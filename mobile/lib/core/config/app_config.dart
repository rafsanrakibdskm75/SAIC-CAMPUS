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

  static const String defaultTimezone = 'Asia/Dhaka';
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 20);
}
