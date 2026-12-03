import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/di/injection.dart';
import '../../domain/entities/salon.dart';
import '../../domain/entities/salon_filter.dart';
import '../../domain/entities/salon_page.dart';
import '../../domain/usecases/get_nearby_salons_usecase.dart';
import '../../domain/usecases/get_salons_usecase.dart';
import 'location_provider.dart';

/// Filtre key'li salon listesi: filtre değişince provider yeniden kurulur ve
/// backend'e `GET /salons?...&page=1` ile gider (CA-007).
///
/// #37 — durum artık sayfa taşır (`SalonPage`): `loadMore()` sonraki sayfayı
/// **ekler**, listenin sonuna gelindiğinde (`page == totalPages`) istek atmaz ve
/// başlıktaki sayı backend'in `meta.total` değeridir. Desen
/// `SalonReviewsNotifier` ile aynıdır.
class SalonsNotifier extends AsyncNotifier<SalonPage> {
  final SalonFilter filter;
  SalonsNotifier(this.filter);

  @override
  Future<SalonPage> build() => _fetch(1);

  /// Sonraki sayfayı getirir ve mevcut listeye ekler.
  ///
  /// Kısa devre koşulları: veri yok, son sayfadayız ya da istek zaten sürüyor.
  /// Böylece sayfa sonunda kaydırma "load-more fırtınası" üretmez ve biten
  /// listede spinner kalmaz.
  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || !current.hasNextPage || current.loadingMore) return;

    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final next = await _fetch(current.page + 1);
      // Aynı salon iki sayfada görünürse (veri kayması) tekrar eklenmez.
      final seen = current.items.map((s) => s.id).toSet();
      final appended = next.items.where((s) => !seen.contains(s.id));
      state = AsyncData(
        current.copyWith(
          items: [...current.items, ...appended],
          page: next.page,
          totalPages: next.totalPages,
          total: next.total,
          loadingMore: false,
        ),
      );
    } catch (_) {
      // Sayfa hatası listeyi bozmaz: yüklenenler kalır, spinner söner.
      state = AsyncData(current.copyWith(loadingMore: false));
    }
  }

  Future<SalonPage> _fetch(int page) async {
    final result = await getIt<GetSalonsUseCase>()(filter, page: page);
    return result.fold((failure) => throw failure, (salonPage) => salonPage);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _fetch(1));
  }
}

final salonsProvider =
    AsyncNotifierProvider.family<SalonsNotifier, SalonPage, SalonFilter>(
      SalonsNotifier.new,
    );

/// Konum bazlı "Yakınımdaki Salonlar" listesi: `locationProvider`'ı izler,
/// konum gelince `GET /salons/nearby?radius=` ile doldurur. Konum yoksa boş
/// liste döner (Home bölümü gizli kalır).
class NearbySalonsNotifier extends AsyncNotifier<List<Salon>> {
  final int radius;
  NearbySalonsNotifier({this.radius = 10});

  @override
  Future<List<Salon>> build() async {
    final location = ref.watch(locationProvider).asData?.value;
    if (location == null) return const <Salon>[];

    final result = await getIt<GetNearbySalonsUseCase>()(
      latitude: location.latitude,
      longitude: location.longitude,
      radius: radius,
    );
    return result.fold((failure) => throw failure, (salons) => salons);
  }
}

final nearbySalonsProvider =
    AsyncNotifierProvider<NearbySalonsNotifier, List<Salon>>(
      NearbySalonsNotifier.new,
    );
