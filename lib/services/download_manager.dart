import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/download_item.dart';
import 'direct_download_policy.dart';

/// Persistent foreground download queue for direct files from sources the user
/// is authorized to save. This deliberately does not inspect protected players,
/// bypass DRM, or extract media from restricted streaming services.
class DownloadManager {
  DownloadManager._(this._preferences, this._dio);

  static const _storageKey = 'download_queue_v1';
  final SharedPreferences _preferences;
  final Dio _dio;
  final Map<String, CancelToken> _tokens = {};
  final Map<String, Completer<void>> _transferFinished = {};
  final Map<String, DownloadItem> _items = {};
  final _changes = StreamController<List<DownloadItem>>.broadcast();
  bool _queuePumpRunning = false;

  Stream<List<DownloadItem>> get changes => _changes.stream;
  List<DownloadItem> get items => List.unmodifiable(_items.values.toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));

  static Future<DownloadManager> create({Dio? dio}) async {
    final prefs = await SharedPreferences.getInstance();
    final manager = DownloadManager._(prefs, dio ?? Dio());
    manager._restore();
    unawaited(manager._pumpQueue());
    return manager;
  }

  void _restore() {
    final raw = _preferences.getString(_storageKey);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      for (final value in decoded) {
        final item = DownloadItem.fromJson(value as Map<String, dynamic>);
        // A process death interrupts active requests. Keep their partial bytes
        // and expose them as paused so the user can explicitly resume.
        _items[item.id] = item.status == DownloadStatus.downloading
            ? item.copyWith(status: DownloadStatus.paused)
            : item;
      }
      unawaited(_persist());
    } catch (_) {
      // Corrupt queue metadata must not prevent the application from starting.
      _preferences.remove(_storageKey);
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
      throw ArgumentError('Only valid HTTP and HTTPS URLs without embedded credentials are supported.');
    }
    final uri = Uri.parse(url.trim());
    final directory = await getApplicationDocumentsDirectory();
    final safeName = _safeFileName(fileName ?? _nameFromUri(uri));
    final uniqueName = '${DateTime.now().microsecondsSinceEpoch}_$safeName';
    final item = DownloadItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      url: uri.toString(),
      fileName: safeName,
      filePath: '${directory.path}/$uniqueName',
      status: DownloadStatus.queued,
      receivedBytes: 0,
      totalBytes: 0,
      createdAt: DateTime.now(),
    );
    _items[item.id] = item;
    await _persist();
    _emit();
    unawaited(_pumpQueue());
    return item;
  }

  /// Runs queued tasks one at a time to avoid saturating mobile storage/network.
  Future<void> _pumpQueue() async {
    if (_queuePumpRunning) return;
    _queuePumpRunning = true;
    try {
      while (true) {
        DownloadItem? next;
        for (final candidate in items.reversed) {
          if (candidate.status == DownloadStatus.queued) {
            next = candidate;
            break;
          }
        }
        if (next == null) break;
        await resume(next.id);
      }
    } finally {
      _queuePumpRunning = false;
    }
  }

  Future<void> resume(String id) async {
    var item = _items[id];
    if (item == null || item.status == DownloadStatus.completed) return;
    if (_tokens.containsKey(id)) {
      if (item.status != DownloadStatus.paused) return;
      final finished = _transferFinished[id];
      if (finished != null) await finished.future;
      item = _items[id];
      if (item == null ||
          item.status != DownloadStatus.paused ||
          _tokens.containsKey(id)) {
        return;
      }
    }
    final file = File(item.filePath);
    final exists = await file.exists();
    final offset = exists ? await file.length() : 0;
    final token = CancelToken();
    final transferFinished = Completer<void>();
    _transferFinished[id] = transferFinished;
    _tokens[id] = token;
    var transferOffset = offset;
    item = item.copyWith(
      status: DownloadStatus.downloading,
      receivedBytes: offset,
      clearError: true,
    );
    _items[id] = item;
    await _persist();
    _emit();

    try {
      final response = await _dio.get<ResponseBody>(
        item.url,
        cancelToken: token,
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: true,
          maxRedirects: 5,
          headers: offset > 0 ? {'Range': 'bytes=$offset-'} : null,
          validateStatus: (status) => status != null && status >= 200 && status < 400,
        ),
      );

      final body = response.data;
      if (body == null) throw const HttpException('The server returned an empty response.');
      final isPartial = response.statusCode == HttpStatus.partialContent;
      final contentRange = response.headers.value('content-range');
      final rangeMatch = contentRange == null
          ? null
          : RegExp(r'^bytes ([0-9]+)-([0-9]+)/([0-9]+|[*])$', caseSensitive: false)
              .firstMatch(contentRange.trim());
      if (isPartial) {
        final rangeStart = int.tryParse(rangeMatch?.group(1) ?? '');
        final rangeEnd = int.tryParse(rangeMatch?.group(2) ?? '');
        if (rangeMatch == null ||
            rangeStart != offset ||
            rangeEnd == null ||
            rangeEnd < rangeStart) {
          throw const HttpException('The server returned an invalid byte-range response.');
        }
      }
      if (offset > 0 && !isPartial) {
        // Server ignored Range. Restart cleanly instead of corrupting the file.
        await file.writeAsBytes([], flush: true);
        transferOffset = 0;
        _items[id] = _items[id]!.copyWith(receivedBytes: 0, totalBytes: 0);
      }
      final append = offset > 0 && isPartial;
      final contentLength = int.tryParse(response.headers.value(Headers.contentLengthHeader) ?? '');
      final rangeTotal = rangeMatch?.group(3) == '*'
          ? null
          : int.tryParse(rangeMatch?.group(3) ?? '');
      final responseTotal = rangeTotal ??
          (contentLength == null ? null : contentLength + transferOffset);
      final initial = _items[id]!;
      _items[id] = initial.copyWith(receivedBytes: transferOffset, totalBytes: responseTotal ?? initial.totalBytes);
      var received = transferOffset;
      var lastPersisted = transferOffset;
      final sink = file.openWrite(mode: append ? FileMode.append : FileMode.write);
      try {
        await for (final chunk in body.stream) {
          if (token.isCancelled) break;
          sink.add(chunk);
          received += chunk.length;
          final current = _items[id];
          if (current != null) {
            _items[id] = current.copyWith(receivedBytes: received);
            _emit();
          }
          if (received - lastPersisted >= 1024 * 1024) {
            await _persist();
            lastPersisted = received;
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (token.isCancelled) return;

      final finalLength = await file.length();
      final current = _items[id]!;
      final expected = current.totalBytes;
      if (expected > 0 && finalLength < expected) {
        throw HttpException('The server ended the transfer before the full file arrived.');
      }
      _items[id] = current.copyWith(
        status: DownloadStatus.completed,
        receivedBytes: finalLength,
        totalBytes: expected > 0 ? expected : finalLength,
        clearError: true,
      );
    } catch (error) {
      if (error is DioException && CancelToken.isCancel(error)) return;
      final current = _items[id];
      if (current != null) {
        final message = error is DioException ? error.message : error.toString();
        _items[id] = current.copyWith(status: DownloadStatus.failed, error: message ?? 'Download failed');
      }
    } finally {
      _tokens.remove(id);
      try {
        await _persist();
        _emit();
      } finally {
        _transferFinished.remove(id);
        if (!transferFinished.isCompleted) transferFinished.complete();
      }
      if (!_queuePumpRunning) unawaited(_pumpQueue());
    }
  }

  Future<void> pause(String id) async {
    final item = _items[id];
    if (item == null || item.status != DownloadStatus.downloading) return;
    _items[id] = item.copyWith(status: DownloadStatus.paused);
    _tokens[id]?.cancel('Paused by user');
    await _persist();
    _emit();
  }

  Future<void> cancel(String id, {bool deletePartialFile = false}) async {
    _tokens[id]?.cancel('Cancelled by user');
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
    final item = _items[id];
    if (item == null) return;
    _tokens[id]?.cancel('Removed from queue');
    if (deleteFile) {
      final file = File(item.filePath);
      if (await file.exists()) await file.delete();
    }
    _items.remove(id);
    await _persist();
    _emit();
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
    return cleaned.isEmpty ? 'download.bin' : cleaned.substring(0, cleaned.length > 120 ? 120 : cleaned.length);
  }

  Future<void> dispose() async {
    for (final token in _tokens.values) {
      token.cancel('Download manager disposed');
    }
    await _changes.close();
    _dio.close(force: true);
  }
}
, caseSensitive: false)
              .firstMatch(contentRange.trim());
      if (isPartial) {
        final rangeStart = int.tryParse(rangeMatch?.group(1) ?? '');
        final rangeEnd = int.tryParse(rangeMatch?.group(2) ?? '');
        if (rangeMatch == null ||
            rangeStart != offset ||
            rangeEnd == null ||
            rangeEnd < rangeStart) {
          throw const HttpException('The server returned an invalid byte-range response.');
        }
      }
      if (offset > 0 && !isPartial) {
        // Server ignored Range. Restart cleanly instead of corrupting the file.
        await file.writeAsBytes([], flush: true);
        transferOffset = 0;
        _items[id] = _items[id]!.copyWith(receivedBytes: 0, totalBytes: 0);
      }
      final append = offset > 0 && isPartial;
      final contentLength = int.tryParse(response.headers.value(Headers.contentLengthHeader) ?? '');
      final rangeTotal = rangeMatch?.group(3) == '*'
          ? null
          : int.tryParse(rangeMatch?.group(3) ?? '');
      final responseTotal = rangeTotal ??
          (contentLength == null ? null : contentLength + transferOffset);
      final initial = _items[id]!;
      _items[id] = initial.copyWith(receivedBytes: transferOffset, totalBytes: responseTotal ?? initial.totalBytes);
      var received = transferOffset;
      var lastPersisted = transferOffset;
      final sink = file.openWrite(mode: append ? FileMode.append : FileMode.write);
      try {
        await for (final chunk in body.stream) {
          if (token.isCancelled) break;
          sink.add(chunk);
          received += chunk.length;
          final current = _items[id];
          if (current != null) {
            _items[id] = current.copyWith(receivedBytes: received);
            _emit();
          }
          if (received - lastPersisted >= 1024 * 1024) {
            await _persist();
            lastPersisted = received;
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (token.isCancelled) return;

      final finalLength = await file.length();
      final current = _items[id]!;
      final expected = current.totalBytes;
      if (expected > 0 && finalLength < expected) {
        throw HttpException('The server ended the transfer before the full file arrived.');
      }
      _items[id] = current.copyWith(
        status: DownloadStatus.completed,
        receivedBytes: finalLength,
        totalBytes: expected > 0 ? expected : finalLength,
        clearError: true,
      );
    } catch (error) {
      if (error is DioException && CancelToken.isCancel(error)) return;
      final current = _items[id];
      if (current != null) {
        final message = error is DioException ? error.message : error.toString();
        _items[id] = current.copyWith(status: DownloadStatus.failed, error: message ?? 'Download failed');
      }
    } finally {
      _tokens.remove(id);
      try {
        await _persist();
        _emit();
      } finally {
        _transferFinished.remove(id);
        if (!transferFinished.isCompleted) transferFinished.complete();
      }
      if (!_queuePumpRunning) unawaited(_pumpQueue());
    }
  }

  Future<void> pause(String id) async {
    final item = _items[id];
    if (item == null || item.status != DownloadStatus.downloading) return;
    _items[id] = item.copyWith(status: DownloadStatus.paused);
    _tokens[id]?.cancel('Paused by user');
    await _persist();
    _emit();
  }

  Future<void> cancel(String id, {bool deletePartialFile = false}) async {
    _tokens[id]?.cancel('Cancelled by user');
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
    final item = _items[id];
    if (item == null) return;
    _tokens[id]?.cancel('Removed from queue');
    if (deleteFile) {
      final file = File(item.filePath);
      if (await file.exists()) await file.delete();
    }
    _items.remove(id);
    await _persist();
    _emit();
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
    return cleaned.isEmpty ? 'download.bin' : cleaned.substring(0, cleaned.length > 120 ? 120 : cleaned.length);
  }

  Future<void> dispose() async {
    for (final token in _tokens.values) {
      token.cancel('Download manager disposed');
    }
    await _changes.close();
    _dio.close(force: true);
  }
}
, caseSensitive: false)
              .firstMatch(contentRange.trim());
      final initial = _items[id]!;
      _items[id] = initial.copyWith(receivedBytes: transferOffset, totalBytes: responseTotal ?? initial.totalBytes);
      var received = transferOffset;
      var lastPersisted = transferOffset;
      final sink = file.openWrite(mode: append ? FileMode.append : FileMode.write);
      try {
        await for (final chunk in body.stream) {
          if (token.isCancelled) break;
          sink.add(chunk);
          received += chunk.length;
          final current = _items[id];
          if (current != null) {
            _items[id] = current.copyWith(receivedBytes: received);
            _emit();
          }
          if (received - lastPersisted >= 1024 * 1024) {
            await _persist();
            lastPersisted = received;
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (token.isCancelled) return;

      final finalLength = await file.length();
      final current = _items[id]!;
      final expected = current.totalBytes;
      if (expected > 0 && finalLength < expected) {
        throw HttpException('The server ended the transfer before the full file arrived.');
      }
      _items[id] = current.copyWith(
        status: DownloadStatus.completed,
        receivedBytes: finalLength,
        totalBytes: expected > 0 ? expected : finalLength,
        clearError: true,
      );
    } catch (error) {
      if (error is DioException && CancelToken.isCancel(error)) return;
      final current = _items[id];
      if (current != null) {
        final message = error is DioException ? error.message : error.toString();
        _items[id] = current.copyWith(status: DownloadStatus.failed, error: message ?? 'Download failed');
      }
    } finally {
      _tokens.remove(id);
      try {
        await _persist();
        _emit();
      } finally {
        _transferFinished.remove(id);
        if (!transferFinished.isCompleted) transferFinished.complete();
      }
      if (!_queuePumpRunning) unawaited(_pumpQueue());
    }
  }

  Future<void> pause(String id) async {
    final item = _items[id];
    if (item == null || item.status != DownloadStatus.downloading) return;
    _items[id] = item.copyWith(status: DownloadStatus.paused);
    _tokens[id]?.cancel('Paused by user');
    await _persist();
    _emit();
  }

  Future<void> cancel(String id, {bool deletePartialFile = false}) async {
    _tokens[id]?.cancel('Cancelled by user');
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
    final item = _items[id];
    if (item == null) return;
    _tokens[id]?.cancel('Removed from queue');
    if (deleteFile) {
      final file = File(item.filePath);
      if (await file.exists()) await file.delete();
    }
    _items.remove(id);
    await _persist();
    _emit();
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
    return cleaned.isEmpty ? 'download.bin' : cleaned.substring(0, cleaned.length > 120 ? 120 : cleaned.length);
  }

  Future<void> dispose() async {
    for (final token in _tokens.values) {
      token.cancel('Download manager disposed');
    }
    await _changes.close();
    _dio.close(force: true);
  }
}
, caseSensitive: false)
              .firstMatch(contentRange.trim());
      if (isPartial) {
        final rangeStart = int.tryParse(rangeMatch?.group(1) ?? '');
        final rangeEnd = int.tryParse(rangeMatch?.group(2) ?? '');
        if (rangeMatch == null ||
            rangeStart != offset ||
            rangeEnd == null ||
            rangeEnd < rangeStart) {
          throw const HttpException('The server returned an invalid byte-range response.');
        }
      }
      if (offset > 0 && !isPartial) {
        // Server ignored Range. Restart cleanly instead of corrupting the file.
        await file.writeAsBytes([], flush: true);
        transferOffset = 0;
        _items[id] = _items[id]!.copyWith(receivedBytes: 0, totalBytes: 0);
      }
      final append = offset > 0 && isPartial;
      final contentLength = int.tryParse(response.headers.value(Headers.contentLengthHeader) ?? '');
      final rangeTotal = rangeMatch?.group(3) == '*'
          ? null
          : int.tryParse(rangeMatch?.group(3) ?? '');
      final responseTotal = rangeTotal ??
          (contentLength == null ? null : contentLength + transferOffset);
      final initial = _items[id]!;
      _items[id] = initial.copyWith(receivedBytes: transferOffset, totalBytes: responseTotal ?? initial.totalBytes);
      var received = transferOffset;
      var lastPersisted = transferOffset;
      final sink = file.openWrite(mode: append ? FileMode.append : FileMode.write);
      try {
        await for (final chunk in body.stream) {
          if (token.isCancelled) break;
          sink.add(chunk);
          received += chunk.length;
          final current = _items[id];
          if (current != null) {
            _items[id] = current.copyWith(receivedBytes: received);
            _emit();
          }
          if (received - lastPersisted >= 1024 * 1024) {
            await _persist();
            lastPersisted = received;
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (token.isCancelled) return;

      final finalLength = await file.length();
      final current = _items[id]!;
      final expected = current.totalBytes;
      if (expected > 0 && finalLength < expected) {
        throw HttpException('The server ended the transfer before the full file arrived.');
      }
      _items[id] = current.copyWith(
        status: DownloadStatus.completed,
        receivedBytes: finalLength,
        totalBytes: expected > 0 ? expected : finalLength,
        clearError: true,
      );
    } catch (error) {
      if (error is DioException && CancelToken.isCancel(error)) return;
      final current = _items[id];
      if (current != null) {
        final message = error is DioException ? error.message : error.toString();
        _items[id] = current.copyWith(status: DownloadStatus.failed, error: message ?? 'Download failed');
      }
    } finally {
      _tokens.remove(id);
      try {
        await _persist();
        _emit();
      } finally {
        _transferFinished.remove(id);
        if (!transferFinished.isCompleted) transferFinished.complete();
      }
      if (!_queuePumpRunning) unawaited(_pumpQueue());
    }
  }

  Future<void> pause(String id) async {
    final item = _items[id];
    if (item == null || item.status != DownloadStatus.downloading) return;
    _items[id] = item.copyWith(status: DownloadStatus.paused);
    _tokens[id]?.cancel('Paused by user');
    await _persist();
    _emit();
  }

  Future<void> cancel(String id, {bool deletePartialFile = false}) async {
    _tokens[id]?.cancel('Cancelled by user');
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
    final item = _items[id];
    if (item == null) return;
    _tokens[id]?.cancel('Removed from queue');
    if (deleteFile) {
      final file = File(item.filePath);
      if (await file.exists()) await file.delete();
    }
    _items.remove(id);
    await _persist();
    _emit();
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
    return cleaned.isEmpty ? 'download.bin' : cleaned.substring(0, cleaned.length > 120 ? 120 : cleaned.length);
  }

  Future<void> dispose() async {
    for (final token in _tokens.values) {
      token.cancel('Download manager disposed');
    }
    await _changes.close();
    _dio.close(force: true);
  }
}
