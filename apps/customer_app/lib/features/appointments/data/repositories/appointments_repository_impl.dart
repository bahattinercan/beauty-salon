import 'package:dio/dio.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/network/api_failure.dart';
import '../../domain/entities/appointment.dart';
import '../../domain/repositories/appointments_repository.dart';
import '../datasources/appointments_remote_datasource.dart';

@Injectable(as: AppointmentsRepository)
class AppointmentsRepositoryImpl implements AppointmentsRepository {
  final AppointmentsRemoteDataSource _remote;
  AppointmentsRepositoryImpl(this._remote);

  @override
  Future<Either<Failure, List<Appointment>>> getMyAppointments() async {
    try {
      return Right(await _remote.getMyAppointments());
    } on DioException catch (e) {
      return Left(failureFromDio(e));
    } catch (_) {
      return const Left(NetworkFailure());
    }
  }

  @override
  Future<Either<Failure, Unit>> cancelAppointment(
    String id, {
    String? reason,
  }) async {
    try {
      await _remote.cancelAppointment(id, reason: reason);
      return const Right(unit);
    } on DioException catch (e) {
      // #32 — a 400/403 body carries why the cancel was refused
      // ("Bu randevu iptal edilemez"), not Dio's generic exception text.
      return Left(failureFromDio(e));
    } catch (_) {
      return const Left(NetworkFailure());
    }
  }
}
