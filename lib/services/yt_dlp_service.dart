import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:ytdlp_flutter/ytdlp_flutter.dart';

class YtDlpService {
  YtDlpService._();

  static final YtDlpService instance = YtDlpService._();
  Future<void>? _initialization;

  Future<void> initialize() async {
    final current = _initialization;
    if (current != null) return current;
    final pending = Ytdlp.init();
    _initialization = pending;
    try {
      await pending;
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  Uri validateUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null ||
        !uri.hasAuthority ||
        !{'http', 'https'}.contains(uri.scheme.toLowerCase()) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('Please enter a valid HTTP or HTTPS media URL.');
    }
    return uri;
  }

  Future<VideoInfo> inspect(String rawUrl) async {
    final uri = validateUrl(rawUrl);
    await initialize();
    return Ytdlp.getVideoInfo(uri.toString());
  }

  Future<String> downloadAudio({
    required String rawUrl,
    required String taskId,
    void Function(YtdlpProgress progress)? onProgress,
  }) async {
    final uri = validateUrl(rawUrl);
    await initialize();
    final documents = await getApplicationDocumentsDirectory();
    final output = Directory('${documents.path}/NPlayer/yt-dlp');
    await output.create(recursive: true);
    return Ytdlp.downloadAudio(
      url: uri.toString(),
      outputDir: output.path,
      taskId: taskId,
      format: 'bestaudio/best',
      onProgress: onProgress,
    );
  }

  Future<bool> cancel(String taskId) => Ytdlp.cancel(taskId);

  Future<String> updateEngine() async {
    await initialize();
    return Ytdlp.update();
  }
}
