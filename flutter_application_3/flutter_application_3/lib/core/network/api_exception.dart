import '../i18n/tr.dart';
import 'package:dio/dio.dart';

/// A failed API call, carrying the server's ProblemDetails (title / detail / code / field errors).
class ApiException implements Exception {
  ApiException({required this.message, this.statusCode, this.code, this.fieldErrors = const {}});

  final String message;
  final int? statusCode;
  final String? code;
  final Map<String, List<String>> fieldErrors;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;
  bool get isNetwork => statusCode == null;

  /// First error for a form field (server keys are case-insensitive, e.g. "Email" or "email").
  String? fieldError(String field) {
    for (final e in fieldErrors.entries) {
      if (e.key.toLowerCase() == field.toLowerCase() && e.value.isNotEmpty) return e.value.first;
    }
    return null;
  }

  factory ApiException.fromDio(DioException e) {
    final response = e.response;
    if (response == null) {
      final timedOut = e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout;
      return ApiException(
        message: timedOut
            ? tr('The server took too long to respond. Check your connection and try again.')
            : tr('Cannot reach the server. Check your connection and try again.'),
      );
    }
    final status = response.statusCode;
    final data = response.data;
    String? title;
    String? detail;
    String? code;
    final fields = <String, List<String>>{};
    if (data is Map) {
      title = data['title'] as String?;
      detail = data['detail'] as String?;
      code = data['code'] as String?;
      final errors = data['errors'];
      if (errors is Map) {
        errors.forEach((k, v) {
          if (v is List) fields[k.toString()] = v.map((x) => x.toString()).toList();
        });
      }
    }
    final fallback = switch (status) {
      400 => tr('Some of the information is not valid. Review the highlighted fields.'),
      401 => tr('Your session has ended. Sign in again.'),
      403 => tr('You do not have permission to do this.'),
      404 => tr('This item was not found or is no longer available.'),
      409 => tr('This action conflicts with the current state. Refresh and try again.'),
      413 => tr('The file is too large.'),
      429 => tr('Too many requests. Wait a moment and try again.'),
      _ => tr('Something went wrong on the server. Try again later.'),
    };
    var message = detail ?? (fields.isNotEmpty ? fields.values.first.first : null) ?? title ?? fallback;
    if (status == 400 && detail == null && fields.isEmpty && title != null) message = title;
    return ApiException(message: message, statusCode: status, code: code, fieldErrors: fields);
  }

  @override
  String toString() => message;
}

String errorMessage(Object error) => error is ApiException
    ? error.message
    : error is DioException
        ? ApiException.fromDio(error).message
        : tr('Something unexpected happened. Try again.');
