import 'package:fpdart/fpdart.dart';
import '../../../../core/error/failures.dart';
import '../entities/salon.dart';
import '../entities/salon_filter.dart';
import '../entities/salon_page.dart';

abstract class SalonsRepository {
  /// #37 — sayfalı sonuç: `items` + backend `meta`sı (`total`, `totalPages`).
  Future<Either<Failure, SalonPage>> getSalons(SalonFilter filter, {int page});

  Future<Either<Failure, List<Salon>>> getNearbySalons({
    required double latitude,
    required double longitude,
    int radius,
  });
}
