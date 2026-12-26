import 'dart:async';
import 'dart:math' as math;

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
  bool _showPassword = false;

  late final AnimationController _entranceController;
  late final Animation<double> _brandFade;
  late final Animation<Offset> _brandSlide;
  late final Animation<Offset> _domeSlide;
  late final Animation<double> _domeFade;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _brandFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.18, 0.72, curve: Curves.easeOut),
    );
    _brandSlide = Tween<Offset>(begin: const Offset(0, 0.22), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _entranceController,
            curve: const Interval(0.18, 0.78, curve: Curves.easeOutCubic),
          ),
        );
    _domeSlide = Tween<Offset>(begin: const Offset(0, 0.14), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _entranceController,
            curve: const Interval(0.05, 0.90, curve: Curves.easeOutCubic),
          ),
        );
    _domeFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.05, 0.55, curve: Curves.easeOut),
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
                      color: SaicPalette.brandNavySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.play_circle_outline_rounded,
                      color: SaicPalette.brandNavy,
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

  InputDecoration _fieldDecoration({
    required String hintText,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        color: Color(0xFF7B8BA1),
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
      ),
      filled: true,
      fillColor: Colors.white,
      prefixIcon: Icon(prefixIcon, color: const Color(0xFF6B7C93), size: 20),
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: SaicPalette.brandAmberLink,
          width: 1.6,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final authState = context.watch<AuthBloc>().state;
    final mq = MediaQuery.of(context);
    final isCompactHeight = mq.size.height < 700;
    final keyboardOpen = mq.viewInsets.bottom > 40;
    final logoSize = keyboardOpen ? 68.0 : (isCompactHeight ? 82.0 : 108.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        resizeToAvoidBottomInset: true,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final topInset = mq.padding.top;
            final brandPaddingTop = keyboardOpen
                ? topInset + 10.0
                : topInset + (isCompactHeight ? 18.0 : 34.0);
            final brandPaddingBottom = keyboardOpen
                ? 10.0
                : (isCompactHeight ? 14.0 : 24.0);
            final estimatedBrandHeight =
                brandPaddingTop + logoSize + 58.0 + brandPaddingBottom;
            final minDomeHeight = math.max(
              0.0,
              constraints.maxHeight - estimatedBrandHeight,
            );

            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const ClampingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top pure-white brand showcase with Hero-synced logo
                  Container(
                    color: Colors.white,
                    padding: EdgeInsets.fromLTRB(
                      24,
                      brandPaddingTop,
                      24,
                      brandPaddingBottom,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Hero(
                          tag: saicBrandLogoHeroTag,
                          child: SaicCampusEmblem(size: logoSize),
                        ),
                        SizedBox(height: keyboardOpen ? 6 : 12),
                        FadeTransition(
                          opacity: _brandFade,
                          child: SlideTransition(
                            position: _brandSlide,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  l10n.appTitle.toUpperCase(),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: SaicPalette.brandNavyDark,
                                    fontSize: keyboardOpen
                                        ? 20
                                        : (isCompactHeight ? 22 : 25),
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                    height: 1.1,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'COLLEGE STUDENT PORTAL',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: SaicPalette.neutralGray,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Bottom curved deep-navy Sign In dome rising from bottom
                  FadeTransition(
                    opacity: _domeFade,
                    child: SlideTransition(
                      position: _domeSlide,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: minDomeHeight),
                        child: CustomPaint(
                          painter: const _LoginNavyArchPainter(),
                          child: SafeArea(
                            top: false,
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 440,
                                ),
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    26,
                                    keyboardOpen
                                        ? 36
                                        : (isCompactHeight ? 42 : 58),
                                    26,
                                    isCompactHeight ? 18 : 28,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        l10n.loginTitle,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 24,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'Enter your credentials to access your\nstudent account',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Colors.white.withValues(
                                            alpha: 0.80,
                                          ),
                                          fontSize: 13.5,
                                          height: 1.4,
                                          fontWeight: FontWeight.w400,
                                        ),
                                      ),
                                      SizedBox(
                                        height: isCompactHeight ? 18 : 24,
                                      ),
                                      TextField(
                                        controller: _emailController,
                                        keyboardType: TextInputType.text,
                                        textInputAction: TextInputAction.next,
                                        style: const TextStyle(
                                          color: SaicPalette.charcoal,
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        autofillHints: const [
                                          AutofillHints.username,
                                          AutofillHints.email,
                                        ],
                                        decoration: _fieldDecoration(
                                          hintText:
                                              'Email / Phone / Student ID',
                                          prefixIcon: Icons.badge_outlined,
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      TextField(
                                        controller: _passwordController,
                                        obscureText: !_showPassword,
                                        textInputAction: TextInputAction.done,
                                        onSubmitted: authState.isBusy
                                            ? null
                                            : (_) => _submit(),
                                        style: const TextStyle(
                                          color: SaicPalette.charcoal,
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        autofillHints: const [
                                          AutofillHints.password,
                                        ],
                                        decoration: _fieldDecoration(
                                          hintText: l10n.passwordLabel,
                                          prefixIcon:
                                              Icons.lock_outline_rounded,
                                          suffixIcon: IconButton(
                                            tooltip: _showPassword
                                                ? l10n.authHidePassword
                                                : l10n.authShowPassword,
                                            onPressed: () => setState(
                                              () => _showPassword =
                                                  !_showPassword,
                                            ),
                                            icon: Icon(
                                              _showPassword
                                                  ? Icons.visibility_outlined
                                                  : Icons
                                                        .visibility_off_outlined,
                                              color: const Color(0xFF6B7C93),
                                              size: 20,
                                            ),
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
                                      Row(
                                        mainAxisAlignment:
                                            SaicDemoSession.enabled
                                            ? MainAxisAlignment.spaceBetween
                                            : MainAxisAlignment.end,
                                        children: [
                                          if (SaicDemoSession.enabled)
                                            TextButton(
                                              style: TextButton.styleFrom(
                                                foregroundColor:
                                                    SaicPalette.brandAmberLink,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 4,
                                                      vertical: 4,
                                                    ),
                                                minimumSize: Size.zero,
                                                tapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                              ),
                                              onPressed: authState.isBusy
                                                  ? null
                                                  : _showDemoRoleDialog,
                                              child: const Text(
                                                'Demo',
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              foregroundColor:
                                                  SaicPalette.brandAmberLink,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 4,
                                                    vertical: 4,
                                                  ),
                                              minimumSize: Size.zero,
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            ),
                                            onPressed: authState.isBusy
                                                ? null
                                                : () => context.go(
                                                    '/forgot-password',
                                                  ),
                                            child: const Text(
                                              'Forgot Password?',
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      SizedBox(
                                        height: isCompactHeight ? 14 : 18,
                                      ),
                                      SaicPressable(
                                        enabled: !authState.isBusy,
                                        child: FilledButton(
                                          style: FilledButton.styleFrom(
                                            backgroundColor: Colors.white,
                                            foregroundColor:
                                                SaicPalette.brandNavyDark,
                                            disabledBackgroundColor: Colors
                                                .white
                                                .withValues(alpha: 0.72),
                                            minimumSize: const Size.fromHeight(
                                              50,
                                            ),
                                            shape: const StadiumBorder(),
                                            elevation: 0,
                                            textStyle: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          onPressed: authState.isBusy
                                              ? null
                                              : _submit,
                                          child: authState.isBusy
                                              ? const SizedBox.square(
                                                  dimension: 20,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2.2,
                                                        color: SaicPalette
                                                            .brandNavyDark,
                                                      ),
                                                )
                                              : Text(l10n.signInButton),
                                        ),
                                      ),
                                      SizedBox(
                                        height: isCompactHeight ? 14 : 20,
                                      ),
                                      Wrap(
                                        alignment: WrapAlignment.center,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            "Don't have an account? ",
                                            style: TextStyle(
                                              color: Colors.white.withValues(
                                                alpha: 0.80,
                                              ),
                                              fontSize: 13,
                                            ),
                                          ),
                                          GestureDetector(
                                            onTap: authState.isBusy
                                                ? null
                                                : () => context.go('/register'),
                                            child: const Text(
                                              'Sign Up',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                              ),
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
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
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
                  color: SaicPalette.brandNavy,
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

/// Paints the deep-navy convex arch rising from the bottom of the Sign In
/// screen, with a subtle lighter navy inner arc sheen along its upper crest.
class _LoginNavyArchPainter extends CustomPainter {
  const _LoginNavyArchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const archDip = 52.0;

    final mainPath = Path()
      ..moveTo(0, archDip)
      ..quadraticBezierTo(size.width / 2, -archDip * 0.65, size.width, archDip)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    final mainPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [SaicPalette.brandNavy, SaicPalette.brandNavyDark],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    canvas.drawPath(mainPath, mainPaint);

    // Subtle soft arc sheen along the crest matching the mockup's depth
    final sheenPath = Path()
      ..moveTo(0, archDip + 8)
      ..quadraticBezierTo(
        size.width / 2,
        -archDip * 0.45,
        size.width,
        archDip + 8,
      )
      ..lineTo(size.width, archDip + 22)
      ..quadraticBezierTo(size.width / 2, -archDip * 0.2, 0, archDip + 22)
      ..close();

    canvas.drawPath(
      sheenPath,
      Paint()..color = SaicPalette.brandNavyWave.withValues(alpha: 0.24),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
