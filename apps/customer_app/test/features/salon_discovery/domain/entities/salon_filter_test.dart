import 'package:customer_app/features/salon_discovery/domain/entities/salon_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SalonFilter', () {
    // #37 — varsayılan istek artık `page=1` taşır: liste sayfa sayfa ilerler.
    test('varsayılan filtre page ve limit taşır', () {
      expect(const SalonFilter().toQueryParameters(),
          {'page': '1', 'limit': '20', 'sortBy': 'rating'});
    });

    test('page parametresi gönderilir (load-more)', () {
      expect(const SalonFilter().toQueryParameters(page: 3)['page'], '3');
      expect(const SalonFilter().toQueryParameters(page: 2, limit: 12),
          containsPair('limit', '12'));
    });

    test('aktif filtreler query parametresine dönüşür', () {
      const filter = SalonFilter(
        search: 'saç',
        categoryId: 'c1',
        minRating: 4,
        priceRange: 2,
        verifiedOnly: true,
        sortBy: 'rating',
      );

      final params = filter.toQueryParameters();
      expect(params['search'], 'saç');
      expect(params['categoryId'], 'c1');
      expect(params['minRating'], '4.0');
      expect(params['priceRange'], '2');
      expect(params['verified'], 'true');
      expect(params['sortBy'], 'rating');
    });

    test('backend\'in destekmediği sıralama sortBy olarak gönderilmez', () {
      const filter = SalonFilter(sortBy: 'price_low');
      expect(filter.toQueryParameters().containsKey('sortBy'), isFalse);
    });

    test('hasActiveFilters yalnızca gerçek bir seçim varsa true olur', () {
      expect(const SalonFilter().hasActiveFilters, isFalse);
      expect(const SalonFilter(minRating: 3).hasActiveFilters, isTrue);
      expect(const SalonFilter(verifiedOnly: true).hasActiveFilters, isTrue);
    });

    test('copyWith yalnızca verilen alanı değiştirir', () {
      const base = SalonFilter(search: 'saç', minRating: 3);
      final updated = base.copyWith(minRating: 4);

      expect(updated.search, 'saç');
      expect(updated.minRating, 4);
    });

    test('aynı değerler aynı hash üretir (Riverpod family key)', () {
      const a = SalonFilter(search: 'x', priceRange: 2);
      const b = SalonFilter(search: 'x', priceRange: 2);

      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });
  });
}
