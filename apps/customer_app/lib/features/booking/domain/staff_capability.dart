import '../../salon_detail/domain/entities/salon_detail.dart';

/// Bir çalışan seçilen hizmetlerin TAMAMINI sunuyor mu?
///
/// Hizmet kimliği taşınıyorsa eşleşme **kimlikle** yapılır: aynı adı taşıyan
/// iki hizmet (ya da yeniden adlandırılmış bir hizmet) artık çalışanı yanlış
/// yetkin göstermez. `serviceIds` boşsa (alanı taşımayan eski yanıtlar) ada
/// göre eşleşmeye düşülür.
///
/// Personel seçici (`staff_step.dart`) ve randevu isteği
/// (`booking_provider.dart`) bu TEK kuralı paylaşır (#39).
bool staffServesAllServices(
  SalonDetailStaff staff,
  List<SalonDetailService> services,
) {
  if (services.isEmpty) return false;
  if (staff.serviceIds.isNotEmpty) {
    return services.every((service) => staff.serviceIds.contains(service.id));
  }
  return services.every((service) => staff.serviceNames.contains(service.name));
}

/// Seçilen hizmetlerin tamamını sunan çalışanların `salon.staff` indeksleri.
List<int> capableStaffIndexes(
  SalonDetail salon,
  List<SalonDetailService> services,
) {
  return [
    for (var i = 0; i < salon.staff.length; i++)
      if (staffServesAllServices(salon.staff[i], services)) i,
  ];
}

/// Randevu isteğine yazılacak `staffId`.
///
/// "Herhangi bir personel" (`staffIndex == -1`, ayrıca henüz seçim yoksa)
/// durumunda **null** döner: o saatte kimin boş olduğunu sunucu seçer
/// (`apps/api` → `POST /appointments`, staffId yoksa boş olan ilk yetkin
/// çalışan atanır). İstemcinin `capable.first` kişisini sabitlemesi, listede
/// boş görünen saati o kişi doluysa 409'a çeviriyordu (#39).
String? resolveStaffIdForRequest({
  required SalonDetail salon,
  required int? staffIndex,
}) {
  if (staffIndex == null || staffIndex == -1) return null;
  if (staffIndex < 0 || staffIndex >= salon.staff.length) return null;
  // Açıkça seçilen çalışan olduğu gibi gönderilir; kullanıcı onu seçti.
  return salon.staff[staffIndex].id;
}
