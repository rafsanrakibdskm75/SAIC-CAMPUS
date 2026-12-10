import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Runtime Android APK integrity & device security inspection report.
class AppSecurityReport {
  const AppSecurityReport({
    this.isRooted = false,
    this.isEmulator = false,
    this.isDebuggerAttached = false,
    this.isDebuggable = false,
    this.isTampered = false,
    this.packageName,
    this.signingCertSha256,
    this.installerPackage,
  });

  final bool isRooted;
  final bool isEmulator;
  final bool isDebuggerAttached;
  final bool isDebuggable;
  final bool isTampered;
  final String? packageName;
  final String? signingCertSha256;
  final String? installerPackage;

  /// True when a critical integrity or anti-tampering check failed in release mode.
  bool get hasCriticalThreat =>
      kReleaseMode && (isTampered || isDebuggerAttached || isDebuggable);

  /// True when a warning-level environment signal is present in release mode.
  bool get hasEnvironmentWarning => kReleaseMode && (isRooted || isEmulator);

  List<String> get detectedIssues => <String>[
    if (isTampered) 'APK integrity / signature verification failed',
    if (isDebuggerAttached) 'Debugger attached',
    if (kReleaseMode && isDebuggable) 'Debuggable flag enabled in release',
    if (isRooted) 'Rooted device detected',
    if (isEmulator) 'Emulator environment detected',
  ];
}

/// Bridges native Android security checks (root, emulator, debugger, APK signature,
/// and FLAG_SECURE screenshot protection) to Flutter.
class AppSecurityService {
  AppSecurityService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(_channelName);

  static const String _channelName = 'edu.saic.campus/security';
  static const String expectedPackageName = 'edu.saic.campus.saic_campus';

  /// Optional compile-time signing certificate SHA-256 hex pin:
  /// `--dart-define=EXPECTED_APK_SIGNING_SHA256=<64-hex-chars>`
  static const String _expectedSigningSha256 = String.fromEnvironment(
    'EXPECTED_APK_SIGNING_SHA256',
  );

  final MethodChannel _channel;

  Future<AppSecurityReport> inspect() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const AppSecurityReport();
    }

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getSecurityReport',
      );
      if (raw == null) {
        return const AppSecurityReport();
      }

      final pkg = raw['packageName'] as String?;
      final certSha256 = (raw['signingCertSha256'] as String?)?.toLowerCase();
      final isTampered = _evaluateTampering(
        packageName: pkg,
        signingCertSha256: certSha256,
      );

      return AppSecurityReport(
        isRooted: raw['isRooted'] == true,
        isEmulator: raw['isEmulator'] == true,
        isDebuggerAttached: raw['isDebuggerAttached'] == true,
        isDebuggable: raw['isDebuggable'] == true,
        isTampered: isTampered,
        packageName: pkg,
        signingCertSha256: certSha256,
        installerPackage: raw['installerPackage'] as String?,
      );
    } on MissingPluginException {
      return const AppSecurityReport();
    } on PlatformException {
      return const AppSecurityReport();
    }
  }

  Future<void> setScreenshotProtection(bool enabled) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      await _channel.invokeMethod<bool>('setScreenshotProtection', <String, dynamic>{
        'enabled': enabled,
      });
    } on MissingPluginException {
      // Ignored in tests or unsupported platforms.
    } on PlatformException {
      // Non-fatal.
    }
  }

  bool _evaluateTampering({
    required String? packageName,
    required String? signingCertSha256,
  }) {
    if (packageName != null &&
        packageName.isNotEmpty &&
        packageName != expectedPackageName) {
      return true;
    }

    final expectedSha = _expectedSigningSha256
        .replaceAll(':', '')
        .trim()
        .toLowerCase();
    if (expectedSha.isNotEmpty) {
      if (signingCertSha256 == null || signingCertSha256 != expectedSha) {
        return true;
      }
    }

    return false;
  }
}

final appSecurityServiceProvider = Provider<AppSecurityService>((ref) {
  return AppSecurityService();
});

final appSecurityReportProvider = FutureProvider<AppSecurityReport>((ref) {
  return ref.read(appSecurityServiceProvider).inspect();
});
