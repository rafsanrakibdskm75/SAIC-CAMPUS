import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/dio_client.dart';
import '../../../core/security/biometric_auth_service.dart';
import '../application/auth_controller.dart';
import '../../../core/widgets/saic_app_bar.dart';

class AccountSecurityScreen extends ConsumerStatefulWidget {
  const AccountSecurityScreen({super.key});

  @override
  ConsumerState<AccountSecurityScreen> createState() =>
      _AccountSecurityScreenState();
}

class _AccountSecurityScreenState extends ConsumerState<AccountSecurityScreen> {
  final _codeController = TextEditingController();
  List<Map<String, dynamic>> _sessions = const [];
  bool _loading = true;
  bool _busy = false;
  bool _bioEnrolled = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _loadSessions();
    _loadBiometricState();
  }

  Future<void> _loadBiometricState() async {
    final cred = await ref
        .read(biometricAuthServiceProvider)
        .readBiometricCredential();
    if (!mounted) return;
    setState(() => _bioEnrolled = cred != null);
  }

  Future<void> _enableFingerprint() async {
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    final bio = ref.read(biometricAuthServiceProvider);
    final available = await bio.isBiometricAvailable();
    if (available) {
      final ok = await bio.authenticate(
        reason: 'Confirm your fingerprint to enable quick login on SAIC CAMPUS',
      );
      if (!ok) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _statusMessage = 'Fingerprint verification cancelled.';
        });
        return;
      }
    }
    try {
      final res = await ref
          .read(dioProvider)
          .post<Map<String, dynamic>>(
            '/auth/biometric/enroll',
            data: {'deviceLabel': 'SAIC Mobile App'},
          );
      final data = res.data?['data'] as Map<String, dynamic>? ?? const {};
      final token = data['biometricToken'] as String?;
      final email = data['email'] as String?;
      if (token != null && email != null) {
        await bio.saveBiometricCredential(email: email, token: token);
      }
      if (!mounted) return;
      setState(() {
        _bioEnrolled = true;
        _busy = false;
        _statusMessage =
            'Fingerprint login enabled! You can now sign in with your fingerprint.';
      });
    } on DioException catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusMessage = classifyDioException(err).message;
      });
    }
  }

  Future<void> _disableFingerprint() async {
    setState(() => _busy = true);
    try {
      await ref
          .read(dioProvider)
          .delete<Map<String, dynamic>>('/auth/biometric/disable');
      await ref.read(biometricAuthServiceProvider).clearBiometricCredential();
      if (!mounted) return;
      setState(() {
        _bioEnrolled = false;
        _busy = false;
        _statusMessage = 'Fingerprint login disabled.';
      });
    } on DioException catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusMessage = classifyDioException(err).message;
      });
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _loadSessions() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(dioProvider).get<Map<String, dynamic>>(
        '/auth/sessions',
      );
      final raw =
          (res.data?['data']?['sessions'] as List<dynamic>?) ??
          const <dynamic>[];
      if (!mounted) return;
      setState(() {
        _sessions = raw.cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _resendVerifyCode() async {
    final email = ref.read(authControllerProvider).user?.email ?? '';
    if (email.isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(dioProvider)
          .post<Map<String, dynamic>>(
            '/auth/resend-verification',
            data: {'email': email},
          );
      if (!mounted) return;
      setState(() {
        _statusMessage = 'A 6-digit verification code was sent to $email.';
        _busy = false;
      });
    } on DioException catch (err) {
      if (!mounted) return;
      setState(() {
        _statusMessage = classifyDioException(err).message;
        _busy = false;
      });
    }
  }

  Future<void> _verifyEmail() async {
    final email = ref.read(authControllerProvider).user?.email ?? '';
    final code = _codeController.text.trim();
    if (email.isEmpty || code.length < 6) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(dioProvider)
          .post<Map<String, dynamic>>(
            '/auth/verify-email',
            data: {'email': email, 'code': code},
          );
      if (!mounted) return;
      _codeController.clear();
      setState(() {
        _statusMessage = 'Your email address is now verified.';
        _busy = false;
      });
    } on DioException catch (err) {
      if (!mounted) return;
      setState(() {
        _statusMessage = classifyDioException(err).message;
        _busy = false;
      });
    }
  }

  Future<void> _revokeAllSessions() async {
    setState(() => _busy = true);
    try {
      await ref
          .read(dioProvider)
          .post<Map<String, dynamic>>('/auth/sessions/revoke-all');
      if (!mounted) return;
      await ref.read(authControllerProvider.notifier).logout();
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(authControllerProvider).user?.email ?? '';
    return Scaffold(
      appBar: const SaicPageAppBar(title: Text('Security & Email Verification')),
      body: SaicLayeredBody(
        child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.fingerprint, size: 28),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Fingerprint / Biometric Login',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _bioEnrolled
                        ? 'Fingerprint quick login is active on this device.'
                        : 'Enable fingerprint login so you can sign in with one touch next time.',
                  ),
                  const SizedBox(height: 10),
                  if (!_bioEnrolled)
                    FilledButton.icon(
                      onPressed: _busy ? null : _enableFingerprint,
                      icon: const Icon(Icons.fingerprint),
                      label: const Text('Enable Fingerprint Login'),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _disableFingerprint,
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Disable Fingerprint Login'),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Verify Email ($email)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _codeController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '6-Digit Code',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _busy ? null : _verifyEmail,
                        child: const Text('Verify'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _busy ? null : _resendVerifyCode,
                    child: const Text('Send / Resend 6-Digit Verification Code'),
                  ),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 8),
                    Text(_statusMessage!),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Active Devices & Sessions (${_sessions.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  if (_loading)
                    const Center(child: CircularProgressIndicator())
                  else if (_sessions.isEmpty)
                    const Text('No active sessions listed.')
                  else
                    ..._sessions.map(
                      (s) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.devices),
                        title: Text(
                          (s['user_agent'] as String?) ?? 'Signed-in device',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          'IP: ${(s['ip_address'] as String?) ?? 'Unknown'}',
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  FilledButton.tonal(
                    onPressed: _busy ? null : _revokeAllSessions,
                    child: const Text('Sign Out All Devices'),
                  ),
                ],
              ),
            ),
          ),
        ],
      )
      ),
    );
  }
}
