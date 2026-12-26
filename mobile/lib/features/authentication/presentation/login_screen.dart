import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/localization/locale_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/motion/saic_route_transitions.dart';
import '../../../core/motion/saic_vector_scene.dart';
import '../../../core/network/api_error_helper.dart';
import '../../../core/security/biometric_auth_service.dart';
import '../../../core/storage/secure_token_storage.dart';
import '../../../core/widgets/saic_brand_logo.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../l10n/app_localizations.dart';
import '../../../app/theme/saic_tokens.dart';
import '../application/auth_bloc.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const _demoEmails = <String>{
    'admin@saic.local',
    'teacher@saic.local',
    'student@saic.local',
  };

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isDemoEmail = false;
  bool _showPassword = false;
  bool _rememberMe = true;
  BiometricCredential? _savedBio;
  String? _bioError;

  @override
  void initState() {
    super.initState();
    _emailController.addListener(_onEmailChanged);
    _loadSavedSecurityPrefs();
  }

  Future<void> _loadSavedSecurityPrefs() async {
    final bio = context.read<BiometricAuthService>();
    final remembered = await bio.readRememberedEmail();
    final cred = await bio.readBiometricCredential();
    if (!mounted) return;
    if (remembered != null &&
        remembered.isNotEmpty &&
        _emailController.text.isEmpty) {
      _emailController.text = remembered;
    }
    if (cred != null) {
      setState(() => _savedBio = cred);
    }
  }

  Future<void> _loginWithFingerprint() async {
    final cred = _savedBio;
    if (cred == null) return;
    setState(() => _bioError = null);
    final bio = context.read<BiometricAuthService>();
    final dio = context.read<Dio>();
    final tokenStorage = context.read<SecureTokenStorage>();
    final authBloc = context.read<AuthBloc>();
    final available = await bio.isBiometricAvailable();
    if (!available) {
      if (!mounted) return;
      setState(
        () => _bioError =
            'Biometric verification is unavailable on this device. Please sign in with your password.',
      );
      return;
    }
    final passed = await bio.authenticate(
      reason: 'Verify your fingerprint to sign in to SAIC CAMPUS',
    );
    if (!passed) {
      if (!mounted) return;
      setState(() => _bioError = 'Fingerprint authentication cancelled.');
      return;
    }
    try {
      final res = await dio.post<Map<String, dynamic>>(
        '/auth/biometric/login',
        data: {'email': cred.email, 'biometricToken': cred.token},
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      final access = data?['accessToken'] as String?;
      final refresh = data?['refreshToken'] as String?;
      if (access != null && refresh != null) {
        await tokenStorage.saveTokens(
          accessToken: access,
          refreshToken: refresh,
        );
        authBloc.add(const AuthRestoreRequested());
      }
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _bioError = SaicApiError.message(
          e,
          fallback:
              'Fingerprint login failed. Please sign in with your password.',
        ),
      );
    }
  }

  void _onEmailChanged() {
    if (!kDebugMode) return;
    final normalized = _emailController.text.trim().toLowerCase();
    final nextIsDemo = _demoEmails.contains(normalized);
    if (nextIsDemo != _isDemoEmail) {
      setState(() => _isDemoEmail = nextIsDemo);
    }
  }

  @override
  void dispose() {
    _emailController.removeListener(_onEmailChanged);
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final bio = context.read<BiometricAuthService>();
    final authBloc = context.read<AuthBloc>();
    unawaited(
      bio.saveRememberedEmail(_rememberMe ? _emailController.text : null),
    );
    var ok = await authBloc.login(
      email: _emailController.text,
      password: _passwordController.text,
    );
    // Two-factor: server asks for the authenticator code, then retry.
    while (!ok &&
        mounted &&
        ['MFA_REQUIRED', 'MFA_INVALID', 'INVALID_MFA'].contains(
          authBloc.state.errorCode,
        )) {
      if (!mounted) return;
      final codeController = TextEditingController();
      final code = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Two-Factor Authentication'),
          content: TextField(
            controller: codeController,
            keyboardType: TextInputType.number,
            maxLength: 6,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '6-digit code',
              hintText: 'From your authenticator app',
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
                  Navigator.of(dialogContext).pop(codeController.text.trim()),
              child: const Text('Verify'),
            ),
          ],
        ),
      );
      codeController.dispose();
      if (code == null || code.isEmpty || !mounted) break;
      ok = await authBloc.login(
        email: _emailController.text,
        password: _passwordController.text,
        totpCode: code,
      );
      if (!ok &&
          (authBloc.state.errorCode == 'MFA_INVALID' ||
              authBloc.state.errorCode == 'INVALID_MFA')) {
        // Wrong code: ask again.
        continue;
      }
      break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final authState = context.watch<AuthBloc>().state;
    final currentLocale = context.watch<LocaleCubit>().state;
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenSize = MediaQuery.sizeOf(context);
    final isWide = screenSize.width >= 760;
    final isCompactHeight = screenSize.height < 700;
    final canopyHeight = SaicCanopyHeight.loginHero(context);

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(
              color: isDark
                  ? SaicSurfaceColors.darkPage
                  : SaicSurfaceColors.lightPage,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AnimatedContainer(
              duration: SaicMotion.duration(context, SaicMotion.standard),
              curve: SaicMotion.standardCurve,
              height: canopyHeight,
              child: const SaicVectorCanopy(pose: SaicVectorPose.loginHero),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: isWide ? 36 : 22,
                  vertical: isCompactHeight ? 12 : 24,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight:
                        constraints.maxHeight - (isCompactHeight ? 24 : 48),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SaicStaggeredEntrance(
                            index: 0,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    boxShadow: [
                                      BoxShadow(
                                        color: colorScheme.primary.withValues(
                                          alpha: .20,
                                        ),
                                        blurRadius: 20,
                                        offset: const Offset(0, 8),
                                      ),
                                    ],
                                  ),
                                  child: const SaicBrandLogo(
                                    size: 48,
                                    borderRadius: 14,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Container(
                                  width: 1.5,
                                  height: 34,
                                  color: Colors.white.withValues(alpha: .42),
                                ),
                                const SizedBox(width: 12),
                                Flexible(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        l10n.appTitle.toUpperCase(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.titleMedium?.copyWith(
                                          letterSpacing: 1.4,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                      Text(
                                        l10n.portalTagline,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodySmall?.copyWith(
                                          color: Colors.white.withValues(
                                            alpha: .86,
                                          ),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: isCompactHeight ? 16 : 30),
                          SaicStaggeredEntrance(
                            index: 1,
                            child: ClipRRect(
                            borderRadius: BorderRadius.circular(28),
                            child: Container(
                                padding: EdgeInsets.all(
                                  isWide && !isCompactHeight ? 32 : 20,
                                ),
                                decoration: BoxDecoration(
                                color: colorScheme.surface,
                                  borderRadius: BorderRadius.circular(28),
                                  border: Border.all(
                                  color: colorScheme.outlineVariant,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                    color: colorScheme.shadow.withValues(
                                        alpha: .09,
                                      ),
                                      blurRadius: 36,
                                      offset: const Offset(0, 16),
                                    ),
                                  ],
                                ),
                                child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Container(
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 6,
                                      ),
                                      child: Text(
                                        l10n.loginTitle,
                                        textAlign: TextAlign.center,
                                      style: textTheme.headlineSmall?.copyWith(
                                              fontWeight: FontWeight.w700,
                                        color: colorScheme.onSurface,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      l10n.loginSubtitle,
                                      textAlign: TextAlign.center,
                                      style: textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    SizedBox(height: isCompactHeight ? 18 : 26),
                                    TextField(
                                      controller: _emailController,
                                      keyboardType: TextInputType.emailAddress,
                                      textInputAction: TextInputAction.next,
                                      autofillHints: const [
                                        AutofillHints.username,
                                        AutofillHints.email,
                                      ],
                                      decoration: InputDecoration(
                                        labelText: l10n.emailLabel,
                                        prefixIcon: const Icon(
                                          Icons.alternate_email_rounded,
                                        ),
                                      ),
                                    ),
                                    SizedBox(height: isCompactHeight ? 10 : 14),
                                    TextField(
                                      controller: _passwordController,
                                      obscureText: !_showPassword,
                                      textInputAction: TextInputAction.done,
                                      onSubmitted: authState.isBusy
                                          ? null
                                          : (_) => _submit(),
                                      autofillHints: const [
                                        AutofillHints.password,
                                      ],
                                      decoration: InputDecoration(
                                        labelText: l10n.passwordLabel,
                                        helperText: _isDemoEmail
                                            ? 'Local demo: any non-empty password'
                                            : null,
                                        prefixIcon: const Icon(
                                          Icons.lock_outline_rounded,
                                        ),
                                        suffixIcon: IconButton(
                                          tooltip: _showPassword
                                              ? l10n.authHidePassword
                                              : l10n.authShowPassword,
                                          onPressed: () => setState(
                                          () => _showPassword = !_showPassword,
                                          ),
                                          icon: Icon(
                                            _showPassword
                                                ? Icons.visibility_off_outlined
                                                : Icons.visibility_outlined,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (authState.errorMessage != null) ...[
                                      const SizedBox(height: 14),
                                      SaicInlineFeedback(
                                        message: authState.errorMessage!,
                                        tone: SaicTone.danger,
                                      ),
                                    ],
                                    if (_bioError != null) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        _bioError!,
                                        style: TextStyle(
                                          fontSize: 12,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error,
                                        ),
                                      ),
                                    ],
                                    Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 8,
                                      runSpacing: 4,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            SizedBox(
                                              width: 24,
                                              height: 24,
                                              child: Checkbox(
                                                value: _rememberMe,
                                                materialTapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                                onChanged: (v) => setState(
                                                  () => _rememberMe = v ?? true,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Flexible(
                                              child: Text(
                                                l10n.authRememberMe,
                                                style: const TextStyle(fontSize: 12.5),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (_savedBio != null)
                                          TextButton.icon(
                                            style: TextButton.styleFrom(
                                              minimumSize: Size.zero,
                                            tapTargetSize: MaterialTapTargetSize
                                                      .shrinkWrap,
                                            padding: const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                            ),
                                            onPressed: authState.isBusy
                                                ? null
                                                : _loginWithFingerprint,
                                            icon: const Icon(
                                              Icons.fingerprint,
                                              size: 18,
                                            ),
                                            label: const Text(
                                              'Fingerprint',
                                              style: TextStyle(fontSize: 12.5),
                                            ),
                                          ),
                                      ],
                                    ),
                                    SizedBox(height: isCompactHeight ? 8 : 14),
                                    SaicPressable(
                                      enabled: !authState.isBusy,
                                      child: FilledButton(
                                        onPressed: authState.isBusy
                                            ? null
                                            : _submit,
                                        child: authState.isBusy
                                            ? const SizedBox.square(
                                                dimension: 20,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              )
                                            : Text(l10n.signInButton),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    OutlinedButton(
                                      onPressed: authState.isBusy
                                          ? null
                                          : () => context.go('/register'),
                                      child: Text(l10n.registerStudentLink),
                                    ),
                                    SizedBox(height: isCompactHeight ? 6 : 10),
                                    Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      spacing: 8,
                                      runSpacing: 2,
                                      children: [
                                        TextButton(
                                          style: TextButton.styleFrom(
                                            minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                          ),
                                          onPressed: authState.isBusy
                                              ? null
                                              : () => context.go(
                                                  '/register-teacher',
                                                ),
                                          child: const Text(
                                            'Teacher Signup',
                                            style: TextStyle(fontSize: 12.5),
                                          ),
                                        ),
                                        TextButton(
                                          style: TextButton.styleFrom(
                                            minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                          ),
                                          onPressed: authState.isBusy
                                              ? null
                                              : () => context.go(
                                                  '/forgot-password',
                                                ),
                                          child: const Text(
                                            'Forgot Password?',
                                            style: TextStyle(fontSize: 12.5),
                                          ),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: isCompactHeight ? 4 : 12),
                                    Text(
                                      '${l10n.defaultTimezoneLabel} (${AppConfig.defaultTimezone})',
                                      textAlign: TextAlign.center,
                                      style: textTheme.labelSmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                            ),
                          ),
                          ),
                          SizedBox(height: isCompactHeight ? 10 : 20),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 10,
                            children: [
                              ChoiceChip(
                                label: Text(l10n.languageEnglish),
                                selected: currentLocale.languageCode == 'en',
                                onSelected: (_) => context
                                    .read<LocaleCubit>()
                                    .setLocale(const Locale('en')),
                              ),
                              ChoiceChip(
                                label: Text(l10n.languageBangla),
                                selected: currentLocale.languageCode == 'bn',
                                onSelected: (_) => context
                                    .read<LocaleCubit>()
                                    .setLocale(const Locale('bn')),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
