import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/core/l10n/app_strings.dart';
import 'package:salon_app/core/l10n/error_text.dart';
import 'package:salon_app/core/network/api_error.dart';
import 'package:salon_app/features/notifications/domain/notification_failure.dart';

/// #20 — tek haritalama: Dio/parse hatası → ApiError → yerelleştirilmiş cümle.
DioException responseError(int status, Object? body) {
  final options = RequestOptions(path: '/salons/owner/my-salons');
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response<dynamic>(requestOptions: options, statusCode: status, data: body),
  );
}

DioException transportError(DioExceptionType type) => DioException(
      requestOptions: RequestOptions(path: '/x'),
      type: type,
    );

/// `errorText`'i gerçek lokalizasyon ağacında çalıştırıp metni döner.
Future<String> localizedText(WidgetTester tester, String lang, Object? error) async {
  late String text;
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(lang),
      supportedLocales: const [Locale('tr'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Builder(
        builder: (context) {
          text = errorText(S.of(context), error);
          return const Scaffold(body: SizedBox.shrink());
        },
      ),
    ),
  );
  return text;
}

void main() {
  group('ApiError.fromDio — durum sınıfları', () {
    test('400 + metin mesaj sunucu açıklamasını taşır', () {
      final api = ApiError.from(responseError(400, {'success': false, 'message': 'Fiyat geçersiz'}));

      expect(api.kind, ApiErrorKind.badRequest);
      expect(api.statusCode, 400);
      expect(api.serverMessage, 'Fiyat geçersiz');
    });

    test('400 + mesaj LISTESI tek satıra indirilir', () {
      final api = ApiError.from(responseError(400, {
        'success': false,
        'message': ['Ad zorunlu', 'Süre 5-480 olmalı'],
      }));

      expect(api.kind, ApiErrorKind.badRequest);
      expect(api.serverMessage, 'Ad zorunlu\nSüre 5-480 olmalı');
    });

    test('400 + express-validator alan listesi validation sınıfına döner', () {
      final api = ApiError.from(responseError(400, {
        'success': false,
        'errors': [
          {'field': 'price', 'message': 'price negatif olamaz'},
          {'field': 'durationMinutes', 'message': 'durationMinutes 5-480 olmalı'},
        ],
      }));

      expect(api.kind, ApiErrorKind.validation);
      expect(api.serverMessage, 'price negatif olamaz\ndurationMinutes 5-480 olmalı');
    });

    test('durum kodları sınıflara ayrılır', () {
      expect(ApiError.from(responseError(401, null)).kind, ApiErrorKind.unauthorized);
      expect(ApiError.from(responseError(403, null)).kind, ApiErrorKind.forbidden);
      expect(ApiError.from(responseError(404, {})).kind, ApiErrorKind.notFound);
      expect(ApiError.from(responseError(409, {'message': 'Çakışma'})).kind, ApiErrorKind.conflict);
      expect(ApiError.from(responseError(422, {})).kind, ApiErrorKind.validation);
      expect(ApiError.from(responseError(500, {'message': 'Boom'})).kind, ApiErrorKind.server);
      expect(ApiError.from(responseError(503, null)).kind, ApiErrorKind.server);
    });

    test('bağlantı ve zaman aşımı ayrı sınıflardır', () {
      expect(ApiError.from(transportError(DioExceptionType.connectionError)).kind,
          ApiErrorKind.connection);
      expect(ApiError.from(transportError(DioExceptionType.connectionTimeout)).kind,
          ApiErrorKind.timeout);
      expect(ApiError.from(transportError(DioExceptionType.receiveTimeout)).kind,
          ApiErrorKind.timeout);
    });

    test('parse ve bilinmeyen hatalar ayrı sınıflara düşer', () {
      expect(ApiError.from(TypeError()).kind, ApiErrorKind.parse);
      expect(ApiError.from(const FormatException('bad')).kind, ApiErrorKind.parse);
      expect(ApiError.from(StateError('nope')).kind, ApiErrorKind.unknown);
    });

    test('taşıyıcı istisna (NotificationFailure) açılır', () {
      final failure = NotificationFailure(ApiError.from(responseError(404, null)));

      expect(ApiError.from(failure).kind, ApiErrorKind.notFound);
    });

    test('toString kullanıcı metni değil, kısa sınıf tanımıdır', () {
      expect(ApiError.from(responseError(404, null)).toString(), 'ApiError(notFound, status: 404)');
    });
  });

  group('errorText — yerelleştirme', () {
    testWidgets('bağlantı hatası iki dilde ayrı cümle verir, ham istisna içermez', (tester) async {
      final error = transportError(DioExceptionType.connectionError);

      final tr = await localizedText(tester, 'tr', error);
      final en = await localizedText(tester, 'en', error);

      expect(tr, 'Bağlantı kurulamadı. İnternetinizi kontrol edip tekrar deneyin.');
      expect(en, 'No connection. Check your internet and try again.');
      expect(tr, isNot(contains('DioException')));
      expect(en, isNot(contains('DioException')));
    });

    testWidgets('zaman aşımı iki dilde ayrı cümle verir', (tester) async {
      final error = transportError(DioExceptionType.receiveTimeout);

      expect(await localizedText(tester, 'tr', error), contains('zaman aşımına'));
      expect(await localizedText(tester, 'en', error), contains('timed out'));
    });

    testWidgets('400 doğrulama mesajı sunucudan geldiği gibi gösterilir', (tester) async {
      final error = responseError(400, {'success': false, 'message': 'Fiyat geçersiz'});

      expect(await localizedText(tester, 'tr', error), 'Fiyat geçersiz');
      expect(await localizedText(tester, 'en', error), 'Fiyat geçersiz');
    });

    testWidgets('401/403/5xx yerelleştirilmiş cümleye düşer', (tester) async {
      expect(await localizedText(tester, 'tr', responseError(401, null)),
          contains('Oturumunuzun süresi'));
      expect(await localizedText(tester, 'en', responseError(401, null)),
          contains('session has expired'));
      expect(await localizedText(tester, 'tr', responseError(403, null)), contains('yetkiniz yok'));
      expect(await localizedText(tester, 'en', responseError(403, null)), contains('permission'));
      // Sunucu açıklaması varsa o gösterilir (bildirim akışının eski davranışı).
      expect(await localizedText(tester, 'tr', responseError(500, {'message': 'Boom'})), 'Boom');
      // Açıklama yoksa sınıfın yerelleştirilmiş cümlesi basılır.
      expect(await localizedText(tester, 'tr', responseError(500, null)),
          contains('Sunucu isteği tamamlayamadı'));
      expect(await localizedText(tester, 'en', responseError(500, null)),
          contains('server could not complete'));
    });

    testWidgets('salon sahibi olmayan hesap kendi cümlesini alır', (tester) async {
      expect(await localizedText(tester, 'tr', const ApiError(ApiErrorKind.ownerOnly)),
          contains('yalnızca salon sahiplerine'));
      expect(await localizedText(tester, 'en', const ApiError(ApiErrorKind.ownerOnly)),
          contains('salon owners only'));
    });

    testWidgets('null hata bile okunur bir cümle üretir', (tester) async {
      expect(await localizedText(tester, 'tr', null), isNotEmpty);
    });
  });
}
