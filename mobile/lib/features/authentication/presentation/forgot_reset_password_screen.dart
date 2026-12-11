import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/widgets/password_strength_indicator.dart';
import '../../../core/widgets/saic_app_bar.dart';

class ForgotResetPasswordScreen extends ConsumerStatefulWidget {
  const ForgotResetPasswordScreen({super.key});

  @override
  ConsumerState<ForgotResetPasswordScreen> createState() =>
      _ForgotResetPasswordScreenState();
}

class _ForgotResetPasswordScreenState
    extends ConsumerState<ForgotResetPasswordScreen> {
  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  final _newPasswordController = TextEditingController();

  bool _codeSent = false;
  bool _busy = false;
  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;
  String? _message;
  bool _isError = false;

  void _startCooldown(int seconds) {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSeconds = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _cooldownSeconds <= 1) {
        timer.cancel();
        if (mounted) setState(() => _cooldownSeconds = 0);
        return;
      }
      setState(() => _cooldownSeconds -= 1);
    });
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailController.dispose();
    _codeController.dispose();
    _newPasswordController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() {
        _isError = true;
        _message = 'Please enter your registered email address.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final res = await ref
          .read(dioProvider)
          .post<Map<String, dynamic>>(
            '/auth/forgot-password',
            data: {'email': email},
          );
      if (!mounted) return;
      final msg =
          (res.data?['data']?['message'] as String?) ??
          'A 6-digit reset code has been sent to your email.';
      final cooldown =
          (res.data?['data']?['cooldownSeconds'] as num?)?.toInt() ?? 30;
      setState(() {
        _codeSent = true;
        _isError = false;
        _message = msg;
        _busy = false;
      });
      _startCooldown(cooldown);
    } on DioException catch (err) {
      if (!mounted) return;
      final details = err.response?.data is Map
          ? (err.response?.data['error']?['details'] as Map?)
          : null;
      final retry = (details?['retryAfterSeconds'] as num?)?.toInt();
      if (retry != null && retry > 0) {
        _startCooldown(retry);
      }
      setState(() {
        _isError = true;
        _message = classifyDioException(err).message;
        _busy = false;
      });
    }
  }

  Future<void> _resetPassword() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final res = await ref
          .read(dioProvider)
          .post<Map<String, dynamic>>(
            '/auth/reset-password',
            data: {
              'email': _emailController.text.trim(),
              'code': _codeController.text.trim(),
              'newPassword': _newPasswordController.text,
            },
          );
      if (!mounted) return;
      final msg =
          (res.data?['data']?['message'] as String?) ??
          'Password reset successfully. You can sign in now.';
      setState(() {
        _isError = false;
        _message = msg;
        _busy = false;
      });
    } on DioException catch (err) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _message = classifyDioException(err).message;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SaicPageAppBar(
        title: const Text('Reset Password'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/login'),
        ),
      ),
      body: SaicLayeredBody(
        child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Enter your registered email to receive a 6-digit reset code, then set a new password.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Registered Email',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: (_busy || _cooldownSeconds > 0) ? null : _sendCode,
                child: Text(
                  _cooldownSeconds > 0
                      ? 'Resend available in ${_cooldownSeconds >= 60 ? '${(_cooldownSeconds / 60).ceil()}m' : '${_cooldownSeconds}s'}'
                        : (_codeSent
                              ? 'Resend 6-Digit Code'
                              : 'Send 6-Digit Code'),
                ),
              ),
              if (_codeSent) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: _codeController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: '6-Digit Reset Code',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _newPasswordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                      labelText:
                          'New Password (min 8 chars, letters + numbers)',
                    border: OutlineInputBorder(),
                  ),
                ),
                PasswordStrengthIndicator(controller: _newPasswordController),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : _resetPassword,
                  child: const Text('Confirm New Password'),
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 14),
                Text(
                  _message!,
                  style: TextStyle(
                    color: _isError
                        ? Theme.of(context).colorScheme.error
                          : SaicSemanticColors.resolve(
                              context,
                              SaicTone.success,
                            ).foreground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        ),
      ),
    );
  }
}
