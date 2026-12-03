import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tz;

import '../l10n/app_strings.dart';

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();

  /// Kanal adı Android'de kanal ilk oluşturulduğunda sabitlenir; dil
  /// değişince eski ad kalmasın diye kanal **dile göre** ayrı açılır (#40).
  static String channelIdFor(String languageCode) =>
      'appointments_reminder_$languageCode';

  /// Planlama ve iptal AYNI türetimi kullanmalı: iki farklı id hesabı, iptal
  /// edilen randevunun hatırlatıcısını silmemek demek (#33).
  static int reminderIdFor(String appointmentId) => appointmentId.hashCode.abs();

  static Future<void> init() async {
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    // iOS izinleri init'te istenmez (aşağıda ensurePermissions).
    const iosSettings = DarwinInitializationSettings();
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );
    await _plugin.initialize(settings);
  }

  /// Bildirim izinleri UYGULAMA AÇILIŞINDA değil, hatırlatma gerçekten
  /// planlanırken istenir. Cihazda ölçülen sorun: `main()` içindeki `init()`
  /// daha ürün görünmeden Android bildirim + tam alarm dialoglarını
  /// açıyordu (kullanıcı bağlamsız iki izin sorusu görüyordu).
  static Future<void> ensurePermissions() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestExactAlarmsPermission();

    await _plugin
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  }

  /// Kanal adı, başlık ve gövde planlama anında **çağıranın dilinden** gelir
  /// (`texts`): uygulama dili ile bildirim dili ayrışmaz (#40).
  static Future<void> scheduleAppointmentReminder({
    required String appointmentId,
    required String salonName,
    required String serviceName,
    required DateTime appointmentDateTime,
    required S texts,
  }) async {
    final reminderTime = appointmentDateTime.subtract(const Duration(hours: 1));
    if (reminderTime.isBefore(DateTime.now())) return;

    // İzinler tam bu noktada sorulur: kullanıcı az önce randevusunu onayladı,
    // "neden soruyorsun" bağlamı ortada.
    await ensurePermissions();

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelIdFor(texts.lang),
        texts.reminderChannelName,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    await _plugin.zonedSchedule(
      reminderIdFor(appointmentId),
      texts.reminderTitle,
      texts.reminderBody(salonName, serviceName),
      tz.TZDateTime.from(reminderTime, tz.local),
      details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  static Future<void> cancelReminder(String appointmentId) async {
    await _plugin.cancel(reminderIdFor(appointmentId));
  }
}
