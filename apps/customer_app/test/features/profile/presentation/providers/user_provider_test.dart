import 'package:customer_app/core/di/injection.dart';
import 'package:customer_app/core/error/failures.dart';
import 'package:customer_app/features/profile/domain/entities/user_profile.dart';
import 'package:customer_app/features/profile/domain/repositories/user_repository.dart';
import 'package:customer_app/features/profile/domain/usecases/get_profile_usecase.dart';
import 'package:customer_app/features/profile/presentation/providers/user_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockUserRepository extends Mock implements UserRepository {}

const _profile = UserProfile(
  id: 'u1',
  email: 'ayse@example.com',
  fullName: 'Ayşe Yılmaz',
  role: 'CUSTOMER',
);

void main() {
  late ProviderContainer container;
  late MockUserRepository mockRepo;

  setUp(() async {
    mockRepo = MockUserRepository();
    await getIt.reset();
    getIt.registerSingleton<GetProfileUseCase>(GetProfileUseCase(mockRepo));
    container = ProviderContainer();
  });

  tearDown(() async {
    container.dispose();
    await getIt.reset();
  });

  // #36 — the profile header must not read as "this account has no profile".
  test('a failed load exposes AsyncError instead of null data', () async {
    when(() => mockRepo.getProfile())
        .thenAnswer((_) async => const Left(NetworkFailure()));

    AsyncValue<UserProfile?>? captured;
    final sub = container.listen(
      userProvider,
      (_, next) => captured = next,
      fireImmediately: true,
    );
    await pumpEventQueue();
    sub.close();

    expect(captured?.hasError, isTrue);
    expect(captured?.error, isA<NetworkFailure>());
    expect(captured?.asData, isNull);
  });

  test('a successful load still yields the profile', () async {
    when(() => mockRepo.getProfile())
        .thenAnswer((_) async => const Right(_profile));

    container.listen(userProvider, (_, _) {});
    expect(await container.read(userProvider.future), _profile);
    expect(container.read(userProvider).hasError, isFalse);
  });

  test('a failed refresh keeps the last known profile and reports the error',
      () async {
    when(() => mockRepo.getProfile())
        .thenAnswer((_) async => const Right(_profile));

    container.listen(userProvider, (_, _) {});
    await container.read(userProvider.future);

    when(() => mockRepo.getProfile())
        .thenAnswer((_) async => const Left(ServerFailure('Sunucu hatası')));

    container.read(userProvider.notifier).refresh();
    await pumpEventQueue();

    final state = container.read(userProvider);
    expect(state.hasError, isTrue);
    expect(state.error, isA<ServerFailure>());
    // The header keeps showing the previous profile while the error is visible.
    expect(state.value, _profile);
    verify(() => mockRepo.getProfile()).called(2);
  });
}
