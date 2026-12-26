import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Signature for saving exported PNG bytes to the device.
typedef StudentIdCardPngSaver = Future<String?> Function(
  Uint8List bytes,
  String fileName,
);

/// Captures the widget inside [boundaryKey] as high-resolution PNG bytes.
Future<Uint8List?> captureWidgetAsPng(
  GlobalKey boundaryKey, {
  double pixelRatio = 3.0,
}) async {
  final renderObject = boundaryKey.currentContext?.findRenderObject();
  if (renderObject is! RenderRepaintBoundary) return null;
  final image = await renderObject.toImage(pixelRatio: pixelRatio);
  try {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// Default platform saver using `file_picker` (supports Android SAF, iOS Files,
/// and desktop Save dialogs).
Future<String?> saveStudentIdCardPngWithFilePicker(
  Uint8List bytes,
  String fileName,
) async {
  final savedUri = await FilePicker.saveFile(
    dialogTitle: 'Save Digital Student ID Card',
    fileName: fileName,
    bytes: bytes,
  );
  return savedUri?.toString();
}

/// Builds a filesystem-safe PNG filename for the student ID card export.
String buildStudentIdCardPngFileName({
  required String idNumber,
  required bool isBackSide,
}) {
  final safeId = idNumber
      .trim()
      .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
  final base = safeId.isEmpty ? 'student' : safeId;
  final side = isBackSide ? 'back' : 'front';
  return 'SAIC-ID-$base-$side.png';
}
