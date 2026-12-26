import 'package:dio/dio.dart';

import '../../features/academic_modules/presentation/document_file_picker.dart';
import '../../features/authentication/data/auth_repository.dart';

/// Single source of truth for converting Dio / runtime errors into concise,
/// human-readable messages across all Flutter screens.
abstract final class SaicApiError {
  static String message(
    Object error, {
    String fallback = 'Something went wrong. Please try again.',
  }) {
    if (error is AuthFailure) {
      final msg = error.message.trim();
      if (msg.isNotEmpty) return msg;
    }
    if (error is AcademicDocumentPickerException) {
      final msg = error.message.trim();
      if (msg.isNotEmpty) return msg;
    }
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final err = data['error'];
        if (err is Map && err['message'] is String) {
          final msg = (err['message'] as String).trim();
          if (msg.isNotEmpty) return msg;
        }
        if (data['message'] is String) {
          final msg = (data['message'] as String).trim();
          if (msg.isNotEmpty) return msg;
        }
      }
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.connectionError) {
        return 'Unable to reach the campus server. Check your internet connection.';
      }
    }
    if (error is StateError) {
      final msg = error.message.trim();
      if (msg.isNotEmpty) return msg;
    }
    return fallback;
  }
}
