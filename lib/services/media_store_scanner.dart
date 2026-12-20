import 'package:flutter/services.dart';

import '../models/library_entry.dart';

class MediaStoreScanner {
  static const MethodChannel _channel =
      MethodChannel('com.novaplayer.app/media');

  static Future<List<LibraryEntry>> scan() async {
    final rows = await _channel.invokeMethod<List<dynamic>>('scanMedia') ?? const [];
    return rows.map((value) {
      final row = Map<String, dynamic>.from(value as Map);
      return LibraryEntry(
        path: row['path'] as String,
        name: row['name'] as String,
        size: (row['size'] as num?)?.toInt() ?? 0,
        extension: row['extension'] as String? ?? '',
        addedAt: DateTime.fromMillisecondsSinceEpoch(
          (row['addedAt'] as num?)?.toInt() ?? 0,
        ),
        kind: row['kind'] as String? ?? 'Other',
      );
    }).toList(growable: false);
  }
}
