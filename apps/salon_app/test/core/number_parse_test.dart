import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/core/utils/number_parse.dart';

/// #22 — ondalık ayırıcı hem `.` hem `,` olabilir; geçersiz girdi null döner.
void main() {
  group('parseDecimal', () {
    test('nokta ondalığını okur', () {
      expect(parseDecimal('12.50'), 12.5);
      expect(parseDecimal('0'), 0);
      expect(parseDecimal('150'), 150);
    });

    test('virgül ondalığını okur (Türkçe klavye)', () {
      expect(parseDecimal('12,50'), 12.5);
      expect(parseDecimal('0,75'), 0.75);
      expect(parseDecimal('  9,9 '), 9.9);
    });

    test('binlik + ondalık karışımını okur', () {
      expect(parseDecimal('1.234,56'), 1234.56);
    });

    test('boşluk ve boş değer null döner', () {
      expect(parseDecimal(''), isNull);
      expect(parseDecimal('   '), isNull);
      expect(parseDecimal(null), isNull);
    });

    test('harf ve çoklu ayırıcı null döner', () {
      expect(parseDecimal('abc'), isNull);
      expect(parseDecimal('12,3,4'), isNull);
      expect(parseDecimal('1..2'), isNull);
      expect(parseDecimal('-'), isNull);
    });

    test('negatif değeri ayrıştırır (alan doğrulaması reddeder)', () {
      expect(parseDecimal('-5'), -5);
    });
  });
}
