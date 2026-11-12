import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/core/utils/appointment_services.dart';

void main() {
  group('servicesLabelFromJson', () {
    test('çoklu hizmette adları seçim sırasına göre birleştirir', () {
      final label = servicesLabelFromJson({
        'services': [
          {'id': 's1', 'name': 'Saç Kesimi', 'price': 250, 'durationMinutes': 45},
          {'id': 's2', 'name': 'Cilt Bakımı', 'price': 400, 'durationMinutes': 60},
        ],
        'service': {'name': 'Saç Kesimi', 'price': 250},
      });

      expect(label, 'Saç Kesimi + Cilt Bakımı');
    });

    test('eski tek hizmetli yanıtta service alanına düşer', () {
      final label = servicesLabelFromJson({
        'service': {'name': 'Manikür', 'price': 150},
      });

      expect(label, 'Manikür');
    });

    test('hizmet yoksa boş döner', () {
      expect(servicesLabelFromJson({}), '');
    });
  });

  group('servicesTotalPriceFromJson', () {
    test('totalPrice varsa onu kullanır', () {
      expect(
        servicesTotalPriceFromJson({
          'services': [
            {'id': 's1', 'name': 'A', 'price': 100},
            {'id': 's2', 'name': 'B', 'price': 200},
          ],
          'totalPrice': 650,
        }),
        650,
      );
    });

    test('totalPrice yoksa satır fiyatlarını toplar', () {
      expect(
        servicesTotalPriceFromJson({
          'services': [
            {'id': 's1', 'name': 'A', 'price': 100.5},
            {'id': 's2', 'name': 'B', 'price': 200},
          ],
        }),
        300.5,
      );
    });

    test('eski tek hizmetli yanıtta service fiyatına düşer', () {
      expect(
        servicesTotalPriceFromJson({
          'service': {'name': 'Manikür', 'price': 150},
        }),
        150,
      );
    });
  });
}
