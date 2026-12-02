import 'dart:convert';
import 'dart:typed_data';

import 'package:customer_app/core/network/api_client.dart';
import 'package:customer_app/features/favorites/data/datasources/favorites_remote_datasource.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sahte ağ adaptörü: `GET /favorites` yanıtını taklit eder, istekleri kaydeder.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.body);

  final Map<String, dynamic> body;
  final List<RequestOptions> requests = [];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

Map<String, dynamic> favoriteSalonJson(int index) => {
      'id': 'salon-$index',
      'name': 'Salon $index',
      'address': 'Adres $index',
      'city': 'İstanbul',
      'district': 'Kadıköy',
      'ratingAvg': 4.5,
      'reviewCount': 10 + index,
      'logoUrl': '/uploads/logo-$index.png',
      'coverImageUrl': '/uploads/cover-$index.png',
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FavoritesRemoteDataSource.getFavoriteSalons', () {
    late ApiClient client;
    late _FakeAdapter adapter;

    // #35 — 60 favori, yani genel salon listesinin 50'lik ilk sayfasından fazla.
    final favorites = List.generate(60, favoriteSalonJson);

    setUp(() {
      client = ApiClient();
      // Bu test yalnız ayrıştırmayı ölçer: auth/log interceptor'ları devre dışı.
      client.dio.interceptors.clear();
      adapter = _FakeAdapter({'success': true, 'data': favorites});
      client.dio.httpClientAdapter = adapter;
    });

    test('60 favorinin tamamını tek çağrıda döner', () async {
      final sut = FavoritesRemoteDataSourceImpl(client);

      final salons = await sut.getFavoriteSalons();

      expect(salons, hasLength(60));
      expect(salons.map((s) => s.id), containsAll(['salon-0', 'salon-59']));
      expect(salons.last.name, 'Salon 59');
      expect(salons.last.ratingAvg, 4.5);
      expect(salons.last.coverImageUrl, '/uploads/cover-59.png');
    });

    test('isteği /favorites ucuna sayfa parametresi olmadan yapar', () async {
      final sut = FavoritesRemoteDataSourceImpl(client);

      await sut.getFavoriteSalons();

      final request = adapter.requests.single;
      expect(request.path, '/favorites');
      expect(request.queryParameters, isEmpty);
    });

    test('getFavoriteIds aynı uçtan 60 id üretir', () async {
      final sut = FavoritesRemoteDataSourceImpl(client);

      final ids = await sut.getFavoriteIds();

      expect(ids, hasLength(60));
      expect(ids, contains('salon-0'));
      expect(ids, contains('salon-59'));
    });
  });
}
