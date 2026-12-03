import 'package:customer_app/core/error/failures.dart';
import 'package:customer_app/features/appointments/domain/repositories/appointments_repository.dart';
import 'package:customer_app/features/appointments/domain/usecases/cancel_appointment_usecase.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockAppointmentsRepository extends Mock
    implements AppointmentsRepository {}

void main() {
  late CancelAppointmentUseCase sut;
  late MockAppointmentsRepository mockRepo;

  setUp(() {
    mockRepo = MockAppointmentsRepository();
    sut = CancelAppointmentUseCase(mockRepo);
  });

  test('a successful call returns Right(unit)', () async {
    when(() => mockRepo.cancelAppointment(any(), reason: any(named: 'reason')))
        .thenAnswer((_) async => const Right(unit));

    final result = await sut('a1');

    expect(result, const Right(unit));
    verify(() => mockRepo.cancelAppointment('a1', reason: null)).called(1);
  });

  test('the cancellation reason reaches the repository (#32)', () async {
    when(() => mockRepo.cancelAppointment(any(), reason: any(named: 'reason')))
        .thenAnswer((_) async => const Right(unit));

    await sut('a1', reason: 'Planım değişti');

    verify(() => mockRepo.cancelAppointment('a1', reason: 'Planım değişti'))
        .called(1);
  });

  test('a ServerFailure comes back as Left(ServerFailure)', () async {
    when(() => mockRepo.cancelAppointment(any(), reason: any(named: 'reason')))
        .thenAnswer((_) async =>
            const Left(ServerFailure('Bu randevu üzerinde işlem yapılamaz')));

    expect(
      await sut('a1'),
      const Left(ServerFailure('Bu randevu üzerinde işlem yapılamaz')),
    );
  });

  test('a NetworkFailure comes back as Left(NetworkFailure)', () async {
    when(() => mockRepo.cancelAppointment(any(), reason: any(named: 'reason')))
        .thenAnswer((_) async => const Left(NetworkFailure()));

    expect(await sut('a1').then((r) => r.fold((f) => f, (_) => null)),
        isA<NetworkFailure>());
  });

  test('an UnauthorizedFailure comes back as Left(UnauthorizedFailure)',
      () async {
    when(() => mockRepo.cancelAppointment(any(), reason: any(named: 'reason')))
        .thenAnswer((_) async => const Left(UnauthorizedFailure()));

    expect(await sut('a1').then((r) => r.fold((f) => f, (_) => null)),
        isA<UnauthorizedFailure>());
  });

  test('an empty id is forwarded unchanged', () async {
    when(() => mockRepo.cancelAppointment(any(), reason: any(named: 'reason')))
        .thenAnswer((_) async => const Right(unit));

    await sut('');

    verify(() => mockRepo.cancelAppointment('', reason: null)).called(1);
  });
}
