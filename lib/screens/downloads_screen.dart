import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/download_item.dart';
import '../models/ytdlp_task.dart';
import '../services/download_manager.dart';
import '../services/ytdlp_task_store.dart';
import 'yt_dlp_screen.dart';
import 'media_player_screen.dart';

class DownloadsPage extends StatefulWidget {
  const DownloadsPage({super.key});

  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage> {
  late final Future<DownloadManager> _managerFuture = DownloadManager.create();
  DownloadManager? _manager;
  StreamSubscription<List<DownloadItem>>? _subscription;
  List<DownloadItem> _items = const [];
  String _filter = 'All';

  @override
  void dispose() {
    _subscription?.cancel();
    _manager?.dispose();
    super.dispose();
  }

  Future<void> _addDownload() async {
    final url = TextEditingController();
    final name = TextEditingController();
    bool authorized = false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add authorized download'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: url,
                onChanged: (_) => setDialogState(() {}),
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Direct file URL',
                  hintText: 'https://example.com/file.mp4',
                ),
              ),
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'File name (optional)'),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: authorized,
                onChanged: (value) =>
                    setDialogState(() => authorized = value ?? false),
                title: const Text('I have permission to save this file'),
                subtitle: const Text(
                  'No DRM, login, paywall or platform restriction bypass.',
                ),
                controlAffinity: ListTileControlAffinity.leading,
              ),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: authorized && url.text.trim().isNotEmpty
                  ? () => Navigator.pop(dialogContext, true)
                  : null,
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    if (accepted != true || !mounted) {
      url.dispose();
      name.dispose();
      return;
    }
    try {
      await _manager?.enqueue(
        url: url.text.trim(),
        fileName: name.text.trim().isEmpty ? null : name.text.trim(),
        sourceAllowsDownload: authorized,
      );
      if (mounted) _message('Download added to queue.');
    } catch (error) {
      if (mounted) _message(error.toString());
    } finally {
      url.dispose();
      name.dispose();
    }
  }

  void _message(String value) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(value)));

  Future<void> _openYtDlp() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const YtDlpScreen()),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<DownloadManager>(
        future: _managerFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _state('Could not start downloads', snapshot.error.toString());
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final manager = _manager ??= snapshot.data!;
          if (_subscription == null) {
            _items = manager.items;
            _subscription = manager.changes.listen((items) {
              if (mounted) setState(() => _items = items);
            });
          }
          final visible = _items.where((item) {
            if (_filter == 'All') return true;
            return item.status.name.toLowerCase() == _filter.toLowerCase();
          }).toList();

          return Scaffold(
            appBar: AppBar(
              title: const Text('Downloads'),
              actions: [
                PopupMenuButton<String>(
                  tooltip: 'Download list options',
                  onSelected: (value) async {
                    if (value == 'clear') await manager.clearCompleted();
                    if (value == 'delete') await manager.clearCompleted(deleteFiles: true);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'clear', child: Text('Remove completed from list')),
                    PopupMenuItem(value: 'delete', child: Text('Delete completed files')),
                  ],
                ),
                IconButton(
                  onPressed: _openYtDlp,
                  icon: const Icon(Icons.graphic_eq_rounded),
                  tooltip: 'yt-dlp media tools',
                ),
                IconButton(
                  onPressed: _addDownload,
                  icon: const Icon(Icons.add),
                  tooltip: 'Add download',
                ),
              ],
            ),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: _addDownload,
              icon: const Icon(Icons.add),
              label: const Text('Add URL'),
            ),
            body: Column(
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(children: [
                    for (final label in [
                      'All',
                      'Queued',
                      'Downloading',
                      'Paused',
                      'Completed',
                      'Failed',
                      'Cancelled',
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(label),
                          selected: _filter == label,
                          onSelected: (_) => setState(() => _filter = label),
                        ),
                      ),
                  ]),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                    children: [
                      if (visible.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: _state(
                            'No direct downloads',
                            'Add a direct file URL from a source that permits saving.',
                          ),
                        )
                      else
                        for (final item in visible)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _downloadCard(manager, item),
                          ),
                      const SizedBox(height: 12),
                      _ytDlpHistory(),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );

  bool _isPlayable(String name) {
    final extension = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    return {
      'mp4', 'm4v', 'mov', 'webm', 'mkv', '3gp',
      'mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac', 'opus',
    }.contains(extension);
  }

  Future<void> _openCompleted(DownloadItem item) async {
    final file = File(item.filePath);
    if (!await file.exists()) {
      if (mounted) _message('Downloaded file is no longer available.');
      return;
    }
    final extension = item.fileName.split('.').last.toLowerCase();
    final audio = {'mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac', 'opus'}.contains(extension);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MediaPlayerScreen(
          path: item.filePath,
          title: item.fileName,
          forceAudio: audio,
        ),
      ),
    );
  }

  Widget _downloadCard(DownloadManager manager, DownloadItem item) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.insert_drive_file_outlined),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                if (item.status == DownloadStatus.completed && _isPlayable(item.fileName))
                  IconButton(
                    tooltip: 'Play downloaded file',
                    icon: const Icon(Icons.play_circle_outline),
                    onPressed: () => _openCompleted(item),
                  ),
                PopupMenuButton<String>(
                  onSelected: (action) {
                    if (action == 'remove') manager.remove(item.id);
                    if (action == 'delete') {
                      manager.remove(item.id, deleteFile: true);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'remove',
                      child: Text('Remove from list'),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete downloaded file'),
                    ),
                  ],
                ),
              ]),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: item.progressFraction ?? (item.totalBytes > 0 ? item.progress : null),
              ),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(
                  child: Text(
                    '${_size(item.receivedBytes)} / '
                    '${item.totalBytes > 0 ? _size(item.totalBytes) : (item.progressFraction == null ? 'Unknown' : '${(item.progress * 100).round()}%')}'
                    ' • ${item.status.name}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (item.status == DownloadStatus.downloading)
                  IconButton(
                    onPressed: () => manager.pause(item.id),
                    icon: const Icon(Icons.pause_circle_outline),
                    tooltip: 'Pause',
                  ),
                if ([
                  DownloadStatus.paused,
                  DownloadStatus.failed,
                  DownloadStatus.cancelled,
                  DownloadStatus.queued,
                ].contains(item.status))
                  IconButton(
                    onPressed: () => manager.resume(item.id),
                    icon: const Icon(Icons.play_circle_outline),
                    tooltip: 'Resume',
                  ),
                if (item.status == DownloadStatus.downloading ||
                    item.status == DownloadStatus.queued)
                  IconButton(
                    onPressed: () => manager.cancel(item.id),
                    icon: const Icon(Icons.cancel_outlined),
                    tooltip: 'Cancel',
                  ),
              ]),
              if (item.error != null)
                Text(
                  item.error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      );

  Widget _ytDlpHistory() => FutureBuilder<List<YtDlpTask>>(
        future: YtDlpTaskStore.loadTasks(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Card(
              child: ListTile(
                leading: const Icon(Icons.warning_amber_rounded),
                title: const Text('yt-dlp history unavailable'),
                subtitle: Text(snapshot.error.toString()),
              ),
            );
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return Card(
              child: ListTile(
                leading: const Icon(Icons.graphic_eq_rounded),
                title: const Text('yt-dlp audio downloads'),
                subtitle: const Text('Your audio download history will appear here.'),
                trailing: IconButton(
                  onPressed: _openYtDlp,
                  icon: const Icon(Icons.add_circle_outline),
                  tooltip: 'Open yt-dlp',
                ),
              ),
            );
          }
          final tasks = snapshot.data!;
          return Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Expanded(
                      child: Text(
                        'yt-dlp audio history',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton(
                      onPressed: _openYtDlp,
                      child: const Text('New'),
                    ),
                  ]),
                  for (final task in tasks)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(_taskIcon(task.status)),
                      title: Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [
                          task.status,
                          if (task.filePath != null) task.filePath!,
                          if (task.error != null) task.error!,
                        ].join(' • '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) async {
                          if (value == 'remove') {
                            final store = await YtDlpTaskStore.create();
                            await store.remove(task.id);
                            if (mounted) setState(() {});
                          }
                          if (value == 'open') _openYtDlp();
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'open',
                            child: Text('New yt-dlp download'),
                          ),
                          PopupMenuItem(
                            value: 'remove',
                            child: Text('Remove history entry'),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );

  IconData _taskIcon(String status) {
    switch (status) {
      case 'completed':
        return Icons.check_circle_outline;
      case 'downloading':
        return Icons.downloading;
      case 'cancelled':
        return Icons.cancel_outlined;
      case 'interrupted':
      case 'failed':
        return Icons.error_outline;
      default:
        return Icons.audio_file_outlined;
    }
  }

  Widget _state(String title, String detail) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.download_for_offline_outlined, size: 52),
              const SizedBox(height: 12),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(detail, textAlign: TextAlign.center),
            ],
          ),
        ),
      );

  String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
