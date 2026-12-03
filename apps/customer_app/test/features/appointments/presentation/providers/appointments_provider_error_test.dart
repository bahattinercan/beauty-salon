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

  // #36 — a failed load is an error, never "no appointments".
  group('AppointmentsNotifier load failure (#36)', () {
    test('a Left becomes AsyncError instead of an empty list', () async {
      when(() => mockRepo.getMyAppointments())
          .thenAnswer((_) async => const Left(NetworkFailure()));

      AsyncValue<List<Appointment>>? captured;
      final sub = container.listen(
        appointmentsProvider,
        (_, next) => captured = next,
        fireImmediately: true,
      );
      await pumpEventQueue();
      sub.close();

      expect(captured?.hasError, isTrue);
      expect(captured?.error, isA<NetworkFailure>());
      expect(captured?.value, isNull);
      expect(captured?.asData, isNull);
    });

    test('refresh re-runs the failing call so the retry button works',
        () async {
      when(() => mockRepo.getMyAppointments())
          .thenAnswer((_) async => const Left(NetworkFailure()));

      container.listen(appointmentsProvider, (_, _) {});
      await pumpEventQueue();
      expect(container.read(appointmentsProvider).hasError, isTrue);

      await container.read(appointmentsProvider.notifier).refresh();
      await pumpEventQueue();

      verify(() => mockRepo.getMyAppointments()).called(2);
      expect(container.read(appointmentsProvider).hasError, isTrue);
    });

    test('an empty result stays valid data, not an error', () async {
      when(() => mockRepo.getMyAppointments())
          .thenAnswer((_) async => const Right(<Appointment>[]));

      container.listen(appointmentsProvider, (_, _) {});
      final appointments = await container.read(appointmentsProvider.future);

      expect(appointments, isEmpty);
      expect(container.read(appointmentsProvider).hasError, isFalse);
    });
  });
}
