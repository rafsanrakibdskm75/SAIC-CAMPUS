import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Allowed College ID image extensions matching backend `IMAGE_MIME_TYPES`
/// (`image/jpeg`, `image/png`, `image/webp`).
const List<String> allowedCollegeIdExtensions = <String>[
  'jpg',
  'jpeg',
  'png',
  'webp',
];

/// Maximum allowed College ID image size (5 MB), matching backend
/// `STORAGE_MAX_COLLEGE_ID_BYTES` default.
const int maxCollegeIdBytes = 5 * 1024 * 1024;

class PickedCollegeIdFile {
  const PickedCollegeIdFile({required this.bytes, required this.filename});

  final Uint8List bytes;
  final String filename;
}

class CollegeIdPickerException implements Exception {
  const CollegeIdPickerException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Validates a selected College ID file against allowed image formats and the
/// 5 MB client-side limit before upload. Backend magic-byte and size checks
/// remain authoritative.
PickedCollegeIdFile validateCollegeIdFile({
  required String filename,
  required Uint8List bytes,
}) {
  final trimmedName = filename.trim();
  if (trimmedName.isEmpty || bytes.isEmpty) {
    throw const CollegeIdPickerException(
      'Selected College ID file is empty or unreadable.',
    );
  }

  final dotIndex = trimmedName.lastIndexOf('.');
  final ext = dotIndex >= 0
      ? trimmedName.substring(dotIndex + 1).toLowerCase()
      : '';
  if (!allowedCollegeIdExtensions.contains(ext)) {
    throw const CollegeIdPickerException(
      'Unsupported file format. Please choose a JPG, PNG, or WebP image.',
    );
  }

  if (bytes.length > maxCollegeIdBytes) {
    throw const CollegeIdPickerException(
      'Image exceeds the 5 MB upload limit. Please select a smaller image.',
    );
  }

  return PickedCollegeIdFile(bytes: bytes, filename: trimmedName);
}

typedef CollegeIdPickerFn = Future<PickedCollegeIdFile?> Function();

Future<PickedCollegeIdFile?> pickCollegeIdFromDevice() async {
  List<PlatformFile> files;
  try {
    files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedCollegeIdExtensions,
    );
  } catch (_) {
    throw const CollegeIdPickerException(
      'Unable to open file picker. Check storage/photo permissions and try again.',
    );
  }

  if (files.isEmpty) {
    return null;
  }

  final file = files.first;
  final knownLength = file.lengthSync() ?? await file.length();
  if (knownLength != null && knownLength > maxCollegeIdBytes) {
    throw const CollegeIdPickerException(
      'Image exceeds the 5 MB upload limit. Please select a smaller image.',
    );
  }

  final Uint8List bytes;
  try {
    bytes = await file.readAsBytes();
  } catch (_) {
    throw const CollegeIdPickerException(
      'Unable to read the selected image file.',
    );
  }

  return validateCollegeIdFile(filename: file.name, bytes: bytes);
}
