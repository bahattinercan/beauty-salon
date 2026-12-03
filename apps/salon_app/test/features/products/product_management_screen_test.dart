import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/core/network/api_client.dart';
import 'package:salon_app/core/network/api_provider.dart';
import 'package:salon_app/core/storage/salon_selection_store.dart';
import 'package:salon_app/core/widgets/state_view.dart';
import 'package:salon_app/features/auth/data/auth_provider.dart';
import 'package:salon_app/features/products/presentation/screens/product_management_screen.dart';

import '../../core/fake_api.dart';

/// Records requests and serves a mutable product list, so a test can prove the
/// screen re-fetches after a write instead of keeping client-only state.
class _FakeProductApi {
  _FakeProductApi(this.products);

  List<Map<String, Object?>> products;
  int listStatus = 200;
  final List<String> requests = [];

  bool called(String method, String path) => requests.contains('$method $path');

  int calls(String method, String path) =>
      requests.where((r) => r == '$method $path').length;

  ApiClient client() {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3000/api/v1'));
    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        final request = '${options.method} ${options.path}';
        requests.add(request);

        if (options.path == '/salons/owner/my-salons') {
          return handler.resolve(_ok(options, salonResponses));
        }

        if (options.path == '/salons/salon-1/products' && options.method == 'GET') {
          if (listStatus >= 400) {
            return handler.reject(DioException(
              requestOptions: options,
              response: Response(
                requestOptions: options,
                statusCode: listStatus,
                data: {'success': false, 'message': 'Test hatası'},
              ),
            ));
          }
          return handler.resolve(_ok(options, {'data': products}));
        }

        if (options.path == '/salons/salon-1/products' && options.method == 'POST') {
          final body = Map<String, dynamic>.from(options.data as Map);
          final created = <String, Object?>{'id': 'p-new', 'isActive': true, ...body};
          products = [created, ...products];
          return handler.resolve(_ok(options, {'data': created}, 201));
        }

        final byId = RegExp(r'^/products/(.+)$').firstMatch(options.path);
        if (byId != null && options.method == 'PATCH') {
          final id = byId.group(1)!;
          final body = Map<String, dynamic>.from(options.data as Map);
          products = [
            for (final p in products) p['id'] == id ? {...p, ...body} : p,
          ];
          return handler.resolve(_ok(options, {'data': {...body, 'id': id}}));
        }

        if (byId != null && options.method == 'DELETE') {
          products = products.where((p) => p['id'] != byId.group(1)).toList();
          return handler.resolve(_ok(options, {'data': {'message': 'Ürün devre dışı bırakıldı'}}));
        }

        return handler.reject(DioException(
          requestOptions: options,
          message: 'unexpected request: $request',
        ));
      },
    ));
    return ApiClient(dio: dio);
  }

  Response<Object?> _ok(RequestOptions options, Map<String, Object?> data, [int status = 200]) =>
      Response<Object?>(
        requestOptions: options,
        statusCode: status,
        data: {'success': true, ...data},
      );
}

Map<String, Object?> _product({
  required String id,
  required String name,
  Object? price = 150,
  Object? stock = 5,
  String? category,
  String? description,
}) =>
    {
      'id': id,
      'name': name,
      'price': price,
      'stockQuantity': stock,
      'category': category,
      'description': description,
      'isActive': true,
    };

/// In-memory stand-in for the selected-salon store (no platform channel in tests).
class _MemorySalonSelectionStore implements SalonSelectionStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String salonId) async => value = salonId;

  @override
  Future<void> clear() async => value = null;
}

Widget _harness(_FakeProductApi api, {String lang = 'tr'}) => ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(api.client()),
        authProvider.overrideWith(() => FakeAuthNotifier()),
        // The selected-salon store uses a platform channel; stand in memory here.
        salonSelectionStoreProvider.overrideWithValue(_MemorySalonSelectionStore()),
      ],
      child: MaterialApp(
        locale: Locale(lang),
        supportedLocales: const [Locale('tr'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const ProductManagementScreen(),
      ),
    );

/// The loading state animates forever, so `pumpAndSettle` would time out;
/// fixed pumps drain the salon + product futures instead.
Future<void> _settle(WidgetTester tester, [int rounds = 8]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('ProductManagementScreen listesi', () {
    testWidgets('ürünleri fiyat ve stok bilgisiyle çizer', (tester) async {
      final api = _FakeProductApi([
        _product(id: 'p1', name: 'Şampuan', price: 120, stock: 8, category: 'Bakım'),
        _product(id: 'p2', name: 'Saç Boyası', price: '250.00', stock: 3),
      ]);

      await tester.pumpWidget(_harness(api));
      await _settle(tester);

      expect(find.text('Şampuan'), findsOneWidget);
      expect(find.text('Saç Boyası'), findsOneWidget);
      expect(find.text('120 ₺'), findsOneWidget);
      // DECIMAL arrives as a string on Postgres fixtures.
      expect(find.text('250 ₺'), findsOneWidget);
      expect(find.text('Stok: 8'), findsOneWidget);
      expect(find.text('Bakım'), findsOneWidget);
      expect(api.called('GET', '/salons/salon-1/products'), isTrue);
    });

    testWidgets('boş liste boş durumu çizer', (tester) async {
      final api = _FakeProductApi([]);

      await tester.pumpWidget(_harness(api));
      await _settle(tester);

      expect(find.text('Henüz ürün eklenmemiş'), findsOneWidget);
      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.byKey(ProductScreenKeys.addButton), findsOneWidget);
    });

    testWidgets('hata durumu hatayı çizer ve tekrar dene listeyi getirir', (tester) async {
      final api = _FakeProductApi([_product(id: 'p1', name: 'Şampuan')])..listStatus = 500;

      await tester.pumpWidget(_harness(api));
      await _settle(tester);

      expect(find.byType(ErrorState), findsOneWidget);
      expect(find.text('Bir şeyler ters gitti'), findsOneWidget);

      api.listStatus = 200;
      await tester.tap(find.text('Tekrar dene'));
      await _settle(tester);

      expect(find.text('Şampuan'), findsOneWidget);
      expect(find.byType(ErrorState), findsNothing);
    });

    testWidgets('İngilizce dilde Türkçe metin basmaz', (tester) async {
      final api = _FakeProductApi([]);

      await tester.pumpWidget(_harness(api, lang: 'en'));
      await _settle(tester);

      expect(find.text('Product Management'), findsOneWidget);
      expect(find.text('No products yet'), findsOneWidget);
      expect(find.text('Ürün Yönetimi'), findsNothing);
    });
  });

  group('ProductManagementScreen yazma işlemleri', () {
    testWidgets('yeni ürün oluşturur ve listeyi API verisiyle yeniler', (tester) async {
      final api = _FakeProductApi([_product(id: 'p1', name: 'Şampuan')]);

      await tester.pumpWidget(_harness(api));
      await _settle(tester);

      await tester.tap(find.byKey(ProductScreenKeys.addButton));
      await _settle(tester);

      await tester.enterText(find.byKey(ProductScreenKeys.nameField), 'Yeni Maske');
      await tester.enterText(find.byKey(ProductScreenKeys.priceField), '90,50');
      await tester.enterText(find.byKey(ProductScreenKeys.stockField), '4');
      await tester.enterText(find.byKey(ProductScreenKeys.categoryField), 'Bakım');

      await tester.tap(find.byKey(ProductScreenKeys.saveButton));
      await _settle(tester);

      expect(api.called('POST', '/salons/salon-1/products'), isTrue);
      expect(api.calls('GET', '/salons/salon-1/products'), greaterThanOrEqualTo(2));
      expect(find.text('Yeni Maske'), findsOneWidget);
      // Comma decimal separator is normalised before it reaches the API.
      expect(api.products.first['price'], 90.5);
      expect(api.products.first['stockQuantity'], 4);
    });

    testWidgets('geçersiz form API isteği atmaz', (tester) async {
      final api = _FakeProductApi([_product(id: 'p1', name: 'Şampuan')]);

      await tester.pumpWidget(_harness(api));
      await _settle(tester);

      await tester.tap(find.byKey(ProductScreenKeys.addButton));
      await _settle(tester);

      await tester.tap(find.byKey(ProductScreenKeys.saveButton));
      await _settle(tester);

      expect(find.text('Ad zorunlu'), findsOneWidget);
      expect(find.text('Fiyat zorunlu'), findsOneWidget);
      expect(api.called('POST', '/salons/salon-1/products'), isFalse);
    });

    testWidgets('mevcut ürünü düzenler ve listeyi yeniler', (tester) async {
      final api = _FakeProductApi([_product(id: 'p1', name: 'Şampuan', price: 120)]);

      await tester.pumpWidget(_harness(api));
      await _settle(tester);

      await tester.tap(find.byKey(ProductScreenKeys.menu('p1')));
      await _settle(tester);
      await tester.tap(find.byKey(ProductScreenKeys.editAction('p1')));
      await _settle(tester);

      await tester.enterText(find.byKey(ProductScreenKeys.nameField), 'Şampuan 500ml');
      await tester.tap(find.byKey(ProductScreenKeys.saveButton));
      await _settle(tester);

      expect(api.called('PATCH', '/products/p1'), isTrue);
      expect(find.text('Şampuan 500ml'), findsOneWidget);
      expect(find.text('Şampuan'), findsNothing);
      expect(api.products.single['name'], 'Şampuan 500ml');
    });

    testWidgets('ürünü pasife alır ve listeden kaldırır', (tester) async {
      final api = _FakeProductApi([
        _product(id: 'p1', name: 'Şampuan'),
        _product(id: 'p2', name: 'Saç Boyası'),
      ]);

      await tester.pumpWidget(_harness(api));
      await _settle(tester);

      await tester.tap(find.byKey(ProductScreenKeys.menu('p1')));
      await _settle(tester);
      await tester.tap(find.byKey(ProductScreenKeys.deactivateAction('p1')));
      await _settle(tester);

      expect(find.text('"Şampuan" pasife alınacak ve listeden kalkacak. Devam edilsin mi?'),
          findsOneWidget);

      await tester.tap(find.byKey(ProductScreenKeys.confirmDeactivate));
      await _settle(tester);

      expect(api.called('DELETE', '/products/p1'), isTrue);
      expect(find.text('Şampuan'), findsNothing);
      expect(find.text('Saç Boyası'), findsOneWidget);
      expect(find.text('Ürün pasife alındı'), findsOneWidget);
    });
  });
}
