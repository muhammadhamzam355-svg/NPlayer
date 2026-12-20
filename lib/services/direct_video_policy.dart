class DirectVideoPolicy {
  DirectVideoPolicy._();

  static const supportedExtensions = {
    'mp4',
    'm4v',
    'mov',
    'webm',
    'ogv',
  };

  /// Accepts only ordinary HTTP(S) URLs for direct video files.
  /// Streaming manifests, blob/data URLs and credential-bearing URLs are rejected.
  static bool isSupportedDirectVideoUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        !{'http', 'https'}.contains(uri.scheme.toLowerCase())) {
      return false;
    }
    if (uri.pathSegments.isEmpty) return false;
    final lastSegment = uri.pathSegments.last;
    final dot = lastSegment.lastIndexOf('.');
    if (dot < 0 || dot == lastSegment.length - 1) return false;
    return supportedExtensions.contains(lastSegment.substring(dot + 1).toLowerCase());
  }
}
