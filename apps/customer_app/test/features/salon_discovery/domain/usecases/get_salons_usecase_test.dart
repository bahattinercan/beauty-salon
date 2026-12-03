import 'package:fpdart/fpdart.dart';
import 'package:customer_app/core/error/failures.dart';
import 'package:customer_app/features/salon_discovery/domain/entities/salon.dart';
import 'package:customer_app/features/salon_discovery/domain/entities/salon_page.dart';
import 'package:customer_app/features/salon_discovery/domain/entities/salon_filter.dart';
import 'package:customer_app/features/salon_discovery/domain/repositories/salons_repository.dart';
import 'package:customer_app/features/salon_discovery/domain/usecases/get_salons_usecase.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockSalonsRepository extends Mock implements SalonsRepository {}

void main() {
  late GetSalonsUseCase sut;
  late MockSalonsRepository mockRepo;

  // mocktail `any()` için örnek değer gerekli (SalonFilter özel bir tip).
  setUpAll(() => registerFallbackValue(const SalonFilter()));

  const tSalon = Salon(
    id: '1',
    name: 'Salon A',
    address: 'Adres',
    ratingAvg: 4.5,
    reviewCount: 10,
    priceRange: 2,
  );

  setUp(() {
    mockRepo = MockSalonsRepository();
    sut = GetSalonsUseCase(mockRepo);
  });

  const tPage = SalonPage(items: [tSalon], total: 7, totalPages: 3);

  test('başarılı çağrıda Right(SalonPage) döner', () async {
    when(() => mockRepo.getSalons(any(), page: any(named: 'page')))
        .thenAnswer((_) async => const Right(tPage));

    const filter = SalonFilter(search: 'saç');
    final result = await sut(filter);

    expect(result, const Right(tPage));
    verify(() => mockRepo.getSalons(filter, page: 1)).called(1);
  });

  test('page parametresi repoya iletilir (#37 load-more)', () async {
    when(() => mockRepo.getSalons(any(), page: any(named: 'page')))
        .thenAnswer((_) async => const Right(tPage));

    await sut(const SalonFilter(), page: 2);

    verify(() => mockRepo.getSalons(const SalonFilter(), page: 2)).called(1);
  });

  test('boş filtre backend’e aynı nesne olarak iletilir', () async {
    when(() => mockRepo.getSalons(any(), page: any(named: 'page')))
        .thenAnswer((_) async => const Right(SalonPage(items: <Salon>[])));

    await sut(const SalonFilter());

    verify(() => mockRepo.getSalons(const SalonFilter(), page: 1)).called(1);
  });

  test('boş sonuç edge case: boş sayfa döner', () async {
    when(() => mockRepo.getSalons(any(), page: any(named: 'page')))
        .thenAnswer((_) async => const Right(SalonPage(items: <Salon>[])));

    final result = await sut(const SalonFilter(search: 'yok'));

    expect(result.fold((_) => null, (page) => page.items), isEmpty);
  });

  test('ServerFailure durumunda Left(ServerFailure) döner', () async {
    when(() => mockRepo.getSalons(any(), page: any(named: 'page')))
        .thenAnswer((_) async => const Left(ServerFailure('Sunucu hatası')));

    final result = await sut(const SalonFilter());

    expect(result, const Left(ServerFailure('Sunucu hatası')));
  });

  test('NetworkFailure durumunda Left(NetworkFailure) döner', () async {
    when(() => mockRepo.getSalons(any(), page: any(named: 'page')))
        .thenAnswer((_) async => const Left(NetworkFailure()));

    final result = await sut(const SalonFilter());

    expect(result.fold((f) => f, (_) => null), isA<NetworkFailure>());
  });
}
