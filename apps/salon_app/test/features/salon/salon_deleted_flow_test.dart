import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/features/auth/data/auth_provider.dart';
import 'package:salon_app/features/dashboard/data/dashboard_provider.dart';
import 'package:salon_app/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:salon_app/features/profile/presentation/widgets/delete_salon_dialog.dart';
import 'package:salon_app/features/reviews/data/reviews_provider.dart';
import 'package:salon_app/features/salon/data/salon_provider.dart';
import 'package:salon_app/features/services/data/services_provider.dart';
import 'package:salon_app/features/staff/data/staff_provider.dart';

import '../../core/fake_api.dart';

/// #23 — salonu silinen/atanmamış sahip boş panelde değil, çalışan bir yolda.

const _emptySalonList = {'success': true, 'data': <Object?>[]};

class _NoSalonNotifier extends SalonNotifier {
  int refreshCalls = 0;

  @override
  Future<SalonInfo?> build() async => null;

  @override
  Future<void> refresh() async => refreshCalls++;
}

class _LoggedInAuth extends AuthNotifier {
  int logoutCalls = 0;

  @override
  Future<AuthState> build() async =>
      const AuthState(isLoggedIn: true, salonOwnerId: 'owner-1', fullName: 'Owner');

  @override
  Future<void> logout() async {
    logoutCalls++;
    state = const AsyncData(AuthState.initial());
  }
}

class _LoggedOutAuth extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthState.initial();
}

class _EmptyDashboard extends DashboardNotifier {
  @override
  Future<DashboardData> build() async => const DashboardData(
        todayCount: 0,
        weekCount: 0,
        monthRevenue: 0,
        avgRating: 0,
        todayAppointments: [],
        weeklyChart: [0, 0, 0, 0, 0, 0, 0],
      );

  @override
  Future<void> refresh() async {}
}

Widget localizedApp(Widget child) => MaterialApp(
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: child,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // deleteSalonAndSignOut -> AuthNotifier.logout() gerçek deleteAll() yolunu izler;
  // secure storage method channel'ı in-memory sahte ile değiştirilir (auth_logout_test
  // ile aynı desen).
  const storageChannel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(storageChannel, (call) async => null);
  });

  group('salon == null sağlayıcı dalları (#23)', () {
    test('salon yokken dashboard sıfır veri döner', () async {
      final container = makeContainer(
        FakeApi(responses: {'/salons/owner/my-salons': _emptySalonList}),
      );
      await settle(container, authProvider);
      await settle(container, salonProvider);

      expect(container.read(salonProvider).value, isNull);

      await settle(container, dashboardProvider);
      final data = container.read(dashboardProvider).requireValue;
      expect(data.todayCount, 0);
      expect(data.todayAppointments, isEmpty);
      expect(data.weeklyChart, [0, 0, 0, 0, 0, 0, 0]);
    });

    test('salon yokken staff/services/reviews boş döner, istek atılmaz', () async {
      final api = FakeApi(responses: {'/salons/owner/my-salons': _emptySalonList});
      final container = makeContainer(api);
      await settle(container, authProvider);
      await settle(container, salonProvider);

      await settle(container, staffProvider);
      await settle(container, servicesProvider);
      await settle(container, reviewsProvider);

      expect(container.read(staffProvider).requireValue, isEmpty);
      expect(container.read(servicesProvider).requireValue, isEmpty);
      expect(container.read(reviewsProvider).requireValue.reviews, isEmpty);
      // Hiçbir salon ucuna gidilmedi: salon id'si olmadan istek atılmıyor.
      expect(api.requests.where((r) => r.contains('/staff')).isEmpty, true);
      expect(api.requests.where((r) => r.contains('/services')).isEmpty, true);
      expect(api.requests.where((r) => r.contains('/reviews/salon')).isEmpty, true);
    });

    test('deleteSalonAndSignOut: DELETE atar, salon null olur, oturum kapanır', () async {
      final api = FakeApi(responses: {
        '/salons/owner/my-salons': salonResponses,
        '/salons/salon-1': {'success': true},
      });
      final container = makeContainer(api);
      await settle(container, authProvider);
      await settle(container, salonProvider);
      expect(container.read(salonProvider).value?.id, 'salon-1');

      await container.read(salonProvider.notifier).deleteSalonAndSignOut('salon-1');

      expect(api.called('DELETE', '/salons/salon-1'), true);
      expect(container.read(salonProvider).value, isNull);
      // #23 — oturum kapandığı için router artık /login'de kalır (bounce yok).
      expect(container.read(authProvider).requireValue.isLoggedIn, false);
    });
  });

  group('Dashboard — salon yok durumu (#23)', () {
    testWidgets('sıfır sayaç yerine açık durum + iki çıkış yolu gösterir', (tester) async {
      final auth = _LoggedInAuth();
      final salon = _NoSalonNotifier();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(() => auth),
            salonProvider.overrideWith(() => salon),
            dashboardProvider.overrideWith(_EmptyDashboard.new),
          ],
          child: localizedApp(const DashboardScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Salon bulunamadı'), findsOneWidget);
      expect(find.textContaining('Bu hesaba bağlı bir salon yok'), findsOneWidget);
      // Sıfır dolu panel çizilmez.
      expect(find.text('Haftalık Randevu'), findsNothing);
      expect(find.text('0'), findsNothing);

      expect(find.text('Tekrar kontrol et'), findsOneWidget);
      expect(find.text('Çıkış Yap'), findsOneWidget);

      await tester.tap(find.text('Tekrar kontrol et'));
      await tester.pump();
      expect(salon.refreshCalls, 1);
    });

    testWidgets('oturum yokken bu durum gösterilmez (login akışı bozulmaz)', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(_LoggedOutAuth.new),
            salonProvider.overrideWith(_NoSalonNotifier.new),
            dashboardProvider.overrideWith(_EmptyDashboard.new),
          ],
          child: localizedApp(const DashboardScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Salon bulunamadı'), findsNothing);
    });
  });

  group('Silme onayı (#23)', () {
    const salon = SalonInfo(
      id: 'salon-1',
      name: 'Güzellik Merkezi',
      ratingAvg: 4.5,
      reviewCount: 3,
      workingHours: {},
    );

    Future<int Function()> pumpDialog(WidgetTester tester) async {
      var confirmed = 0;
      await tester.pumpWidget(
        localizedApp(
          Scaffold(
            body: DeleteSalonDialog(
              salon: salon,
              onConfirmed: () async => confirmed++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return () => confirmed;
    }

    testWidgets('salon adı yazılmadan silme düğmesi kapalıdır', (tester) async {
      final confirmed = await pumpDialog(tester);

      final button = tester.widget<ElevatedButton>(find.byKey(const Key('delete-salon-submit')));
      expect(button.onPressed, isNull);
      expect(find.textContaining('çalışan, hizmet ve randevu'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('delete-salon-confirm')), 'Yanlış Ad');
      await tester.pump();
      expect(
        tester.widget<ElevatedButton>(find.byKey(const Key('delete-salon-submit'))).onPressed,
        isNull,
      );
      expect(confirmed(), 0);
    });

    testWidgets('salon adı birebir yazılınca silme onaylanır', (tester) async {
      final confirmed = await pumpDialog(tester);

      await tester.enterText(find.byKey(const Key('delete-salon-confirm')), 'Güzellik Merkezi');
      await tester.pump();

      await tester.tap(find.byKey(const Key('delete-salon-submit')));
      await tester.pumpAndSettle();

      expect(confirmed(), 1);
    });
  });
}
