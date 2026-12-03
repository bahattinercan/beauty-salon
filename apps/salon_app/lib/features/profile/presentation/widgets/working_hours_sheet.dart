import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/l10n/error_text.dart';
import '../../../salon/data/salon_provider.dart';

/// Gün anahtarını aktif dile çevirir (`monday` → Pazartesi / Monday).
///
/// Profil ekranındaki salt-okunur çalışma saati listesi de aynı eşlemeyi kullanır;
/// tek kaynak burasıdır.
String workingDayLabel(String key, S s) {
  switch (key) {
    case 'monday':
      return s.monday;
    case 'tuesday':
      return s.tuesday;
    case 'wednesday':
      return s.wednesday;
    case 'thursday':
      return s.thursday;
    case 'friday':
      return s.friday;
    case 'saturday':
      return s.saturday;
    case 'sunday':
      return s.sunday;
    default:
      return key;
  }
}

/// #9 — kayıt öncesi GÜN BAZINDA aralık doğrulaması.
///
/// Kural: açık günde kapanış açılıştan **sonra** olmalı; eşit aralık (`09:00-09:00`)
/// sıfır süreli gün demektir ve o da reddedilir. Kapalı gün (`isClosed`) aralık
/// istemez — saati ne olursa olsun geçerlidir.
///
/// Dönen harita yalnız HATALI günleri taşır (`gün → mesaj`); böylece hata ilgili
/// günün satırında gösterilir, ilk hatada durup diğerlerini gizlemez.
Map<String, String> workingHoursErrors(Map<String, WorkingDay> hours, S s) {
  final errors = <String, String>{};
  for (final key in kDayKeys) {
    final day = hours[key];
    if (day == null || day.isClosed) continue;
    // HH:mm metin karşılaştırması: sabit genişlikte saatler sözlük sırasıyla
    // kronolojik sıraya denk gelir (00:00 … 23:59).
    if (day.close.compareTo(day.open) <= 0) {
      errors[key] = s.workingHoursInvalid(workingDayLabel(key, s));
    }
  }
  return errors;
}

/// Çalışma saatleri düzenleme sayfası (modal bottom sheet).
///
/// Doğrulama `workingHoursErrors` ile yapılır: geçersiz aralıkta `updateInfo`
/// ÇAĞRILMAZ, sayfa kapanmaz ve kullanıcının düzenlemeleri korunur.
class WorkingHoursSheet extends ConsumerStatefulWidget {
  final SalonInfo? salon;

  const WorkingHoursSheet({super.key, required this.salon});

  @override
  ConsumerState<WorkingHoursSheet> createState() => _WorkingHoursSheetState();
}

class _WorkingHoursSheetState extends ConsumerState<WorkingHoursSheet> {
  late Map<String, WorkingDay> _hours;
  bool _saving = false;
  /// #9 — gün anahtarı → gösterilen hata; yalnız kaydetmeye basıldıktan sonra dolar.
  Map<String, String> _errors = const {};

  @override
  void initState() {
    super.initState();
    _hours = {
      for (final key in kDayKeys) key: widget.salon?.workingHours[key] ?? WorkingDay.defaultOpen,
    };
  }

  Future<void> _pickTime(String dayKey, bool isOpen) async {
    final current = _hours[dayKey]!;
    final parts = (isOpen ? current.open : current.close).split(':');
    final initial = TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    final formatted = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    _update(dayKey, WorkingDay(
      open: isOpen ? formatted : current.open,
      close: isOpen ? current.close : formatted,
      isClosed: current.isClosed,
    ));
  }

  /// Düzenlenen günün hatası temizlenir: kullanıcı düzeltirken eski mesaj kalmasın.
  void _update(String dayKey, WorkingDay day) {
    setState(() {
      _hours[dayKey] = day;
      if (_errors.isNotEmpty && _errors.containsKey(dayKey)) {
        _errors = {..._errors}..remove(dayKey);
      }
    });
  }

  Future<void> _save() async {
    final s = S.of(context);
    final errors = workingHoursErrors(_hours, s);
    setState(() => _errors = errors);
    // #9 — geçersiz aralıkta istek atılmaz; sayfa ve düzenlemeler yerinde kalır.
    if (errors.isNotEmpty) return;

    setState(() => _saving = true);
    try {
      await ref.read(salonProvider.notifier).updateInfo({
        'workingHours': {
          for (final e in _hours.entries) e.key: e.value.toJson(),
        },
      });
      // Başarıda sayfa kapanır; kapanmış sayfada `setState` çağrılmaz.
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      // Hata sonrası sayfa AÇIK kalır (düzenlemeler korunur) ve düğme yeniden etkinleşir.
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorText(S.of(context), e)), backgroundColor: AppColors.of(context).error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: c.textHint, borderRadius: BorderRadius.circular(2)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Uzun başlık (TR: "Çalışma Saatlerini Düzenle") dar modal
                  // genişliğinde taşmasın: başlık esner, ikon sabit kalır.
                  Expanded(
                    child: Text(s.editWorkingHours,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                  ),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    ...kDayKeys.map((key) {
                      final day = _hours[key]!;
                      final error = _errors[key];
                      return Padding(
                        key: Key('working-hours-row-$key'),
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                SizedBox(
                                  width: 90,
                                  child: Text(workingDayLabel(key, s),
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                                ),
                                Switch(
                                  key: Key('working-hours-toggle-$key'),
                                  value: !day.isClosed,
                                  activeThumbColor: c.primary,
                                  onChanged: (val) => _update(key,
                                      WorkingDay(open: day.open, close: day.close, isClosed: !val)),
                                ),
                                if (!day.isClosed) ...[
                                  const SizedBox(width: 4),
                                  _TimeChip(key: Key('working-hours-open-$key'), time: day.open, onTap: () => _pickTime(key, true)),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 4),
                                    child: Text('-', style: TextStyle(fontWeight: FontWeight.bold)),
                                  ),
                                  _TimeChip(key: Key('working-hours-close-$key'), time: day.close, onTap: () => _pickTime(key, false)),
                                ] else
                                  Padding(
                                    padding: const EdgeInsets.only(left: 8),
                                    child: Text(s.closed, style: TextStyle(color: c.textHint, fontSize: 13)),
                                  ),
                              ],
                            ),
                            if (error != null)
                              Padding(
                                key: Key('working-hours-error-$key'),
                                padding: const EdgeInsets.only(left: 4, top: 2, bottom: 4),
                                child: Row(
                                  children: [
                                    Icon(Icons.error_outline, size: 14, color: c.error),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(error, style: TextStyle(fontSize: 12, color: c.error)),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        key: const Key('working-hours-save'),
                        onPressed: _saving ? null : _save,
                        child: _saving
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.of(context).onPrimary))
                            : Text(s.save),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeChip extends StatelessWidget {
  final String time;
  final VoidCallback onTap;

  const _TimeChip({super.key, required this.time, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: c.secondary,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: c.primary.withValues(alpha: 0.4)),
        ),
        child: Text(time, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.primary)),
      ),
    );
  }
}
