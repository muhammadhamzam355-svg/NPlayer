enum DownloadStatus { queued, downloading, paused, completed, failed, cancelled }

class DownloadItem {
  const DownloadItem({
    required this.id,
    required this.url,
    required this.fileName,
    required this.filePath,
    required this.status,
    required this.receivedBytes,
    required this.totalBytes,
    required this.createdAt,
    this.error,
    this.progressFraction,
  });

  final String id;
  final String url;
  final String fileName;
  final String filePath;
  final DownloadStatus status;
  final int receivedBytes;
  final int totalBytes;
  final DateTime createdAt;
  final String? error;
  final double? progressFraction;

  double get progress {
    final fraction = progressFraction;
    if (fraction != null) return fraction.clamp(0.0, 1.0).toDouble();
    if (totalBytes <= 0) return 0.0;
    return (receivedBytes / totalBytes).clamp(0.0, 1.0).toDouble();
  }

  DownloadItem copyWith({
    DownloadStatus? status,
    int? receivedBytes,
    int? totalBytes,
    String? error,
    bool clearError = false,
    String? filePath,
    double? progressFraction,
  }) => DownloadItem(
        id: id,
        url: url,
        fileName: fileName,
        filePath: filePath ?? this.filePath,
        status: status ?? this.status,
        receivedBytes: receivedBytes ?? this.receivedBytes,
        totalBytes: totalBytes ?? this.totalBytes,
        createdAt: createdAt,
        error: clearError ? null : error ?? this.error,
        progressFraction: progressFraction ?? this.progressFraction,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'url': url,
        'fileName': fileName,
        'filePath': filePath,
        'status': status.name,
        'receivedBytes': receivedBytes,
        'totalBytes': totalBytes,
        'createdAt': createdAt.toIso8601String(),
        'error': error,
        'progressFraction': progressFraction,
      };

  factory DownloadItem.fromJson(Map<String, dynamic> json) => DownloadItem(
        id: json['id'] as String,
        url: json['url'] as String,
        fileName: json['fileName'] as String,
        filePath: json['filePath'] as String,
        status: DownloadStatus.values.firstWhere(
          (value) => value.name == json['status'],
          orElse: () => DownloadStatus.failed,
        ),
        receivedBytes: (json['receivedBytes'] as num?)?.toInt() ?? 0,
        totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
        error: json['error'] as String?,
        progressFraction: (json['progressFraction'] as num?)?.toDouble(),
      );
}
