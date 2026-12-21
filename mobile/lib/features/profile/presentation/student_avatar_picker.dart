import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/saic_dialogs.dart';
import '../../authentication/application/auth_controller.dart';

/// Allowed profile picture extensions matching backend `IMAGE_MIME_TYPES`.
const List<String> allowedAvatarExtensions = <String>[
  'jpg',
  'jpeg',
  'png',
  'webp',
];

/// Maximum profile picture file size (5 MB), matching backend upload limit.
const int maxAvatarBytes = 5 * 1024 * 1024;

class PickedAvatarImage {
  const PickedAvatarImage({required this.bytes, required this.filename});

  final Uint8List bytes;
  final String filename;
}

class AvatarPickerException implements Exception {
  const AvatarPickerException(this.message);
  final String message;

  @override
  String toString() => message;
}

class AvatarActionResult {
  const AvatarActionResult({
    this.changed = false,
    this.message,
    this.isError = false,
  });

  final bool changed;
  final String? message;
  final bool isError;
}

/// Validates a picked profile picture before decoding and cropping.
PickedAvatarImage validateAvatarImageFile({
  required String filename,
  required Uint8List bytes,
}) {
  final trimmedName = filename.trim();
  if (trimmedName.isEmpty || bytes.isEmpty) {
    throw const AvatarPickerException(
      'Selected image is empty or unreadable. Please choose another photo.',
    );
  }

  final dotIndex = trimmedName.lastIndexOf('.');
  final ext = dotIndex >= 0
      ? trimmedName.substring(dotIndex + 1).toLowerCase()
      : '';
  if (!allowedAvatarExtensions.contains(ext)) {
    throw const AvatarPickerException(
      'Unsupported image format. Please select a JPG, PNG, or WebP photo.',
    );
  }

  if (bytes.length > maxAvatarBytes) {
    throw const AvatarPickerException(
      'Image exceeds the 5 MB limit. Please select a smaller photo.',
    );
  }

  return PickedAvatarImage(bytes: bytes, filename: trimmedName);
}

/// Decodes raw image bytes into a [ui.Image] to verify integrity before crop.
Future<ui.Image> decodeAndValidateAvatarImage(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      if (frame.image.width <= 0 || frame.image.height <= 0) {
        frame.image.dispose();
        throw const AvatarPickerException(
          'The selected image is invalid or corrupted. Please choose another photo.',
        );
      }
      return frame.image;
    } finally {
      codec.dispose();
    }
  } on AvatarPickerException {
    rethrow;
  } catch (_) {
    throw const AvatarPickerException(
      'The selected image is invalid or corrupted. Please choose another photo.',
    );
  }
}

typedef StudentAvatarPickerFn = Future<PickedAvatarImage?> Function();

/// Opens the device photo gallery via existing `file_picker` dependency.
/// Returns `null` when the user cancels selection.
Future<PickedAvatarImage?> pickAvatarFromGallery() async {
  List<PlatformFile> files;
  try {
    files = await FilePicker.pickFiles(type: FileType.image);
  } on PlatformException catch (err) {
    final combined = '${err.code} ${err.message ?? ''}'.toLowerCase();
    if (combined.contains('permission') ||
        combined.contains('denied') ||
        combined.contains('access')) {
      throw const AvatarPickerException(
        'Photo gallery access was denied. Please enable photo permissions in device settings and try again.',
      );
    }
    throw const AvatarPickerException(
      'Unable to open the photo gallery. Please check permissions and try again.',
    );
  } catch (_) {
    throw const AvatarPickerException(
      'Unable to open the photo gallery. Please check permissions and try again.',
    );
  }

  if (files.isEmpty) return null;

  final file = files.first;
  final knownLength = file.lengthSync() ?? await file.length();
  if (knownLength != null && knownLength > maxAvatarBytes) {
    throw const AvatarPickerException(
      'Image exceeds the 5 MB limit. Please select a smaller photo.',
    );
  }

  final Uint8List bytes;
  try {
    bytes = await file.readAsBytes();
  } catch (_) {
    throw const AvatarPickerException(
      'Unable to read the selected image. Please try another photo.',
    );
  }

  return validateAvatarImageFile(filename: file.name, bytes: bytes);
}

final studentAvatarPickerProvider = Provider<StudentAvatarPickerFn>(
  (ref) => pickAvatarFromGallery,
);

/// Extracts `user` from an API envelope `{ data: { user: ... } }` or `{ user: ... }`.
UserSummaryDto? _parseUpdatedUser(dynamic raw) {
  if (raw is! Map) return null;
  final data = raw['data'];
  final candidate = data is Map ? data['user'] : raw['user'];
  if (candidate is Map<String, dynamic>) {
    return UserSummaryDto.fromJson(candidate);
  }
  if (candidate is Map) {
    return UserSummaryDto.fromJson(Map<String, dynamic>.from(candidate));
  }
  return null;
}

/// Uploads cropped PNG bytes to `POST /auth/me/avatar` and syncs [AuthController].
Future<void> uploadStudentAvatarBytes(WidgetRef ref, Uint8List pngBytes) async {
  final oldUrl = ref.read(authControllerProvider).user?.avatarUrl?.trim();
  final form = FormData.fromMap(<String, dynamic>{
    'avatar': MultipartFile.fromBytes(
      pngBytes,
      filename: 'avatar.png',
      contentType: DioMediaType('image', 'png'),
    ),
  });
  final response = await ref
      .read(dioProvider)
      .post<Map<String, dynamic>>('/auth/me/avatar', data: form);
  if (oldUrl != null && oldUrl.isNotEmpty) {
    PaintingBinding.instance.imageCache.evict(NetworkImage(oldUrl));
  }
  final updated = _parseUpdatedUser(response.data);
  if (updated != null) {
    await ref.read(authControllerProvider.notifier).updateCurrentUser(updated);
  } else {
    await ref.read(authControllerProvider.notifier).restoreSession();
  }
}

/// Removes the custom profile photo via `DELETE /auth/me/avatar` and restores initials.
Future<void> removeStudentAvatar(WidgetRef ref) async {
  final oldUrl = ref.read(authControllerProvider).user?.avatarUrl?.trim();
  final response = await ref
      .read(dioProvider)
      .delete<Map<String, dynamic>>('/auth/me/avatar');
  if (oldUrl != null && oldUrl.isNotEmpty) {
    PaintingBinding.instance.imageCache.evict(NetworkImage(oldUrl));
  }
  final updated = _parseUpdatedUser(response.data);
  if (updated != null) {
    await ref.read(authControllerProvider.notifier).updateCurrentUser(updated);
  } else {
    await ref.read(authControllerProvider.notifier).restoreSession();
  }
}

/// Runs gallery pick -> validate -> decode -> interactive crop -> upload.
Future<AvatarActionResult> pickCropAndUploadStudentAvatar(
  BuildContext context,
  WidgetRef ref, {
  VoidCallback? onUploadStarted,
}) async {
  final PickedAvatarImage? picked;
  try {
    picked = await ref.read(studentAvatarPickerProvider)();
  } on AvatarPickerException catch (err) {
    return AvatarActionResult(message: err.message, isError: true);
  }
  if (picked == null) {
    return const AvatarActionResult();
  }

  final ui.Image decoded;
  try {
    decoded = await decodeAndValidateAvatarImage(picked.bytes);
  } on AvatarPickerException catch (err) {
    return AvatarActionResult(message: err.message, isError: true);
  }

  if (!context.mounted) {
    decoded.dispose();
    return const AvatarActionResult();
  }

  final croppedBytes = await Navigator.of(context).push<Uint8List>(
    MaterialPageRoute<Uint8List>(
      fullscreenDialog: true,
      builder: (_) => StudentAvatarCropScreen(image: decoded),
    ),
  );
  if (croppedBytes == null || croppedBytes.isEmpty) {
    return const AvatarActionResult();
  }

  onUploadStarted?.call();
  try {
    await uploadStudentAvatarBytes(ref, croppedBytes);
    return const AvatarActionResult(
      changed: true,
      message: 'Profile picture updated!',
    );
  } on DioException catch (err) {
    return AvatarActionResult(
      message: classifyDioException(err).message,
      isError: true,
    );
  } catch (_) {
    return const AvatarActionResult(
      message: 'Could not upload profile picture. Please try again.',
      isError: true,
    );
  }
}

/// Prompts confirmation and removes the custom student profile photo.
Future<AvatarActionResult> confirmAndRemoveStudentAvatar(
  BuildContext context,
  WidgetRef ref, {
  VoidCallback? onRemoveStarted,
}) async {
  final confirmed = await showSaicConfirmDialog(
    context,
    title: 'Remove Profile Photo?',
    message: 'Your custom profile photo will be removed and replaced with your default initials.',
    cancelLabel: 'Cancel',
    confirmLabel: 'Remove Photo',
  );
  if (!confirmed) {
    return const AvatarActionResult();
  }

  onRemoveStarted?.call();
  try {
    await removeStudentAvatar(ref);
    return const AvatarActionResult(
      changed: true,
      message: 'Profile picture removed.',
    );
  } on DioException catch (err) {
    return AvatarActionResult(
      message: classifyDioException(err).message,
      isError: true,
    );
  } catch (_) {
    return const AvatarActionResult(
      message: 'Could not remove profile picture. Please try again.',
      isError: true,
    );
  }
}

/// Reusable bottom sheet exposing Choose / Replace and Remove avatar actions.
Future<AvatarActionResult> showStudentAvatarActionSheet(
  BuildContext context,
  WidgetRef ref, {
  required bool hasCustomAvatar,
  VoidCallback? onProcessingStart,
}) async {
  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (sheetCtx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          SaicSpacing.md,
          0,
          SaicSpacing.md,
          SaicSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Profile Photo',
              style: Theme.of(sheetCtx).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: SaicSpacing.xs),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(
                hasCustomAvatar ? 'Replace Photo' : 'Choose Photo from Gallery',
              ),
              onTap: () => Navigator.of(sheetCtx).pop('pick'),
            ),
            if (hasCustomAvatar)
              ListTile(
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: Theme.of(sheetCtx).colorScheme.error,
                ),
                title: Text(
                  'Remove Photo',
                  style: TextStyle(color: Theme.of(sheetCtx).colorScheme.error),
                ),
                onTap: () => Navigator.of(sheetCtx).pop('remove'),
              ),
          ],
        ),
      ),
    ),
  );

  if (!context.mounted || action == null) {
    return const AvatarActionResult();
  }
  if (action == 'pick') {
    return pickCropAndUploadStudentAvatar(
      context,
      ref,
      onUploadStarted: onProcessingStart,
    );
  }
  if (action == 'remove') {
    return confirmAndRemoveStudentAvatar(
      context,
      ref,
      onRemoveStarted: onProcessingStart,
    );
  }
  return const AvatarActionResult();
}

/// Interactive circular crop screen using Flutter's native [InteractiveViewer]
/// and `dart:ui` offscreen rendering (zero extra dependencies).
class StudentAvatarCropScreen extends StatefulWidget {
  const StudentAvatarCropScreen({super.key, required this.image});

  /// Ownership transfers to this widget and is disposed when popped.
  final ui.Image image;

  @override
  State<StudentAvatarCropScreen> createState() =>
      _StudentAvatarCropScreenState();
}

class _StudentAvatarCropScreenState extends State<StudentAvatarCropScreen> {
  final TransformationController _transformController =
      TransformationController();
  double _cropSize = 0;
  double _baseScale = 1;
  double _dispW = 0;
  double _dispH = 0;
  bool _initialized = false;
  bool _saving = false;
  String? _errorText;

  @override
  void dispose() {
    _transformController.dispose();
    widget.image.dispose();
    super.dispose();
  }

  void _initLayoutIfNeeded(double cropSize) {
    if (_initialized && _cropSize == cropSize) return;
    _cropSize = cropSize;
    final imgW = widget.image.width.toDouble();
    final imgH = widget.image.height.toDouble();
    _baseScale = math.max(cropSize / imgW, cropSize / imgH);
    _dispW = imgW * _baseScale;
    _dispH = imgH * _baseScale;
    _resetTransform();
    _initialized = true;
  }

  void _resetTransform() {
    final dx = (_cropSize - _dispW) / 2;
    final dy = (_cropSize - _dispH) / 2;
    _transformController.value = Matrix4.identity()
      ..setTranslationRaw(dx, dy, 0);
  }

  void _zoomBy(double factor) {
    final current = _transformController.value.getMaxScaleOnAxis();
    final target = (current * factor).clamp(1.0, 4.0);
    if ((target - current).abs() < 0.01) return;
    final ratio = target / current;
    final center = _cropSize / 2;
    final currentMat = _transformController.value.clone();
    final translateX = currentMat.storage[12];
    final translateY = currentMat.storage[13];
    var nextX = center - (center - translateX) * ratio;
    var nextY = center - (center - translateY) * ratio;

    // Keep the image covering the square crop frame cleanly.
    final scaledW = _dispW * target;
    final scaledH = _dispH * target;
    nextX = nextX.clamp(_cropSize - scaledW, 0.0);
    nextY = nextY.clamp(_cropSize - scaledH, 0.0);

    _transformController.value = Matrix4.identity()
      ..setTranslationRaw(nextX, nextY, 0)
      ..scaleByDouble(target, target, 1.0, 1.0);
  }

  Future<void> _saveCropped() async {
    if (_saving || !_initialized) return;
    setState(() {
      _saving = true;
      _errorText = null;
    });

    try {
      final inv = Matrix4.inverted(_transformController.value);
      final topLeft = MatrixUtils.transformPoint(inv, Offset.zero);
      final bottomRight = MatrixUtils.transformPoint(
        inv,
        Offset(_cropSize, _cropSize),
      );

      final imgW = widget.image.width.toDouble();
      final imgH = widget.image.height.toDouble();
      final srcLeft = (topLeft.dx / _baseScale).clamp(0.0, imgW);
      final srcTop = (topLeft.dy / _baseScale).clamp(0.0, imgH);
      final srcRight = (bottomRight.dx / _baseScale).clamp(srcLeft + 1, imgW);
      final srcBottom = (bottomRight.dy / _baseScale).clamp(srcTop + 1, imgH);
      final srcRect = Rect.fromLTRB(srcLeft, srcTop, srcRight, srcBottom);

      const outputSize = 512.0;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImageRect(
        widget.image,
        srcRect,
        const Rect.fromLTWH(0, 0, outputSize, outputSize),
        Paint()..filterQuality = FilterQuality.high,
      );
      final picture = recorder.endRecording();
      final rendered = await picture.toImage(
        outputSize.toInt(),
        outputSize.toInt(),
      );
      picture.dispose();

      final ByteData? byteData;
      try {
        byteData = await rendered.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        rendered.dispose();
      }
      if (byteData == null) {
        throw const AvatarPickerException('Could not encode cropped image.');
      }

      if (!mounted) return;
      Navigator.of(context).pop(byteData.buffer.asUint8List());
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorText = 'Could not crop image. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Cancel',
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded),
        ),
        title: const Text('Crop Profile Photo'),
        actions: [
          IconButton(
            tooltip: 'Reset crop',
            onPressed: _saving ? null : _resetTransform,
            icon: const Icon(Icons.refresh_rounded),
          ),
          TextButton(
            onPressed: _saving ? null : _saveCropped,
            child: Text(
              _saving ? 'Saving...' : 'Save',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final available = math.min(
                    constraints.maxWidth - 32,
                    constraints.maxHeight - 32,
                  );
                  final cropSize = available.clamp(180.0, 420.0);
                  _initLayoutIfNeeded(cropSize);

                  return Center(
                    child: SizedBox.square(
                      dimension: cropSize,
                      child: ClipRect(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            InteractiveViewer(
                              transformationController: _transformController,
                              constrained: false,
                              panEnabled: !_saving,
                              scaleEnabled: !_saving,
                              minScale: 1.0,
                              maxScale: 4.0,
                              boundaryMargin: EdgeInsets.zero,
                              child: SizedBox(
                                width: _dispW,
                                height: _dispH,
                                child: RawImage(
                                  image: widget.image,
                                  fit: BoxFit.fill,
                                ),
                              ),
                            ),
                            const IgnorePointer(
                              child: CustomPaint(
                                painter: _CircularCropOverlayPainter(),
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
            if (_errorText != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: SaicSpacing.md,
                  vertical: SaicSpacing.xs,
                ),
                child: Text(
                  _errorText!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.redAccent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                SaicSpacing.md,
                SaicSpacing.xs,
                SaicSpacing.md,
                SaicSpacing.md,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Pinch to zoom and drag to adjust',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: Colors.white70),
                  ),
                  const SizedBox(height: SaicSpacing.xs),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'Zoom out',
                        color: Colors.white,
                        onPressed: _saving ? null : () => _zoomBy(0.8),
                        icon: const Icon(Icons.zoom_out_rounded),
                      ),
                      const SizedBox(width: SaicSpacing.md),
                      IconButton(
                        tooltip: 'Reset crop',
                        color: Colors.white,
                        onPressed: _saving ? null : _resetTransform,
                        icon: const Icon(Icons.center_focus_strong_rounded),
                      ),
                      const SizedBox(width: SaicSpacing.md),
                      IconButton(
                        tooltip: 'Zoom in',
                        color: Colors.white,
                        onPressed: _saving ? null : () => _zoomBy(1.25),
                        icon: const Icon(Icons.zoom_in_rounded),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircularCropOverlayPainter extends CustomPainter {
  const _CircularCropOverlayPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2;

    final scrimPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(center: center, radius: radius));

    canvas.drawPath(
      scrimPath,
      Paint()..color = Colors.black.withValues(alpha: 0.56),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.92)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _CircularCropOverlayPainter oldDelegate) =>
      false;
}
