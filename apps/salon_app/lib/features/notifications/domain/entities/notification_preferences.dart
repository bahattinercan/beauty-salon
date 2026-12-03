import 'notification_event.dart';

/// #4 — Bildirim tercihleri SUNUCUDA DEĞİL cihazda tutulur.
///
/// Her anahtar API'nin `data.event` değeriyle birebir eşleşir; bildirim merkezi
/// bu tercihlere göre süzer. Varsayılan: her olay açık. Bilinmeyen olaylar
/// (ör. `data.event` taşımayan eski kayıtlar) her zaman görünür kalır.
class NotificationPreferences {
  final bool appointmentCreated;
  final bool appointmentCancelled;
  final bool reviewCreated;

  const NotificationPreferences({
    this.appointmentCreated = true,
    this.appointmentCancelled = true,
    this.reviewCreated = true,
  });

  /// Hiçbir tercih kapatılmamış hâli (cihazda kayıt yokken de bu geçerli).
  static const NotificationPreferences all = NotificationPreferences();

  bool shows(String? event) => switch (event) {
        NotificationEvent.appointmentCreated => appointmentCreated,
        NotificationEvent.appointmentCancelled => appointmentCancelled,
        NotificationEvent.reviewCreated => reviewCreated,
        _ => true,
      };

  NotificationPreferences copyWith({
    bool? appointmentCreated,
    bool? appointmentCancelled,
    bool? reviewCreated,
  }) =>
      NotificationPreferences(
        appointmentCreated: appointmentCreated ?? this.appointmentCreated,
        appointmentCancelled: appointmentCancelled ?? this.appointmentCancelled,
        reviewCreated: reviewCreated ?? this.reviewCreated,
      );

  Map<String, bool> toJson() => {
        NotificationEvent.appointmentCreated: appointmentCreated,
        NotificationEvent.appointmentCancelled: appointmentCancelled,
        NotificationEvent.reviewCreated: reviewCreated,
      };

  /// Eksik anahtar varsayılana (açık) düşer; bilinmeyen anahtar yok sayılır.
  factory NotificationPreferences.fromJson(Map<String, dynamic> json) => NotificationPreferences(
        appointmentCreated: json[NotificationEvent.appointmentCreated] as bool? ?? true,
        appointmentCancelled: json[NotificationEvent.appointmentCancelled] as bool? ?? true,
        reviewCreated: json[NotificationEvent.reviewCreated] as bool? ?? true,
      );

  @override
  bool operator ==(Object other) =>
      other is NotificationPreferences &&
      other.appointmentCreated == appointmentCreated &&
      other.appointmentCancelled == appointmentCancelled &&
      other.reviewCreated == reviewCreated;

  @override
  int get hashCode => Object.hash(appointmentCreated, appointmentCancelled, reviewCreated);
}
