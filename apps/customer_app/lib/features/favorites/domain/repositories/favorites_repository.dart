import 'package:fpdart/fpdart.dart';
import '../../../../core/error/failures.dart';
import '../../../salon_discovery/domain/entities/salon.dart';

abstract class FavoritesRepository {
  Future<Either<Failure, Set<String>>> getFavoriteIds();

  /// #35 — Favori salonların tamamı (ilk sayfa salon listesinden bağımsız).
  Future<Either<Failure, List<Salon>>> getFavoriteSalons();

  Future<Either<Failure, Unit>> toggle(String salonId);
}
