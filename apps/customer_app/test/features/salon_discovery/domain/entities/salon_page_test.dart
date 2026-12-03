import 'package:customer_app/features/salon_discovery/domain/entities/salon.dart';
import 'package:customer_app/features/salon_discovery/domain/entities/salon_page.dart';
import 'package:flutter_test/flutter_test.dart';

Salon salon(String id) =>
    Salon(id: id, name: 'Salon $id', address: 'Adres', ratingAvg: 4, reviewCount: 1);

void main() {
  group('SalonPage (#37)', () {
    test('resultCount backend meta.total gösterir, yüklenen satır sayısını değil', () {
      final page = SalonPage(
        items: [salon('a'), salon('b')],
        page: 1,
        totalPages: 6,
        total: 120,
      );

      expect(page.items, hasLength(2));
      expect(page.resultCount, 120);
    });

    test('meta.total yoksa (düz liste yanıtı) yüklenen sayıya düşer', () {
      final page = SalonPage(items: [salon('a'), salon('b')]);
      expect(page.resultCount, 2);
    });

    test('hasNextPage son sayfada false olur', () {
      expect(const SalonPage(items: <Salon>[]).hasNextPage, isFalse);
      expect(
        SalonPage(items: [salon('a')], page: 1, totalPages: 2).hasNextPage,
        isTrue,
      );
      expect(
        SalonPage(items: [salon('a')], page: 2, totalPages: 2).hasNextPage,
        isFalse,
      );
    });

    test('copyWith yalnız verilen alanı değiştirir', () {
      final page = SalonPage(
        items: [salon('a')],
        page: 1,
        totalPages: 3,
        total: 9,
      );
      final loading = page.copyWith(loadingMore: true);

      expect(loading.loadingMore, isTrue);
      expect(loading.page, 1);
      expect(loading.total, 9);
      expect(loading.items, page.items);
    });
  });
}
