import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/features/notifications/data/notification_preferences_store.dart';
import 'package:salon_app/features/notifications/domain/entities/notification_event.dart';
import 'package:salon_app/features/notifications/domain/entities/notification_item.dart';
import 'package:salon_app/features/notifications/domain/entities/notification_page.dart';
import 'package:salon_app/features/notifications/domain/entities/notification_preferences.dart';

import 'notification_fake_api.dart';
import 'preferences_fake.dart';

NotificationItem _item(String id, String? event, {bool isRead = false}) => NotificationItem(
      id: id,
      title: 'sunucu başlığı',
      body: 'sunucu gövdesi',
      type: 'APPOINTMENT',
      data: event == null ? null : {'event': event, 'customerName': 'Ayşe'},
      isRead: isRead,
    );

void main() {
  group('NotificationPreferences (#4)', () {
    test('varsayılan: her olay açık, bilinmeyen olay her zaman görünür', () {
      const prefs = NotificationPreferences.all;

      expect(prefs.appointmentCreated, true);
      expect(prefs.appointmentCancelled, true);
      expect(prefs.reviewCreated, true);
      expect(prefs.shows(NotificationEvent.appointmentCreated), true);
      expect(prefs.shows(NotificationEvent.appointmentCancelled), true);
      expect(prefs.shows(NotificationEvent.reviewCreated), true);
      expect(prefs.shows('legacy.unknown'), true);
      expect(prefs.shows(null), true);
    });

    test('kapatılan olay gizlenir, diğerleri açık kalır', () {
      const prefs = NotificationPreferences(appointmentCancelled: false);

      expect(prefs.shows(NotificationEvent.appointmentCancelled), false);
      expect(prefs.shows(NotificationEvent.appointmentCreated), true);
      expect(prefs.shows(NotificationEvent.reviewCreated), true);
    });

    test('JSON gidiş-dönüşü eksik anahtarları açık varsayılana düşürür', () {
      final restored = NotificationPreferences.fromJson({
        NotificationEvent.appointmentCancelled: false,
        'bilinmeyen': true,
      });

      expect(restored.appointmentCancelled, false);
      expect(restored.appointmentCreated, true);
      expect(restored.reviewCreated, true);
    });

    test('bildirim merkezi tercihlerin kapattığı olayları filtreler', () {
      final page = NotificationPage(
        items: [
          _item('n1', NotificationEvent.appointmentCreated),
          _item('n2', NotificationEvent.appointmentCancelled),
          _item('n3', NotificationEvent.reviewCreated),
          _item('n4', null),
        ],
        page: 1,
        totalPages: 2,
        total: 40,
      );

      final visible = page.filteredBy(
        const NotificationPreferences(appointmentCreated: false, appointmentCancelled: false),
      );

      expect(visible.items.map((n) => n.id), ['n3', 'n4']);
      // Sunucu sayfalama bilgisi korunur: filtre yalnız gösterimi daraltır.
      expect(visible.total, 40);
      expect(visible.totalPages, 2);
    });
  });

  group('NotificationPreferencesNotifier (#4 — cihazda kalıcılık)', () {
    ProviderContainer containerWith(MemoryNotificationPreferencesStore store) => ProviderContainer(
          overrides: [notificationPreferencesStoreProvider.overrideWithValue(store)],
        );

    test('tercih cihaz deposuna yazılır ve yeni oturumda geri okunur', () async {
      final store = MemoryNotificationPreferencesStore();
      final first = containerWith(store);
      await settle(() => first.read(notificationPreferencesProvider));

      await first.read(notificationPreferencesProvider.notifier).setAppointmentCreated(false);
      await first.read(notificationPreferencesProvider.notifier).setReviewCreated(false);

      expect(store.value.appointmentCreated, false);
      expect(store.value.reviewCreated, false);
      expect(store.writes, 2);
      first.dispose();

      // "Uygulama yeniden açıldı": aynı cihaz deposu yeni konteynerde okunur.
      final second = containerWith(store);
      addTearDown(second.dispose);
      await settle(() => second.read(notificationPreferencesProvider));

      final restored = second.read(notificationPreferencesProvider).requireValue;
      expect(restored.appointmentCreated, false);
      expect(restored.reviewCreated, false);
      expect(restored.appointmentCancelled, true);
    });

    test('depoda kayıt yokken tüm olaylar açık başlar', () async {
      final store = MemoryNotificationPreferencesStore();
      final container = containerWith(store);
      addTearDown(container.dispose);

      await settle(() => container.read(notificationPreferencesProvider));

      expect(container.read(notificationPreferencesProvider).requireValue, NotificationPreferences.all);
    });
  });
}
