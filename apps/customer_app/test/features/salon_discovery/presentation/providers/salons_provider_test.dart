import 'package:customer_app/core/di/injection.dart';
import 'package:customer_app/core/error/failures.dart';
import 'package:customer_app/features/salon_discovery/domain/entities/salon.dart';
import 'package:customer_app/features/salon_discovery/domain/entities/salon_filter.dart';
import 'package:customer_app/features/salon_discovery/domain/entities/salon_page.dart';
import 'package:customer_app/features/salon_discovery/domain/repositories/salons_repository.dart';
import 'package:customer_app/features/salon_discovery/domain/usecases/get_salons_usecase.dart';
import 'package:customer_app/features/salon_discovery/presentation/providers/salons_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockSalonsRepository extends Mock implements SalonsRepository {}

Salon salon(String id) => Salon(
      id: id,
      name: 'Salon $id',
      address: 'Adres $id',
      ratingAvg: 4.5,
      reviewCount: 3,
    );

void main() {
  late ProviderContainer container;
  late MockSalonsRepository mockRepo;
  const filter = SalonFilter();

  setUpAll(() {
    registerFallbackValue(const SalonFilter());
  });

  setUp(() async {
    mockRepo = MockSalonsRepository();
    await getIt.reset();
    getIt.registerSingleton<GetSalonsUseCase>(GetSalonsUseCase(mockRepo));
    container = ProviderContainer();
  });

  tearDown(() async {
    container.dispose();
    await getIt.reset();
  });

  /// `page=2` isteğini yakalayan stub: sayfalar sırayla döner.
  void stubPages(List<SalonPage> pages) {
    when(() => mockRepo.getSalons(any(), page: any(named: 'page')))
        .thenAnswer((invocation) async {
      final page = invocation.namedArguments[#page] as int;
      return Right(pages[page - 1]);
    });
  }

  group('SalonsNotifier (#37 sayfalama)', () {
    test('ilk sayfa backend meta total/totalPages taşır', () async {
      stubPages([
        SalonPage(items: [salon('a')], page: 1, totalPages: 2, total: 3),
        SalonPage(items: [salon('b'), salon('c')], page: 2, totalPages: 2, total: 3),
      ]);

      container.listen(salonsProvider(filter), (_, _) {});
      final page = await container.read(salonsProvider(filter).future);

      expect(page.items.map((s) => s.id), ['a']);
      // Başlıktaki sayı: yüklenen satır değil, backend'in total'ı.
      expect(page.total, 3);
      expect(page.resultCount, 3);
      expect(page.hasNextPage, isTrue);
      verify(() => mockRepo.getSalons(filter, page: 1)).called(1);
    });

    test('loadMore ikinci sayfayı EKLER (yerine koymaz) ve total korunur', () async {
      stubPages([
        SalonPage(items: [salon('a'), salon('b')], page: 1, totalPages: 2, total: 4),
        SalonPage(items: [salon('c'), salon('d')], page: 2, totalPages: 2, total: 4),
      ]);

      container.listen(salonsProvider(filter), (_, _) {});
      await container.read(salonsProvider(filter).future);

      await container.read(salonsProvider(filter).notifier).loadMore();

      final page = container.read(salonsProvider(filter)).requireValue;
      expect(page.items.map((s) => s.id), ['a', 'b', 'c', 'd']);
      expect(page.items, hasLength(4));
      expect(page.total, 4);
      expect(page.page, 2);
      expect(page.hasNextPage, isFalse);
      expect(page.loadingMore, isFalse);
      verify(() => mockRepo.getSalons(filter, page: 2)).called(1);
    });

    test('son sayfada loadMore istek atmaz (bitti guard)', () async {
      stubPages([
        SalonPage(items: [salon('a')], page: 1, totalPages: 1, total: 1),
      ]);

      container.listen(salonsProvider(filter), (_, _) {});
      await container.read(salonsProvider(filter).future);

      await container.read(salonsProvider(filter).notifier).loadMore();
      await container.read(salonsProvider(filter).notifier).loadMore();

      verifyNever(() => mockRepo.getSalons(any(), page: 2));
      final page = container.read(salonsProvider(filter)).requireValue;
      expect(page.items, hasLength(1));
      expect(page.loadingMore, isFalse);
    });

    test('aynı salon iki sayfada gelirse tekrar eklenmez', () async {
      stubPages([
        SalonPage(items: [salon('a'), salon('b')], page: 1, totalPages: 2, total: 3),
        SalonPage(items: [salon('b'), salon('c')], page: 2, totalPages: 2, total: 3),
      ]);

      container.listen(salonsProvider(filter), (_, _) {});
      await container.read(salonsProvider(filter).future);
      await container.read(salonsProvider(filter).notifier).loadMore();

      final page = container.read(salonsProvider(filter)).requireValue;
      expect(page.items.map((s) => s.id), ['a', 'b', 'c']);
    });

    test('sayfa isteği hata verirse yüklenen liste korunur, spinner söner', () async {
      when(() => mockRepo.getSalons(any(), page: 1)).thenAnswer(
        (_) async => Right(
          SalonPage(items: [salon('a')], page: 1, totalPages: 3, total: 9),
        ),
      );
      when(() => mockRepo.getSalons(any(), page: 2))
          .thenAnswer((_) async => const Left(NetworkFailure()));

      container.listen(salonsProvider(filter), (_, _) {});
      await container.read(salonsProvider(filter).future);
      await container.read(salonsProvider(filter).notifier).loadMore();

      final page = container.read(salonsProvider(filter)).requireValue;
      expect(page.items.map((s) => s.id), ['a']);
      expect(page.loadingMore, isFalse);
      expect(page.page, 1);
    });

    test('refresh ilk sayfaya döner', () async {
      stubPages([
        SalonPage(items: [salon('a')], page: 1, totalPages: 2, total: 2),
        SalonPage(items: [salon('b')], page: 2, totalPages: 2, total: 2),
      ]);

      container.listen(salonsProvider(filter), (_, _) {});
      await container.read(salonsProvider(filter).future);
      await container.read(salonsProvider(filter).notifier).loadMore();
      await container.read(salonsProvider(filter).notifier).refresh();

      final page = container.read(salonsProvider(filter)).requireValue;
      expect(page.items.map((s) => s.id), ['a']);
      expect(page.page, 1);
    });
  });
}
