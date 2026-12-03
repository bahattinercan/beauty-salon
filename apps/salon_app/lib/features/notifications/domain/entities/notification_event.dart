/// #4 — Sunucunun `data.event` alanına yazdığı olay anahtarları.
///
/// API (`apps/api/src/utils/notificationEvents.js`) ile istemci aynı sabitleri
/// kullanır: tercih filtreleri ve yerelleştirme bu anahtarlara bakar. `data.event`
/// taşımayan eski kayıtlar bilinmeyen olay sayılır ve her zaman görünür.
class NotificationEvent {
  const NotificationEvent._();

  static const appointmentCreated = 'appointment.created';
  static const appointmentCancelled = 'appointment.cancelled';
  static const reviewCreated = 'review.created';
}
