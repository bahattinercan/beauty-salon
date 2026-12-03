import 'package:dio/dio.dart';
import '../error/failures.dart';

const String _fallbackServerMessage = 'Sunucu hatası';

/// #32 — Dio's own `message` for a 4xx is a generic "this exception was thrown
/// because ..." paragraph, so a refused action (400/403) reaches the UI without
/// the API's explanation. This returns the API's own body message instead.
///
/// Handles the `{ success: false, message: "..." }` envelope used by the API and
/// a raw string body; anything else yields `null`.
String? apiMessageOf(Object? data) {
  if (data is Map) {
    final message = data['message'] ?? data['error'];
    if (message is String && message.trim().isNotEmpty) return message.trim();
  }
  if (data is String && data.trim().isNotEmpty) return data.trim();
  return null;
}

/// Maps a [DioException] onto the app's [Failure] types, keeping the API's
/// message when the server explained why the request was rejected.
Failure failureFromDio(DioException error) {
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
    case DioExceptionType.connectionError:
    case DioExceptionType.badCertificate:
      return const NetworkFailure();
    case DioExceptionType.cancel:
      return const ServerFailure('İstek iptal edildi');
    case DioExceptionType.badResponse:
    case DioExceptionType.unknown:
      break;
  }

  final message = apiMessageOf(error.response?.data);
  if (error.response?.statusCode == 401) {
    return message == null
        ? const UnauthorizedFailure()
        : UnauthorizedFailure(message);
  }
  return ServerFailure(message ?? _fallbackServerMessage);
}
