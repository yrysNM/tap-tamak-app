import 'package:dio/dio.dart';

/// Error surfaced to the UI. [message] is already human readable:
/// either the backend's message or a localized fallback key (`l_...`).
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode = 0, this.data});

  final String message;
  final int statusCode;
  final Object? data;

  bool get isNetwork => statusCode == 0;
  bool get isUnauthorized => statusCode == 401;

  static const _statusKeys = <int, String>{
    400: 'l_Bad_request',
    401: 'l_Unauthorized',
    403: 'l_Forbidden',
    404: 'l_Not_found',
    408: 'l_Timeout',
    409: 'l_Conflict',
    422: 'l_Unprocessable',
    429: 'l_Too_many_requests',
  };

  factory ApiException.fromDio(DioException e) {
    final status = e.response?.statusCode ?? 0;
    final data = e.response?.data;
    String? message;
    if (data is Map) {
      final m = data['message'];
      if (m is List) {
        message = m.join(', ');
      } else if (m is String && m.isNotEmpty) {
        message = m;
      }
    }
    if (message == null) {
      if (status == 0) {
        message = 'l_Network_error';
      } else if (status >= 500) {
        message = 'l_Server_error';
      } else {
        message = _statusKeys[status] ?? 'l_Request_failed';
      }
    }
    return ApiException(message, statusCode: status, data: data);
  }

  @override
  String toString() => 'ApiException($statusCode): $message';
}
