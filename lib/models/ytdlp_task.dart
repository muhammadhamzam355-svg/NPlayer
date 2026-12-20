class YtDlpTask {
  const YtDlpTask({
    required this.id,
    required this.url,
    required this.title,
    required this.status,
    required this.createdAt,
    this.filePath,
    this.error,
  });

  final String id;
  final String url;
  final String title;
  final String status;
  final DateTime createdAt;
  final String? filePath;
  final String? error;

  YtDlpTask copyWith({
    String? title,
    String? status,
    String? filePath,
    String? error,
    bool clearError = false,
  }) => YtDlpTask(
        id: id,
        url: url,
        title: title ?? this.title,
        status: status ?? this.status,
        createdAt: createdAt,
        filePath: filePath ?? this.filePath,
        error: clearError ? null : error ?? this.error,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'url': url,
        'title': title,
        'status': status,
        'createdAt': createdAt.toIso8601String(),
        'filePath': filePath,
        'error': error,
      };

  factory YtDlpTask.fromJson(Map<String, dynamic> json) => YtDlpTask(
        id: json['id'] as String,
        url: json['url'] as String? ?? '',
        title: json['title'] as String? ?? 'Untitled media',
        status: json['status'] as String? ?? 'failed',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
        filePath: json['filePath'] as String?,
        error: json['error'] as String?,
      );
}
