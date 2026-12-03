import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/extensions/error_extensions.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/services/notification_service.dart';
import '../../../appointments/presentation/providers/appointments_provider.dart';
import '../../../salon_detail/domain/entities/salon_detail.dart';
import '../../../salon_detail/domain/usecases/get_salon_detail_usecase.dart';
import '../../domain/entities/booking_slot.dart';
import '../../domain/staff_capability.dart';
import '../../domain/usecases/create_booking_usecase.dart';
import '../../domain/usecases/get_available_slots_usecase.dart';

/// Bir randevuda seçilebilecek en fazla hizmet (API ile aynı sınır).
const int maxServicesPerBooking = 5;

/// `copyWith` ile nullable alanı bilinçli olarak temizleyebilmek için sentinel.
const Object _unset = Object();

/// Booking akışının tüm business state'i. Ekran yalnızca bunu okur
/// (CLAUDE.md §5: server data State sınıfında tutulmaz).
///
/// `serviceIndexes` müşterinin seçim sırasını korur: API'de ilk hizmet ana
/// hizmet olur ve süreler bu sırayla toplanır.
class BookingState {
  final SalonDetail salon;
  final int step;
  final List<int> serviceIndexes;
  final int? staffIndex; // -1 = herhangi bir personel
  final DateTime date;
  final String? time;
  final List<BookingSlot> slots;
  final bool loadingSlots;
  final bool submitting;
  final String? error;

  const BookingState({
    required this.salon,
    this.step = 0,
    this.serviceIndexes = const [],
    this.staffIndex,
    required this.date,
    this.time,
    this.slots = const [],
    this.loadingSlots = false,
    this.submitting = false,
    this.error,
  });

  List<SalonDetailService> get services =>
      serviceIndexes.map((index) => salon.services[index]).toList();

  /// Ana hizmet (ilk seçilen) — geriye dönük kullanım için.
  SalonDetailService? get service {
    final selected = services;
    return selected.isEmpty ? null : selected.first;
  }

  double get totalPrice =>
      services.fold(0.0, (sum, item) => sum + item.price);

  int get totalDurationMinutes =>
      services.fold(0, (sum, item) => sum + item.durationMinutes);

  /// "Saç Kesimi + Manikür" — kart/özet metinleri için.
  String get servicesLabel => services.map((item) => item.name).join(' + ');

  bool isServiceSelected(int index) => serviceIndexes.contains(index);

  String? get staffName =>
      staffIndex == null || staffIndex == -1 ? null : salon.staff[staffIndex!].fullName;

  bool canProceed() {
    if (submitting) return false;
    switch (step) {
      case 0:
        return serviceIndexes.isNotEmpty;
      case 1:
        return staffIndex != null;
      case 2:
        return time != null;
      case 3:
        return true;
      default:
        return false;
    }
  }

  BookingState copyWith({
    int? step,
    List<int>? serviceIndexes,
    Object? staffIndex = _unset,
    DateTime? date,
    Object? time = _unset,
    List<BookingSlot>? slots,
    bool? loadingSlots,
    bool? submitting,
    Object? error = _unset,
  }) =>
      BookingState(
        salon: salon,
        step: step ?? this.step,
        serviceIndexes: serviceIndexes ?? this.serviceIndexes,
        staffIndex:
            identical(staffIndex, _unset) ? this.staffIndex : staffIndex as int?,
        date: date ?? this.date,
        time: identical(time, _unset) ? this.time : time as String?,
        slots: slots ?? this.slots,
        loadingSlots: loadingSlots ?? this.loadingSlots,
        submitting: submitting ?? this.submitting,
        error: identical(error, _unset) ? this.error : error as String?,
      );
}

class BookingNotifier extends AsyncNotifier<BookingState> {
  final String salonId;
  BookingNotifier(this.salonId);

  /// Uçuştaki availability isteğinin anahtarı (date|services|staff). Aynı
  /// slot değişimi için ikinci çağrı yok sayılır (#38).
  String? _slotsRequestKey;

  /// Her yeni turda artar: geç dönen eski yanıt yeni state'i ezemez.
  int _slotsRequestSeq = 0;

  @override
  Future<BookingState> build() async {
    final result = await getIt<GetSalonDetailUseCase>()(salonId);
    return result.fold(
      (failure) => throw failure,
      (salon) => BookingState(
        salon: salon,
        date: DateTime.now().add(const Duration(days: 1)),
      ),
    );
  }

  BookingState? get _current => state.asData?.value;

  /// Hizmeti seçime ekler/çıkarır. Seçim değişince çalışan, saat ve slotlar
  /// sıfırlanır: toplam süre değiştiği için eski saatler geçersizdir.
  void toggleService(int index) {
    final s = _current;
    if (s == null) return;

    final selected = [...s.serviceIndexes];
    if (selected.contains(index)) {
      selected.remove(index);
    } else {
      if (selected.length >= maxServicesPerBooking) return;
      selected.add(index);
    }

    state = AsyncData(s.copyWith(
      serviceIndexes: selected,
      staffIndex: null,
      time: null,
      slots: const [],
      error: null,
    ));
  }

  void selectStaff(int index) {
    final s = _current;
    if (s == null) return;
    state = AsyncData(s.copyWith(staffIndex: index, time: null, slots: const [], error: null));
  }

  void selectTime(String time) {
    final s = _current;
    if (s == null) return;
    state = AsyncData(s.copyWith(time: time));
  }

  void nextStep() {
    final s = _current;
    if (s == null) return;
    final next = s.step + 1;
    state = AsyncData(s.copyWith(step: next));
    if (next == 2) loadSlots();
  }

  void backStep() {
    final s = _current;
    if (s == null || s.step == 0) return;
    state = AsyncData(s.copyWith(step: s.step - 1, error: null));
  }

  Future<void> setDate(DateTime date) async {
    final s = _current;
    if (s == null) return;
    state = AsyncData(s.copyWith(date: date, time: null, slots: const []));
    await loadSlots();
  }

  Future<void> loadSlots() async {
    final s = _current;
    if (s == null) return;
    final services = s.services;
    if (services.isEmpty) return;

    // Seçilen hizmetlerin tamamını sunan kimse yoksa istek atılmaz.
    if (capableStaffIndexes(s.salon, services).isEmpty) {
      state = AsyncData(s.copyWith(loadingSlots: false, slots: const [], error: null));
      return;
    }

    // "Herhangi bir personel" -> `staffId: null`: sunucu yetkin havuzun
    // birleşimini TEK yanıtta hesaplar (staffId opsiyonel, bkz. apps/api
    // getAvailableSlots). Personel çarpı sayıda istek atılmaz (#38).
    final staffId = resolveStaffIdForRequest(salon: s.salon, staffIndex: s.staffIndex);
    final serviceIds = services.map((service) => service.id).toList();
    final date = _dateToString(s.date);

    // Aynı slot değişimi için tek tur: `nextStep()` ve ekranın kendi çağrısı
    // üst üste binse de ikinci istek atılmaz.
    final requestKey = '$date|${serviceIds.join(',')}|${staffId ?? 'any'}';
    if (_slotsRequestKey == requestKey) return;

    _slotsRequestKey = requestKey;
    final seq = ++_slotsRequestSeq;
    state = AsyncData(s.copyWith(loadingSlots: true, slots: const [], time: null));

    final result = await getIt<GetAvailableSlotsUseCase>()(
      salonId: salonId,
      staffId: staffId,
      serviceIds: serviceIds,
      date: date,
    );

    // Daha yeni bir tur başladıysa bu (geç kalan) yanıt yok sayılır.
    if (seq != _slotsRequestSeq) return;
    _slotsRequestKey = null;

    final cur = _current;
    if (cur == null) return;

    result.fold(
      // Hata "boş saat" gibi gosterilmez: 429/ağ hatası retry ile görünür (#38).
      (failure) => state = AsyncData(
        cur.copyWith(loadingSlots: false, slots: const [], error: failure.displayMessage),
      ),
      (slots) => state = AsyncData(
        cur.copyWith(loadingSlots: false, slots: mergeSlots([slots]), error: null),
      ),
    );
  }

  /// Başarılıysa appointment id döner, hata durumunda null.
  ///
  /// `texts` hatırlatma bildiriminin dilini belirler: planlama anında hangi dil
  /// ekranda açıksa bildirim de o dilde kurulur (#40).
  Future<String?> submit(String note, {required S texts}) async {
    final s = _current;
    if (s == null) return null;
    final services = s.services;
    final time = s.time;
    if (services.isEmpty || time == null) return null;

    state = AsyncData(s.copyWith(submitting: true, error: null));

    final result = await getIt<CreateBookingUseCase>()(
      salonId: salonId,
      staffId: resolveStaffIdForRequest(salon: s.salon, staffIndex: s.staffIndex),
      serviceIds: services.map((service) => service.id).toList(),
      date: _dateToString(s.date),
      startTime: time,
      note: note.trim().isEmpty ? null : note.trim(),
    );

    return result.fold(
      (failure) {
        final cur = _current;
        if (cur != null) {
          state = AsyncData(
            cur.copyWith(error: failure.localizedIn(texts), submitting: false),
          );
        }
        return null;
      },
      (appointmentId) async {
        final cur = _current;
        if (cur != null) state = AsyncData(cur.copyWith(submitting: false));

        ref.read(appointmentsProvider.notifier).refresh();

        final timeParts = time.split(':');
        final appointmentDateTime = DateTime(
          s.date.year,
          s.date.month,
          s.date.day,
          int.parse(timeParts[0]),
          int.parse(timeParts[1]),
        );

        await NotificationService.scheduleAppointmentReminder(
          appointmentId: appointmentId,
          salonName: s.salon.name,
          serviceName: s.servicesLabel,
          appointmentDateTime: appointmentDateTime,
          texts: texts,
        );

        return appointmentId;
      },
    );
  }

  static String _dateToString(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Çoklu çalışanların boş saatlerini tek listede birleştirir.
List<BookingSlot> mergeSlots(List<List<BookingSlot>> perStaff) {
  final byTime = <String, BookingSlot>{};
  for (final slots in perStaff) {
    for (final slot in slots) {
      final existing = byTime[slot.time];
      if (existing == null || (slot.available && !existing.available)) {
        byTime[slot.time] = slot;
      }
    }
  }
  final merged = byTime.values.toList();
  merged.sort((a, b) => a.time.compareTo(b.time));
  return merged;
}

final bookingProvider =
    AsyncNotifierProvider.family<BookingNotifier, BookingState, String>(
      BookingNotifier.new,
    );
