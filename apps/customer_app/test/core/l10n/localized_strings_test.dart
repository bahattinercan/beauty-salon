import 'package:customer_app/core/error/failures.dart';
import 'package:customer_app/core/extensions/datetime_extensions.dart';
import 'package:customer_app/core/extensions/error_extensions.dart';
import 'package:customer_app/core/l10n/app_strings.dart';
import 'package:customer_app/core/services/notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Türkçe'ye özgü karakterler: İngilizce metinde bulunmamalı.
final turkishOnlyLetters = RegExp('[çğıİöşüÇĞÖŞÜ]');

const locales = [Locale('tr'), Locale('en')];

const delegates = [
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

/// Ekranda görünen metinleri toplayan sonda widget'ı.
class _LocaleProbe extends StatelessWidget {
  final DateTime threeDaysAgo;
  final DateTime oneWeekAgo;
  final DateTime twoMonthsAgo;
  final String serviceName;

  const _LocaleProbe({
    required this.serviceName,
    required this.threeDaysAgo,
    required this.oneWeekAgo,
    required this.twoMonthsAgo,
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      body: Column(
        children: [
          Text(const NetworkFailure().localizedMessage(context)),
          Text(const UnauthorizedFailure().localizedMessage(context)),
          Text(const LocationPermissionDeniedFailure().localizedMessage(context)),
          Text(const ImagePickFailure().localizedMessage(context)),
          Text(DateTime.now().timeAgo(s)), // "Bugün"/"Today"
          Text(threeDaysAgo.timeAgo(s)),
          Text(oneWeekAgo.timeAgo(s)),
          Text(twoMonthsAgo.timeAgo(s)),
          Text(s.reminderTitle),
          Text(s.reminderBody('Elegance', serviceName)),
        ],
      ),
    );
  }
}

void main() {
  final now = DateTime.now();
  final threeDaysAgo = now.subtract(const Duration(days: 3));
  final oneWeekAgo = now.subtract(const Duration(days: 7));
  final twoMonthsAgo = now.subtract(const Duration(days: 62));

  Future<void> pumpProbe(
    WidgetTester tester,
    Locale locale, {
    String serviceName = 'Haircut',
  }) async {
    S.resetCurrentLanguage();
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: locales,
        localizationsDelegates: delegates,
        home: _LocaleProbe(
          threeDaysAgo: threeDaysAgo,
          oneWeekAgo: oneWeekAgo,
          twoMonthsAgo: twoMonthsAgo,
          serviceName: serviceName,
        ),
      ),
    );
    await tester.pump();
  }

  group('Failure metinleri — dil (#40)', () {
    testWidgets('en: hata metinleri İngilizce ve Türkçe karakter içermez', (tester) async {
      await pumpProbe(tester, const Locale('en'));

      expect(find.text('No internet connection'), findsOneWidget);
      expect(find.text('Your session has expired'), findsOneWidget);
      expect(find.text('Location permission denied'), findsOneWidget);
      expect(find.text('Could not select the photo'), findsOneWidget);

      for (final text in tester.widgetList<Text>(find.byType(Text))) {
        expect(turkishOnlyLetters.hasMatch(text.data ?? ''), isFalse,
            reason: 'İngilizce yerelde Türkçe metin sızdı: "${text.data}"');
      }
    });

    testWidgets('tr: hata metinleri Türkçe kalır (regresyon yok)', (tester) async {
      await pumpProbe(tester, const Locale('tr'));

      expect(find.text('İnternet bağlantısı yok'), findsOneWidget);
      expect(find.text('Oturum süresi doldu'), findsOneWidget);
      expect(find.text('Konum izni reddedildi'), findsOneWidget);
      expect(find.text('Fotoğraf seçilemedi'), findsOneWidget);
    });

    testWidgets('displayMessage (bağlamsız) son çözülen dili izler', (tester) async {
      await pumpProbe(tester, const Locale('en'));
      expect(const NetworkFailure().displayMessage, 'No internet connection');

      await pumpProbe(tester, const Locale('tr'));
      expect(const NetworkFailure().displayMessage, 'İnternet bağlantısı yok');
    });

    test('server türü API mesajını korur, boşsa genel metne düşer', () {
      expect(
        const ServerFailure('Bu hizmet bulunamadı').localizedIn(const S.forLanguage('en')),
        'Bu hizmet bulunamadı',
      );
      expect(
        const ServerFailure().localizedIn(const S.forLanguage('en')),
        'Something went wrong',
      );
      expect(
        const CacheFailure().localizedIn(const S.forLanguage('en')),
        'Saved data could not be read',
      );
    });
  });

  group('Göreli zaman — dil (#40)', () {
    testWidgets('en: "Today" / "3 days ago" / "1 week ago" / "2 months ago"', (tester) async {
      await pumpProbe(tester, const Locale('en'));

      expect(find.text('Today'), findsOneWidget);
      expect(find.text('3 days ago'), findsOneWidget);
      expect(find.text('1 week ago'), findsOneWidget);
      expect(find.text('2 months ago'), findsOneWidget);
      expect(find.text('3 gün önce'), findsNothing);
    });

    testWidgets('tr: "Bugün" / "3 gün önce"', (tester) async {
      await pumpProbe(tester, const Locale('tr'), serviceName: 'Saç Kesimi');

      expect(find.text('Bugün'), findsOneWidget);
      expect(find.text('3 gün önce'), findsOneWidget);
      expect(find.text('1 hafta önce'), findsOneWidget);
      expect(find.text('2 ay önce'), findsOneWidget);
    });
  });

  group('Yerel hatırlatıcı metni — dil (#40)', () {
    testWidgets('planlama anında ekrandaki dil kullanılır', (tester) async {
      await pumpProbe(tester, const Locale('en'));

      expect(find.text('Your appointment is coming up'), findsOneWidget);
      expect(find.text('Elegance — your Haircut appointment is in 1 hour!'),
          findsOneWidget);
      expect(S.forLanguage('en').reminderChannelName, 'Appointment reminders');
    });

    test('kanal id dili taşır (kanal adı Android tarafında sabitlenir)', () {
      expect(NotificationService.channelIdFor('en'), 'appointments_reminder_en');
      expect(NotificationService.channelIdFor('tr'), 'appointments_reminder_tr');
    });

    test('tr metni Türkçe kalır', () {
      const s = S.forLanguage('tr');
      expect(s.reminderTitle, 'Randevunuz yaklaşıyor');
      expect(s.reminderBody('Elegance', 'Saç Kesimi'),
          'Elegance — Saç Kesimi randevunuz 1 saat sonra!');
    });
  });
}
