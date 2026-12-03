import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_provider.dart';
import '../../salon/data/salon_provider.dart';

/// #2 — Salon adına randevu oluşturma akışının veri katmanı.
///
/// Müşteri listesi ayrı bir müşteri tablosundan değil, salonun randevu
/// geçmişinden gelir (`GET /salons/:salonId/customers`). Uygunluk saatleri
/// API'nin kendi slot ucundan okunur; doğrulama/çakışma mesajları çağırana
/// olduğu gibi taşınır (`errorText` sunucu metnini gösterir).

class SalonCustomer {
  final String id;
  final String fullName;
  final String? email;
  final String? phone;
  final int appointmentCount;
  final String? lastVisitDate;

  const SalonCustomer({
    required this.id,
    required this.fullName,
    this.email,
    this.phone,
    this.appointmentCount = 0,
    this.lastVisitDate,
  });

  factory SalonCustomer.fromJson(Map<String, dynamic> j) => SalonCustomer(
        id: j['id']?.toString() ?? '',
        fullName: j['fullName']?.toString() ?? '',
        email: j['email']?.toString(),
        phone: j['phone']?.toString(),
        appointmentCount: (j['appointmentCount'] as num?)?.toInt() ?? 0,
        lastVisitDate: j['lastVisitDate']?.toString(),
      );
}

final salonCustomersProvider =
    AsyncNotifierProvider<SalonCustomersNotifier, List<SalonCustomer>>(
        SalonCustomersNotifier.new);

class SalonCustomersNotifier extends AsyncNotifier<List<SalonCustomer>> {
  @override
  Future<List<SalonCustomer>> build() => _fetch();

  Future<List<SalonCustomer>> _fetch() async {
    final salon = await ref.watch(salonProvider.future);
    if (salon == null) return const [];

    final res = await ref.read(apiClientProvider).dio.get(
          '/salons/${salon.id}/customers',
          queryParameters: const {'limit': 100},
        );
    final list = (res.data['data'] as List?) ?? const [];
    return list
        .map((e) => SalonCustomer.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_fetch);
  }
}

/// Uygunluk sorgusu anahtarı: hizmet + çalışan + tarih. `family` anahtarı
/// olduğu için değer eşitliği gerekir.
class SlotQuery {
  final String serviceId;
  final String staffId;
  final String date;

  const SlotQuery({
    required this.serviceId,
    required this.staffId,
    required this.date,
  });

  @override
  bool operator ==(Object other) =>
      other is SlotQuery &&
      other.serviceId == serviceId &&
      other.staffId == staffId &&
      other.date == date;

  @override
  int get hashCode => Object.hash(serviceId, staffId, date);
}

class AvailableSlot {
  final String time;
  final bool available;

  const AvailableSlot({required this.time, required this.available});

  factory AvailableSlot.fromJson(Map<String, dynamic> j) => AvailableSlot(
        time: j['time']?.toString() ?? '',
        available: j['available'] as bool? ?? false,
      );
}

/// Uygun saatler API'den gelir: istemci kendi slot hesabını yapmaz, böylece
/// çalışma saati ve çakışma kuralları tek yerde kalır.
final availableSlotsProvider =
    FutureProvider.family<List<AvailableSlot>, SlotQuery>((ref, query) async {
  final salon = await ref.watch(salonProvider.future);
  if (salon == null) return const [];

  final res = await ref.read(apiClientProvider).dio.get(
    '/appointments/available-slots',
    queryParameters: {
      'salonId': salon.id,
      'serviceId': query.serviceId,
      'staffId': query.staffId,
      'date': query.date,
    },
  );
  final list = (res.data['data'] as List?) ?? const [];
  return list
      .map((e) => AvailableSlot.fromJson(e as Map<String, dynamic>))
      .toList();
});
