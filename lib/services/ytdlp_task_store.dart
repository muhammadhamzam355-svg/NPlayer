import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/ytdlp_task.dart';

class YtDlpTaskStore {
  YtDlpTaskStore._(this._preferences, this._tasks);

  static const _key = 'ytdlp_task_history_v1';
  final SharedPreferences _preferences;
  final List<YtDlpTask> _tasks;

  List<YtDlpTask> get tasks => List.unmodifiable(_tasks);

  static Future<YtDlpTaskStore> create({bool recoverInterrupted = false}) async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_key);
    final tasks = <YtDlpTask>[];
    var recoveredInterruptedTask = false;
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        for (final value in decoded) {
          if (value is Map<String, dynamic>) {
            var task = YtDlpTask.fromJson(value);
            // The wrapper does not expose durable task restoration/resume.
            if (recoverInterrupted && task.status == 'downloading') {
              recoveredInterruptedTask = true;
              task = task.copyWith(
                status: 'interrupted',
                error: 'App closed before this task finished. Start it again from its source.',
              );
            }
            tasks.add(task);
          }
        }
      } catch (_) {
        await preferences.remove(_key);
      }
    }
    final store = YtDlpTaskStore._(preferences, tasks);
    if (recoveredInterruptedTask) await store._persist();
    return store;
  }

  static Future<void> recoverInterruptedTasks() async {
    await create(recoverInterrupted: true);
  }

  static Future<List<YtDlpTask>> loadTasks() async {
    final store = await create();
    return store.tasks;
  }

  Future<void> save(YtDlpTask task) async {
    final index = _tasks.indexWhere((value) => value.id == task.id);
    if (index == -1) {
      _tasks.insert(0, task);
    } else {
      _tasks[index] = task;
    }
    _tasks.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (_tasks.length > 100) _tasks.removeRange(100, _tasks.length);
    await _persist();
  }

  Future<void> remove(String id) async {
    _tasks.removeWhere((task) => task.id == id);
    await _persist();
  }

  Future<void> clear() async {
    _tasks.clear();
    await _persist();
  }

  Future<void> _persist() async {
    await _preferences.setString(
      _key,
      jsonEncode(_tasks.map((task) => task.toJson()).toList()),
    );
  }
}
