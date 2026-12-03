import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/core/network/api_provider.dart';
import 'package:salon_app/features/notifications/data/notification_preferences_store.dart';
import 'package:salon_app/features/notifications/domain/entities/notification_event.dart';
import 'package:salon_app/features/notifications/domain/entities/notification_preferences.dart';
import 'package:salon_app/features/notifications/presentation/screens/notification_settings_screen.dart';
import 'package:salon_app/features/notifications/presentation/screens/notifications_screen.dart';

import 'notification_fake_api.dart';
import 'preferences_fake.dart';

Widget _harness({
  required Widget child,
  required MemoryNotificationPreferencesStore store,
  FakeNotificationApi? api,
  String lang = 'tr',
}) =>
    ProviderScope(
      overrides: [
        notificationPreferencesStoreProvider.overrideWithValue(store),
        if (api != null) apiClientProvider.overrideWithValue(api.client()),
      ],
      child: MaterialApp(
        locale: Locale(lang),
        supportedLocales: const [Locale('tr'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: child,
      ),
    );

FakeNotificationApi _feedApi() => FakeNotificationApi(
      (o) => jsonResponse(
        o,
        pageBody([
          notificationJson(
            id: 'n1',
            data: {
              'event': NotificationEvent.appointmentCreated,
              'customerName': 'Ayşe Yıldız',
              'date': '2026-02-11',
              'startTime': '10:00',
            },
          ),
          notificationJson(
            id: 'n2',
            data: {
              'event': NotificationEvent.appointmentCancelled,
              'customerName': 'Mehmet Kaya',
              'date': '2026-02-12',
              'startTime': '14:00',
            },
          ),
          notificationJson(
            id: 'n3',
            type: 'REVIEW',
            data: {
              'event': NotificationEvent.reviewCreated,
              'customerName': 'Zeynep Demir',
              'rating': 4,
            },
          ),
        ]),
      ),
    );

void main() {
  group('Bildirim ayarları ekranı (#4)', () {
    testWidgets('üç olay anahtarı gösterilir ve kapatma cihaz deposuna yazılır', (tester) async {
      final store = MemoryNotificationPreferencesStore();

      await tester.pumpWidget(_harness(
        store: store,
        child: const NotificationSettingsScreen(),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Bildirim Ayarları'), findsOneWidget);
      expect(find.byKey(NotificationSettingsKeys.appointmentCreated), findsOneWidget);
      expect(find.byKey(NotificationSettingsKeys.appointmentCancelled), findsOneWidget);
      expect(find.byKey(NotificationSettingsKeys.reviewCreated), findsOneWidget);

      await tester.tap(find.byKey(NotificationSettingsKeys.reviewCreated));
      await tester.pumpAndSettle();

      expect(store.value.reviewCreated, false);
      expect(store.value.appointmentCreated, true);
      expect(store.writes, 1);
      final tile = tester.widget<SwitchListTile>(
        find.byKey(NotificationSettingsKeys.reviewCreated),
      );
      expect(tile.value, false);
    });

    testWidgets('depodaki tercih ekranda açık başlangıç durumu olarak okunur', (tester) async {
      final store = MemoryNotificationPreferencesStore(
        const NotificationPreferences(appointmentCancelled: false),
      );

      await tester.pumpWidget(_harness(
        store: store,
        child: const NotificationSettingsScreen(),
      ));
      await tester.pumpAndSettle();

      expect(
        tester.widget<SwitchListTile>(find.byKey(NotificationSettingsKeys.appointmentCancelled)).value,
        false,
      );
      expect(
        tester.widget<SwitchListTile>(find.byKey(NotificationSettingsKeys.appointmentCreated)).value,
        true,
      );
    });
  });

  group('Bildirim merkezi tercihleri uygular (#4)', () {
    testWidgets('kapatılan olay listede görünmez', (tester) async {
      final store = MemoryNotificationPreferencesStore(
        const NotificationPreferences(appointmentCancelled: false),
      );

      await tester.pumpWidget(_harness(
        store: store,
        api: _feedApi(),
        child: const NotificationsScreen(),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Ayşe Yıldız, 2026-02-11 10:00 için randevu oluşturdu.'), findsOneWidget);
      expect(find.text('Zeynep Demir salonunuza 5 üzerinden 4 puan verdi.'), findsOneWidget);
      expect(find.text('Mehmet Kaya, 2026-02-12 14:00 randevusunu iptal etti.'), findsNothing);
    });

    testWidgets('tüm olaylar kapalıysa gizlendiği açıklanır', (tester) async {
      final store = MemoryNotificationPreferencesStore(
        const NotificationPreferences(
          appointmentCreated: false,
          appointmentCancelled: false,
          reviewCreated: false,
        ),
      );

      await tester.pumpWidget(_harness(
        store: store,
        api: _feedApi(),
        child: const NotificationsScreen(),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Bildirimlerin tümü ayarlarınızla gizlenmiş'), findsOneWidget);
      expect(find.textContaining('için randevu oluşturdu'), findsNothing);
    });

    testWidgets('İngilizce dilde olay metni İngilizce kurulur', (tester) async {
      final store = MemoryNotificationPreferencesStore();

      await tester.pumpWidget(_harness(
        store: store,
        api: _feedApi(),
        lang: 'en',
        child: const NotificationsScreen(),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Ayşe Yıldız booked an appointment on 2026-02-11 10:00.'), findsOneWidget);
      expect(find.text('Mehmet Kaya cancelled the appointment on 2026-02-12 14:00.'), findsOneWidget);
      expect(find.text('Zeynep Demir rated your salon 4 out of 5.'), findsOneWidget);
    });

    testWidgets('merkezden ayarlar ekranı açılır', (tester) async {
      final store = MemoryNotificationPreferencesStore();

      await tester.pumpWidget(_harness(
        store: store,
        api: _feedApi(),
        child: const NotificationsScreen(),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Bildirim Ayarları'));
      await tester.pumpAndSettle();

      expect(find.byType(NotificationSettingsScreen), findsOneWidget);
      expect(find.byKey(NotificationSettingsKeys.reviewCreated), findsOneWidget);
    });
  });
}
