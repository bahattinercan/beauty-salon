import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/error/failure_guard.dart';
import '../../../salon_discovery/domain/entities/salon.dart';
import '../../domain/repositories/favorites_repository.dart';
import '../../domain/usecases/get_favorite_ids_usecase.dart';
import '../../domain/usecases/toggle_favorite_usecase.dart';

class FavoritesNotifier extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() => _fetch();

  /// #36 — a failure becomes `AsyncError`, not an empty set that reads as
  /// "no favorites".
  Future<Set<String>> _fetch() async =>
      valueOrThrow(await getIt<GetFavoriteIdsUseCase>()());

  bool isFavorite(String salonId) =>
      state.asData?.value.contains(salonId) ?? false;

  Future<void> toggle(String salonId) async {
    final current = state.asData?.value ?? {};
    // Optimistic update
    if (current.contains(salonId)) {
      state = AsyncData(Set.from(current)..remove(salonId));
    } else {
      state = AsyncData(Set.from(current)..add(salonId));
    }
    final result = await getIt<ToggleFavoriteUseCase>()(salonId);
    result.fold((_) => state = AsyncData(current), (_) => null);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_fetch);
  }
}

final favoritesProvider = AsyncNotifierProvider<FavoritesNotifier, Set<String>>(
  FavoritesNotifier.new,
);

/// #35 — Favoriler ekranının verisi. `GET /favorites` zaten salonun tamamını
/// döndüğü için ekran ilk sayfa salon listesiyle kesişim almaz; böylece 50'lik
/// sayfa sınırının altında kalan favoriler de görünür.
///
/// `favoritesProvider` yalnız kalp ikonlarının iyimser id kümesi olarak kalır.
class FavoriteSalonsNotifier extends AsyncNotifier<List<Salon>> {
  @override
  Future<List<Salon>> build() => _fetch();

  Future<List<Salon>> _fetch() async {
    final result = await getIt<FavoritesRepository>().getFavoriteSalons();
    return result.fold((failure) => throw failure, (salons) => salons);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_fetch);
  }
}

final favoriteSalonsProvider =
    AsyncNotifierProvider<FavoriteSalonsNotifier, List<Salon>>(
      FavoriteSalonsNotifier.new,
    );
