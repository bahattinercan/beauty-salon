import 'package:customer_app/core/di/injection.dart';
import 'package:customer_app/core/error/failures.dart';
import 'package:customer_app/features/reviews/domain/entities/review.dart';
import 'package:customer_app/features/reviews/domain/repositories/reviews_repository.dart';
import 'package:customer_app/features/reviews/domain/usecases/get_my_reviews_usecase.dart';
import 'package:customer_app/features/reviews/presentation/providers/my_reviews_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockReviewsRepository extends Mock implements ReviewsRepository {}

void main() {
  late ProviderContainer container;
  late MockReviewsRepository mockRepo;

  setUp(() async {
    mockRepo = MockReviewsRepository();
    await getIt.reset();
    getIt.registerSingleton<GetMyReviewsUseCase>(
        GetMyReviewsUseCase(mockRepo));
    container = ProviderContainer();
  });

  tearDown(() async {
    container.dispose();
    await getIt.reset();
  });

  // #36 — an error must reach the screen as ErrorState, not as \"no reviews\".
  test('a failed load exposes an error state instead of an empty list',
      () async {
    when(() => mockRepo.getMyReviews())
        .thenAnswer((_) async => const Left(NetworkFailure()));

    AsyncValue<List<Review>>? captured;
    final sub = container.listen(
      myReviewsProvider,
      (_, next) => captured = next,
      fireImmediately: true,
    );
    await pumpEventQueue();
    sub.close();

    expect(captured?.hasError, isTrue);
    expect(captured?.error, isA<NetworkFailure>());
    expect(captured?.asData, isNull);
  });

  test('an empty review list is data, not an error', () async {
    when(() => mockRepo.getMyReviews())
        .thenAnswer((_) async => const Right(<Review>[]));

    container.listen(myReviewsProvider, (_, _) {});
    final reviews = await container.read(myReviewsProvider.future);

    expect(reviews, isEmpty);
    expect(container.read(myReviewsProvider).hasError, isFalse);
  });
}
