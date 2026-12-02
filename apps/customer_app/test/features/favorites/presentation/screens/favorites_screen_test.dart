import 'package:customer_app/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:customer_app/features/favorites/presentation/screens/favorites_screen.dart';
import 'package:customer_app/features/favorites/presentation/widgets/favorite_salon_card.dart';
import 'package:customer_app/core/widgets/state_view.dart';
import 'package:customer_app/features/salon_discovery/domain/entities/salon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Salon salon(int index) => Salon(
      id: 'salon-$index',
      name: 'Salon $index',
      address: 'Adres $index',
      city: 'İstanbul',
      district: 'Kadıköy',
      ratingAvg: 4.5,
      reviewCount: 10 + index,
      coverImageUrl: '/uploads/cover-$index.png',
    );

/// Deterministik sahte notifier'lar: getIt/DI olmadan ekran davranışını ölçer.
class _FakeFavoriteSalonsNotifier extends FavoriteSalonsNotifier {
  _FakeFavoriteSalonsNotifier(this.salons);

  final List<Salon> salons;

  @override
  Future<List<Salon>> build() async => salons;
}

class _FakeFavoritesNotifier extends FavoritesNotifier {
  _FakeFavoritesNotifier(this.initialIds);

  final Set<String> initialIds;

  @override
  Future<Set<String>> build() async => initialIds;

  @override
  Future<void> toggle(String salonId) async {
    final current = state.asData?.value ?? {};
    state = AsyncData(Set.from(current)..remove(salonId));
  }
}

void main() {
  Future<void> pumpScreen(
    WidgetTester tester, {
    required List<Salon> salons,
    required Set<String> ids,
  }) async {
    // Uzun liste tek karede kurulsun diye yüksek bir görünüm alanı.
    tester.view.physicalSize = const Size(800, 16000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          favoriteSalonsProvider
              .overrideWith(() => _FakeFavoriteSalonsNotifier(salons)),
          favoritesProvider.overrideWith(() => _FakeFavoritesNotifier(ids)),
        ],
        child: const MaterialApp(home: FavoritesScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  // #35 — Genel salon listesinin ilk sayfası 50 salonla sınırlı; favoriler
  // ekranı artık `GET /favorites` yanıtını kullandığı için 60'ı da gösterir.
  testWidgets('60 favorinin 60 kartı da görünür', (tester) async {
    final salons = List.generate(60, salon);
    final ids = salons.map((s) => s.id).toSet();

    await pumpScreen(tester, salons: salons, ids: ids);

    expect(find.byType(FavoriteSalonCard), findsNWidgets(60));
    expect(find.text('Salon 59'), findsOneWidget);
    expect(find.byType(EmptyState), findsNothing);
  });

  testWidgets('gerçekten boş favori listesinde boş durum gösterilir', (tester) async {
    await pumpScreen(tester, salons: const [], ids: const {});

    expect(find.byType(FavoriteSalonCard), findsNothing);
    expect(find.byType(EmptyState), findsOneWidget);
  });

  testWidgets('iyimser kaldırma kartı hemen gizler', (tester) async {
    final salons = List.generate(3, salon);
    final ids = salons.map((s) => s.id).toSet();

    await pumpScreen(tester, salons: salons, ids: ids);
    expect(find.byType(FavoriteSalonCard), findsNWidgets(3));

    await tester.tap(find.byIcon(Icons.favorite).first);
    await tester.pumpAndSettle();

    expect(find.byType(FavoriteSalonCard), findsNWidgets(2));
    expect(find.text('Salon 0'), findsNothing);
  });
}
