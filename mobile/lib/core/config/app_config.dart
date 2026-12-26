abstract final class AppConfig {
  static const String defaultApiBaseUrl =
      'https://server.mytsbd.top/api/v1';
  static const String _envApiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Resolves the API base URL from `--dart-define=API_BASE_URL=...` when
  /// provided, falling back to [defaultApiBaseUrl].
  static String get apiBaseUrl {
    if (_envApiBaseUrl.isNotEmpty) {
      return _envApiBaseUrl;
    }
    return defaultApiBaseUrl;
  }

  /// Derives the server origin (`scheme://host[:port]`) from [apiBaseUrl] so
  /// relative media/storage paths never hardcode a specific production domain.
  static String get serverOrigin {
    final uri = Uri.tryParse(apiBaseUrl);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return 'https://server.mytsbd.top';
    }
    final portPart = uri.hasPort ? ':${uri.port}' : '';
    return '${uri.scheme}://${uri.host}$portPart';
  }

  static Uri resolveMediaUri(String relativeOrAbsolutePath) {
    final trimmed = relativeOrAbsolutePath.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return Uri.parse(trimmed);
    }
    final normalized = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return Uri.parse('$serverOrigin$normalized');
  }

  static const String defaultTimezone = 'Asia/Dhaka';
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 20);
}
