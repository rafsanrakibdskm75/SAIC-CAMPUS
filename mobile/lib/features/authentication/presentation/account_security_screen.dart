import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/security/biometric_auth_service.dart';
import '../application/auth_bloc.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';

class AccountSecurityScreen extends StatefulWidget {
  const AccountSecurityScreen({super.key});

  @override
  State<AccountSecurityScreen> createState() => _AccountSecurityScreenState();
}

class _AccountSecurityScreenState extends State<AccountSecurityScreen> {
  final _codeController = TextEditingController();
  List<Map<String, dynamic>> _sessions = const [];
  bool _loading = true;
  bool _busy = false;
  bool _bioEnrolled = false;
  bool _mfaEnabled = false;
  String? _mfaSecret;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _loadSessions();
    _loadBiometricState();
    _loadMfaState();
  }

  Future<void> _loadBiometricState() async {
    final cred = await context
        .read<BiometricAuthService>()
        .readBiometricCredential();
    if (!mounted) return;
    setState(() => _bioEnrolled = cred != null);
  }

  Future<void> _enableFingerprint() async {
    final bio = context.read<BiometricAuthService>();
    final dio = context.read<Dio>();
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    final available = await bio.isBiometricAvailable();
    if (!available) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusMessage =
            'Biometric hardware is not configured on this device.';
      });
      return;
    }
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
    try {
      final res = await dio.post<Map<String, dynamic>>(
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
        _statusMessage =
            'Fingerprint login enabled! You can now sign in with your fingerprint.';
      });
    } on DioException catch (err) {
      if (!mounted) return;
      setState(() => _statusMessage = classifyDioException(err).message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _statusMessage = 'Could not enable fingerprint login right now.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disableFingerprint() async {
    final dio = context.read<Dio>();
    final bio = context.read<BiometricAuthService>();
    setState(() => _busy = true);
    try {
      await dio.delete<Map<String, dynamic>>('/auth/biometric/disable');
      await bio.clearBiometricCredential();
      if (!mounted) return;
      setState(() {
        _bioEnrolled = false;
        _statusMessage = 'Fingerprint login disabled.';
      });
    } on DioException catch (err) {
      if (!mounted) return;
      setState(() => _statusMessage = classifyDioException(err).message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _statusMessage = 'Could not disable fingerprint login right now.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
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
      final res = await context.read<Dio>().get<Map<String, dynamic>>(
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
    final email = context.read<AuthBloc>().state.user?.email ?? '';
    if (email.isEmpty) return;
    final dio = context.read<Dio>();
    setState(() => _busy = true);
    try {
      await dio.post<Map<String, dynamic>>(
        '/auth/resend-verification',
        data: {'email': email},
      );
      if (!mounted) return;
      setState(() {
        _statusMessage = 'A 6-digit verification code was sent to $email.';
      });
    } on DioException catch (err) {
      if (!mounted) return;
      setState(() => _statusMessage = classifyDioException(err).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyEmail() async {
    final email = context.read<AuthBloc>().state.user?.email ?? '';
    final code = _codeController.text.trim();
    if (email.isEmpty || code.length < 6) return;
    final dio = context.read<Dio>();
    setState(() => _busy = true);
    try {
      await dio.post<Map<String, dynamic>>(
        '/auth/verify-email',
        data: {'email': email, 'code': code},
      );
      if (!mounted) return;
      _codeController.clear();
      setState(() {
        _statusMessage = 'Your email address is now verified.';
      });
    } on DioException catch (err) {
      if (!mounted) return;
      setState(() => _statusMessage = classifyDioException(err).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revokeAllSessions() async {
    final dio = context.read<Dio>();
    final authBloc = context.read<AuthBloc>();
    setState(() => _busy = true);
    try {
      await dio.post<Map<String, dynamic>>('/auth/sessions/revoke-all');
      if (!mounted) return;
      await authBloc.logout();
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
    }
  }

  Future<void> _loadMfaState() async {
    try {
      final res = await context.read<Dio>().get<Map<String, dynamic>>(
        '/auth/mfa/status',
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (!mounted) return;
      setState(() => _mfaEnabled = data?['enabled'] == true);
    } catch (_) {}
  }

  Future<void> _enrollMfa() async {
    final dio = context.read<Dio>();
    setState(() => _busy = true);
    try {
      final res = await dio.post<Map<String, dynamic>>('/auth/mfa/enroll');
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (!mounted) return;
      setState(() {
        _mfaSecret = data?['secret'] as String?;
        _statusMessage =
            'Add this secret to your authenticator app, then enter the 6-digit code below to confirm.';
      });
    } catch (e) {
      if (mounted) setState(() => _statusMessage = 'MFA setup failed.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmMfa() async {
    final dio = context.read<Dio>();
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirm Authenticator'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: const InputDecoration(
            labelText: '6-digit code',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (code == null || code.isEmpty || !mounted) return;
    try {
      await dio.post<Map<String, dynamic>>(
        '/auth/mfa/confirm',
        data: {'code': code},
      );
      if (!mounted) return;
      setState(() {
        _mfaEnabled = true;
        _mfaSecret = null;
        _statusMessage = 'Two-factor authentication is on.';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _statusMessage = 'Wrong code. Try again.');
      }
    }
  }

  Future<void> _disableMfa() async {
    final dio = context.read<Dio>();
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Turn Off Two-Factor'),
        content: TextField(
          controller: controller,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Your password',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Turn Off'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (password == null || password.isEmpty || !mounted) return;
    try {
      await dio.post<Map<String, dynamic>>(
        '/auth/mfa/disable',
        data: {'password': password},
      );
      if (!mounted) return;
      setState(() {
        _mfaEnabled = false;
        _statusMessage = 'Two-factor authentication is off.';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _statusMessage = 'Could not turn off MFA.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = context.watch<AuthBloc>().state.user?.email ?? '';
    return Scaffold(
      appBar: const SaicPageAppBar(title: Text('Security & Email Verification')),
      body: SaicLayeredBody(
        child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SaicStaggeredEntrance(
            index: 0,
            child: SaicSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const SaicIconBadge(icon: Icons.fingerprint),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Fingerprint / Biometric Login',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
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
          SaicStaggeredEntrance(
            index: 1,
            child: SaicSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const SaicIconBadge(icon: Icons.phonelink_lock_outlined),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Authenticator App (MFA)',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _mfaEnabled
                        ? 'Two-factor authentication is on. Login asks for a 6-digit code.'
                        : 'Add a 6-digit authenticator code on top of your password.',
                  ),
                  if (_mfaSecret != null) ...[
                    const SizedBox(height: 10),
                    SelectableText(
                      _mfaSecret!,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (!_mfaEnabled && _mfaSecret == null)
                    FilledButton.icon(
                      onPressed: _busy ? null : _enrollMfa,
                      icon: const Icon(Icons.qr_code_2_outlined),
                      label: const Text('Set Up Authenticator'),
                    )
                  else if (!_mfaEnabled)
                    FilledButton.icon(
                      onPressed: _busy ? null : _confirmMfa,
                      icon: const Icon(Icons.verified_outlined),
                      label: const Text('Enter Code to Confirm'),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _disableMfa,
                      icon: const Icon(Icons.lock_open_outlined),
                      label: const Text('Turn Off MFA'),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          SaicStaggeredEntrance(
            index: 2,
            child: SaicSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const SaicIconBadge(icon: Icons.mark_email_read_outlined),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Verify Email ($email)',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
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
