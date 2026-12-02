import 'package:customer_app/core/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NotificationService.reminderIdFor (#33)', () {
    test('planlama ve iptal aynı randevu için aynı bildirim id`sini verir', () {
      // zoneSchedule ve cancel bu tek türetimi kullanır; farklı hesap, iptal
      // edilen randevunun hatırlatıcısını silmemek demekti.
      expect(
        NotificationService.reminderIdFor('appointment-1'),
        NotificationService.reminderIdFor('appointment-1'),
      );
    });

    test('aynı salondaki iki randevu farklı bildirim id`si alır', () {
      expect(
        NotificationService.reminderIdFor('appointment-1'),
        isNot(NotificationService.reminderIdFor('appointment-2')),
      );
    });

    test('salon id`sinden türetilen id gerçek randevu id`sininkinden farklıdır', () {
      expect(
        NotificationService.reminderIdFor('salon-1'),
        isNot(NotificationService.reminderIdFor('appointment-1')),
      );
    });
  });
}
