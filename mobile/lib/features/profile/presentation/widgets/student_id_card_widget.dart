import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Computes the 4-year validity year from a student's academic session string.
///
/// Examples:
/// - `22-23` -> `2026`
/// - `2022-23` -> `2026`
/// - `2022-2023` -> `2026`
/// - `25-26` -> `2029`
///
/// Falls back to [fallbackYear] (or the current calendar year) if [session]
/// cannot be parsed.
int computeIdCardValidityYear(String? session, {int? fallbackYear}) {
  final raw = (session ?? '').trim();
  if (raw.isNotEmpty) {
    final fourDigit = RegExp(r'\b(20\d{2})\b').firstMatch(raw);
    if (fourDigit != null) {
      final startYear = int.tryParse(fourDigit.group(1)!);
      if (startYear != null) return startYear + 4;
    }
    final twoDigitRange = RegExp(r'\b(\d{2})\s*[-/]\s*\d{2}\b').firstMatch(raw);
    if (twoDigitRange != null) {
      final startShort = int.tryParse(twoDigitRange.group(1)!);
      if (startShort != null) return 2000 + startShort + 4;
    }
  }
  return fallbackYear ?? DateTime.now().year;
}

/// Immutable data model rendered on the landscape Student Digital ID Card.
class StudentIdCardData {
  const StudentIdCardData({
    required this.fullName,
    required this.department,
    required this.idNumber,
    required this.session,
    required this.bloodGroup,
    required this.validUpToYear,
    this.avatarUrl,
    this.initials = 'ST',
  });

  final String fullName;
  final String department;
  final String idNumber;
  final String session;
  final String bloodGroup;
  final int validUpToYear;
  final String? avatarUrl;
  final String initials;
}

/// Interactive 2-sided landscape Student ID Card that flips 180° on tap.
class FlippableStudentIdCard extends StatefulWidget {
  const FlippableStudentIdCard({
    super.key,
    required this.data,
    this.captureKey,
    this.onSideChanged,
  });

  final StudentIdCardData data;

  /// Optional [RepaintBoundary] key attached to the currently visible card face
  /// for PNG export.
  final GlobalKey? captureKey;

  /// Called whenever the card flips between front (`false`) and back (`true`).
  final ValueChanged<bool>? onSideChanged;

  @override
  State<FlippableStudentIdCard> createState() => _FlippableStudentIdCardState();
}

class _FlippableStudentIdCardState extends State<FlippableStudentIdCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;
  bool _isBack = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
    );
    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleSide() {
    if (_isBack) {
      _controller.reverse();
    } else {
      _controller.forward();
    }
    setState(() => _isBack = !_isBack);
    widget.onSideChanged?.call(_isBack);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: _isBack
              ? 'Student ID card back side. Tap to flip to front side.'
              : 'Student ID card front side. Tap to flip to back side.',
          child: GestureDetector(
            key: const Key('student-id-card-flip-target'),
            onTap: _toggleSide,
            child: AspectRatio(
              aspectRatio: StudentIdCardFront.designWidth /
                  StudentIdCardFront.designHeight,
              child: AnimatedBuilder(
                animation: _animation,
                builder: (context, _) {
                  final angle = _animation.value * math.pi;
                  final showBack = angle > (math.pi / 2);
                  final face = showBack
                      ? Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.rotationY(math.pi),
                          child: RepaintBoundary(
                            key: widget.captureKey,
                            child: StudentIdCardBack(data: widget.data),
                          ),
                        )
                      : RepaintBoundary(
                          key: widget.captureKey,
                          child: StudentIdCardFront(data: widget.data),
                        );

                  return Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0012)
                      ..rotateY(angle),
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: face,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: _toggleSide,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.flip_camera_android_rounded,
                  size: 15,
                  color: scheme.primary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    _isBack
                        ? 'Back Side · Tap card to view Front'
                        : 'Front Side · Tap card to view Back',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Fixed + dynamic Front Side of the SIMT Student Identity Card.
class StudentIdCardFront extends StatelessWidget {
  const StudentIdCardFront({super.key, required this.data});

  static const double designWidth = 560;
  static const double designHeight = 352;

  static const Color _headerBlue = Color(0xFF0A5EA8);
  static const Color _headerGold = Color(0xFFF3CA40);
  static const Color _accentMaroon = Color(0xFF8C1D20);
  static const Color _photoBg = Color(0xFFDCE3EC);
  static const Color _photoSilhouette = Color(0xFFBCC7D6);

  final StudentIdCardData data;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = (data.avatarUrl?.trim().isNotEmpty ?? false);
    return Container(
      key: const Key('student-id-card-front'),
      width: designWidth,
      height: designHeight,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD5DCE4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x260F172A),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Top Blue Header (fixed)
          Container(
            height: 76,
            color: _headerBlue,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  padding: const EdgeInsets.all(3),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/images/saic_app_logo.png',
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Center(
                        child: Text(
                          'SIMT',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: _headerBlue,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'SAIC INSTITUTE OF MANAGEMENT',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _headerGold,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.3,
                          height: 1.12,
                        ),
                      ),
                      Text(
                        '& TECHNOLOGY',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _headerGold,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Main Content Area
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Left Column: Ribbon + Student Fields + Barcode
                  Expanded(
                    flex: 67,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Maroon IDENTITY CARD ribbon (fixed)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Container(
                            margin: const EdgeInsets.only(right: 12, bottom: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 4,
                            ),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Color(0xFF7D1619),
                                  Color(0xFFA22428),
                                  Color(0xFF7D1619),
                                ],
                              ),
                              borderRadius: BorderRadius.all(
                                Radius.circular(2),
                              ),
                            ),
                            child: const Text(
                              'IDENTITY CARD',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                        ),
                        _FrontFieldRow(
                          label: 'Name',
                          value: data.fullName,
                          boldValue: true,
                        ),
                        _FrontFieldRow(
                          label: 'Department',
                          value: data.department,
                          compactValue: true,
                        ),
                        _FrontFieldRow(
                          label: 'ID No.',
                          value: data.idNumber,
                          boldValue: true,
                        ),
                        _FrontFieldRow(
                          label: 'Session',
                          value: data.session,
                          boldValue: true,
                        ),
                        _FrontFieldRow(
                          label: 'Blood Group',
                          value: data.bloodGroup,
                          boldValue: true,
                          showDivider: false,
                        ),
                        const Spacer(),
                        // Dynamic Barcode from Student ID No.
                        Padding(
                          padding: const EdgeInsets.only(top: 4, right: 24),
                          child: SizedBox(
                            height: 26,
                            child: CustomPaint(
                              painter: _Code128BarcodePainter(data.idNumber),
                              size: const Size(double.infinity, 26),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 10),

                  // Right Column: Student Photo + Authorized Signature
                  Expanded(
                    flex: 33,
                    child: Column(
                      children: [
                        Expanded(
                          child: Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: _photoBg,
                              border: Border.all(
                                color: const Color(0xFF2B3A4B),
                                width: 1.2,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: hasPhoto
                                ? Image.network(
                                    data.avatarUrl!.trim(),
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) =>
                                        _StudentPhotoPlaceholder(
                                          initials: data.initials,
                                        ),
                                  )
                                : _StudentPhotoPlaceholder(
                                    initials: data.initials,
                                  ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        // Placeholder Authorized Signature (fixed)
                        SizedBox(
                          height: 24,
                          width: 112,
                          child: CustomPaint(
                            painter: _SignaturePlaceholderPainter(),
                          ),
                        ),
                        const Text(
                          'Authorized Signature',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Color(0xFF111827),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Bottom Maroon Bar (fixed)
          Container(
            height: 12,
            width: double.infinity,
            color: _accentMaroon,
          ),
        ],
      ),
    );
  }
}

class _FrontFieldRow extends StatelessWidget {
  const _FrontFieldRow({
    required this.label,
    required this.value,
    this.boldValue = false,
    this.compactValue = false,
    this.showDivider = true,
  });

  final String label;
  final String value;
  final bool boldValue;
  final bool compactValue;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2.5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              SizedBox(
                width: 110,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF111827),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                ),
              ),
              const Text(
                ': ',
                style: TextStyle(
                  color: Color(0xFF111827),
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              Expanded(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: const Color(0xFF111827),
                    fontSize: compactValue ? 12 : 13.5,
                    fontWeight: boldValue ? FontWeight.w800 : FontWeight.w700,
                    height: 1.15,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (showDivider)
          Container(
            height: 1.4,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF9E2B2F),
                  Color(0x559E2B2F),
                  Color(0x009E2B2F),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _StudentPhotoPlaceholder extends StatelessWidget {
  const _StudentPhotoPlaceholder({required this.initials});

  final String initials;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: StudentIdCardFront._photoSilhouette,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  initials,
                  style: const TextStyle(
                    color: Color(0xFF475569),
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: 78,
                height: 36,
                decoration: const BoxDecoration(
                  color: StudentIdCardFront._photoSilhouette,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(38),
                  ),
                ),
              ),
            ],
          ),
        ),
        const Positioned(
          bottom: 6,
          left: 4,
          right: 4,
          child: Text(
            'STUDENT PHOTO',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Color(0xFF334155),
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
            ),
          ),
        ),
      ],
    );
  }
}

/// Fixed + dynamic Back Side of the SIMT Student Identity Card.
class StudentIdCardBack extends StatelessWidget {
  const StudentIdCardBack({super.key, required this.data});

  final StudentIdCardData data;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('student-id-card-back'),
      width: StudentIdCardFront.designWidth,
      height: StudentIdCardFront.designHeight,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD5DCE4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x260F172A),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Faint SIMT Emblem Watermark (fixed)
          IgnorePointer(
            child: Opacity(
              opacity: 0.14,
              child: Padding(
                padding: const EdgeInsets.only(top: 30),
                child: Image.asset(
                  'assets/images/saic_app_logo.png',
                  width: 170,
                  height: 170,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),

          // Foreground Content
          Padding(
            padding: const EdgeInsets.fromLTRB(34, 24, 34, 22),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Dynamic Validity Year Banner
                Container(
                  width: double.infinity,
                  color: Colors.black,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Text(
                    'This ID Card is valid up to-${data.validUpToYear}',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                      height: 1.15,
                    ),
                  ),
                ),

                // Fixed Return Instructions & Address
                const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'If you found, please return this card to:',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Color(0xFF111827),
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Saic Institute of Management & Technology',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Color(0xFF111827),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                    SizedBox(height: 12),
                    Text(
                      'M/3, Section-14',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Color(0xFF111827),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Mirpur, Dhaka-1216, Bangladesh',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Color(0xFF111827),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Tel : 02-48040228, Mobile: 01936006817-8',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Color(0xFF111827),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),

                // Fixed Website Footer
                const Text(
                  'Web: simt.edu.bd',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(0xFF111827),
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.2,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Placeholder vector signature for the Authorized Signature slot.
/// Can be replaced with an official signature image asset later.
class _SignaturePlaceholderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(size.width * 0.14, size.height * 0.70)
      ..cubicTo(
        size.width * 0.04,
        size.height * 0.22,
        size.width * 0.34,
        size.height * 0.06,
        size.width * 0.38,
        size.height * 0.44,
      )
      ..cubicTo(
        size.width * 0.42,
        size.height * 0.88,
        size.width * 0.20,
        size.height * 0.96,
        size.width * 0.48,
        size.height * 0.52,
      )
      ..cubicTo(
        size.width * 0.56,
        size.height * 0.36,
        size.width * 0.62,
        size.height * 0.68,
        size.width * 0.72,
        size.height * 0.54,
      )
      ..quadraticBezierTo(
        size.width * 0.80,
        size.height * 0.44,
        size.width * 0.90,
        size.height * 0.56,
      );

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Pure-Dart Code 128B barcode painter encoded from the student's ID number.
class _Code128BarcodePainter extends CustomPainter {
  const _Code128BarcodePainter(this.value);

  final String value;

  // Standard Code 128 bar/space width patterns (index 0..106).
  static const List<String> _patterns = <String>[
    '212222', '222122', '222221', '121223', '121322', '131222', '122213',
    '122312', '132212', '221213', '221312', '231212', '112232', '122132',
    '122231', '113222', '123122', '123221', '223211', '221132', '221231',
    '213212', '223112', '312131', '311222', '321122', '321221', '312212',
    '322112', '322211', '212123', '212321', '232121', '111323', '131123',
    '131321', '112313', '132113', '132311', '211313', '231113', '231311',
    '112133', '112331', '132131', '113123', '113321', '133121', '313121',
    '211331', '231131', '213113', '213311', '213131', '311123', '311321',
    '331121', '312113', '312311', '332111', '314111', '221411', '431111',
    '111224', '111422', '121124', '121421', '141122', '141221', '112214',
    '112412', '122114', '122411', '142112', '142211', '241211', '221114',
    '413111', '241112', '134111', '111242', '121142', '121241', '114212',
    '124112', '124211', '411212', '421112', '421211', '212141', '214121',
    '412121', '111143', '111341', '131141', '114113', '114311', '411113',
    '411311', '113141', '114131', '311141', '411131', '211412', '211214',
    '211232', '2331112',
  ];

  static const int _startCodeB = 104;
  static const int _stopCode = 106;

  List<int> _encode(String raw) {
    final clean = raw.trim().isEmpty ? 'SIMT-ID' : raw.trim();
    final codes = <int>[_startCodeB];
    var checksum = _startCodeB;
    var position = 1;
    for (final unit in clean.codeUnits) {
      if (unit < 32 || unit > 126) continue;
      final code = unit - 32;
      codes.add(code);
      checksum += code * position;
      position++;
    }
    codes.add(checksum % 103);
    codes.add(_stopCode);
    return codes;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final codes = _encode(value);
    var totalModules = 0;
    for (final c in codes) {
      final p = _patterns[c];
      for (var i = 0; i < p.length; i++) {
        totalModules += p.codeUnitAt(i) - 48;
      }
    }
    if (totalModules <= 0) return;

    final moduleWidth = size.width / totalModules;
    final paint = Paint()..color = const Color(0xFF111827);
    var x = 0.0;
    for (final c in codes) {
      final p = _patterns[c];
      for (var i = 0; i < p.length; i++) {
        final w = (p.codeUnitAt(i) - 48) * moduleWidth;
        if (i.isEven) {
          canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), paint);
        }
        x += w;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Code128BarcodePainter oldDelegate) =>
      oldDelegate.value != value;
}
