import 'package:customer_app/core/di/injection.dart';
import 'package:customer_app/core/error/failures.dart';
import 'package:customer_app/features/appointments/domain/entities/appointment.dart';
import 'package:customer_app/features/appointments/domain/repositories/appointments_repository.dart';
import 'package:customer_app/features/appointments/domain/usecases/cancel_appointment_usecase.dart';
import 'package:customer_app/features/appointments/domain/usecases/get_appointments_usecase.dart';
import 'package:customer_app/features/appointments/presentation/providers/appointments_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockAppointmentsRepository extends Mock
    implements AppointmentsRepository {}

const _appointment = Appointment(
  id: 'a1',
  date: '2099-01-01',
  startTime: '10:00',
  endTime: '11:00',
  status: 'PENDING',
  salon: AppointmentSalon(id: 's1', name: 'Salon A'),
);

void main() {
  late ProviderContainer container;
  late MockAppointmentsRepository mockRepo;

  setUp(() async {
    mockRepo = MockAppointmentsRepository();
    await getIt.reset();
    getIt.registerSingleton<GetAppointmentsUseCase>(
        GetAppointmentsUseCase(mockRepo));
    getIt.registerSingleton<CancelAppointmentUseCase>(
        CancelAppointmentUseCase(mockRepo));

    when(() => mockRepo.getMyAppointments())
        .thenAnswer((_) async => const Right([_appointment]));

    container = ProviderContainer();
  });

  tearDown(() async {
    container.dispose();
    await getIt.reset();
  });

  Future<void> load() async {
    container.listen(appointmentsProvider, (_, _) {});
    await container.read(appointmentsProvider.future);
  }

  group('AppointmentsNotifier.cancel (#32)', () {
    test('a refused cancel returns the failure and keeps the list', () async {
      when(() => mockRepo.cancelAppointment(any(), reason: any(named: 'reason')))
          .thenAnswer((_) async =>
              const Left(ServerFailure('Bu randevu iptal edilemez')));

      await load();

      final result = await container
          .read(appointmentsProvider.notifier)
          .cancel('a1', reason: 'Planım değişti');

      expect(result.fold((f) => f, (_) => null),
          isA<ServerFailure>().having(
              (f) => f.message, 'message', 'Bu randevu iptal edilemez'));
      // No refresh was triggered: the list still holds the appointment.
      verify(() => mockRepo.getMyAppointments()).called(1);
      expect(container.read(appointmentsProvider).value, [_appointment]);
    });

    test('the entered reason is handed to the use case', () async {
      when(() => mockRepo.cancelAppointment(any(), reason: any(named: 'reason')))
          .thenAnswer((_) async =>
              const Left(ServerFailure('Bu randevu iptal edilemez')));

      await load();

      await container
          .read(appointmentsProvider.notifier)
          .cancel('a1', reason: 'Planım değişti');

      verify(() => mockRepo.cancelAppointment('a1', reason: 'Planım değişti'))
          .called(1);
    });
  });
}
