import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/core/network/api_provider.dart';
import 'package:salon_app/features/auth/data/auth_provider.dart';
import '../../core/fake_api.dart';

/// #6: auth akışları doğrudan `ApiClient()` kurmaz; istekler
/// `apiClientProvider` üzerinden geçer. Test bu yüzden sahte istemciyi
/// provider override'ı ile verir — istek sahte transport'a düşmezse
/// FakeApi kaydı boş kalır.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const storageChannel =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  late Map<String, String> storage;

  setUp(() {
    storage = {};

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

  ProviderContainer containerWith(FakeApi api) {
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(api.client())],
    );
    addTearDown(container.dispose);
    return container;
  }

  FakeApi apiWith(Map<String, Object?> responses) =>
      FakeApi(responses: responses);

  const sessionPayload = {
    'data': {
      'user': {'id': 'owner-1', 'fullName': 'Test Owner', 'role': 'SALON_OWNER'},
      'accessToken': 'access-1',
      'refreshToken': 'refresh-1',
    },
  };

  group('#6 auth çağrıları ortak istemciyi kullanır', () {
    test('login sahte istemciye gider ve oturumu açar', () async {
      final api = apiWith({'/auth/login': sessionPayload});
      final container = containerWith(api);

      await container.read(authProvider.notifier).login('owner@test.com', 'secret');

      expect(api.called('POST', '/auth/login'), isTrue);
      final state = container.read(authProvider);
      expect(state.hasError, isFalse);
      expect(state.value!.isLoggedIn, isTrue);
      expect(state.value!.salonOwnerId, 'owner-1');
      expect(storage['access_token'], 'access-1');
      expect(storage['refresh_token'], 'refresh-1');
    });

    test('register sahte istemciye gider ve oturumu açar', () async {
      final api = apiWith({'/auth/register': sessionPayload});
      final container = containerWith(api);

      await container.read(authProvider.notifier).register(
            fullName: 'Test Owner',
            email: 'owner@test.com',
            password: 'secret',
          );

      expect(api.called('POST', '/auth/register'), isTrue);
      final state = container.read(authProvider);
      expect(state.hasError, isFalse);
      expect(state.value!.isLoggedIn, isTrue);
      expect(storage['user_id'], 'owner-1');
    });

    test('şifre akışları ortak istemciyi kullanır', () async {
      final api = apiWith({
        '/auth/change-password': {'success': true},
        '/auth/forgot-password': {'success': true},
        '/auth/reset-password': {'success': true},
      });
      final container = containerWith(api);
      final auth = container.read(authProvider.notifier);

      await auth.changePassword('old-secret', 'new-secret');
      await auth.forgotPassword('owner@test.com');
      await auth.resetPassword('owner@test.com', 'reset-token', 'new-secret');

      expect(api.called('POST', '/auth/change-password'), isTrue);
      expect(api.called('POST', '/auth/forgot-password'), isTrue);
      expect(api.called('POST', '/auth/reset-password'), isTrue);
    });

    test('salon sahibi olmayan kullanıcı sınıflandırılmış hatayla reddedilir',
        () async {
      final api = apiWith({
        '/auth/login': {
          'data': {
            'user': {'id': 'u-1', 'fullName': 'Customer', 'role': 'CUSTOMER'},
            'accessToken': 'access-1',
            'refreshToken': 'refresh-1',
          },
        },
      });
      final container = containerWith(api);

      await container.read(authProvider.notifier).login('c@test.com', 'secret');

      expect(api.called('POST', '/auth/login'), isTrue);
      expect(container.read(authProvider).hasError, isTrue);
      expect(storage.containsKey('access_token'), isFalse);
    });
  });
}
