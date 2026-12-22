import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taptamaq/core/api/api_client.dart';
import 'package:taptamaq/core/config/env.dart';
import 'package:taptamaq/core/providers.dart';
import 'package:taptamaq/features/update/app_update.dart';
import 'package:taptamaq/features/update/update_gate.dart';

import 'api_client_test.dart' show MemoryTokens;
import 'helpers.dart';

/// Answers `/app-version` with [body]; null means the server fails.
class _VersionAdapter implements HttpClientAdapter {
  _VersionAdapter(this.body);
  String? body;
  RequestOptions? last;

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<List<int>>? _,
    Future<void>? _,
  ) async {
    last = o;
    return ResponseBody.fromString(
      body ?? '{}',
      body == null ? 500 : 200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

String _limits(String? android) =>
    '{"data":{"android":{"minVersion":${android == null ? null : '"$android"'}},'
    '"ios":{"minVersion":null}}}';

void main() {
  Future<_VersionAdapter> open(WidgetTester t, String? body) async {
    final adapter = _VersionAdapter(body);
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = adapter;
    await pump(t, const UpdateGate(child: Text('app')), [
      apiClientProvider.overrideWithValue(
        ApiClient(tokens: MemoryTokens(), dio: dio),
      ),
    ]);
    return adapter;
  }

  test('Env.appVersion matches pubspec.yaml', () {
    final version = RegExp(
      r'^version: ([\d.]+)\+',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(Env.appVersion, version);
  });

  test('compares versions by number', () {
    expect(isOlderVersion('1.1.6', '1.1.7'), isTrue);
    expect(isOlderVersion('1.1.7', '1.1.7'), isFalse);
    expect(isOlderVersion('1.1.10', '1.1.7'), isFalse);
    expect(isOlderVersion('1.1.7', '1.2'), isTrue);
    expect(isOlderVersion('1.1.7', 'oops'), isFalse);
  });

  testWidgets('an old version sees only the update screen', (t) async {
    await open(t, _limits('99.0.0'));
    expect(find.byType(UpdateRequiredScreen), findsOneWidget);
    expect(find.text('Жаңарту'), findsOneWidget);
    expect(find.text('app'), findsNothing);
  });

  testWidgets('a current version opens and reports itself', (t) async {
    final adapter = await open(t, _limits(Env.appVersion));
    expect(find.text('app'), findsOneWidget);
    expect(adapter.last!.headers['X-App-Platform'], 'android');
    expect(adapter.last!.headers['X-App-Version'], Env.appVersion);
  });

  testWidgets('no limit or a failing server never blocks', (t) async {
    await open(t, _limits(null));
    expect(find.text('app'), findsOneWidget);
    await open(t, null);
    expect(find.text('app'), findsOneWidget);
  });

  testWidgets('a limit set while the app is open applies on return', (t) async {
    final adapter = await open(t, _limits(null));
    adapter.body = _limits('99.0.0');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(UpdateRequiredScreen), findsOneWidget);
  });
}
