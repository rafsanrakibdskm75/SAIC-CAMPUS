import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/motion/saic_vector_scene.dart';
import '../../../core/widgets/saic_brand_logo.dart';
import '../../../core/network/dio_client.dart';
import '../../../l10n/app_localizations.dart';
import '../../authentication/application/auth_bloc.dart';
import '../../authentication/presentation/college_id_picker.dart';
import '../../../core/widgets/saic_app_bar.dart';
import 'student_avatar_picker.dart';
import 'widgets/student_id_card_exporter.dart';
import 'widgets/student_id_card_widget.dart';

class DigitalIdCardScreen extends StatefulWidget {
  const DigitalIdCardScreen({super.key, this.onSaveIdCardPng});

  /// Optional override for saving exported ID card PNG bytes (primarily used
  /// in widget tests).
  final StudentIdCardPngSaver? onSaveIdCardPng;

  @override
  State<DigitalIdCardScreen> createState() => _DigitalIdCardScreenState();
}

class _DigitalIdCardScreenState extends State<DigitalIdCardScreen> {
  static const _bloodGroups = [
    '',
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];

  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  final _rollCtrl = TextEditingController();

  String _bloodGroup = '';
  bool _busy = false;
  String? _message;
  bool _isError = false;
  final GlobalKey _studentCardCaptureKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _syncFromUser();
  }

  void _syncFromUser() {
    final u = context.read<AuthBloc>().state.user;
    if (u == null) return;
    _nameCtrl.text = u.fullName;
    _phoneCtrl.text = u.phone ?? '';
    _addressCtrl.text = u.address ?? '';
    _bioCtrl.text = u.bio ?? '';
    _rollCtrl.text = u.studentIdNumber ?? '';
    _bloodGroup = _bloodGroups.contains(u.bloodGroup ?? '')
        ? (u.bloodGroup ?? '')
        : '';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _bioCtrl.dispose();
    _rollCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleStudentAvatarAction(
    Future<AvatarActionResult> Function(VoidCallback onProcessingStart) action,
  ) async {
    setState(() {
      _message = null;
    });
    final result = await action(() {
      if (mounted) {
        setState(() => _busy = true);
      }
    });
    if (mounted) {
      setState(() {
        _busy = false;
        _isError = result.isError;
        _message = result.message;
      });
    }
  }

  Future<void> _downloadStudentIdCardPdf(StudentIdCardData cardData) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
      _isError = false;
    });

    final frontKey = GlobalKey();
    final backKey = GlobalKey();
    OverlayEntry? offscreenEntry;
    try {
      final overlay = Overlay.of(context, rootOverlay: true);
      offscreenEntry = OverlayEntry(
        builder: (_) => Positioned(
          left: -10000,
          top: 0,
          child: IgnorePointer(
            child: Material(
              color: Colors.transparent,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RepaintBoundary(
                    key: frontKey,
                    child: StudentIdCardFront(data: cardData),
                  ),
                  RepaintBoundary(
                    key: backKey,
                    child: StudentIdCardBack(data: cardData),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      // Ensure network avatar image is fully decoded before capturing for PDF.
      final avatarUrl = cardData.avatarUrl?.trim() ?? '';
      if (avatarUrl.isNotEmpty) {
        try {
          await precacheImage(NetworkImage(avatarUrl), context);
        } catch (_) {
          // Proceed with initials fallback if offline or image fails to load.
        }
      }
      if (!mounted) return;

      overlay.insert(offscreenEntry);

      // Schedule & wait one frame so both RepaintBoundaries lay out and paint.
      WidgetsBinding.instance.scheduleFrame();
      await WidgetsBinding.instance.endOfFrame;

      final frontImg = await captureWidgetAsRgb(frontKey, pixelRatio: 2.0);
      final backImg = await captureWidgetAsRgb(backKey, pixelRatio: 2.0);

      offscreenEntry.remove();
      offscreenEntry = null;

      if (frontImg == null || backImg == null) {
        if (!mounted) return;
        setState(() {
          _isError = true;
          _message = 'Could not render ID card PDF. Please try again.';
        });
        return;
      }

      final pdfBytes = buildTwoSidedIdCardPdf(front: frontImg, back: backImg);
      final fileName = buildStudentIdCardPdfFileName(
        idNumber: cardData.idNumber,
      );
      final saver =
          widget.onSaveIdCardPng ?? saveStudentIdCardPdfWithFilePicker;
      final savedPath = await saver(pdfBytes, fileName);
      if (!mounted) return;
      if (savedPath == null || savedPath.trim().isEmpty) {
        setState(() {
          _isError = false;
          _message = null;
        });
        return;
      }
      setState(() {
        _isError = false;
        _message = 'ID Card PDF (Front & Back) saved ($fileName).';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _message = 'Could not save ID card PDF. Please try again.';
      });
    } finally {
      offscreenEntry?.remove();
      if (mounted) setState(() => _busy = false);
    }
  }

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'SC';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Future<void> _uploadPhoto() async {
    PickedCollegeIdFile? file;
    try {
      file = await context.read<CollegeIdPickerFn>()();
    } on CollegeIdPickerException catch (err) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _message = err.message;
      });
      return;
    }
    if (file == null || !mounted) return;

    final dio = context.read<Dio>();
    final authBloc = context.read<AuthBloc>();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final form = FormData.fromMap({
        'avatar': MultipartFile.fromBytes(file.bytes, filename: file.filename),
      });
      await dio.post<Map<String, dynamic>>('/auth/me/avatar', data: form);
      authBloc.add(const AuthRestoreRequested());
      if (!mounted) return;
      setState(() {
        _isError = false;
        _message = 'Profile picture updated!';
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
        _message = 'Could not upload profile picture.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveProfile() async {
    final authBloc = context.read<AuthBloc>();
    final dio = context.read<Dio>();
    final u = authBloc.state.user;
    if (u == null) return;
    final locked = u.idCardLocked;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (u.isAdmin) {
        await dio.patch<Map<String, dynamic>>(
          '/auth/me/profile',
          data: <String, dynamic>{
            if (!locked) 'fullName': _nameCtrl.text.trim(),
            if (!locked) 'bloodGroup': _bloodGroup,
            if (!locked && u.isStudent && _rollCtrl.text.trim().isNotEmpty)
              'boardRoll': _rollCtrl.text.trim(),
            'phone': _phoneCtrl.text.trim(),
            'address': _addressCtrl.text.trim(),
            'bio': _bioCtrl.text.trim(),
          },
        );
        authBloc.add(const AuthRestoreRequested());
        if (!mounted) return;
        setState(() {
          _isError = false;
          _message = 'Account information saved!';
        });
      } else {
        await dio.post<Map<String, dynamic>>(
          '/auth/me/profile-update-request',
          data: <String, dynamic>{
            'fullName': _nameCtrl.text.trim(),
            'bloodGroup': _bloodGroup,
            if (u.isStudent && _rollCtrl.text.trim().isNotEmpty)
              'studentIdNumber': _rollCtrl.text.trim(),
            'phone': _phoneCtrl.text.trim(),
            'address': _addressCtrl.text.trim(),
            'bio': _bioCtrl.text.trim(),
          },
        );
        if (!mounted) return;
        setState(() {
          _isError = false;
          _message = 'Submitted for Admin review! Your profile will update once approved.';
        });
      }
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
        _message = 'Could not save account information.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _lockIdCard() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save ID Card Permanently?'),
        content: const Text(
          'Once permanently saved, ONLY an Admin or Super Admin can modify your Name, Photo, ID No, or Blood Group.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save Permanently'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final dio = context.read<Dio>();
    final authBloc = context.read<AuthBloc>();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await dio.post<Map<String, dynamic>>('/auth/me/id-card/lock');
      authBloc.add(const AuthRestoreRequested());
      if (!mounted) return;
      setState(() {
        _isError = false;
        _message = 'Digital ID Card permanently saved and locked!';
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
        _message = 'Could not lock ID Card.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = context.watch<AuthBloc>().state.user;
    if (u == null) {
      return const Scaffold(body: Center(child: Text('Not signed in')));
    }
    final isStudentOnly = !u.isTeacher;
    final hasCustomAvatar = u.avatarUrl?.trim().isNotEmpty ?? false;
    final locked = u.idCardLocked;
    final scheme = Theme.of(context).colorScheme;
    final headerColor = Theme.of(context).brightness == Brightness.dark
        ? SaicPalette.darkHeader
        : SaicPalette.brandGreenDark;
    final dept = u.departmentCode != null
        ? '${u.departmentCode} - ${u.departmentName ?? ''}'
        : 'Not assigned';
    final idNo = u.uniqueId ?? u.studentIdNumber ?? 'Pending';
    final sessionLabel = u.isTeacher ? 'Designation' : 'Session';
    final sessionVal = u.isTeacher
        ? (u.designation ?? 'Faculty')
        : (u.sessionCode ?? 'Not assigned');
    final initials = _initials(u.fullName);

    final avatarFallback = Text(
      initials,
      style: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: scheme.onPrimaryContainer,
      ),
    );

    final avatarWidget = Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: scheme.primaryContainer,
        border: Border.all(
          color: scheme.primary.withValues(alpha: .22),
          width: 2.5,
        ),
      ),
      alignment: Alignment.center,
      child: hasCustomAvatar
          ? ClipOval(
              child: Image.network(
                u.avatarUrl!.trim(),
                width: 88,
                height: 88,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Center(child: avatarFallback),
              ),
            )
          : avatarFallback,
    );

    final studentCardData = StudentIdCardData(
      fullName: u.fullName,
      department: (u.departmentName?.trim().isNotEmpty ?? false)
          ? u.departmentName!.trim()
          : (u.departmentCode?.trim().isNotEmpty ?? false)
          ? u.departmentCode!.trim()
          : 'Not assigned',
      idNumber: idNo,
      session: u.sessionCode ?? 'Not assigned',
      bloodGroup: (u.bloodGroup?.trim().isNotEmpty ?? false)
          ? u.bloodGroup!.trim()
          : 'Not Set',
      validUpToYear: computeIdCardValidityYear(u.sessionCode),
      avatarUrl: u.avatarUrl,
      initials: initials,
    );

    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(
          isStudentOnly ? 'Digital Student ID' : 'Digital ID Card & Profile',
        ),
      ),
      body: SaicLayeredBody(
        child: ListView(
          padding: const EdgeInsets.all(SaicSpacing.md),
          children: [
            // Digital College ID Card Preview
            SaicStaggeredEntrance(
              index: 0,
              child: isStudentOnly
                  ? Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: FlippableStudentIdCard(
                          captureKey: _studentCardCaptureKey,
                          data: studentCardData,
                        ),
                      ),
                    )
                  : Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 350),
                        child: Card(
                          clipBehavior: Clip.antiAlias,
                          elevation: 4,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(SaicRadius.xl),
                          ),
                          child: Column(
                            children: [
                              Stack(
                                children: [
                                  const Positioned.fill(
                                    child: SaicVectorCanopy(
                                      pose: SaicVectorPose.portalCompact,
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      children: [
                                        SaicBrandLogo(
                                          size: 44,
                                          borderRadius: 10,
                                          fallbackColor: headerColor,
                                          fallbackIconColor:
                                              SaicPalette.brandOrange,
                                          fallbackIconSize: 32,
                                        ),
                                        const SizedBox(height: 6),
                                        const Text(
                                          'Saic Institute of Management & Technology (SIMT)',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${u.branchName ?? 'Mirpur-14'} Campus · ${u.isTeacher ? 'FACULTY ID' : 'STUDENT ID'}',
                                          style: const TextStyle(
                                            color: SaicPalette.brandOrange,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  children: [
                                    avatarWidget,
                                    const SizedBox(height: 10),
                                    Text(
                                      u.fullName,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      dept,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: scheme.primary,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    _IdRow('ID No', idNo),
                                    _IdRow(sessionLabel, sessionVal),
                                    _IdRow(
                                      'Blood Group',
                                      u.bloodGroup ?? 'Not Set',
                                      highlight: true,
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: double.infinity,
                                color: scheme.inverseSurface,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                  horizontal: 12,
                                ),
                                child: Text(
                                  locked
                                      ? '✓ Permanently Saved · Admin/Super Admin only to edit'
                                      : 'Preview · Tap Save Permanently below to lock ID Card',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: scheme.onInverseSurface,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 12),
            if (isStudentOnly) ...[
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _downloadStudentIdCardPdf(studentCardData),
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: const Text('Download PDF (Front & Back)'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _handleStudentAvatarAction(
                            (onStart) => pickCropAndUploadStudentAvatar(
                              context,
                              onUploadStarted: onStart,
                            ),
                          ),
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: Text(
                      hasCustomAvatar ? 'Replace Photo' : 'Add Photo',
                    ),
                  ),
                  if (hasCustomAvatar)
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _handleStudentAvatarAction(
                              (onStart) => confirmAndRemoveStudentAvatar(
                                context,
                                onRemoveStarted: onStart,
                              ),
                            ),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: scheme.error,
                      ),
                      label: Text(
                        'Remove Photo',
                        style: TextStyle(color: scheme.error),
                      ),
                    ),
                ],
              ),
              if (_busy) ...[
                const SizedBox(height: 12),
                const Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 12),
                Text(
                  _message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _isError
                        ? scheme.error
                        : SaicSemanticColors.resolve(
                            context,
                            SaicTone.success,
                          ).foreground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ] else ...[
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _uploadPhoto,
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: const Text('Upload Photo'),
                  ),
                  if (!locked)
                    FilledButton.icon(
                      onPressed: _busy ? null : _lockIdCard,
                      icon: const Icon(Icons.lock_outline, size: 18),
                      label: const Text('Save Permanently'),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Edit Account Information',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _nameCtrl,
                        readOnly: locked,
                        decoration: const InputDecoration(
                          labelText: 'Full Name',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: _bloodGroup,
                        decoration: const InputDecoration(
                          labelText: 'Blood Group',
                          border: OutlineInputBorder(),
                        ),
                        items: _bloodGroups
                            .map(
                              (bg) => DropdownMenuItem(
                                value: bg,
                                child: Text(
                                  bg.isEmpty ? 'Select Blood Group' : bg,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: locked
                            ? null
                            : (v) => setState(() => _bloodGroup = v ?? ''),
                      ),
                      const SizedBox(height: 10),
                      if (u.isStudent) ...[
                        TextField(
                          controller: _rollCtrl,
                          readOnly: locked,
                          decoration: const InputDecoration(
                            labelText: 'ID No / BTEB Board Roll',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      TextField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Phone Number',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _addressCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Address',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _bioCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Short Bio',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      if (_message != null) ...[
                        const SizedBox(height: 10),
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
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _busy ? null : _saveProfile,
                        child: Text(_busy ? 'Saving...' : 'Save Account Info'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Builder(
              builder: (context) {
                final l10n = AppLocalizations.of(context)!;
                final qrPayload = Uri(
                  scheme: 'saiccampus',
                  host: 'verify',
                  queryParameters: <String, String>{
                    'uid': u.id,
                    if ((u.studentIdNumber ?? u.uniqueId ?? '').isNotEmpty)
                      'id': u.studentIdNumber ?? u.uniqueId ?? '',
                    'role': u.isTeacher ? 'TEACHER' : 'STUDENT',
                  },
                ).toString();
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.qr_code_2_rounded,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              l10n.idCardQrTitle,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant,
                            ),
                          ),
                          child: QrImageView(
                            data: qrPayload,
                            size: 168,
                            backgroundColor: Colors.white,
                            semanticsLabel: l10n.idCardQrTitle,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          l10n.idCardQrHint,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 12),
                        Divider(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l10n.idCardEmergencyTitle,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'SAIC Institute of Management and Technology · Mirpur-14, Dhaka',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _IdRow extends StatelessWidget {
  const _IdRow(this.label, this.value, {this.highlight = false});

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: SaicSpacing.xs,
        runSpacing: SaicSpacing.xxs,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: highlight ? Theme.of(context).colorScheme.error : null,
            ),
          ),
        ],
      ),
    );
  }
}
