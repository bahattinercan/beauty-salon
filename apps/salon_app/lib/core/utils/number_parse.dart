/// #22 — Form alanlarındaki ondalık sayıyı yerel ayardan bağımsız okur.
///
/// Türkçe klavyede kullanıcı `12,50` yazar; `double.tryParse` bunu reddeder ve
/// eski kod sessizce 0 yazıyordu. Burada hem `.` hem `,` ondalık ayırıcı kabul
/// edilir; `1.234,56` gibi binlik + ondalık karışımı da doğru okunur.
/// Geçersiz girdi `null` döner (çağıran alan hatası gösterir).
double? parseDecimal(String? raw) {
  var text = (raw ?? '').trim().replaceAll(' ', '').replaceAll('\u00a0', '');
  if (text.isEmpty) return null;

  final commas = ','.allMatches(text).length;
  final dots = '.'.allMatches(text).length;

  if (commas > 0 && dots > 0) {
    // Binlik ayırıcı nokta, ondalık virgül: 1.234,56
    if (commas == 1 && dots >= 1) {
      text = text.replaceAll('.', '').replaceAll(',', '.');
    } else {
      return null;
    }
  } else if (commas == 1) {
    text = text.replaceAll(',', '.');
  } else if (commas > 1 || dots > 1) {
    return null;
  }

  final value = double.tryParse(text);
  if (value == null || value.isNaN || value.isInfinite) return null;
  return value;
}
