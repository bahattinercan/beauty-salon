import 'package:injectable/injectable.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../domain/entities/appointment.dart';
import '../models/appointment_model.dart';

abstract class AppointmentsRemoteDataSource {
  Future<List<Appointment>> getMyAppointments();
  Future<void> cancelAppointment(String id, {String? reason});
}

@Injectable(as: AppointmentsRemoteDataSource)
class AppointmentsRemoteDataSourceImpl implements AppointmentsRemoteDataSource {
  final ApiClient _apiClient;
  AppointmentsRemoteDataSourceImpl(this._apiClient);

  @override
  Future<List<Appointment>> getMyAppointments() async {
    final response = await _apiClient.get(ApiConstants.myAppointments);
    final data = response.data['data'];
    final items = data is List ? data : <dynamic>[];
    return items
        .map((e) => AppointmentModel.fromJson(e as Map<String, dynamic>).toEntity())
        .toList();
  }

  /// #32 — `reason` is part of the cancel flow: the API stores it as
  /// `cancellationReason` and the salon owner reads it. An empty reason sends no
  /// body, exactly like before, so nothing is invented when the customer skips
  /// the optional field.
  @override
  Future<void> cancelAppointment(String id, {String? reason}) async {
    final trimmed = reason?.trim();
    await _apiClient.patch(
      '/appointments/$id/cancel',
      data: (trimmed == null || trimmed.isEmpty) ? null : {'reason': trimmed},
    );
  }
}
