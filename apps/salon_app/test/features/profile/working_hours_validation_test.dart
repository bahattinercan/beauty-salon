import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/features/profile/presentation/widgets/working_hours_sheet.dart';
import 'package:salon_app/features/salon/data/salon_provider.dart';

/// #9 — çalışma saatleri kaydı öncesi doğrulama.
///
/// Kapsam: geçerli aralık kaydedilir; eşit ve ters aralık kaydı ENGELLER (istek
/// atılmaz, sayfa kapanmaz, düzenlemeler korunur); kapalı gün aralık istemez;
/// hata doğru GÜNÜN satırında gösterilir (ilk hatada durup diğerini gizlemez).
///
/// Doğrulama saf fonksiyondan (`workingHoursErrors`) gelir; burada kullanıcı
/// akışı (kaydet düğmesi) ve gün bazlı hata yerleşimi doğrulanır.

/// `updateInfo` çağrısını kaydeder; ağa çıkmaz.
class _RecordingSalon extends SalonNotifier {
  final SalonInfo? salon;
  final List<Map<String, dynamic>> updates = [];

  _RecordingSalon(this.salon);

  @override
  Future<SalonInfo?> build() async => salon;

  @override
  Future<void> updateInfo(Map<String, dynamic> data) async {
    updates.add(data);
  }
}

SalonInfo _salonWith(Map<String, WorkingDay> hours) => SalonInfo(
      id: 'salon-1',
      name: 'Güzellik Merkezi',
      ratingAvg: 4.5,
      reviewCount: 3,
      workingHours: hours,
    );

WorkingDay _day(String open, String close, {bool isClosed = false}) =>
    WorkingDay(open: open, close: close, isClosed: isClosed);

/// Üretimdeki gibi: sheet `showModalBottomSheet` ile açılır (pop davranışı gerçek).
Widget _host(SalonInfo? salon, _RecordingSalon notifier) => ProviderScope(
      overrides: [salonProvider.overrideWith(() => notifier)],
      child: MaterialApp(
        locale: const Locale('tr'),
        supportedLocales: const [Locale('tr'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                key: const Key('open-sheet'),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (ctx) => WorkingHoursSheet(salon: salon),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('open-sheet')));
  await tester.pumpAndSettle();
}

Future<void> _tapSave(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('working-hours-save')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('geçerli aralık kaydedilir ve sayfa kapanır', (tester) async {
    final notifier = _RecordingSalon(_salonWith({'monday': _day('09:00', '18:00')}));
    await tester.pumpWidget(_host(notifier.salon, notifier));
    await _openSheet(tester);
    await _tapSave(tester);

    expect(notifier.updates, hasLength(1));
    final saved = (notifier.updates.single['workingHours'] as Map)['monday'] as Map;
    expect(saved['open'], '09:00');
    expect(saved['close'], '18:00');
    expect(saved['isClosed'], false);
    // Hata yok, sayfa kapandı.
    expect(find.byType(WorkingHoursSheet), findsNothing);
  });

  testWidgets('eşit aralık (09:00-09:00) kaydı engeller, hata o günün satırında', (tester) async {
    final notifier = _RecordingSalon(_salonWith({'monday': _day('09:00', '09:00')}));
    await tester.pumpWidget(_host(notifier.salon, notifier));
    await _openSheet(tester);
    await _tapSave(tester);

    // İstek atılmadı, sayfa ve düzenlemeler yerinde.
    expect(notifier.updates, isEmpty);
    expect(find.byType(WorkingHoursSheet), findsOneWidget);
    expect(find.byKey(const Key('working-hours-error-monday')), findsOneWidget);
    expect(find.text('Kapanış saati açılıştan sonra olmalı (Pazartesi).'), findsOneWidget);
  });

  testWidgets('ters aralık (18:00-09:00) kaydı engeller', (tester) async {
    final notifier = _RecordingSalon(_salonWith({'monday': _day('18:00', '09:00')}));
    await tester.pumpWidget(_host(notifier.salon, notifier));
    await _openSheet(tester);
    await _tapSave(tester);

    expect(notifier.updates, isEmpty);
    expect(find.byType(WorkingHoursSheet), findsOneWidget);
    expect(find.byKey(const Key('working-hours-error-monday')), findsOneWidget);
  });

  testWidgets('kapalı gün aralık istemez: ters saatlerle bile kaydedilir', (tester) async {
    final notifier = _RecordingSalon(_salonWith({
      'monday': _day('18:00', '09:00', isClosed: true),
      'tuesday': _day('10:00', '19:00'),
    }));
    await tester.pumpWidget(_host(notifier.salon, notifier));
    await _openSheet(tester);
    await _tapSave(tester);

    expect(notifier.updates, hasLength(1));
    final hours = notifier.updates.single['workingHours'] as Map;
    expect((hours['monday'] as Map)['isClosed'], true);
    expect((hours['tuesday'] as Map)['isClosed'], false);
    // Kapalı günde hata gösterilmedi.
    expect(find.byKey(const Key('working-hours-error-monday')), findsNothing);
    expect(find.byType(WorkingHoursSheet), findsNothing);
  });

  testWidgets('kapalı gün açıkken bozuk aralık, kapatılınca kaydı bloklamaz', (tester) async {
    final notifier = _RecordingSalon(_salonWith({'wednesday': _day('18:00', '09:00')}));
    await tester.pumpWidget(_host(notifier.salon, notifier));
    await _openSheet(tester);

    // Önce çarşamba AÇIK: bozuk aralık kaydı engeller.
    await _tapSave(tester);
    expect(notifier.updates, isEmpty);
    expect(find.byKey(const Key('working-hours-error-wednesday')), findsOneWidget);

    // Günü kapat: hata temizlenir (kullanıcı düzeltiyor) ve kayıt geçer.
    await tester.tap(find.byKey(const Key('working-hours-toggle-wednesday')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('working-hours-error-wednesday')), findsNothing);

    await _tapSave(tester);
    expect(notifier.updates, hasLength(1));
    final hours = notifier.updates.single['workingHours'] as Map;
    expect((hours['wednesday'] as Map)['isClosed'], true);
  });

  testWidgets('hata doğru güne bağlanır: her geçersiz gün kendi mesajını taşır', (tester) async {
    final notifier = _RecordingSalon(_salonWith({
      'monday': _day('09:00', '18:00'), // geçerli
      'friday': _day('20:00', '08:00'), // ters
      'saturday': _day('12:00', '12:00'), // eşit
    }));
    await tester.pumpWidget(_host(notifier.salon, notifier));
    await _openSheet(tester);
    await _tapSave(tester);

    expect(notifier.updates, isEmpty);
    // Geçerli gün hatasız; iki geçersiz gün kendi satırında hata taşıyor.
    expect(find.byKey(const Key('working-hours-error-monday')), findsNothing);
    expect(find.byKey(const Key('working-hours-error-friday')), findsOneWidget);
    expect(find.byKey(const Key('working-hours-error-saturday')), findsOneWidget);
    expect(find.text('Kapanış saati açılıştan sonra olmalı (Cuma).'), findsOneWidget);
    expect(find.text('Kapanış saati açılıştan sonra olmalı (Cumartesi).'), findsOneWidget);
  });
}
