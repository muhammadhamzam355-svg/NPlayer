import 'package:background_downloader/background_downloader.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owns the native background transfer runtime for the app.
class BackgroundDownloadRuntime {
  BackgroundDownloadRuntime._();

  static Future<void>? _initialization;

  static Future<void> initialize() => _initialization ??= _initialize();

  static Future<void> _initialize() async {
    final downloader = FileDownloader();
    await downloader.configure(
      globalConfig: (Config.holdingQueue, (1, 1, 1)),
    );
    await downloader.start(autoCleanDatabase: true);
    downloader.configureNotification(
      running: const TaskNotification('NPlayer downloading', '{filename} · {progress}'),
      complete: const TaskNotification('Download complete', '{filename}'),
      error: const TaskNotification('Download failed', '{filename}'),
      paused: const TaskNotification('Download paused', '{filename}'),
      canceled: const TaskNotification('Download cancelled', '{filename}'),
      progressBar: true,
    );
  }

  static Future<PermissionStatus> requestNotificationPermission() async {
    await initialize();
    final downloader = FileDownloader();
    const permission = PermissionType.notifications;
    var status = await downloader.permissions.status(permission);
    final preferences = await SharedPreferences.getInstance();
    final alreadyPrompted = preferences.getBool('notifications_permission_prompted') ?? false;
    if (status != PermissionStatus.granted && !alreadyPrompted) {
      await preferences.setBool('notifications_permission_prompted', true);
      status = await downloader.permissions.request(permission);
    }
    return status;
  }
}
