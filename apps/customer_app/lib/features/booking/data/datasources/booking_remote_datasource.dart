import 'package:injectable/injectable.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../domain/entities/booking_slot.dart';
import '../models/booking_slot_model.dart';

/// API randevu yanıtı `data.id` taşımıyorsa fırlatılır. Id uydurulamaz:
/// hatırlatıcı bu değerle planlandığı için salon id'sine düşmek yanlış
/// randevuya (ve iptal edilemeyen bir bildirime) yol açar (#33).
class MissingAppointmentIdException implements Exception {
  const MissingAppointmentIdException();

  @override
  String toString() => 'MissingAppointmentIdException: randevu yanıtında data.id yok';
}

abstract class BookingRemoteDataSource {
  /// `staffId` **opsiyonel**: null verilirse istek `staffId` parametresi
  /// göndermez ve sunucu yetkin personelin birleşimini hesaplar (#38).
  Future<List<BookingSlot>> getAvailableSlots({
    required String salonId,
    String? staffId,
    required List<String> serviceIds,
    required String date,
  });

  Future<String> createBooking({
    required String salonId,
    String? staffId,
    required List<String> serviceIds,
    required String date,
    required String startTime,
    String? note,
  });
}

@Injectable(as: BookingRemoteDataSource)
class BookingRemoteDataSourceImpl implements BookingRemoteDataSource {
  final ApiClient _apiClient;
  BookingRemoteDataSourceImpl(this._apiClient);

  @override
  Future<List<BookingSlot>> getAvailableSlots({
    required String salonId,
    String? staffId,
    required List<String> serviceIds,
    required String date,
  }) async {
    final response = await _apiClient.get(
      ApiConstants.availableSlots,
      queryParameters: {
        'salonId': salonId,
        // "Herhangi bir personel" seçildiğinde parametre hiç gönderilmez:
        // sunucu yetkin havuzu kurup birleşimi tek yanıtta döner (#38).
        'staffId': ?staffId,
        // Birden fazla hizmet tek randevuda: API virgüllü liste bekliyor
        'serviceIds': serviceIds.join(','),
        'date': date,
      },
    );
    final data = response.data['data'];
    final slots = data is List ? data : <dynamic>[];
    return slots
        .map((s) => BookingSlotModel.fromJson(s as Map<String, dynamic>).toEntity())
        .toList();
  }

  @override
  Future<String> createBooking({
    required String salonId,
    String? staffId,
    required List<String> serviceIds,
    required String date,
    required String startTime,
    String? note,
  }) async {
    final body = <String, dynamic>{
      'salonId': salonId,
      'serviceIds': serviceIds,
      'date': date,
      'startTime': startTime,
      'staffId': ?staffId,
      if (note != null && note.isNotEmpty) 'note': note,
    };
    final response =
        await _apiClient.post(ApiConstants.appointments, data: body);
    // Her başarılı yanıt {success, data, timestamp} zarfıyla döner
    // (apps/api/src/utils/helpers.js successResponse): id zarfın İÇİNDEDİR.
    final envelope = response.data;
    final payload = envelope is Map ? envelope['data'] : null;
    final id = payload is Map ? payload['id']?.toString() : null;
    if (id == null || id.isEmpty) {
      throw const MissingAppointmentIdException();
    }
    return id;
  }
}
