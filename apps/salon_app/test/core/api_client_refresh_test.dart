import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/core/network/api_client.dart';

/// Sahte transport: her path için sırayla tüketilen yanıt listesi döner,
/// listenin son elemanı tekrar eder. Yapılan çağrılar kaydedilir.
class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this.script);

  final Map<String, List<_Reply>> script;
  final Map<String, int> _served = {};
  final List<String> calls = [];

  int count(String path) => calls.where((call) => call == path).length;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options.path);

    final replies = script[options.path];
    if (replies == null || replies.isEmpty) {
      return ResponseBody.fromString(
        jsonEncode({'success': false}),
        404,
        headers: _jsonHeaders,
      );
    }

    final served = _served[options.path] ?? 0;
    _served[options.path] = served + 1;
    final reply = replies[served < replies.length ? served : replies.length - 1];

    return ResponseBody.fromString(
      jsonEncode(reply.body),
      reply.status,
      headers: _jsonHeaders,
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Reply {
  const _Reply(this.status, this.body);

  final int status;
  final Object? body;
}

const _jsonHeaders = {
  Headers.contentTypeHeader: ['application/json'],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const storageChannel =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  late Map<String, String> storage;

  setUp(() {
    storage = {
      'access_token': 'stale-access',
      'refresh_token': 'refresh-1',
      'user_id': 'owner-1',
      'user_name': 'Test Owner',
      'app_locale': 'en',
      'app_theme': 'dark',
    };

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(storageChannel, (call) async {
      final args = call.arguments is Map ? call.arguments as Map : const {};
      final key = args['key']?.toString();
      switch (call.method) {
        case 'read':
          return storage[key];
        case 'containsKey':
          return storage.containsKey(key);
        case 'write':
          storage[key!] = args['value']?.toString() ?? '';
          return null;
        case 'delete':
          storage.remove(key);
          return null;
        case 'deleteAll':
          storage.clear();
          return null;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(storageChannel, null);
  });

  /// Gerçek interceptor + sahte transport: üretimdeki yenileme akışı koşar.
  Dio clientWith(_ScriptedAdapter adapter) {
    final dio = Dio(BaseOptions(baseUrl: 'http://api.test/api/v1'));
    dio.httpClientAdapter = adapter;
    return ApiClient(dio: dio, attachAuthInterceptor: true).dio;
  }

  group('#7 token yenileme tekrar denemesi', () {
    const endpoint = '/salons/owner/my-salons';

    test('yenilenen istek yeniden 401 dönerse en fazla bir kez tekrar denenir',
        () async {
      final adapter = _ScriptedAdapter({
        endpoint: const [_Reply(401, {'success': false})],
        AuthInterceptor.refreshPath: const [
          _Reply(200, {
            'data': {'accessToken': 'fresh-access', 'refreshToken': 'refresh-2'}
          })
        ],
      });
      final dio = clientWith(adapter);

      await expectLater(
        dio.get<dynamic>(endpoint),
        throwsA(isA<DioException>()
            .having((e) => e.response?.statusCode, 'statusCode', 401)),
      );

      expect(adapter.count(endpoint), 2,
          reason: 'ilk istek + yenileme sonrası tek tekrar');
      expect(adapter.count(AuthInterceptor.refreshPath), 1,
          reason: 'yenileme yalnız bir kez denenir');
      expect(storage['access_token'], 'fresh-access');
      expect(storage['refresh_token'], 'refresh-2');
      expect(storage.containsKey('user_id'), isTrue,
          reason: 'yenileme başarılı olduğu için oturum silinmez');
    });

    test('yenileme başarılıysa istek bir kez tekrar edilir ve yanıt döner',
        () async {
      final adapter = _ScriptedAdapter({
        endpoint: const [
          _Reply(401, {'success': false}),
          _Reply(200, {
            'data': [
              {'id': 'salon-1'}
            ]
          }),
        ],
        AuthInterceptor.refreshPath: const [
          _Reply(200, {
            'data': {'accessToken': 'fresh-access', 'refreshToken': 'refresh-2'}
          })
        ],
      });
      final dio = clientWith(adapter);

      final response = await dio.get<dynamic>(endpoint);

      expect(response.statusCode, 200);
      expect(adapter.count(endpoint), 2);
      expect(adapter.count(AuthInterceptor.refreshPath), 1);
    });

    test('yenileme başarısızsa oturum temizlenir, tercihler korunur, hata iletilir',
        () async {
      final adapter = _ScriptedAdapter({
        endpoint: const [_Reply(401, {'success': false})],
        AuthInterceptor.refreshPath: const [_Reply(401, {'success': false})],
      });
      final dio = clientWith(adapter);

      await expectLater(
        dio.get<dynamic>(endpoint),
        throwsA(isA<DioException>()
            .having((e) => e.response?.statusCode, 'statusCode', 401)),
      );

      expect(adapter.count(AuthInterceptor.refreshPath), 1,
          reason: 'yenileme ucunun 401 yanıtı ikinci bir yenileme başlatmaz');
      expect(storage.containsKey('access_token'), isFalse);
      expect(storage.containsKey('refresh_token'), isFalse);
      expect(storage.containsKey('user_id'), isFalse);
      expect(storage.containsKey('user_name'), isFalse);
      expect(storage['app_locale'], 'en');
      expect(storage['app_theme'], 'dark');
    });

    test('refresh token yoksa yenileme denenmez, hata üst katmana iletilir',
        () async {
      storage.remove('refresh_token');

      final adapter = _ScriptedAdapter({
        endpoint: const [_Reply(401, {'success': false})],
      });
      final dio = clientWith(adapter);

      await expectLater(
        dio.get<dynamic>(endpoint),
        throwsA(isA<DioException>()
            .having((e) => e.response?.statusCode, 'statusCode', 401)),
      );

      expect(adapter.count(AuthInterceptor.refreshPath), 0);
      expect(adapter.count(endpoint), 1);
    });
  });
}
