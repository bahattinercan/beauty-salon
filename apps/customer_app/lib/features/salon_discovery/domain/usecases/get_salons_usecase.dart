import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/error/failures.dart';
import '../entities/salon_page.dart';
import '../entities/salon_filter.dart';
import '../repositories/salons_repository.dart';

@injectable
class GetSalonsUseCase {
  final SalonsRepository _repository;
  GetSalonsUseCase(this._repository);

  Future<Either<Failure, SalonPage>> call(SalonFilter filter, {int page = 1}) =>
      _repository.getSalons(filter, page: page);
}
