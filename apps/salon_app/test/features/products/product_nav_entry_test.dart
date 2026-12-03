import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:salon_app/app/router.dart';
import 'package:salon_app/core/network/api_provider.dart';
import 'package:salon_app/core/storage/salon_selection_store.dart';
import 'package:salon_app/features/auth/data/auth_provider.dart';
import 'package:salon_app/shared/widgets/salon_main_scaffold.dart';

import '../../core/fake_api.dart';

/// The shell only needs a router to read its location from, so the two routes
/// here are markers: tapping the nav entry must land on the products route.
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
            GoRoute(
              path: '/products',
              builder: (context, state) => const Scaffold(body: Text('products-route')),
            ),
          ],
        ),
      ],
    );

/// The shell draws the salon switcher bar too, so it needs a provider scope and
/// an in-memory selected-salon store (the real one uses a platform channel).
class _MemorySalonSelectionStore implements SalonSelectionStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String salonId) async => value = salonId;

  @override
  Future<void> clear() async => value = null;
}

void main() {
  group('Ürün ekranı gezinmeden erişilebilir', () {
    testWidgets('alt gezinmede Ürünler girişi ürün rotasına gider', (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(
            FakeApi(responses: const {'/salons/owner/my-salons': salonResponses}).client(),
          ),
          authProvider.overrideWith(() => FakeAuthNotifier()),
          salonSelectionStoreProvider.overrideWithValue(_MemorySalonSelectionStore()),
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
      ));
      await tester.pumpAndSettle();

      expect(find.text('dashboard-route'), findsOneWidget);
      expect(find.text('Ürünler'), findsOneWidget);

      await tester.tap(find.text('Ürünler'));
      await tester.pumpAndSettle();

      expect(find.text('products-route'), findsOneWidget);
    });

    testWidgets('uygulama yönlendiricisi /products rotasını kayıtlı tutar', (tester) async {
      final container = ProviderContainer(overrides: [
        apiClientProvider.overrideWithValue(FakeApi(responses: const {}).client()),
        authProvider.overrideWith(() => FakeAuthNotifier()),
      ]);
      addTearDown(container.dispose);

      final router = container.read(routerProvider);

      // ShellRoute içindeki rotaları düzleştirip yolu arıyoruz.
      final paths = <String>[];
      void collect(List<RouteBase> routes) {
        for (final route in routes) {
          if (route is GoRoute) {
            paths.add(route.path);
            collect(route.routes);
          } else if (route is ShellRoute) {
            collect(route.routes);
          }
        }
      }

      collect(router.configuration.routes);
      expect(paths, contains('/products'));
    });
  });
}
