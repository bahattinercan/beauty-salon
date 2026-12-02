import 'package:customer_app/core/di/injection.dart';
import 'package:customer_app/core/error/failures.dart';
import 'package:customer_app/features/favorites/domain/repositories/favorites_repository.dart';
import 'package:customer_app/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:customer_app/features/salon_discovery/domain/entities/salon.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:fpdart/fpdart.dart';

class MockFavoritesRepository extends Mock implements FavoritesRepository {}

Salon salon(int index) => Salon(
      id: 'salon-$index',
      name: 'Salon $index',
      address: 'Adres $index',
      city: 'İstanbul',
      district: 'Kadıköy',
      ratingAvg: 4.5,
      reviewCount: 10 + index,
      coverImageUrl: '/uploads/cover-$index.png',
    );

void main() {
  late ProviderContainer container;
  late MockFavoritesRepository mockRepo;

  // #35 — Genel salon listesi ilk sayfada en fazla 50 salon döner; favoriler
  // ekranı bu sınıra bağlı olmamalı.
  final sixtyFavorites = List.generate(60, salon);

  setUp(() async {
    mockRepo = MockFavoritesRepository();
    await getIt.reset();
    getIt.registerSingleton<FavoritesRepository>(mockRepo);
    container = ProviderContainer();
  });

  tearDown(() async {
    container.dispose();
    await getIt.reset();
  });

  group('FavoriteSalonsNotifier', () {
    test('60 favorinin tamamını yayınlar (ilk sayfa sınırına takılmaz)', () async {
      when(() => mockRepo.getFavoriteSalons())
          .thenAnswer((_) async => Right(sixtyFavorites));

      container.listen(favoriteSalonsProvider, (_, _) {});
      final salons = await container.read(favoriteSalonsProvider.future);

      expect(salons, hasLength(60));
      expect(salons.map((s) => s.id), containsAll(['salon-0', 'salon-59']));
      verify(() => mockRepo.getFavoriteSalons()).called(1);
      // Favoriler ekranı genel salon listesini artık hiç istemez.
      verifyNever(() => mockRepo.getFavoriteIds());
    });

    test('gerçekten boş favori listesinde boş liste döner', () async {
      when(() => mockRepo.getFavoriteSalons())
          .thenAnswer((_) async => const Right(<Salon>[]));

      container.listen(favoriteSalonsProvider, (_, _) {});
      final salons = await container.read(favoriteSalonsProvider.future);

      expect(salons, isEmpty);
    });

    test('ServerFailure durumunda hata durumuna düşer', () async {
      when(() => mockRepo.getFavoriteSalons())
          .thenAnswer((_) async => const Left(ServerFailure('Sunucu hatası')));

      AsyncValue<List<Salon>>? captured;
      final sub = container.listen(
        favoriteSalonsProvider,
        (_, next) => captured = next,
        fireImmediately: true,
      );
      await pumpEventQueue();
      sub.close();

      expect(captured?.hasError, isTrue);
      expect(captured!.error, isA<ServerFailure>());
      expect((captured!.error as ServerFailure).message, 'Sunucu hatası');
    });
  });
}
