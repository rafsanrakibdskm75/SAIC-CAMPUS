import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Allowed document/image extensions matching backend `FileValidationService`
/// for `study_resource` and `assignment_submission`.
const List<String> allowedAcademicDocumentExtensions = <String>[
  'pdf',
  'jpg',
  'jpeg',
  'png',
  'webp',
  'docx',
  'pptx',
  'xlsx',
];

/// Maximum allowed upload size (25 MB), matching backend `DEFAULT_LIMITS`.
const int maxAcademicDocumentBytes = 25 * 1024 * 1024;

class PickedAcademicDocument {
  const PickedAcademicDocument({required this.bytes, required this.filename});

  final Uint8List bytes;
  final String filename;
}

class AcademicDocumentPickerException implements Exception {
  const AcademicDocumentPickerException(this.message);
  final String message;

  @override
  String toString() => message;
}

PickedAcademicDocument validateAcademicDocumentFile({
  required String filename,
  required Uint8List bytes,
}) {
  final trimmedName = filename.trim();
  if (trimmedName.isEmpty || bytes.isEmpty) {
    throw const AcademicDocumentPickerException(
      'Selected file is empty or unreadable.',
    );
  }

  final dotIndex = trimmedName.lastIndexOf('.');
  final ext = dotIndex >= 0
      ? trimmedName.substring(dotIndex + 1).toLowerCase()
      : '';
  if (!allowedAcademicDocumentExtensions.contains(ext)) {
    throw const AcademicDocumentPickerException(
      'Unsupported file format. Allowed: PDF, JPG, PNG, WebP, DOCX, PPTX, XLSX.',
    );
  }

  if (bytes.length > maxAcademicDocumentBytes) {
    throw const AcademicDocumentPickerException(
      'File exceeds the 25 MB upload limit.',
    );
  }

  return PickedAcademicDocument(bytes: bytes, filename: trimmedName);
}

typedef AcademicDocumentPickerFn = Future<PickedAcademicDocument?> Function();

Future<PickedAcademicDocument?> pickAcademicDocumentFromDevice() async {
  List<PlatformFile> files;
  try {
    files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedAcademicDocumentExtensions,
    );
  } catch (_) {
    throw const AcademicDocumentPickerException(
      'Unable to open file picker. Check storage permissions and try again.',
    );
  }

  if (files.isEmpty) {
    return null;
  }

  final file = files.first;
  final knownLength = file.lengthSync() ?? await file.length();
  if (knownLength != null && knownLength > maxAcademicDocumentBytes) {
    throw const AcademicDocumentPickerException(
      'File exceeds the 25 MB upload limit.',
    );
  }

  final bytes = await file.readAsBytes();
  return validateAcademicDocumentFile(filename: file.name, bytes: bytes);
}
