import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/demo/saic_demo_session.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/security/biometric_auth_service.dart';
import '../../../core/widgets/saic_brand_logo.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../l10n/app_localizations.dart';
import '../application/auth_bloc.dart';
import 'splash_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  late final AnimationController _entranceController;
  late final Animation<double> _brandFade;
  late final Animation<Offset> _brandSlide;
  late final Animation<double> _pillsFade;
  late final Animation<Offset> _pillsSlide;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _brandFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.18, 0.68, curve: Curves.easeOut),
    );
    _brandSlide = Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _entranceController,
            curve: const Interval(0.18, 0.74, curve: Curves.easeOutCubic),
          ),
        );
    _pillsFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.28, 0.92, curve: Curves.easeOut),
    );
    _pillsSlide = Tween<Offset>(begin: const Offset(0, 0.14), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _entranceController,
            curve: const Interval(0.28, 0.96, curve: Curves.easeOutCubic),
          ),
        );
    _loadRememberedEmail();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (SaicMotion.isReduced(context)) {
      _entranceController.value = 1.0;
    } else if (!_entranceController.isAnimating &&
        _entranceController.value == 0.0) {
      _entranceController.forward();
    }
  }

  Future<void> _loadRememberedEmail() async {
    try {
      final bio = context.read<BiometricAuthService>();
      final remembered = await bio.readRememberedEmail();
      if (!mounted) return;
      if (remembered != null &&
          remembered.isNotEmpty &&
          _emailController.text.isEmpty) {
        _emailController.text = remembered;
      }
    } catch (_) {
      // Ignore secure storage read failures in headless/test environments.
    }
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final bio = context.read<BiometricAuthService>();
    final authBloc = context.read<AuthBloc>();
    unawaited(bio.saveRememberedEmail(_emailController.text.trim()));

    var ok = await authBloc.login(
      email: _emailController.text,
      password: _passwordController.text,
    );

    // Two-factor: server asks for the authenticator code, then retry.
    while (!ok &&
        mounted &&
        [
          'MFA_REQUIRED',
          'MFA_INVALID',
          'INVALID_MFA',
        ].contains(authBloc.state.errorCode)) {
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
        continue;
      }
      break;
    }
  }

  Future<void> _openSignInSheet({bool focusPhone = false}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (sheetContext) {
        return _SignInModalSheet(
          emailController: _emailController,
          passwordController: _passwordController,
          focusPhone: focusPhone,
          onSubmit: _submit,
          onForgotPassword: () {
            Navigator.of(sheetContext).pop();
            context.go('/forgot-password');
          },
        );
      },
    );
  }

  Future<void> _showDemoRoleDialog() async {
    if (!SaicDemoSession.enabled) return;
    final authBloc = context.read<AuthBloc>();
    final selectedRole = await showDialog<SaicDemoRole>(
      context: context,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: SaicPalette.skySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.play_circle_outline_rounded,
                      color: SaicPalette.skyPrimary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Demo Mode',
                          style: Theme.of(dialogContext).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'Preview the app UI without verification',
                          style: Theme.of(dialogContext).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(dialogContext)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _DemoRoleOptionTile(
                icon: Icons.school_rounded,
                title: 'As Student',
                subtitle: 'Md. Sakib Hasan • SIMT-2025-002 (CST)',
                onTap: () =>
                    Navigator.of(dialogContext).pop(SaicDemoRole.student),
              ),
              const SizedBox(height: 10),
              _DemoRoleOptionTile(
                icon: Icons.co_present_rounded,
                title: 'As Teacher',
                subtitle: 'Engr. Arifur Rahman • Senior Lecturer (CST)',
                onTap: () =>
                    Navigator.of(dialogContext).pop(SaicDemoRole.teacher),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (selectedRole != null && mounted) {
      await authBloc.enterDemoMode(selectedRole);
    }
  }

  Future<void> _showCampusInfoDialog() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const SaicBrandLogo(size: 40, borderRadius: 12),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SAIC CAMPUS Portal',
                            style: Theme.of(dialogContext).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            'SAIC Institute of Management & Technology',
                            style: Theme.of(dialogContext).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Access verified routines, attendance, assignments, resources, notices, and exam results using your institutional account.',
                  style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    context.go('/forgot-password');
                  },
                  icon: const Icon(Icons.lock_reset_rounded, size: 18),
                  label: const Text('Forgot Password?'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    context.go('/register-teacher');
                  },
                  icon: const Icon(Icons.co_present_rounded, size: 18),
                  label: const Text('Teacher Registration'),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final mq = MediaQuery.of(context);
    final isCompactHeight = mq.size.height < 680;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF061B2E),
        resizeToAvoidBottomInset: false,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Seamless full-bleed campus building background
            Image.asset(
              SplashScreen.buildingAssetPath,
              fit: BoxFit.cover,
              alignment: Alignment.center,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, _, _) =>
                  const ColoredBox(color: Color(0xFF082238)),
            ),

            // Atmospheric deep blue-green gradient scrim
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.35, 0.65, 1.0],
                  colors: [
                    const Color(0xFF0A3D7A).withValues(alpha: 0.45),
                    const Color(0xFF0C2E4E).withValues(alpha: 0.28),
                    const Color(0xFF062534).withValues(alpha: 0.72),
                    const Color(0xFF041A24).withValues(alpha: 0.92),
                  ],
                ),
              ),
            ),

            // Smooth atmospheric gradient over the lower greenery & dock area
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: mq.size.height * 0.56,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.45, 1.0],
                      colors: [
                        Colors.transparent,
                        const Color(0xFF06212E).withValues(alpha: 0.36),
                        const Color(0xFF041824).withValues(alpha: 0.72),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Foreground layout
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          22,
                          saicAuthLogoTopOffset,
                          22,
                          isCompactHeight ? 14 : 22,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Locked Hero emblem (identical position to SplashScreen)
                            // + sequenced Welcome copy below it
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Hero(
                                  tag: saicBrandLogoHeroTag,
                                  child: SaicAuthLogoBadge(),
                                ),
                                const SizedBox(height: 16),
                                FadeTransition(
                                  opacity: _brandFade,
                                  child: SlideTransition(
                                    position: _brandSlide,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Welcome back',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: isCompactHeight ? 26 : 30,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -0.4,
                                            shadows: [
                                              Shadow(
                                                color: Colors.black.withValues(
                                                  alpha: 0.40,
                                                ),
                                                blurRadius: 12,
                                                offset: const Offset(0, 2),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'Sign in to continue your journey',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: Colors.white.withValues(
                                              alpha: 0.86,
                                            ),
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w500,
                                            shadows: [
                                              Shadow(
                                                color: Colors.black.withValues(
                                                  alpha: 0.35,
                                                ),
                                                blurRadius: 8,
                                                offset: const Offset(0, 1),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            // Bottom glassmorphic 3-pill stack + footer row
                            FadeTransition(
                              opacity: _pillsFade,
                              child: SlideTransition(
                                position: _pillsSlide,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 420,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 24),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        // Pill 1: Frosted white glass
                                        _GlassAuthPill(
                                          icon: Icons.badge_outlined,
                                          label: 'Sign in with Email / ID',
                                          frostedLight: true,
                                          enabled: !authState.isBusy,
                                          onTap: () => _openSignInSheet(
                                            focusPhone: false,
                                          ),
                                        ),
                                        const SizedBox(height: 12),

                                        // Pill 2: Dark translucent glass
                                        _GlassAuthPill(
                                          icon: Icons.phone_outlined,
                                          label: 'Sign in with Phone',
                                          frostedLight: false,
                                          enabled: !authState.isBusy,
                                          onTap: () => _openSignInSheet(
                                            focusPhone: true,
                                          ),
                                        ),

                                        // Pill 3: Demo Mode (when enabled)
                                        if (SaicDemoSession.enabled) ...[
                                          const SizedBox(height: 12),
                                          _GlassAuthPill(
                                            icon: Icons
                                                .play_circle_outline_rounded,
                                            label: 'Demo Mode',
                                            frostedLight: false,
                                            enabled: !authState.isBusy,
                                            onTap: _showDemoRoleDialog,
                                          ),
                                        ],

                                        SizedBox(
                                          height: isCompactHeight ? 16 : 22,
                                        ),

                                        // Footer row: Need an account? Sign up -> + (i)
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Wrap(
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                spacing: 6,
                                                runSpacing: 4,
                                                children: [
                                                  Text(
                                                    'Need an account?',
                                                    style: TextStyle(
                                                      color: Colors.white
                                                          .withValues(
                                                            alpha: 0.82,
                                                          ),
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                    ),
                                                  ),
                                                  GestureDetector(
                                                    onTap: authState.isBusy
                                                        ? null
                                                        : () => context.go(
                                                            '/register',
                                                          ),
                                                    child: const Text(
                                                      'Sign up →',
                                                      style: TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 13.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        decoration:
                                                            TextDecoration
                                                                .underline,
                                                        decorationColor:
                                                            Colors.white,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            IconButton(
                                              tooltip: 'Campus Portal Info',
                                              onPressed: authState.isBusy
                                                  ? null
                                                  : _showCampusInfoDialog,
                                              style: IconButton.styleFrom(
                                                backgroundColor: Colors.white
                                                    .withValues(alpha: 0.14),
                                                foregroundColor: Colors.white,
                                                side: BorderSide(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.28),
                                                ),
                                                fixedSize: const Size(38, 38),
                                              ),
                                              icon: const Icon(
                                                Icons.info_outline_rounded,
                                                size: 19,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlassAuthPill extends StatelessWidget {
  const _GlassAuthPill({
    required this.icon,
    required this.label,
    required this.frostedLight,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool frostedLight;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fgColor = frostedLight ? const Color(0xFF10203B) : Colors.white;
    final bgColor = frostedLight
        ? Colors.white.withValues(alpha: 0.86)
        : const Color(0xFF0A1D2E).withValues(alpha: 0.56);
    final borderColor = frostedLight
        ? Colors.white.withValues(alpha: 0.92)
        : Colors.white.withValues(alpha: 0.24);
    final dividerColor = frostedLight
        ? const Color(0xFF10203B).withValues(alpha: 0.16)
        : Colors.white.withValues(alpha: 0.22);

    return SaicPressable(
      enabled: enabled,
      child: ClipPath(
        clipper: const ShapeBorderClipper(shape: StadiumBorder()),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Material(
            color: bgColor,
            shape: StadiumBorder(
              side: BorderSide(color: borderColor, width: 1.1),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? onTap : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Icon(icon, color: fgColor, size: 20),
                    const SizedBox(width: 12),
                    Container(width: 1, height: 20, color: dividerColor),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: fgColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '→',
                      style: TextStyle(
                        color: fgColor,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SignInModalSheet extends StatefulWidget {
  const _SignInModalSheet({
    required this.emailController,
    required this.passwordController,
    required this.focusPhone,
    required this.onSubmit,
    required this.onForgotPassword,
  });

  final TextEditingController emailController;
  final TextEditingController passwordController;
  final bool focusPhone;
  final Future<void> Function() onSubmit;
  final VoidCallback onForgotPassword;

  @override
  State<_SignInModalSheet> createState() => _SignInModalSheetState();
}

class _SignInModalSheetState extends State<_SignInModalSheet> {
  bool _showPassword = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final authState = context.watch<AuthBloc>().state;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            decoration: BoxDecoration(
              color: isDark
                  ? SaicSurfaceColors.darkContent.withValues(alpha: 0.94)
                  : Colors.white.withValues(alpha: 0.94),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              border: Border(
                top: BorderSide(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.white,
                  width: 1.2,
                ),
              ),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: scheme.outlineVariant,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.focusPhone
                          ? 'Sign in with Phone'
                          : l10n.loginTitle,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.focusPhone
                          ? 'Enter your registered phone number and password'
                          : 'Enter your Email, Phone, or Student ID',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: widget.emailController,
                      autofocus: widget.focusPhone,
                      keyboardType: widget.focusPhone
                          ? TextInputType.phone
                          : TextInputType.text,
                      textInputAction: TextInputAction.next,
                      autofillHints: widget.focusPhone
                          ? const [AutofillHints.telephoneNumber]
                          : const [
                              AutofillHints.username,
                              AutofillHints.email,
                            ],
                      decoration: InputDecoration(
                        labelText: widget.focusPhone
                            ? l10n.phoneLabel
                            : 'Email / Phone / Student ID',
                        hintText: widget.focusPhone
                            ? '01XXXXXXXXX'
                            : 'Email / Phone / Student ID',
                        prefixIcon: Icon(
                          widget.focusPhone
                              ? Icons.phone_outlined
                              : Icons.badge_outlined,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: widget.passwordController,
                      obscureText: !_showPassword,
                      textInputAction: TextInputAction.done,
                      onSubmitted: authState.isBusy
                          ? null
                          : (_) => widget.onSubmit(),
                      autofillHints: const [AutofillHints.password],
                      decoration: InputDecoration(
                        labelText: l10n.passwordLabel,
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          tooltip: _showPassword
                              ? l10n.authHidePassword
                              : l10n.authShowPassword,
                          onPressed: () =>
                              setState(() => _showPassword = !_showPassword),
                          icon: Icon(
                            _showPassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    if (authState.errorMessage != null) ...[
                      const SizedBox(height: 12),
                      SaicInlineFeedback(
                        message: authState.errorMessage!,
                        tone: SaicTone.danger,
                      ),
                    ],
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: authState.isBusy
                            ? null
                            : widget.onForgotPassword,
                        child: const Text('Forgot Password?'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SaicPressable(
                      enabled: !authState.isBusy,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: SaicPalette.skyPrimary,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(50),
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onPressed: authState.isBusy ? null : widget.onSubmit,
                        child: authState.isBusy
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(l10n.signInButton),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DemoRoleOptionTile extends StatelessWidget {
  const _DemoRoleOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: SaicPalette.skyPrimary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
