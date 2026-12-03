import '../../../../core/l10n/app_strings.dart';

/// #32 — Appointment-only copy. The shared `S` file is owned by another change,
/// so the same mechanism (`S.of(context)` plus `isEn`) is extended here instead
/// of adding keys to it.
extension AppointmentsStrings on S {
  String get appointmentsCancelFailed =>
      isEn ? 'Could not cancel the appointment' : 'Randevu iptal edilemedi';

  String get appointmentsCancelReasonHint =>
      isEn ? 'Reason (optional)' : 'İptal nedeni (isteğe bağlı)';
}
