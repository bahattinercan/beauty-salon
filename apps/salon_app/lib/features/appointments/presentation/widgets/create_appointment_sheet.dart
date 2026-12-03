import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/l10n/error_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../services/data/services_provider.dart';
import '../../../staff/data/staff_provider.dart';
import '../../data/appointment_creation_provider.dart';
import '../../data/appointments_provider.dart';

/// #2 — Salon adına randevu formunun test anahtarları.
class CreateAppointmentKeys {
  const CreateAppointmentKeys._();

  static const openButton = Key('create-appointment-open');
  static const submitButton = Key('create-appointment-submit');
  static const noteField = Key('create-appointment-note');
  static const errorBox = Key('create-appointment-error');

  static Key customer(String id) => Key('create-appointment-customer-$id');
  static Key service(String id) => Key('create-appointment-service-$id');
  static Key staff(String id) => Key('create-appointment-staff-$id');
  static Key date(String isoDate) => Key('create-appointment-date-$isoDate');
  static Key slot(String time) => Key('create-appointment-slot-$time');
}

/// Müşteri + hizmet + çalışan + uygun saat seçip salon adına randevu açar.
///
/// Sıra zorunlu: çalışan listesi seçilen hizmeti sunanlarla, saat listesi ise
/// API'nin uygunluk yanıtıyla sınırlanır. Kayıt başarılıysa `pop(true)` döner;
/// çağıran ekran listeyi tazeler ve onay gösterir.
class CreateAppointmentSheet extends ConsumerStatefulWidget {
  final DateTime initialDate;

  const CreateAppointmentSheet({super.key, required this.initialDate});

  @override
  ConsumerState<CreateAppointmentSheet> createState() =>
      _CreateAppointmentSheetState();
}

class _CreateAppointmentSheetState extends ConsumerState<CreateAppointmentSheet> {
  static const _dayWindow = 14;

  final _noteCtrl = TextEditingController();

  SalonCustomer? _customer;
  SalonService? _service;
  StaffMember? _staff;
  late DateTime _date;
  late final DateTime _windowStart;
  String? _slot;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _date = DateUtils.dateOnly(widget.initialDate);
    _windowStart = _date;
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  static String isoDate(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  /// Seçim penceresi sabit: gün seçimi listeyi kaydırmaz.
  List<DateTime> get _days =>
      List.generate(_dayWindow, (i) => _windowStart.add(Duration(days: i)));

  Future<void> _submit() async {
    final s = S.of(context);
    final customer = _customer;
    final service = _service;
    final staff = _staff;
    final slot = _slot;

    if (customer == null || service == null || staff == null || slot == null) {
      setState(() => _error = s.createAppointmentMissingSelection);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ref.read(salonAppointmentsProvider.notifier).create(
            customerId: customer.id,
            serviceId: service.id,
            staffId: staff.id,
            date: isoDate(_date),
            startTime: slot,
            note: _noteCtrl.text,
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        // API'nin kendi mesajı korunur: dolu slot "genel hata" gibi görünmez.
        _error = errorText(s, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = S.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.createAppointmentTitle,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.close),
                  tooltip: s.dismiss,
                ),
              ],
            ),
            const SizedBox(height: 8),
            _sectionTitle(s.createAppointmentCustomer, c),
            _customerSection(s, c),
            _sectionTitle(s.createAppointmentService, c),
            _serviceSection(s, c),
            _sectionTitle(s.createAppointmentStaff, c),
            _staffSection(s, c),
            _sectionTitle(s.createAppointmentDate, c),
            _dateSection(s, c),
            _sectionTitle(s.createAppointmentTime, c),
            _slotSection(s, c),
            const SizedBox(height: 16),
            TextField(
              key: CreateAppointmentKeys.noteField,
              controller: _noteCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: s.createAppointmentNote,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                key: CreateAppointmentKeys.errorBox,
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: c.error.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: c.error.withValues(alpha: 0.4)),
                ),
                child: Text(_error!, style: TextStyle(fontSize: 12, color: c.error)),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                key: CreateAppointmentKeys.submitButton,
                onPressed: _saving ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(s.createAppointmentAction,
                        style: TextStyle(color: c.onPrimary, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String label, AppColors c) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: c.textSecondary,
          ),
        ),
      );

  Widget _hint(String text, AppColors c) => Text(
        text,
        style: TextStyle(fontSize: 12, color: c.textSecondary),
      );

  Widget _customerSection(S s, AppColors c) {
    final customersAsync = ref.watch(salonCustomersProvider);
    return customersAsync.when(
      loading: () => const SkeletonList(count: 1, itemHeight: 32),
      error: (e, _) => _hint(errorText(s, e), c),
      data: (customers) {
        if (customers.isEmpty) return _hint(s.createAppointmentNoCustomers, c);
        return _chipWrap(
          children: [
            for (final customer in customers)
              _chip(
                key: CreateAppointmentKeys.customer(customer.id),
                label: customer.fullName,
                selected: _customer?.id == customer.id,
                onTap: () => setState(() => _customer = customer),
                c: c,
              ),
          ],
        );
      },
    );
  }

  Widget _serviceSection(S s, AppColors c) {
    final servicesAsync = ref.watch(servicesProvider);
    return servicesAsync.when(
      loading: () => const SkeletonList(count: 1, itemHeight: 32),
      error: (e, _) => _hint(errorText(s, e), c),
      data: (services) {
        final active = services.where((service) => service.isActive).toList();
        if (active.isEmpty) return _hint(s.noServicesYet, c);
        return _chipWrap(
          children: [
            for (final service in active)
              _chip(
                key: CreateAppointmentKeys.service(service.id),
                label: service.name,
                selected: _service?.id == service.id,
                onTap: () => setState(() {
                  _service = service;
                  _staff = null;
                  _slot = null;
                }),
                c: c,
              ),
          ],
        );
      },
    );
  }

  Widget _staffSection(S s, AppColors c) {
    final staffAsync = ref.watch(staffProvider);
    final service = _service;
    if (service == null) return _hint(s.createAppointmentMissingSelection, c);

    return staffAsync.when(
      loading: () => const SkeletonList(count: 1, itemHeight: 32),
      error: (e, _) => _hint(errorText(s, e), c),
      data: (staff) {
        // Yalnızca seçilen hizmeti sunan aktif çalışanlar atanabilir (API kuralı).
        final capable = staff
            .where((member) => member.isActive && member.serviceIds.contains(service.id))
            .toList();
        if (capable.isEmpty) return _hint(s.createAppointmentNoStaff, c);
        return _chipWrap(
          children: [
            for (final member in capable)
              _chip(
                key: CreateAppointmentKeys.staff(member.id),
                label: member.fullName,
                selected: _staff?.id == member.id,
                onTap: () => setState(() {
                  _staff = member;
                  _slot = null;
                }),
                c: c,
              ),
          ],
        );
      },
    );
  }

  Widget _dateSection(S s, AppColors c) {
    return _chipWrap(
      children: [
        for (final day in _days)
          _chip(
            key: CreateAppointmentKeys.date(isoDate(day)),
            label: '${s.dayAbbreviations[day.weekday - 1]} '
                '${day.day.toString().padLeft(2, '0')}.${day.month.toString().padLeft(2, '0')}',
            selected: DateUtils.isSameDay(_date, day),
            onTap: () => setState(() {
              _date = day;
              _slot = null;
            }),
            c: c,
          ),
      ],
    );
  }

  Widget _slotSection(S s, AppColors c) {
    final service = _service;
    final staff = _staff;
    if (service == null || staff == null) {
      return _hint(s.createAppointmentMissingSelection, c);
    }

    final slotsAsync = ref.watch(availableSlotsProvider(
      SlotQuery(serviceId: service.id, staffId: staff.id, date: isoDate(_date)),
    ));

    return slotsAsync.when(
      loading: () => const SkeletonList(count: 1, itemHeight: 32),
      // Uygunluk ucu 400/404 dönebilir (kapalı gün, salona ait olmayan hizmet):
      // sunucu metni olduğu gibi gösterilir.
      error: (e, _) => _hint(errorText(s, e), c),
      data: (slots) {
        final available = slots.where((slot) => slot.available).toList();
        if (available.isEmpty) return _hint(s.createAppointmentNoSlots, c);
        return _chipWrap(
          children: [
            for (final slot in available)
              _chip(
                key: CreateAppointmentKeys.slot(slot.time),
                label: slot.time,
                selected: _slot == slot.time,
                onTap: () => setState(() => _slot = slot.time),
                c: c,
              ),
          ],
        );
      },
    );
  }

  Widget _chipWrap({required List<Widget> children}) => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: children,
      );

  Widget _chip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required AppColors c,
  }) {
    return GestureDetector(
      key: key,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? c.primary : c.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: selected ? c.primary : c.secondaryDark),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: selected ? c.onPrimary : c.textPrimary,
          ),
        ),
      ),
    );
  }
}
