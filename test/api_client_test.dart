import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taptamaq/core/api/api_client.dart';
import 'package:taptamaq/core/api/api_exception.dart';
import 'package:taptamaq/core/storage/token_storage.dart';

class MemoryTokens implements TokenStorage {
  final map = <String, String>{};
  @override
  Future<String?> readAccessToken() async => map['a'];
  @override
  Future<String?> readRefreshToken() async => map['r'];
  @override
  Future<String?> readUserJson() async => map['u'];
  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    map['a'] = accessToken;
    map['r'] = refreshToken;
  }

  @override
  Future<void> saveUserJson(String json) async => map['u'] = json;
  @override
  Future<void> clear() async => map.clear();
}

/// Fake server: /me needs "Bearer new", /auth/refresh rotates tokens.
class FakeAdapter implements HttpClientAdapter {
  int refreshCalls = 0;
  bool refreshFails = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<List<int>>? body,
    Future<void>? cancel,
  ) async {
    ResponseBody json200(Object data) => ResponseBody.fromString(
      jsonEncode({'data': data}),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
    ResponseBody err(int code, String msg) => ResponseBody.fromString(
      jsonEncode({'statusCode': code, 'message': msg}),
      code,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

    if (o.path == '/auth/refresh') {
      refreshCalls++;
      if (refreshFails) return err(401, 'bad refresh');
      return json200({
        'accessToken': 'new',
        'refreshToken': 'r2',
        'user': {'id': '1', 'firstName': 'A', 'role': 'USER'},
      });
    }
    if (o.path == '/me') {
      return o.headers['Authorization'] == 'Bearer new'
          ? json200({'ok': true})
          : err(401, 'expired');
    }
    if (o.path == '/bad') return err(400, 'Phone must be a valid phone number');
    return err(404, 'nope');
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late MemoryTokens tokens;
  late FakeAdapter adapter;
  late ApiClient api;

  setUp(() async {
    tokens = MemoryTokens();
    adapter = FakeAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = adapter;
    api = ApiClient(tokens: tokens, dio: dio);
    await api.setTokens('old', 'r1');
  });

  test('unwraps data envelope and refreshes once on parallel 401s', () async {
    // Refresh uses its own Dio, so point it at the fake adapter too.
    api = ApiClientForTest(tokens, adapter);
    await api.setTokens('old', 'r1');
    final results = await Future.wait([
      api.get<Map<String, dynamic>>('/me'),
      api.get<Map<String, dynamic>>('/me'),
    ]);
    expect(results.every((r) => r['ok'] == true), isTrue);
    expect(adapter.refreshCalls, 1);
    expect(tokens.map['a'], 'new');
    expect(tokens.map['r'], 'r2');
  });

  test('expired session calls onSessionExpired', () async {
    api = ApiClientForTest(tokens, adapter..refreshFails = true);
    await api.setTokens('old', 'r1');
    var expired = false;
    api.onSessionExpired = () => expired = true;
    await expectLater(api.get<Object?>('/me'), throwsA(isA<ApiException>()));
    expect(expired, isTrue);
  });

  test('backend message is surfaced', () async {
    try {
      await api.get<Object?>('/bad');
      fail('should throw');
    } on ApiException catch (e) {
      expect(e.statusCode, 400);
      expect(e.message, 'Phone must be a valid phone number');
    }
  });
}

class ApiClientForTest extends ApiClient {
  ApiClientForTest(TokenStorage tokens, FakeAdapter adapter)
    : super(
        tokens: tokens,
        dio: Dio(BaseOptions(baseUrl: 'http://test'))
          ..httpClientAdapter = adapter,
        refreshDio: Dio(BaseOptions(baseUrl: 'http://test'))
          ..httpClientAdapter = adapter,
      );
}
