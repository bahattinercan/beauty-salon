import 'package:customer_app/core/services/geolocation.dart';
import 'package:customer_app/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:customer_app/features/salon_discovery/domain/entities/salon.dart';
import 'package:customer_app/features/salon_discovery/domain/entities/salon_filter.dart';
import 'package:customer_app/features/salon_discovery/domain/entities/salon_page.dart';
import 'package:customer_app/features/salon_discovery/domain/entities/service_category.dart';
import 'package:customer_app/features/salon_discovery/presentation/providers/categories_provider.dart';
import 'package:customer_app/features/salon_discovery/presentation/providers/location_provider.dart';
import 'package:customer_app/features/salon_discovery/presentation/providers/salons_provider.dart';
import 'package:customer_app/features/salon_discovery/presentation/screens/discover_screen.dart';
import 'package:customer_app/features/salon_discovery/presentation/widgets/discover_salon_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Salon salon(String id) => Salon(
      id: id,
      name: 'Salon $id',
      address: 'Adres $id',
      city: 'İstanbul',
      district: 'Kadıköy',
      ratingAvg: 4.5,
      reviewCount: 12,
    );

/// Deterministik sahte notifier: DI/getIt olmadan ekran davranışı ölçülür.
class _FakeSalonsNotifier extends SalonsNotifier {
  _FakeSalonsNotifier(this.first, this.next) : super(const SalonFilter());

  final SalonPage first;
  final SalonPage next;
  int loadMoreCalls = 0;

  @override
  Future<SalonPage> build() async => first;

  @override
  Future<void> loadMore() async {
    loadMoreCalls++;
    final current = state.asData?.value;
    if (current == null || !current.hasNextPage) return;
    state = AsyncData(
      current.copyWith(
        items: [...current.items, ...next.items],
        page: next.page,
        totalPages: next.totalPages,
        total: next.total,
      ),
    );
  }
}

class _FakeCategoriesNotifier extends CategoriesNotifier {
  @override
  Future<List<ServiceCategory>> build() async => const <ServiceCategory>[];
}

class _FakeLocationNotifier extends LocationNotifier {
  @override
  Future<Geolocation?> build() async => null;
}

class _FakeFavoritesNotifier extends FavoritesNotifier {
  @override
  Future<Set<String>> build() async => <String>{};
}

void main() {
  /// #37 — 120 sonuçlu bir arama: ilk sayfada 2 kart, `meta.total` 120.
  final firstPage = SalonPage(
    items: [salon('a'), salon('b')],
    page: 1,
    totalPages: 2,
    total: 120,
  );
  final secondPage = SalonPage(
    items: [salon('c'), salon('d')],
    page: 2,
    totalPages: 2,
    total: 120,
  );

  late _FakeSalonsNotifier notifier;

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    notifier = _FakeSalonsNotifier(firstPage, secondPage);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          salonsProvider.overrideWith2((_) => notifier),
          categoriesProvider.overrideWith(_FakeCategoriesNotifier.new),
          locationProvider.overrideWith(_FakeLocationNotifier.new),
          favoritesProvider.overrideWith(_FakeFavoritesNotifier.new),
        ],
        child: const MaterialApp(
          locale: Locale('tr'),
          supportedLocales: [Locale('tr'), Locale('en')],
          localizationsDelegates: [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: DiscoverScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('sayaç yüklenen satır sayısını değil meta.total gösterir', (tester) async {
    await pumpScreen(tester);

    // 2 kart yüklü ama başlık backend'in toplamını gösteriyor.
    expect(find.byType(DiscoverSalonCard), findsNWidgets(2));
    expect(find.text('120 salon bulundu'), findsOneWidget);
    expect(find.text('2 salon bulundu'), findsNothing);
  });

  testWidgets('liste sonuna kaydırınca loadMore çağrılır ve gelenler EKLENİR', (tester) async {
    await pumpScreen(tester);

    await tester.drag(find.byType(GridView), const Offset(0, -1500));
    await tester.pumpAndSettle();

    expect(notifier.loadMoreCalls, greaterThan(0));
    expect(find.byType(DiscoverSalonCard), findsNWidgets(4));
    // Toplam değişmez: sayfa eklemek meta.total'ı değiştirmez.
    expect(find.text('120 salon bulundu'), findsOneWidget);
  });
}
