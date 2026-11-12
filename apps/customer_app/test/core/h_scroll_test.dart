import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:customer_app/core/widgets/h_scroll.dart';

void main() {
  group('AppScrollBehavior', () {
    test('fare ve trackpad ile sürüklemeye izin verir', () {
      // Web/masaüstünde yatay şeritler fareyle kaydırılamıyordu; bu küme
      // daralırsa şeritler yeniden "donuk" hâle gelir.
      const behavior = AppScrollBehavior();
      final devices = behavior.dragDevices;

      expect(devices, contains(PointerDeviceKind.mouse));
      expect(devices, contains(PointerDeviceKind.trackpad));
      expect(devices, contains(PointerDeviceKind.touch));
    });
  });
}
