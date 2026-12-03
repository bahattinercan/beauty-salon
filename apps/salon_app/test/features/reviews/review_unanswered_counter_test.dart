import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/core/network/api_client.dart';
import 'package:salon_app/core/network/api_provider.dart';
import 'package:salon_app/core/storage/salon_selection_store.dart';
import 'package:salon_app/features/auth/data/auth_provider.dart';
import 'package:salon_app/features/reviews/presentation/screens/salon_reviews_screen.dart';

import '../../core/fake_api.dart';

/// Yorum listesinin `meta` bloğunu sunucu gibi döndürür: sayaçlar sayfadan
/// bağımsızdır ve yanıt eklendiğinde azalır.
class _FakeReviewApi {
  _FakeReviewApi({this.unanswered = 7, this.total = 40});

  int unanswered;
  int total;
  final List<String> requests = [];

  bool called(String method, String path) => requests.contains('$method $path');

  ApiClient client() {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3000/api/v1'));
    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        final request = '${options.method} ${options.path}';
        requests.add(request);

        if (options.path == '/salons/owner/my-salons') {
          // Salon ucu gövdeyi sarmadan döner: `{'data': [...]}`.
          return handler.resolve(Response<Object?>(
            requestOptions: options,
            statusCode: 200,
            data: salonResponses,
          ));
        }

        if (options.path == '/reviews/salon/salon-1') {
          return handler.resolve(Response<Object?>(
            requestOptions: options,
            statusCode: 200,
            data: {
              'success': true,
              'data': {
                'data': _reviews(),
                'meta': {
                  'total': total,
                  'page': 1,
                  'limit': 20,
                  'totalPages': (total / 20).ceil(),
                  'unanswered': unanswered,
                },
              },
            },
          ));
        }

        if (options.path == '/reviews/rv1/reply') {
          unanswered -= 1;
          return handler.resolve(_ok(options, {'data': {'id': 'rv1'}}));
        }

        return handler.reject(DioException(
          requestOptions: options,
          message: 'unexpected request: $request',
        ));
      },
    ));
    return ApiClient(dio: dio);
  }

  List<Map<String, Object?>> _reviews() => [
        {
          'id': 'rv1',
          'customer': {'fullName': 'Zeynep Kaya'},
          'rating': 4,
          'comment': 'Harika bir deneyim',
          'salonReply': null,
          'isVisible': true,
          'createdAt': '2026-02-01T10:00:00.000Z',
        },
        {
          'id': 'rv2',
          'customer': {'fullName': 'Elif Şahin'},
          'rating': 5,
          'comment': 'Çok memnun kaldım',
          'salonReply': null,
          'isVisible': true,
          'createdAt': '2026-02-02T10:00:00.000Z',
        },
      ];

  Response<Object?> _ok(RequestOptions options, Map<String, Object?> data) =>
      Response<Object?>(
        requestOptions: options,
        statusCode: 200,
        data: {'success': true, ...data},
      );
}

/// Seçili salon deposu cihaz kanalı kullanır; testte bellek içi karşılığı verilir
/// (aksi hâlde `salonProvider` storage okumasında bekler).
class _MemorySalonSelectionStore implements SalonSelectionStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String salonId) async => value = salonId;

  @override
  Future<void> clear() async => value = null;
}

Widget _harness(_FakeReviewApi api) => ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(api.client()),
        authProvider.overrideWith(() => FakeAuthNotifier()),
        salonSelectionStoreProvider.overrideWithValue(_MemorySalonSelectionStore()),
      ],
      child: MaterialApp(
        locale: const Locale('tr'),
        supportedLocales: const [Locale('tr'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const SalonReviewsScreen(),
      ),
    );

/// Yükleme iskeleti sonsuz animasyonlu: sabit pompalarla ilerliyoruz.
Future<void> _settle(WidgetTester tester, [int rounds = 8]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('Yanıtsız yorum sayacı (#5)', () {
    testWidgets('sayaç sunucudaki toplamı gösterir, yüklenen sayfayı saymaz', (tester) async {
      final api = _FakeReviewApi(unanswered: 7, total: 40);

      await tester.pumpWidget(_harness(api));
      await _settle(tester);

      // Sayfada 2 yanıtsız yorum var; sunucu 7 diyor: sayaç 7 olmalı.
      expect(find.text('Zeynep Kaya'), findsOneWidget);
      expect(find.text('Elif Şahin'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      expect(find.text('2'), findsNothing);
      // `meta.total` da sunucudan: yüklenecek geri kalan = 40 - 2.
      expect(find.text('Daha fazla göster (38)'), findsOneWidget);
    });

    testWidgets('yanıt eklendikten sonra sayaç yenilenir', (tester) async {
      final api = _FakeReviewApi(unanswered: 7);

      await tester.pumpWidget(_harness(api));
      await _settle(tester);
      expect(find.text('7'), findsOneWidget);

      await tester.tap(find.text('Yanıtla').first);
      await _settle(tester);

      await tester.enterText(find.byType(TextField).last, 'Teşekkür ederiz');
      await tester.tap(find.text('Gönder'));
      await _settle(tester);

      expect(api.called('PATCH', '/reviews/rv1/reply'), isTrue);
      // Liste yeniden çekildi: sunucunun yeni sayacı ekranda.
      expect(find.text('6'), findsOneWidget);
      expect(find.text('7'), findsNothing);
    });
  });
}
