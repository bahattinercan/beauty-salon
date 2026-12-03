import 'package:salon_app/features/notifications/data/notification_preferences_store.dart';
import 'package:salon_app/features/notifications/domain/entities/notification_preferences.dart';

/// Cihaz deposunun sahte karşılığı: tercihler bellekte tutulur, iki ayrı
/// `ProviderContainer` aynı örneği paylaşınca "uygulama yeniden açıldı" senaryosu
/// kurulabilir.
class MemoryNotificationPreferencesStore implements NotificationPreferencesStore {
  NotificationPreferences value;

  MemoryNotificationPreferencesStore([this.value = NotificationPreferences.all]);

  int writes = 0;

  @override
  Future<NotificationPreferences> read() async => value;

  @override
  Future<void> write(NotificationPreferences preferences) async {
    writes += 1;
    value = preferences;
  }
}
