import 'dart:ui' show Tristate;

import 'package:customer_app/app/theme/app_theme.dart';
import 'package:customer_app/app/widgets/pill_bottom_nav.dart';
import 'package:customer_app/core/l10n/app_strings.dart';
import 'package:customer_app/core/widgets/salon_card.dart';
import 'package:customer_app/core/widgets/salon_card_image.dart';
import 'package:customer_app/features/booking/presentation/widgets/staff_step.dart';
import 'package:customer_app/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:customer_app/features/salon_discovery/domain/entities/salon.dart';
import 'package:customer_app/features/salon_discovery/presentation/widgets/discover_salon_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// #41 — kart, kalp, alt gezinme ve personel seçimi erişilebilirlik sözleşmesi.
///
/// Kapsam: kart bir `button` düğümü ve anlamlı bir etiket yayar; kalp `toggled`
/// durumunu bildirir, en az 44x44 dokunma hedefi vardır ve tıklamada durumu
/// çevirir; personel satırı `selected` bildirir; alt gezinme öğesi 44px altına
/// düşmeyen bir düğmedir.

class _FakeFavoritesNotifier extends FavoritesNotifier {
  _FakeFavoritesNotifier(this.ids);

  final Set<String> ids;

  @override
  Future<Set<String>> build() async => ids;
}

Salon _salon({String id = 's1', double rating = 4.5, int reviews = 12}) => Salon(
      id: id,
      name: 'Rosalina Güzellik Merkezi',
      address: 'Abdi Ipekçi Cad. No:14',
      city: 'İstanbul',
      district: 'Şişli',
      ratingAvg: rating,
      reviewCount: reviews,
      priceRange: 2,
    );

Widget _wrap(Widget child, {double width = 260}) => MaterialApp(
      theme: AppTheme.lightTheme,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('tr'), Locale('en')],
      locale: const Locale('tr'),
      home: Scaffold(
        body: Center(child: SizedBox(width: width, child: child)),
      ),
    );

Widget _withFavorites(Widget child, Set<String> ids, {double width = 260}) =>
    ProviderScope(
      overrides: [favoritesProvider.overrideWith(() => _FakeFavoritesNotifier(ids))],
      child: _wrap(child, width: width),
    );

SalonCard _card({bool isFavorite = false, VoidCallback? onFavoriteTap}) => SalonCard(
      id: 's1',
      name: 'Rosalina Güzellik Merkezi',
      imageUrl: '',
      rating: 4.5,
      reviewCount: 12,
      distance: '1.2 km',
      priceRange: '₺₺',
      address: 'Abdi Ipekçi Cad. No:14',
      isFavorite: isFavorite,
      onFavoriteTap: onFavoriteTap ?? () {},
    );

void main() {
  group('SalonCard (#41)', () {
    testWidgets('kart bir düğme: ad, puan ve mesafe etikette', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(_withFavorites(_card(), const <String>{}));

      final node = tester.getSemantics(find.byType(SalonCard));
      expect(node.label, contains('Rosalina Güzellik Merkezi'));
      expect(node.label, contains('4.5'));
      expect(node.label, contains('1.2 km'));
      final data = node.getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      handle.dispose();
    });

    testWidgets('karttaki serbest metinler ayrı düğüm olarak okunmaz', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(_withFavorites(_card(), const <String>{}));

      // Adres yalnız kartın etiketinde değil; dekoratif olduğu için ayrı
      // semantics düğümü üretmemeli.
      expect(find.bySemanticsLabel('Abdi Ipekçi Cad. No:14'), findsNothing);
      handle.dispose();
    });
  });

  group('Favori kalbi (#41)', () {
    testWidgets('etiket + toggled durumu ve en az 44x44 hedef', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(_withFavorites(_card(), const <String>{}));

      final size = tester.getSize(find.byKey(SalonCardImage.favoriteKey));
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));

      final node = tester.getSemantics(find.bySemanticsLabel('Favorilerim'));
      expect(node.label, 'Favorilerim');
      final data = node.getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      // Toggle düğmesi: durum taşıyor ve kapalı.
      expect(data.flagsCollection.isToggled, Tristate.isFalse);
      handle.dispose();
    });

    testWidgets('favori iken toggled=true, tıklama geri çağrıyı tetikler', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;

      await tester.pumpWidget(
        _withFavorites(
          _card(isFavorite: true, onFavoriteTap: () => taps++),
          const {'s1'},
        ),
      );

      final node = tester.getSemantics(find.bySemanticsLabel('Favorilerim'));
      expect(
        node.getSemanticsData().flagsCollection.isToggled,
        Tristate.isTrue,
      );

      await tester.tap(find.byKey(SalonCardImage.favoriteKey));
      expect(taps, 1);
      handle.dispose();
    });
  });

  group('DiscoverSalonCard (#41)', () {
    testWidgets('grid kartı da düğme düğümü ve etiket yayar', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(
        _withFavorites(
          DiscoverSalonCard(salon: _salon()),
          const {'s1'},
          width: 169,
        ),
      );

      final node = tester.getSemantics(find.byType(DiscoverSalonCard));
      expect(node.label, contains('Rosalina Güzellik Merkezi'));
      expect(node.getSemanticsData().flagsCollection.isButton, isTrue);

      // Favori kalbi grid kartında da 44x44 hedefiyle duruyor.
      final heartSize = tester.getSize(find.byKey(SalonCardImage.favoriteKey));
      expect(heartSize.width, greaterThanOrEqualTo(44));
      expect(heartSize.height, greaterThanOrEqualTo(44));
      handle.dispose();
    });
  });

  group('StaffOption (#41)', () {
    testWidgets('seçili satır selected=true, seçili olmayan false bildirir', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(
        _wrap(
          Column(
            children: [
              StaffOption(
                isSelected: true,
                name: 'Ayşe Yılmaz',
                subtitle: 'Saç · 8 yıl',
                onTap: () {},
              ),
              StaffOption(
                isSelected: false,
                name: 'Mehmet Demir',
                subtitle: 'Sakal · 5 yıl',
                onTap: () {},
              ),
            ],
          ),
        ),
      );

      // Etiket `Semantics` düğümünde: ada göre bulunur (widget'ın en yakın
      // semantics düğümü çocuk düğüm olabilir).
      final selected =
          tester.getSemantics(find.bySemanticsLabel('Ayşe Yılmaz, Saç · 8 yıl'));
      final notSelected = tester.getSemantics(
        find.bySemanticsLabel('Mehmet Demir, Sakal · 5 yıl'),
      );

      expect(selected.label, contains('Ayşe Yılmaz'));
      expect(selected.label, contains('Saç · 8 yıl'));
      expect(
        selected.getSemanticsData().flagsCollection.isSelected,
        Tristate.isTrue,
      );
      expect(
        notSelected.getSemanticsData().flagsCollection.isSelected,
        Tristate.isFalse,
      );
      expect(selected.getSemanticsData().flagsCollection.isButton, isTrue);
      handle.dispose();
    });
  });

  group('PillBottomNav (#41)', () {
    testWidgets('her öğe düğme, aktif olan selected ve hedef en az 44px', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('tr'), Locale('en')],
          locale: const Locale('tr'),
          home: Scaffold(
            extendBody: true,
            body: const SizedBox.shrink(),
            bottomNavigationBar: Builder(
              builder: (context) => PillBottomNav(
                items: navItemsOf(S.of(context)),
                currentIndex: 0,
                onTap: (_) {},
              ),
            ),
          ),
        ),
      );

      final active = tester.getSemantics(find.bySemanticsLabel('Ana Sayfa'));
      expect(active.getSemanticsData().flagsCollection.isButton, isTrue);
      expect(
        active.getSemanticsData().flagsCollection.isSelected,
        Tristate.isTrue,
      );

      for (final label in ['Ana Sayfa', 'Keşfet', 'Randevular', 'Profil']) {
        final size = tester.getSize(
          find.ancestor(
            of: find.bySemanticsLabel(label),
            matching: find.byType(ConstrainedBox),
          ).first,
        );
        expect(size.width, greaterThanOrEqualTo(44));
        expect(size.height, greaterThanOrEqualTo(44));
      }
      handle.dispose();
    });
  });
}
