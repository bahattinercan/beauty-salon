import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/features/products/data/products_provider.dart';

void main() {
  group('SalonProduct.fromJson', () {
    test('API gövdesini okur (DECIMAL fiyat metin olarak gelir)', () {
      final product = SalonProduct.fromJson({
        'id': 'p1',
        'name': 'Şampuan',
        'description': 'Onarıcı',
        'price': '149.90',
        'stockQuantity': 12,
        'category': 'Bakım',
        'isActive': true,
      });

      expect(product.id, 'p1');
      expect(product.name, 'Şampuan');
      expect(product.description, 'Onarıcı');
      expect(product.price, 149.9);
      expect(product.stockQuantity, 12);
      expect(product.category, 'Bakım');
      expect(product.isActive, isTrue);
      expect(product.hasCategory, isTrue);
      expect(product.hasDescription, isTrue);
    });

    test('sayısal fiyat ve eksik alanlar güvenli varsayılana düşer', () {
      final product = SalonProduct.fromJson({'id': 'p2', 'name': 'Maske', 'price': 90});

      expect(product.price, 90);
      expect(product.stockQuantity, 0);
      expect(product.category, isNull);
      expect(product.description, isNull);
      expect(product.isActive, isTrue);
      expect(product.hasCategory, isFalse);
      expect(product.hasDescription, isFalse);
    });

    test('boş kategori metni kategori sayılmaz', () {
      final product = SalonProduct.fromJson({'id': 'p3', 'name': 'Tarak', 'category': '   '});

      expect(product.hasCategory, isFalse);
    });
  });
}
