import 'package:customer_app/core/di/injection.dart';
import 'package:customer_app/core/error/failures.dart';
import 'package:customer_app/features/favorites/domain/repositories/favorites_repository.dart';
import 'package:customer_app/features/favorites/domain/usecases/get_favorite_ids_usecase.dart';
import 'package:customer_app/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockFavoritesRepository extends Mock implements FavoritesRepository {}

void main() {
  late ProviderContainer container;
  late MockFavoritesRepository mockRepo;

  setUp(() async {
    mockRepo = MockFavoritesRepository();
    await getIt.reset();
    getIt.registerSingleton<GetFavoriteIdsUseCase>(
        GetFavoriteIdsUseCase(mockRepo));
    container = ProviderContainer();
  });

  tearDown(() async {
    container.dispose();
    await getIt.reset();
  });

  // #36 — a failed request must not look like \"you have no favorites\".
  test('a failed load exposes AsyncError instead of an empty id set', () async {
    when(() => mockRepo.getFavoriteIds())
        .thenAnswer((_) async => const Left(NetworkFailure()));

    AsyncValue<Set<String>>? captured;
    final sub = container.listen(
      favoritesProvider,
      (_, next) => captured = next,
      fireImmediately: true,
    );
    await pumpEventQueue();
    sub.close();

    expect(captured?.hasError, isTrue);
    expect(captured?.error, isA<NetworkFailure>());
    expect(captured?.asData, isNull);
  });

  test('a genuinely empty result stays valid data', () async {
    when(() => mockRepo.getFavoriteIds())
        .thenAnswer((_) async => const Right(<String>{}));

    container.listen(favoritesProvider, (_, _) {});
    final ids = await container.read(favoritesProvider.future);

    expect(ids, isEmpty);
    expect(container.read(favoritesProvider).hasError, isFalse);
  });

  test('refresh surfaces the failure instead of clearing the set', () async {
    when(() => mockRepo.getFavoriteIds())
        .thenAnswer((_) async => const Left(NetworkFailure()));

    container.listen(favoritesProvider, (_, _) {});
    await pumpEventQueue();
    expect(container.read(favoritesProvider).hasError, isTrue);

    await container.read(favoritesProvider.notifier).refresh();

    expect(container.read(favoritesProvider).hasError, isTrue);
    verify(() => mockRepo.getFavoriteIds()).called(2);
  });
}
