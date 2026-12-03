import '../../../../core/l10n/app_strings.dart';
import '../../domain/entities/notification_event.dart';
import '../../domain/entities/notification_item.dart';

/// #4 — Bilinen olayların başlık ve gövdesi aktif dilde kurulur.
///
/// Sunucu kaydı metin de taşır (API'nin diğer kullanıcı metinleri gibi Türkçe
/// varsayılan); o metin yalnız bilinmeyen olaylarda gösterilir. Böylece
/// bildirim merkezi her iki dilde de doğru metni basar.
class NotificationText {
  final String title;
  final String body;

  const NotificationText(this.title, this.body);

  factory NotificationText.of(S s, NotificationItem item) {
    final name = item.dataString('customerName');
    final customer = (name == null || name.trim().isEmpty) ? s.customerFallback : name.trim();
    final when = [
      item.dataString('date'),
      item.dataString('startTime'),
    ].whereType<String>().where((part) => part.trim().isNotEmpty).join(' ');

    return switch (item.event) {
      NotificationEvent.appointmentCreated => NotificationText(
          s.notifAppointmentCreatedTitle,
          s.notifAppointmentCreatedBody(customer, when),
        ),
      NotificationEvent.appointmentCancelled => NotificationText(
          s.notifAppointmentCancelledTitle,
          s.notifAppointmentCancelledBody(customer, when),
        ),
      NotificationEvent.reviewCreated => NotificationText(
          s.notifReviewCreatedTitle,
          s.notifReviewCreatedBody(
            customer,
            int.tryParse(item.dataString('rating') ?? '') ?? 0,
          ),
        ),
      _ => NotificationText(item.title, item.body),
    };
  }
}
