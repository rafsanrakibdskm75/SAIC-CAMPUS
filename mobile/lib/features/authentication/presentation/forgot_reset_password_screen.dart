import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/widgets/password_strength_indicator.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../l10n/app_localizations.dart';
import 'auth_form_widgets.dart';

class ForgotResetPasswordScreen extends StatefulWidget {
  const ForgotResetPasswordScreen({super.key});

  @override
  State<ForgotResetPasswordScreen> createState() =>
      _ForgotResetPasswordScreenState();
}

class _ForgotResetPasswordScreenState extends State<ForgotResetPasswordScreen> {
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
      final res = await context.read<Dio>().post<Map<String, dynamic>>(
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
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _message = 'Could not send reset code. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final res = await context.read<Dio>().post<Map<String, dynamic>>(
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
      });
    } on DioException catch (err) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _message = classifyDioException(err).message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _message = 'Could not reset password. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.authRecoveryTitle),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/login'),
        ),
      ),
      body: SaicLayeredBody(
        child: AuthFormLayout(
          child: SaicStaggeredEntrance(
            index: 0,
            child: SaicSurfaceCard(
              padding: const EdgeInsets.all(SaicSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SaicIconBadge(icon: Icons.lock_reset_rounded),
                      const SizedBox(width: SaicSpacing.sm),
                      Expanded(
                        child: Text(
                          l10n.authRecoveryIntro,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: l10n.authRegisteredEmail,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: (_busy || _cooldownSeconds > 0) ? null : _sendCode,
                    child: Text(
                      _cooldownSeconds > 0
                          ? '${l10n.authResendWait} ${_cooldownSeconds}s'
                          : (_codeSent ? l10n.authResendCode : l10n.authSendCode),
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: SaicMotion.duration(context, SaicMotion.fast),
                    switchInCurve: SaicMotion.standardCurve,
                    child: _codeSent
                        ? Column(
                            key: const ValueKey<String>('reset-step'),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const SizedBox(height: 16),
                              TextField(
                                controller: _codeController,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: l10n.authResetCode,
                                  border: const OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 10),
                              AuthPasswordField(
                                controller: _newPasswordController,
                                label: l10n.newPasswordLabel,
                                hint: l10n.authPasswordHint,
                              ),
                              PasswordStrengthIndicator(
                                controller: _newPasswordController,
                              ),
                              const SizedBox(height: 12),
                              AuthSubmitButton(
                                busy: _busy,
                                onPressed: _resetPassword,
                                label: l10n.authConfirmPassword,
                              ),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 14),
                    SaicInlineFeedback(
                      message: _message!,
                      tone: _isError ? SaicTone.danger : SaicTone.success,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
