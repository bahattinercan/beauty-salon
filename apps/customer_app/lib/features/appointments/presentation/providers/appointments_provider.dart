import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/services/notification_service.dart';
import '../../domain/entities/appointment.dart';
import '../../domain/usecases/cancel_appointment_usecase.dart';
import '../../domain/usecases/get_appointments_usecase.dart';

class AppointmentsNotifier extends AsyncNotifier<List<Appointment>> {
  @override
  Future<List<Appointment>> build() => _fetch();

  Future<List<Appointment>> _fetch() async {
    final result = await getIt<GetAppointmentsUseCase>()();
    return result.fold((_) => [], (appointments) => appointments);
  }

  /// #32 — Returns the API outcome instead of assuming success, so the screen
  /// can report a refusal. The local reminder is cancelled and the list is
  /// refreshed only after the API accepted the cancellation.
  Future<Either<Failure, Unit>> cancel(String id, {String? reason}) async {
    final result = await getIt<CancelAppointmentUseCase>()(id, reason: reason);
    if (result.isLeft()) return result;

    await NotificationService.cancelReminder(id);
    state = await AsyncValue.guard(_fetch);
    return result;
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_fetch);
  }
}

final appointmentsProvider =
    AsyncNotifierProvider<AppointmentsNotifier, List<Appointment>>(
  AppointmentsNotifier.new,
);
