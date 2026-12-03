import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../domain/entities/notification_preferences.dart';

/// Cihaz deposu. Mevcut soyutlama `flutter_secure_storage` (tema ve dil de aynı
/// depoyu kullanır); testler bunu sahte bir depo ile değiştirir.
abstract class NotificationPreferencesStore {
  Future<NotificationPreferences> read();
  Future<void> write(NotificationPreferences preferences);
}

class SecureNotificationPreferencesStore implements NotificationPreferencesStore {
  static const storageKey = 'notification_preferences';

  final FlutterSecureStorage _storage;

  const SecureNotificationPreferencesStore([this._storage = const FlutterSecureStorage()]);

  @override
  Future<NotificationPreferences> read() async {
    final raw = await _storage.read(key: storageKey);
    if (raw == null || raw.isEmpty) return NotificationPreferences.all;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return NotificationPreferences.all;
      return NotificationPreferences.fromJson(Map<String, dynamic>.from(decoded));
    } on FormatException {
      // Bozuk kayıt kullanıcıyı kilitlemesin: varsayılana dön.
      return NotificationPreferences.all;
    }
  }

  @override
  Future<void> write(NotificationPreferences preferences) =>
      _storage.write(key: storageKey, value: jsonEncode(preferences.toJson()));
}

final notificationPreferencesStoreProvider = Provider<NotificationPreferencesStore>(
  (ref) => const SecureNotificationPreferencesStore(),
);

final notificationPreferencesProvider =
    AsyncNotifierProvider<NotificationPreferencesNotifier, NotificationPreferences>(
  NotificationPreferencesNotifier.new,
);

class NotificationPreferencesNotifier extends AsyncNotifier<NotificationPreferences> {
  @override
  Future<NotificationPreferences> build() =>
      ref.read(notificationPreferencesStoreProvider).read();

  Future<void> setAppointmentCreated(bool value) =>
      _save(_current.copyWith(appointmentCreated: value));

  Future<void> setAppointmentCancelled(bool value) =>
      _save(_current.copyWith(appointmentCancelled: value));

  Future<void> setReviewCreated(bool value) => _save(_current.copyWith(reviewCreated: value));

  NotificationPreferences get _current =>
      state.asData?.value ?? NotificationPreferences.all;

  /// Ekranı bekletmeden yeni değeri yayınlar, sonra cihaza yazar: tercih
  /// uygulama yeniden açıldığında da geçerli olur.
  Future<void> _save(NotificationPreferences next) async {
    state = AsyncData(next);
    await ref.read(notificationPreferencesStoreProvider).write(next);
  }
}
