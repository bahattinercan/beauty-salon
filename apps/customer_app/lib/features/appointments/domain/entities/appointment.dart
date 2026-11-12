import '../../../../core/utils/turkish_date_utils.dart';

class AppointmentSalon {
  final String id;
  final String name;
  final String? address;

  const AppointmentSalon({
    required this.id,
    required this.name,
    this.address,
  });
}

class AppointmentStaff {
  final String id;
  final String fullName;

  const AppointmentStaff({required this.id, required this.fullName});
}

class AppointmentService {
  final String id;
  final String name;
  final double price;
  final int durationMinutes;

  const AppointmentService({
    required this.id,
    required this.name,
    required this.price,
    required this.durationMinutes,
  });
}

class Appointment {
  final String id;
  final String date;
  final String startTime;
  final String endTime;
  final String status;
  final String? note;
  final AppointmentSalon salon;
  final AppointmentStaff? staff;

  /// Ana hizmet (ilk seçilen) — çoklu hizmette `services` dolu gelir.
  final AppointmentService? service;

  /// Randevudaki tüm hizmetler, seçim sırasına göre.
  final List<AppointmentService> services;
  final double totalPrice;
  final int totalDurationMinutes;

  const Appointment({
    required this.id,
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.status,
    this.note,
    required this.salon,
    this.staff,
    this.service,
    this.services = const [],
    this.totalPrice = 0,
    this.totalDurationMinutes = 0,
  });

  /// Kart/özet metni: "Manikür + Cilt Bakımı".
  String get servicesLabel {
    if (services.isNotEmpty) {
      return services.map((item) => item.name).join(' + ');
    }
    return service?.name ?? '-';
  }

  bool get isUpcoming =>
      (status == 'PENDING' || status == 'CONFIRMED') &&
      DateTime.tryParse(date)
              ?.isAfter(DateTime.now().subtract(const Duration(days: 1))) ==
          true;

  bool get isPast => status == 'COMPLETED' || status == 'NO_SHOW';

  bool get isCancelled => status == 'CANCELLED';

  String get formattedDate {
    final dt = DateTime.tryParse(date);
    if (dt == null) return date;
    return TurkishDateUtils.formatDate(dt);
  }

  /// "09:00 - 09:45" — API bazı kayıtlarda "09:00:00" döndürüyor, saniyeyi kırp.
  String get formattedTime => '${_hhmm(startTime)} - ${_hhmm(endTime)}';

  static String _hhmm(String raw) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(raw.trim());
    if (match == null) return raw;
    return '${match.group(1)!.padLeft(2, '0')}:${match.group(2)}';
  }
}
