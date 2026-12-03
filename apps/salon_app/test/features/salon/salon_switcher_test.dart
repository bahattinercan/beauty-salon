import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:salon_app/core/network/api_provider.dart';
import 'package:salon_app/core/storage/salon_selection_store.dart';
import 'package:salon_app/features/auth/data/auth_provider.dart';
import 'package:salon_app/shared/widgets/salon_main_scaffold.dart';

import '../../core/fake_api.dart';

/// #3 — kabuktaki salon seçici.
///
/// Kapsam:
///  - çok salonlu hesapta şerit görünür, seçili salonu gösterir; dokununca tüm
///    salonlar listelenir ve seçim değişince şerit + depo güncellenir,
///  - tek salonlu hesapta şerit HİÇ çizilmez (bugünkü sade gezinme korunur);
///    ölü bir seçici düğmesi gösterilmez.

class _MemoryStore implements SalonSelectionStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String salonId) async => value = salonId;

  @override
  Future<void> clear() async => value = null;
}

const _twoSalons = {
  'success': true,
  'data': [
    {'id': 'salon-1', 'name': 'Güzellik Merkezi', 'address': 'Kadıköy'},
    {'id': 'salon-2', 'name': 'Kuaför Dünya', 'address': 'Beşiktaş'},
  ],
};

const _oneSalon = {
  'success': true,
  'data': [
    {'id': 'salon-1', 'name': 'Güzellik Merkezi'},
  ],
};

/// Kabuk konumu `GoRouterState`'ten okur: testte de gerçek bir router gerekir.
GoRouter _shellRouter() => GoRouter(
      initialLocation: '/dashboard',
      routes: [
        ShellRoute(
          builder: (context, state, child) => SalonMainScaffold(child: child),
          routes: [
            GoRoute(
              path: '/dashboard',
              builder: (context, state) => const Scaffold(body: Text('dashboard-route')),
            ),
          ],
        ),
      ],
    );

Future<void> _pumpShell(WidgetTester tester, Map<String, Object?> salons, _MemoryStore store) async {
  final api = FakeApi(responses: {'/salons/owner/my-salons': salons});
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(api.client()),
        authProvider.overrideWith(() => FakeAuthNotifier()),
        salonSelectionStoreProvider.overrideWithValue(store),
      ],
      child: MaterialApp.router(
        routerConfig: _shellRouter(),
        locale: const Locale('tr'),
        supportedLocales: const [Locale('tr'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Çok salonlu hesapta seçici (#3)', () {
    testWidgets('şerit seçili salonu gösterir ve dokununca tüm salonları listeler', (tester) async {
      final store = _MemoryStore();
      await _pumpShell(tester, _twoSalons, store);

      expect(find.byKey(const Key('salon-switcher')), findsOneWidget);
      expect(find.text('Güzellik Merkezi'), findsOneWidget);
      expect(find.text('Salon değiştir'), findsOneWidget);

      await tester.tap(find.byKey(const Key('salon-switcher')));
      await tester.pumpAndSettle();

      expect(find.text('Salonlarınız'), findsOneWidget);
      expect(find.byKey(const Key('salon-switcher-option-salon-1')), findsOneWidget);
      expect(find.byKey(const Key('salon-switcher-option-salon-2')), findsOneWidget);
      // Seçili salon hem şeritte hem listede görünür.
      expect(find.text('Güzellik Merkezi'), findsNWidgets(2));
    });

    testWidgets('listedeki diğer salon seçilince şerit ve cihaz kaydı güncellenir', (tester) async {
      final store = _MemoryStore();
      await _pumpShell(tester, _twoSalons, store);

      await tester.tap(find.byKey(const Key('salon-switcher')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('salon-switcher-option-salon-2')));
      await tester.pumpAndSettle();

      // Liste kapandı, şerit yeni salonu gösteriyor.
      expect(find.text('Salonlarınız'), findsNothing);
      expect(find.text('Kuaför Dünya'), findsOneWidget);
      expect(find.text('Güzellik Merkezi'), findsNothing);
      expect(store.value, 'salon-2');
      // Gezinme bozulmadı: gövde hâlâ rotanın ekranı.
      expect(find.text('dashboard-route'), findsOneWidget);
    });
  });

  group('Tek salonlu hesapta seçici (#3)', () {
    testWidgets('şerit çizilmez, ölü düğme yok, gövde bugünkü gibi kalır', (tester) async {
      final store = _MemoryStore();
      await _pumpShell(tester, _oneSalon, store);

      expect(find.byKey(const Key('salon-switcher')), findsNothing);
      expect(find.text('Salon değiştir'), findsNothing);
      expect(find.text('dashboard-route'), findsOneWidget);
      expect(store.value, isNull, reason: 'tek salon varsayılan; cihaza yazılmaz');
    });
  });
}
