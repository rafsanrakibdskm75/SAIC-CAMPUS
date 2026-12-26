import 'package:url_launcher/url_launcher.dart';

typedef UrlLaunchFn = Future<bool> Function(Uri uri);

class DownloadLaunchException implements Exception {
  const DownloadLaunchException(this.message);
  final String message;

  @override
  String toString() => message;
}

class DownloadLauncher {
  DownloadLauncher({required this.apiBaseUrl, UrlLaunchFn? launchFn})
    : _launchFn =
          launchFn ??
          ((uri) => launchUrl(uri, mode: LaunchMode.externalApplication));

  final String apiBaseUrl;
  final UrlLaunchFn _launchFn;

  Uri resolveDownloadUri(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      throw const DownloadLaunchException('Download URL is missing or empty.');
    }

    final parsed = Uri.tryParse(trimmed);
    if (parsed == null) {
      throw const DownloadLaunchException('Invalid download URL format.');
    }

    if (parsed.hasScheme) {
      if (parsed.scheme != 'http' && parsed.scheme != 'https') {
        throw const DownloadLaunchException('Unsupported download URL scheme.');
      }
      return parsed;
    }

    final base = Uri.parse(apiBaseUrl);
    final origin = Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
    );
    return origin.resolve(trimmed);
  }

  Future<void> launchDownload(String rawUrl) async {
    final uri = resolveDownloadUri(rawUrl);
    try {
      final launched = await _launchFn(uri);
      if (!launched) {
        throw const DownloadLaunchException(
          'No application available to open this file.',
        );
      }
    } on DownloadLaunchException {
      rethrow;
    } catch (_) {
      throw const DownloadLaunchException(
        'Unable to open download link. Please try again.',
      );
    }
  }
}
