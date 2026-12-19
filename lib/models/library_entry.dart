class LibraryEntry {
  const LibraryEntry({
    required this.path,
    required this.name,
    required this.size,
    required this.extension,
    required this.addedAt,
  });

  final String path;
  final String name;
  final int size;
  final String extension;
  final DateTime addedAt;

  Map<String, Object?> toJson() => {
    'path': path,
    'name': name,
    'size': size,
    'extension': extension,
    'addedAt': addedAt.toIso8601String(),
  };

  factory LibraryEntry.fromJson(Map<String, dynamic> json) => LibraryEntry(
    path: json['path'] as String,
    name: json['name'] as String,
    size: (json['size'] as num?)?.toInt() ?? 0,
    extension: (json['extension'] as String? ?? '').toLowerCase(),
    addedAt: DateTime.tryParse(json['addedAt'] as String? ?? '') ?? DateTime.now(),
  );
}
