import 'dart:convert';
import 'dart:io' show zlib;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Signature for saving exported ID card bytes (PDF or PNG) to the device.
typedef StudentIdCardPngSaver = Future<String?> Function(
  Uint8List bytes,
  String fileName,
);

/// Raw packed RGB image data ready to embed into a PDF Image XObject.
class CapturedRgbImage {
  const CapturedRgbImage({
    required this.width,
    required this.height,
    required this.rgbBytes,
  });

  final int width;
  final int height;
  final Uint8List rgbBytes;
}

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

/// Captures the widget inside [boundaryKey] as packed 24-bit RGB bytes
/// composited over white for lossless PDF embedding.
Future<CapturedRgbImage?> captureWidgetAsRgb(
  GlobalKey boundaryKey, {
  double pixelRatio = 2.0,
}) async {
  final renderObject = boundaryKey.currentContext?.findRenderObject();
  if (renderObject is! RenderRepaintBoundary) return null;
  final image = await renderObject.toImage(pixelRatio: pixelRatio);
  try {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (byteData == null) return null;
    final rgba = byteData.buffer.asUint8List();
    final pixelCount = image.width * image.height;
    final rgb = Uint8List(pixelCount * 3);
    for (var i = 0, j = 0; i < pixelCount * 4; i += 4, j += 3) {
      final a = rgba[i + 3];
      if (a == 255) {
        rgb[j] = rgba[i];
        rgb[j + 1] = rgba[i + 1];
        rgb[j + 2] = rgba[i + 2];
      } else if (a == 0) {
        rgb[j] = 255;
        rgb[j + 1] = 255;
        rgb[j + 2] = 255;
      } else {
        final inv = 255 - a;
        rgb[j] = ((rgba[i] * a + 255 * inv) ~/ 255);
        rgb[j + 1] = ((rgba[i + 1] * a + 255 * inv) ~/ 255);
        rgb[j + 2] = ((rgba[i + 2] * a + 255 * inv) ~/ 255);
      }
    }
    return CapturedRgbImage(
      width: image.width,
      height: image.height,
      rgbBytes: rgb,
    );
  } finally {
    image.dispose();
  }
}

/// Builds a print-ready A4 PDF 1.4 document containing both the Front and Back
/// sides of the Student ID Card (CR80 landscape aspect ratio, centered with
/// subtle cut-guide borders) with zero external PDF dependencies.
Uint8List buildTwoSidedIdCardPdf({
  required CapturedRgbImage front,
  required CapturedRgbImage back,
}) {
  // A4 portrait in points (72 pt = 1 inch)
  const pageW = 595.28;
  const pageH = 841.89;

  // CR80 landscape print size scaled cleanly for easy viewing & printing
  // (320 x 201 pt preserves 560:352 aspect ratio cleanly on A4)
  const cardW = 320.0;
  const cardH = 201.14;
  final cardX = (pageW - cardW) / 2;
  const frontY = pageH - 120.0 - cardH; // upper half
  const backY = frontY - 82.0 - cardH; // lower half

  final frontCompressed = Uint8List.fromList(zlib.encode(front.rgbBytes));
  final backCompressed = Uint8List.fromList(zlib.encode(back.rgbBytes));

  final content = StringBuffer()
    // Header title
    ..writeln(
      'BT /F2 13 Tf 0.06 0.14 0.28 rg 95 796 Td (SAIC INSTITUTE OF MANAGEMENT & TECHNOLOGY) Tj ET',
    )
    ..writeln(
      'BT /F1 9.5 Tf 0.35 0.42 0.52 rg 188 780 Td (Digital Student ID Card - Front & Back Print Sheet) Tj ET',
    )
    // Front label & image + cut border
    ..writeln(
      'BT /F2 10 Tf 0.06 0.14 0.28 rg ${cardX.toStringAsFixed(2)} ${(frontY + cardH + 10).toStringAsFixed(2)} Td (FRONT SIDE) Tj ET',
    )
    ..writeln(
      'q ${cardW.toStringAsFixed(2)} 0 0 ${cardH.toStringAsFixed(2)} ${cardX.toStringAsFixed(2)} ${frontY.toStringAsFixed(2)} cm /Im1 Do Q',
    )
    ..writeln(
      'q 0.78 0.82 0.88 RG 0.75 w [4 3] 0 d ${cardX.toStringAsFixed(2)} ${frontY.toStringAsFixed(2)} ${cardW.toStringAsFixed(2)} ${cardH.toStringAsFixed(2)} re S Q',
    )
    // Back label & image + cut border
    ..writeln(
      'BT /F2 10 Tf 0.06 0.14 0.28 rg ${cardX.toStringAsFixed(2)} ${(backY + cardH + 10).toStringAsFixed(2)} Td (BACK SIDE) Tj ET',
    )
    ..writeln(
      'q ${cardW.toStringAsFixed(2)} 0 0 ${cardH.toStringAsFixed(2)} ${cardX.toStringAsFixed(2)} ${backY.toStringAsFixed(2)} cm /Im2 Do Q',
    )
    ..writeln(
      'q 0.78 0.82 0.88 RG 0.75 w [4 3] 0 d ${cardX.toStringAsFixed(2)} ${backY.toStringAsFixed(2)} ${cardW.toStringAsFixed(2)} ${cardH.toStringAsFixed(2)} re S Q',
    )
    // Footer hint
    ..writeln(
      'BT /F1 8.5 Tf 0.42 0.48 0.56 rg 178 44 Td (Print at 100% scale and cut along the dashed guide lines.) Tj ET',
    );

  final contentBytes = ascii.encode(content.toString());

  final out = BytesBuilder(copy: false);
  final offsets = <int, int>{};

  void writeStr(String s) => out.add(ascii.encode(s));
  void beginObj(int id) {
    offsets[id] = out.length;
    writeStr('$id 0 obj\n');
  }

  writeStr('%PDF-1.4\n');
  out.add(const <int>[0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]);

  beginObj(1);
  writeStr('<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');

  beginObj(2);
  writeStr('<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n');

  beginObj(3);
  writeStr(
    '<< /Type /Page /Parent 2 0 R '
    '/MediaBox [0 0 ${pageW.toStringAsFixed(2)} ${pageH.toStringAsFixed(2)}] '
    '/Resources << /Font << /F1 5 0 R /F2 6 0 R >> /XObject << /Im1 7 0 R /Im2 8 0 R >> >> '
    '/Contents 4 0 R >>\nendobj\n',
  );

  beginObj(4);
  writeStr('<< /Length ${contentBytes.length} >>\nstream\n');
  out.add(contentBytes);
  writeStr('\nendstream\nendobj\n');

  beginObj(5);
  writeStr('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n');

  beginObj(6);
  writeStr(
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>\nendobj\n',
  );

  beginObj(7);
  writeStr(
    '<< /Type /XObject /Subtype /Image /Width ${front.width} /Height ${front.height} '
    '/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode '
    '/Length ${frontCompressed.length} >>\nstream\n',
  );
  out.add(frontCompressed);
  writeStr('\nendstream\nendobj\n');

  beginObj(8);
  writeStr(
    '<< /Type /XObject /Subtype /Image /Width ${back.width} /Height ${back.height} '
    '/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode '
    '/Length ${backCompressed.length} >>\nstream\n',
  );
  out.add(backCompressed);
  writeStr('\nendstream\nendobj\n');

  final xrefOffset = out.length;
  const count = 9;
  writeStr('xref\n0 $count\n0000000000 65535 f \n');
  for (var i = 1; i < count; i++) {
    final off = offsets[i] ?? 0;
    writeStr('${off.toString().padLeft(10, '0')} 00000 n \n');
  }
  writeStr(
    'trailer\n<< /Size $count /Root 1 0 R >>\nstartxref\n$xrefOffset\n%%EOF\n',
  );
  return out.toBytes();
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

/// Default platform saver for the 2-sided print-ready PDF.
Future<String?> saveStudentIdCardPdfWithFilePicker(
  Uint8List bytes,
  String fileName,
) async {
  final savedUri = await FilePicker.saveFile(
    dialogTitle: 'Save Digital Student ID Card (PDF)',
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
  final safeId = idNumber.trim().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
  final base = safeId.isEmpty ? 'student' : safeId;
  final side = isBackSide ? 'back' : 'front';
  return 'SAIC-ID-$base-$side.png';
}

/// Builds a filesystem-safe PDF filename for the 2-sided student ID card export.
String buildStudentIdCardPdfFileName({required String idNumber}) {
  final safeId = idNumber.trim().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
  final base = safeId.isEmpty ? 'student' : safeId;
  return 'SAIC-ID-$base-front-back.pdf';
}
