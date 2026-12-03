import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/core/network/api_provider.dart';
import 'package:salon_app/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:salon_app/features/notifications/presentation/widgets/notification_card.dart';

import 'notification_fake_api.dart';

/// #21 — bildirimler alanında hardcoded Türkçe metin kalmadığını iki dilde ölçer.
Widget harness(FakeNotificationApi api, String lang, Widget child) => ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(api.client())],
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

void main() {
  group('NotificationsScreen yerelleştirme (#21)', () {
    testWidgets('Türkçe: başlık, boş durum ve ipucu Türkçe', (tester) async {
      final api = FakeNotificationApi((o) => jsonResponse(o, pageBody(const [])));

      await tester.pumpWidget(harness(api, 'tr', const NotificationsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Bildirimler'), findsOneWidget);
      expect(find.text('Henüz bildiriminiz yok'), findsOneWidget);
      expect(find.text('Randevu ve yorum hareketleri burada görünecek.'), findsOneWidget);
      expect(find.text('No notifications yet'), findsNothing);
    });

    testWidgets('İngilizce: aynı ekran Türkçe metin basmaz', (tester) async {
      final api = FakeNotificationApi(
        (o) => jsonResponse(
          o,
          pageBody([
            notificationJson(id: 'n1', isRead: false),
          ]),
        ),
      );

      await tester.pumpWidget(harness(api, 'en', const NotificationsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Notifications'), findsWidgets);
      expect(find.text('Bildirimler'), findsNothing);
      // Okunmamış olduğu için "tümünü okundu işaretle" düğmesi İngilizce ad taşır.
      expect(find.byTooltip('Mark all as read'), findsOneWidget);
      expect(find.byTooltip('Tümünü okundu işaretle'), findsNothing);
      expect(find.byType(NotificationCard), findsOneWidget);
    });

    testWidgets('İngilizce boş durum metni İngilizce', (tester) async {
      final api = FakeNotificationApi((o) => jsonResponse(o, pageBody(const [])));

      await tester.pumpWidget(harness(api, 'en', const NotificationsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('No notifications yet'), findsOneWidget);
      expect(find.text('Appointment and review activity will appear here.'), findsOneWidget);
      expect(find.text('Henüz bildiriminiz yok'), findsNothing);
    });

    testWidgets('Türkçe: "tümünü okundu işaretle" Türkçe ad taşır', (tester) async {
      final api = FakeNotificationApi(
        (o) => jsonResponse(o, pageBody([notificationJson(id: 'n1', isRead: false)])),
      );

      await tester.pumpWidget(harness(api, 'tr', const NotificationsScreen()));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Tümünü okundu işaretle'), findsOneWidget);
      expect(find.byTooltip('Mark all as read'), findsNothing);
    });

    testWidgets('İngilizce: load-more düğmesi İngilizce sayı biçimini kullanır', (tester) async {
      final api = FakeNotificationApi(
        (o) => jsonResponse(
          o,
          pageBody(
            [notificationJson(id: 'n1')],
            page: 1,
            totalPages: 3,
            total: 4,
          ),
        ),
      );

      await tester.pumpWidget(harness(api, 'en', const NotificationsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Show more (3)'), findsOneWidget);
      expect(find.textContaining('Daha fazla göster'), findsNothing);
    });
  });
}
