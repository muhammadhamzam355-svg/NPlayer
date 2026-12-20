import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/download_item.dart';
import '../models/library_entry.dart';
import 'background_download_runtime.dart';
import 'direct_download_policy.dart';
import 'library_store.dart';

/// Persistent Android-native background download queue.
class DownloadManager {
  DownloadManager._(this._preferences);

  static const _storageKey = 'download_queue_v1';
  final SharedPreferences _preferences;
  final Map<String, Transfer> _transfers = {};
  final Map<String, void Function()> _progressListeners = {};
  final Map<String, void Function()> _statusListeners = {};
  final Map<String, DownloadItem> _items = {};
  final _changes = StreamController<List<DownloadItem>>.broadcast();

  Stream<List<DownloadItem>> get changes => _changes.stream;
  List<DownloadItem> get items => List.unmodifiable(
        _items.values.toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      );

  static Future<DownloadManager> create() async {
    await BackgroundDownloadRuntime.initialize();
    final preferences = await SharedPreferences.getInstance();
    final manager = DownloadManager._(preferences);
    manager._restore();
    unawaited(manager._reconnectNativeTasks());
    return manager;
  }

  void _restore() {
    final raw = _preferences.getString(_storageKey);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      for (final value in decoded) {
        final item = DownloadItem.fromJson(value as Map<String, dynamic>);
        _items[item.id] = item;
      }
    } catch (_) {
      _preferences.remove(_storageKey);
    }
  }

  Future<void> _reconnectNativeTasks() async {
    final records = await FileDownloader().database.allRecords();
    final recordsById = {for (final record in records) record.taskId: record};
    for (final item in items) {
      if (item.status == DownloadStatus.completed ||
          item.status == DownloadStatus.failed ||
          item.status == DownloadStatus.cancelled) {
        continue;
      }
      final record = recordsById[item.id];
      if (record != null && record.status.isFinalState &&
          record.status != TaskStatus.complete) {
        _items[item.id] = item.copyWith(
          status: record.status == TaskStatus.canceled
              ? DownloadStatus.cancelled
              : DownloadStatus.failed,
          error: record.status == TaskStatus.notFound
              ? 'The source file was not found (HTTP 404).'
              : record.status == TaskStatus.failed
                  ? 'The background transfer failed.'
                  : null,
        );
        await _persist();
        _emit();
        continue;
      }
      try {
        final transfer = await FileDownloader().transfers.getOrStart(_taskFor(item));
        _attach(transfer);
        _syncTransfer(transfer);
      } catch (error) {
        final current = _items[item.id];
        if (current != null && current.status != DownloadStatus.paused) {
          _items[item.id] = current.copyWith(
            status: DownloadStatus.failed,
            error: 'Could not restore background transfer: $error',
          );
          await _persist();
          _emit();
        }
      }
    }
  }

  Future<DownloadItem> enqueue({
    required String url,
    String? fileName,
    required bool sourceAllowsDownload,
  }) async {
    if (!sourceAllowsDownload) {
      throw ArgumentError('The source has not authorized downloading this file.');
    }
    if (!DirectDownloadPolicy.isAllowedUrl(url)) {
      throw ArgumentError(
        'Only valid HTTP and HTTPS URLs without embedded credentials are supported.',
      );
    }

    // Notification permission is optional; denying it must not block downloads.
    try {
      await BackgroundDownloadRuntime.requestNotificationPermission();
    } catch (_) {
      // Continue without notifications if the platform permission is unavailable.
    }

    final uri = Uri.parse(url.trim());
    final directory = await getApplicationDocumentsDirectory();
    final downloadDirectory = Directory(
      '${directory.path}${Platform.pathSeparator}NPlayer',
    );
    await downloadDirectory.create(recursive: true);

    final safeName = _safeFileName(fileName ?? _nameFromUri(uri));
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final uniqueName = '${id}_$safeName';
    final item = DownloadItem(
      id: id,
      url: uri.toString(),
      fileName: safeName,
      filePath: '${downloadDirectory.path}${Platform.pathSeparator}$uniqueName',
      status: DownloadStatus.queued,
      receivedBytes: 0,
      totalBytes: 0,
      progressFraction: 0,
      createdAt: DateTime.now(),
    );
    _items[item.id] = item;
    await _persist();
    _emit();
    await _startTransfer(item);
    return _items[item.id] ?? item;
  }

  DownloadTask _taskFor(DownloadItem item) {
    final nativeFilename = item.filePath.split(Platform.pathSeparator).last;
    return DownloadTask(
      taskId: item.id,
      url: item.url,
      filename: nativeFilename,
      directory: 'NPlayer',
      baseDirectory: BaseDirectory.applicationDocuments,
      updates: Updates.statusAndProgress,
      allowPause: true,
      retries: 3,
      transferHints: {TransferHint.largeFile},
      displayName: item.fileName,
    );
  }

  Future<void> _startTransfer(DownloadItem item) async {
    final transfer = await FileDownloader().transfers.getOrStart(_taskFor(item));
    _attach(transfer);
    _syncTransfer(transfer);
  }

  void _attach(Transfer transfer) {
    final id = transfer.task.taskId;
    final previous = _transfers[id];
    final oldProgress = _progressListeners.remove(id);
    final oldStatus = _statusListeners.remove(id);
    if (previous != null) {
      if (oldProgress != null) previous.progressNotifier.removeListener(oldProgress);
      if (oldStatus != null) previous.statusNotifier.removeListener(oldStatus);
    }

    void progressChanged() {
      final current = _items[id];
      if (current == null) return;
      final fraction = transfer.progressNotifier.value;
      _items[id] = current.copyWith(
        progressFraction: fraction,
        receivedBytes: current.totalBytes > 0 && fraction != null
            ? (current.totalBytes * fraction).round()
            : current.receivedBytes,
      );
      _emit();
      unawaited(_persist());
    }

    void statusChanged() => _syncTransfer(transfer);

    _transfers[id] = transfer;
    _progressListeners[id] = progressChanged;
    _statusListeners[id] = statusChanged;
    transfer.progressNotifier.addListener(progressChanged);
    transfer.statusNotifier.addListener(statusChanged);
    progressChanged();
  }

  void _syncTransfer(Transfer transfer) {
    final id = transfer.task.taskId;
    final item = _items[id];
    if (item == null) return;
    final status = transfer.statusNotifier.value;
    DownloadStatus mapped;
    if (status == TaskStatus.complete) {
      mapped = DownloadStatus.completed;
    } else if (status == TaskStatus.failed || status == TaskStatus.notFound) {
      mapped = DownloadStatus.failed;
    } else if (status == TaskStatus.canceled) {
      mapped = DownloadStatus.cancelled;
    } else if (status == TaskStatus.paused) {
      mapped = DownloadStatus.paused;
    } else if (status == TaskStatus.running) {
      mapped = DownloadStatus.downloading;
    } else {
      mapped = DownloadStatus.queued;
    }

    final fraction = transfer.progressNotifier.value;
    _items[id] = item.copyWith(
      status: mapped,
      progressFraction: fraction,
      receivedBytes: item.totalBytes > 0 && fraction != null
          ? (item.totalBytes * fraction).round()
          : item.receivedBytes,
      clearError: mapped == DownloadStatus.downloading,
    );
    _emit();
    unawaited(_persist());

    if (mapped == DownloadStatus.completed) {
      unawaited(_registerTransferFile(id, transfer));
    } else if (mapped == DownloadStatus.failed) {
      final error = transfer.exceptionNotifier.value;
      if (error != null) {
        _items[id] = _items[id]!.copyWith(error: error.toString());
        unawaited(_persist());
        _emit();
      }
    }
  }

  Future<void> _registerTransferFile(String id, Transfer transfer) async {
    try {
      final file = await transfer.file;
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file || stat.size <= 0) return;
      final current = _items[id];
      if (current == null) return;
      _items[id] = current.copyWith(
        filePath: file.path,
        receivedBytes: stat.size,
        totalBytes: stat.size,
        progressFraction: 1,
        status: DownloadStatus.completed,
        clearError: true,
      );
      await _registerCompletedFile(file, displayName: current.fileName);
      await _persist();
      _emit();
    } catch (error) {
      final current = _items[id];
      if (current != null) {
        _items[id] = current.copyWith(
          status: DownloadStatus.failed,
          error: 'The background task completed but its file could not be opened: $error',
        );
        await _persist();
        _emit();
      }
    }
  }

  Future<void> resume(String id) async {
    final item = _items[id];
    if (item == null || item.status == DownloadStatus.completed) return;
    final existing = _transfers[id];
    if (existing != null && existing.statusNotifier.value == TaskStatus.paused) {
      final resumed = await existing.resume();
      if (resumed) {
        _syncTransfer(existing);
        return;
      }
      await _startTransfer(item);
      return;
    }
    await _startTransfer(item);
  }

  Future<void> pause(String id) async {
    final item = _items[id];
    if (item == null) return;
    final transfer = _transfers[id] ??
        await FileDownloader().transfers.getOrStart(_taskFor(item));
    _attach(transfer);
    await transfer.pause();
    _syncTransfer(transfer);
  }

  Future<void> cancel(String id, {bool deletePartialFile = false}) async {
    final transfer = _transfers[id];
    final cancelled = transfer != null
        ? await transfer.cancel()
        : await FileDownloader().cancelTaskWithId(id);
    if (!cancelled && transfer != null) {
      _syncTransfer(transfer);
      return;
    }
    final item = _items[id];
    if (item == null) return;
    if (deletePartialFile) {
      final file = File(item.filePath);
      if (await file.exists()) await file.delete();
      _items.remove(id);
    } else {
      _items[id] = item.copyWith(status: DownloadStatus.cancelled);
    }
    await _persist();
    _emit();
  }

  Future<void> remove(String id, {bool deleteFile = false}) async {
    final transfer = _transfers[id];
    if (transfer != null && !transfer.statusNotifier.value.isFinalState) {
      final cancelled = await transfer.cancel();
      if (!cancelled) return;
    } else if (transfer == null) {
      await FileDownloader().cancelTaskWithId(id);
    }
    final item = _items[id];
    if (item == null) return;
    if (deleteFile) {
      final file = File(item.filePath);
      if (await file.exists()) await file.delete();
      final library = await LibraryStore.create();
      await library.remove(item.filePath);
    }
    _items.remove(id);
    await _persist();
    _emit();
  }

  Future<void> clearCompleted({bool deleteFiles = false}) async {
    final completed = _items.values
        .where((item) => item.status == DownloadStatus.completed)
        .toList();
    for (final item in completed) {
      if (deleteFiles) {
        final file = File(item.filePath);
        if (await file.exists()) await file.delete();
        final library = await LibraryStore.create();
        await library.remove(item.filePath);
      }
      _items.remove(item.id);
    }
    await _persist();
    _emit();
  }

  Future<void> _registerCompletedFile(File file, {String? displayName}) async {
    try {
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file || stat.size <= 0) return;
      final name = file.uri.pathSegments.isEmpty
          ? 'download'
          : file.uri.pathSegments.last;
      final extension = name.contains('.')
          ? name.split('.').last.toLowerCase()
          : '';
      const videos = {'mp4', 'm4v', 'mov', 'webm', 'mkv', '3gp', 'ogv'};
      const music = {'mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac', 'opus'};
      const images = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic'};
      const documents = {
        'pdf', 'txt', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'epub',
      };
      final kind = videos.contains(extension)
          ? 'Videos'
          : music.contains(extension)
              ? 'Music'
              : images.contains(extension)
                  ? 'Images'
                  : documents.contains(extension)
                      ? 'Documents'
                      : 'Other';
      final store = await LibraryStore.create();
      await store.addAll([
        LibraryEntry(
          path: file.path,
          name: displayName ?? name,
          size: stat.size,
          extension: extension,
          addedAt: DateTime.now(),
          kind: kind,
        ),
      ]);
    } catch (_) {
      // Keep a successful transfer successful even if Library indexing fails.
    }
  }

  Future<void> _persist() async {
    await _preferences.setString(
      _storageKey,
      jsonEncode(_items.values.map((item) => item.toJson()).toList()),
    );
  }

  void _emit() {
    if (!_changes.isClosed) _changes.add(items);
  }

  String _nameFromUri(Uri uri) {
    final segment = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    return segment.isEmpty ? 'download.bin' : segment;
  }

  String _safeFileName(String value) {
    final cleaned = value.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
    return cleaned.isEmpty
        ? 'download.bin'
        : cleaned.substring(0, cleaned.length > 120 ? 120 : cleaned.length);
  }

  Future<void> dispose() async {
    for (final entry in _transfers.entries) {
      final progress = _progressListeners[entry.key];
      final status = _statusListeners[entry.key];
      if (progress != null) entry.value.progressNotifier.removeListener(progress);
      if (status != null) entry.value.statusNotifier.removeListener(status);
    }
    _transfers.clear();
    _progressListeners.clear();
    _statusListeners.clear();
    await _changes.close();
  }
}
