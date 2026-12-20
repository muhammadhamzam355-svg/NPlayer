import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:ytdlp_flutter/ytdlp_flutter.dart';

import '../models/library_entry.dart';
import '../models/ytdlp_task.dart';
import '../services/library_store.dart';
import '../services/yt_dlp_service.dart';
import '../services/ytdlp_task_store.dart';

class YtDlpScreen extends StatefulWidget {
  const YtDlpScreen({super.key});

  @override
  State<YtDlpScreen> createState() => _YtDlpScreenState();
}

class _YtDlpScreenState extends State<YtDlpScreen> {
  final _url = TextEditingController();
  final _service = YtDlpService.instance;
  VideoInfo? _info;
  String? _inspectedUrl;
  bool _authorized = false;
  bool _loadingInfo = false;
  bool _downloading = false;
  bool _updatingEngine = false;
  double? _progress;
  int? _downloadedBytes;
  int? _totalBytes;
  int? _eta;
  String? _error;
  String? _savedPath;
  late String _taskId =
      'nplayer-${DateTime.now().microsecondsSinceEpoch}';

  @override
  void dispose() {
    _url.dispose();
    if (_downloading) unawaited(_service.cancel(_taskId));
    super.dispose();
  }

  Future<void> _inspect() async {
    if (_loadingInfo || _downloading || _updatingEngine) return;
    FocusScope.of(context).unfocus();
    final requestedUrl = _url.text.trim();
    setState(() {
      _loadingInfo = true;
      _error = null;
      _info = null;
      _inspectedUrl = null;
      _savedPath = null;
    });
    try {
      final info = await _service.inspect(requestedUrl);
      if (!mounted || _url.text.trim() != requestedUrl) return;
      setState(() {
        _info = info;
        _inspectedUrl = requestedUrl;
      });
    } catch (error) {
      if (mounted && _url.text.trim() == requestedUrl) {
        setState(() => _error = _friendlyError(error));
      }
    } finally {
      if (mounted) setState(() => _loadingInfo = false);
    }
  }

  Future<void> _downloadAudio() async {
    if (_downloading || _loadingInfo || _updatingEngine || !_authorized ||
        _info == null ||
        _inspectedUrl != _url.text.trim()) return;
    _taskId = 'nplayer-${DateTime.now().microsecondsSinceEpoch}';
    setState(() {
      _downloading = true;
      _progress = null;
      _downloadedBytes = null;
      _totalBytes = null;
      _eta = null;
      _error = null;
      _savedPath = null;
    });
    YtDlpTaskStore? history;
    final taskTitle = _info?.title ?? 'yt-dlp audio download';
    final taskCreatedAt = DateTime.now();
    try {
      history = await YtDlpTaskStore.create();
      await history.save(YtDlpTask(
        id: _taskId,
        url: _url.text.trim(),
        title: taskTitle,
        status: 'downloading',
        createdAt: taskCreatedAt,
      ));
      final path = await _service.downloadAudio(
        rawUrl: _url.text,
        taskId: _taskId,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() {
            _progress = progress.fraction?.clamp(0.0, 1.0).toDouble();
            _downloadedBytes = progress.downloadedBytes;
            _totalBytes = progress.totalBytes;
            _eta = progress.etaSeconds == null
                ? null
                : progress.etaSeconds!.clamp(0, 24 * 60 * 60).toInt();
          });
        },
      );
      final file = File(path);
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file || stat.size <= 0) {
        throw StateError('The media engine returned an empty or invalid output file.');
      }
      final store = await LibraryStore.create();
      await store.addAll([
        LibraryEntry(
          path: path,
          name: path.split(Platform.pathSeparator).last,
          size: stat.size,
          extension: path.split('.').last.toLowerCase(),
          addedAt: DateTime.now(),
          kind: 'Music',
        ),
      ]);
      await history.save(YtDlpTask(
        id: _taskId,
        url: _url.text.trim(),
        title: taskTitle,
        status: 'completed',
        createdAt: taskCreatedAt,
        filePath: path,
      ));
      if (mounted) setState(() => _savedPath = path);
    } catch (error) {
      final cancelled = error is YtdlpCancelledException;
      if (history != null) {
        try {
          await history.save(YtDlpTask(
            id: _taskId,
            url: _url.text.trim(),
            title: taskTitle,
            status: cancelled ? 'cancelled' : 'failed',
            createdAt: taskCreatedAt,
            error: _friendlyError(error),
          ));
        } catch (_) {
          // Preserve the original download error if local history cannot be saved.
        }
      }
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _updateEngine() async {
    setState(() => _updatingEngine = true);
    try {
      final status = await _service.updateEngine();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(status)),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Engine update failed: ${_friendlyError(error)}')),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingEngine = false);
    }
  }

  Future<void> _cancel() async {
    try {
      final requested = await _service.cancel(_taskId);
      if (mounted && requested) {
        setState(() => _error = 'Cancellation requested…');
      }
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    }
  }

  String _friendlyError(Object error) {
    if (error is YtdlpCancelledException) {
      return 'Download cancelled.';
    }
    if (error is FormatException) return error.message;
    if (error is StateError) return error.message;
    final value = error.toString();
    if (value.contains('UnsupportedError')) {
      return 'This feature is not supported on this device or platform.';
    }
    return value.replaceFirst(
      RegExp(r'^(Exception|ArgumentError):\s*'),
      '',
    );
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return Scaffold(
      appBar: AppBar(
        title: const Text('yt-dlp media'),
        actions: [
          IconButton(
            onPressed: _updatingEngine || _downloading || _loadingInfo
                ? null
                : _updateEngine,
            tooltip: 'Update yt-dlp engine',
            icon: _updatingEngine
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.system_update_alt),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            enabled: !_downloading && !_loadingInfo && !_updatingEngine,
            controller: _url,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {
              _info = null;
              _inspectedUrl = null;
              _authorized = false;
              _savedPath = null;
              _error = null;
            }),
            onSubmitted: (_) => _inspect(),
            decoration: InputDecoration(
              labelText: 'Media page URL',
              hintText: 'Paste a public media page URL',
              prefixIcon: const Icon(Icons.link),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                onPressed: _loadingInfo || _downloading || _updatingEngine
                    ? null
                    : _inspect,
                icon: const Icon(Icons.search),
                tooltip: 'Inspect media',
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'First use may download and prepare the yt-dlp runtime. A Wi-Fi connection is recommended for initial setup.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _loadingInfo || _downloading || _updatingEngine || _url.text.trim().isEmpty
                ? null
                : _inspect,
            icon: _loadingInfo
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.info_outline),
            label: const Text('Get media information'),
          ),
          if (info != null) ...[
            const SizedBox(height: 20),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (info.thumbnailUrl != null)
                    Image.network(
                      info.thumbnailUrl!,
                      height: 190,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          const SizedBox(height: 12),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          info.title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(info.uploader ?? 'Unknown publisher'),
                        if (info.webpageUrl != null) ...[
                          const SizedBox(height: 6),
                          SelectableText(
                            info.webpageUrl!,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                        if (info.durationSeconds != null)
                          Text('Duration: ${_duration(info.durationSeconds!)}'),
                        if (info.ext != null) Text('Source format: ${info.ext}'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Audio download',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'Downloads the best available audio stream in its original container when supported. No re-encoding is requested.',
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _authorized,
              onChanged: _downloading
                  ? null
                  : (value) => setState(() => _authorized = value ?? false),
              title: const Text('I own this content or have permission to save it'),
              subtitle: const Text(
                'No DRM, account, paywall or access-control bypass.',
              ),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            if (_downloading) ...[
              LinearProgressIndicator(value: _progress),
              const SizedBox(height: 6),
              Text(_progressLabel),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _cancel,
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Cancel'),
                ),
              ),
            ] else
              FilledButton.icon(
                onPressed: _authorized ? _downloadAudio : null,
                icon: const Icon(Icons.audio_file),
                label: const Text('Download audio'),
              ),
          ],
          if (_savedPath != null) ...[
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.check_circle, color: Colors.green),
              title: const Text('Saved to Library'),
              subtitle: Text(
                _savedPath!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_error!),
              ),
            ),
          ],
          const SizedBox(height: 20),
          const Text(
            'Use only with content you are allowed to download. Availability depends on the source and its terms. Protected or restricted streams are not supported by this app.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  String get _progressLabel {
    final parts = <String>[];
    if (_progress != null) {
      parts.add('${(_progress! * 100).toStringAsFixed(1)}%');
    }
    if (_downloadedBytes != null) {
      parts.add(
        '${_formatBytes(_downloadedBytes!)}'
        '${_totalBytes == null ? '' : ' / ${_formatBytes(_totalBytes!)}'}',
      );
    }
    if (_eta != null) parts.add('ETA ${_eta}s');
    return parts.isEmpty ? 'Downloading…' : parts.join(' • ');
  }

  String _formatBytes(int bytes) {
    const unit = 1024;
    if (bytes < unit) return '$bytes B';
    if (bytes < unit * unit) return '${(bytes / unit).toStringAsFixed(1)} KB';
    if (bytes < unit * unit * unit) {
      return '${(bytes / (unit * unit)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (unit * unit * unit)).toStringAsFixed(2)} GB';
  }

  String _duration(double seconds) {
    final value = seconds.round();
    final hours = value ~/ 3600;
    final minutes = (value % 3600) ~/ 60;
    final remaining = value % 60;
    return hours > 0
        ? '$hours:${minutes.toString().padLeft(2, '0')}:${remaining.toString().padLeft(2, '0')}'
        : '$minutes:${remaining.toString().padLeft(2, '0')}';
  }
}
