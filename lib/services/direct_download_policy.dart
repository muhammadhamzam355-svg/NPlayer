/// Validation for user-provided direct-file download URLs.
///
/// This policy deliberately accepts only ordinary HTTP(S) URLs. It does not
/// resolve redirects or inspect protected media players.
class DirectDownloadPolicy {
  const DirectDownloadPolicy._();

  static bool isAllowedUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    return uri != null &&
        const {'http', 'https'}.contains(uri.scheme.toLowerCase()) &&
        uri.hasAuthority &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
  }
}
