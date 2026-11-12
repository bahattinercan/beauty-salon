/// Randevu JSON'undan çoklu hizmet bilgisini okuyan yardımcılar.
///
/// API tek randevuda birden fazla hizmet döndürebilir: `services[]` dizisi
/// (seçim sırasına göre) ve `totalPrice` / `totalDurationMinutes` toplamları.
/// Eski kayıtlarda yalnız `service` alanı bulunur; bu yardımcılar iki biçimi de
/// aynı metne/sayıya indirger.
library;

String servicesLabelFromJson(Map<String, dynamic> json) {
  final raw = json['services'];
  if (raw is List) {
    final names = raw
        .whereType<Map>()
        .map((item) => item['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toList();
    if (names.isNotEmpty) return names.join(' + ');
  }
  return json['service']?['name']?.toString() ?? '';
}

double servicesTotalPriceFromJson(Map<String, dynamic> json) {
  final total = (json['totalPrice'] as num?)?.toDouble();
  if (total != null) return total;

  final raw = json['services'];
  if (raw is List && raw.isNotEmpty) {
    return raw.fold<double>(
      0,
      (sum, item) => sum + (((item as Map)['price'] as num?)?.toDouble() ?? 0),
    );
  }
  return (json['service']?['price'] as num?)?.toDouble() ?? 0;
}
