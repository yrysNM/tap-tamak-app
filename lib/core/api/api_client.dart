// Private fields are kept explicit for readability.
// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/env.dart';
import '../storage/token_storage.dart';
import 'api_exception.dart';

/// Auth endpoints where a 401 means bad credentials, never an expired session.
const _skipRefreshPaths = [
  '/auth/login',
  '/auth/register',
  '/auth/forgot-password',
  '/auth/refresh',
];

/// Thin wrapper over Dio that:
/// * adds the bearer token,
/// * refreshes the session once on 401 and retries the request,
/// * unwraps the backend's `{ data, message }` envelope,
/// * converts every failure into [ApiException].
class ApiClient {
  ApiClient({
    required TokenStorage tokens,
    String baseUrl = Env.apiBaseUrl,
    Dio? dio,
    Dio? refreshDio,
  }) : _refreshDio = refreshDio,
       _tokens = tokens,
       _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: baseUrl,
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 30),
               headers: {'Accept': 'application/json'},
             ),
           ) {
    _dio.interceptors.add(
      InterceptorsWrapper(onRequest: _onRequest, onError: _onError),
    );
  }

  final Dio _dio;
  final Dio? _refreshDio;
  final TokenStorage _tokens;

  String? _accessToken;
  String? _refreshToken;
  Completer<bool>? _refreshing;

  /// Called when the session can no longer be refreshed (user must log in).
  void Function()? onSessionExpired;

  /// Called after a successful refresh with the rotated tokens and raw user.
  void Function(Map<String, dynamic>? user)? onTokensRefreshed;

  Future<void> loadTokens() async {
    _accessToken = await _tokens.readAccessToken();
    _refreshToken = await _tokens.readRefreshToken();
  }

  bool get hasSession => _accessToken != null;

  Future<void> setTokens(String access, String refresh) async {
    _accessToken = access;
    _refreshToken = refresh;
    await _tokens.saveTokens(accessToken: access, refreshToken: refresh);
  }

  Future<void> clearTokens() async {
    _accessToken = null;
    _refreshToken = null;
    await _tokens.clear();
  }

  // ---------------------------------------------------------------- requests

  Future<T> get<T>(String path, {Map<String, dynamic>? query}) =>
      _send<T>(() => _dio.get(path, queryParameters: _clean(query)));

  Future<T> post<T>(String path, {Object? body, Map<String, dynamic>? query}) =>
      _send<T>(
        () => _dio.post(path, data: body, queryParameters: _clean(query)),
      );

  Future<T> patch<T>(String path, {Object? body}) =>
      _send<T>(() => _dio.patch(path, data: body));

  Future<T> put<T>(String path, {Object? body}) =>
      _send<T>(() => _dio.put(path, data: body));

  Future<T> delete<T>(String path, {Object? body}) =>
      _send<T>(() => _dio.delete(path, data: body));

  /// Multipart upload. [onProgress] receives a value between 0 and 1.
  Future<T> upload<T>(
    String path,
    FormData form, {
    String method = 'POST',
    void Function(double progress)? onProgress,
  }) => _send<T>(
    () => _dio.request(
      path,
      data: form,
      options: Options(method: method),
      onSendProgress: onProgress == null
          ? null
          : (sent, total) {
              if (total > 0) onProgress(sent / total);
            },
    ),
  );

  Future<T> _send<T>(Future<Response<dynamic>> Function() run) async {
    try {
      final res = await run();
      return unwrap(res.data) as T;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Backend wraps payloads as `{ data: ..., message?: ... }`.
  static Object? unwrap(Object? body) {
    if (body is Map && body.containsKey('data')) return body['data'];
    return body;
  }

  static Map<String, dynamic>? _clean(Map<String, dynamic>? q) {
    if (q == null) return null;
    return {
      for (final e in q.entries)
        if (e.value != null && e.value != '') e.key: e.value,
    };
  }

  // ------------------------------------------------------------ interceptors

  void _onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    // Lets the server refuse orders from versions that must be updated.
    options.headers['X-App-Platform'] = defaultTargetPlatform.name
        .toLowerCase();
    options.headers['X-App-Version'] = Env.appVersion;
    final token = _accessToken;
    if (token != null && !options.headers.containsKey('Authorization')) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  Future<void> _onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final req = err.requestOptions;
    final is401 = err.response?.statusCode == 401;
    final skip = _skipRefreshPaths.any((p) => req.path.startsWith(p));
    final alreadyRetried = req.extra['retried'] == true;

    if (!is401 || skip || alreadyRetried || _refreshToken == null) {
      if (is401 && !skip && _refreshToken == null && _accessToken != null) {
        onSessionExpired?.call();
      }
      return handler.next(err);
    }

    final ok = await _refreshOnce();
    if (!ok) {
      onSessionExpired?.call();
      return handler.next(err);
    }

    try {
      req.extra['retried'] = true;
      req.headers['Authorization'] = 'Bearer $_accessToken';
      final res = await _dio.fetch<dynamic>(req);
      handler.resolve(res);
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) onSessionExpired?.call();
      handler.next(e);
    }
  }

  /// Ensures concurrent 401s trigger only one refresh call.
  Future<bool> _refreshOnce() {
    final pending = _refreshing;
    if (pending != null) return pending.future;
    final c = Completer<bool>();
    _refreshing = c;
    () async {
      try {
        final refreshDio =
            _refreshDio ?? Dio(BaseOptions(baseUrl: _dio.options.baseUrl));
        final res = await refreshDio.post<dynamic>(
          '/auth/refresh',
          data: {'refreshToken': _refreshToken},
        );
        final data = unwrap(res.data) as Map<String, dynamic>;
        await setTokens(
          data['accessToken'] as String,
          data['refreshToken'] as String,
        );
        onTokensRefreshed?.call(data['user'] as Map<String, dynamic>?);
        c.complete(true);
      } catch (_) {
        c.complete(false);
      } finally {
        _refreshing = null;
      }
    }();
    return c.future;
  }
}
