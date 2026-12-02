import 'package:customer_app/core/network/api_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// #34 — LogInterceptor yalnız debug'da takılır ve gövde logu varsayılan kapalıdır.
/// Parola/token değerleri log satırında maskelenir.
void main() {
  group('ApiClient log interceptor', () {
    test('release/profile derlemesinde hiçbir log interceptor’ı takılmaz', () {
      expect(ApiClient.buildLogInterceptor(isDebug: false), isNull);
    });

    test('debug interceptor gövde ve başlık logunu varsayılan olarak kapatır', () {
      final interceptor = ApiClient.buildLogInterceptor(isDebug: true);

      expect(interceptor, isA<LogInterceptor>());
      expect(interceptor!.requestBody, isFalse);
      expect(interceptor.responseBody, isFalse);
      expect(interceptor.requestHeader, isFalse);
      expect(interceptor.responseHeader, isFalse);
    });

    test('gövde logu yalnız API_LOG_BODIES dart-define’ı ile açılır', () {
      final interceptor = ApiClient.buildLogInterceptor(isDebug: true)!;

      // Testler dart-define olmadan koşar; varsayılan kapalı olmalı.
      expect(kLogHttpBodies, isFalse);
      expect(interceptor.requestBody, kLogHttpBodies);
      expect(interceptor.responseBody, kLogHttpBodies);
    });

    test('gerçek ApiClient örneğinde gövde loglayan interceptor yok', () {
      final logInterceptors =
          ApiClient().dio.interceptors.whereType<LogInterceptor>();

      for (final interceptor in logInterceptors) {
        expect(interceptor.requestBody, isFalse);
        expect(interceptor.responseBody, isFalse);
      }
    });
  });

  group('redactSensitiveLogLine', () {
    test('login gövdesindeki parolayı maskeler', () {
      final line = redactSensitiveLogLine(
        '{"email": "ada@test.com", "password": "CokGizli123!"}',
      );

      expect(line, contains('ada@test.com'));
      expect(line, isNot(contains('CokGizli123!')));
      expect(line, contains('"password": "$kLogMask"'));
    });

    test('accessToken / refreshToken değerlerini maskeler', () {
      final line = redactSensitiveLogLine(
        '{"accessToken": "eyJhbGciOi.payload.sig", "refreshToken": "eyJhbGciOi.refresh.sig"}',
      );

      expect(line, isNot(contains('eyJhbGciOi.payload.sig')));
      expect(line, isNot(contains('eyJhbGciOi.refresh.sig')));
      expect(line, contains('"accessToken": "$kLogMask"'));
      expect(line, contains('"refreshToken": "$kLogMask"'));
    });

    test('Bearer başlığını ve reset token alanını maskeler', () {
      final line = redactSensitiveLogLine(
        'Authorization: Bearer abc.def.ghi, token: 123456',
      );

      expect(line, isNot(contains('abc.def.ghi')));
      expect(line, isNot(contains('123456')));
      expect(line, contains('Bearer $kLogMask'));
    });

    test('gizli olmayan satırı değiştirmez', () {
      const original = 'GET https://api.example.com/api/v1/salons -> 200';

      expect(redactSensitiveLogLine(original), original);
    });
  });
}
