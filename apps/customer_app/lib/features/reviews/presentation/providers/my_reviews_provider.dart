import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/error/failure_guard.dart';
import '../../domain/entities/review.dart';
import '../../domain/usecases/get_my_reviews_usecase.dart';

/// Kullanıcının yorumları. Yorumlarım ekranı ve profil istatistikleri
/// aynı kaynağı kullanır (eskiden provider ekran dosyasının içindeydi).
///
/// #36 — a failure is rethrown so the screen renders `ErrorState` with a retry
/// instead of the empty state.
final myReviewsProvider = FutureProvider.autoDispose<List<Review>>((ref) async {
  return valueOrThrow(await getIt<GetMyReviewsUseCase>()());
});
