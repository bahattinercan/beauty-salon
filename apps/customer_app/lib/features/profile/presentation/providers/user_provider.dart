import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/error/failure_guard.dart';
import '../../../../core/error/failures.dart';
import '../../domain/entities/user_profile.dart';
import '../../domain/usecases/get_profile_usecase.dart';
import '../../domain/usecases/update_profile_usecase.dart';

class UserNotifier extends AsyncNotifier<UserProfile?> {
  @override
  Future<UserProfile?> build() => _load();

  Future<UserProfile?> _load() async =>
      valueOrThrow(await getIt<GetProfileUseCase>()());

  /// #36 — a failed reload keeps the last known profile (the header must not
  /// fall back to blank placeholders) while the failure stays readable through
  /// `AsyncValue.hasError`, so the screen can offer a retry. Invalidating lets
  /// Riverpod keep the previous value on the error, which rebuilding the state
  /// by hand (`copyWithPrevious`) cannot do from outside the package.
  void refresh() => ref.invalidateSelf();

  Future<Either<Failure, UserProfile>> updateProfile({
    String? fullName,
    String? phone,
    String? avatarUrl,
  }) async {
    final result = await getIt<UpdateProfileUseCase>()(
      fullName: fullName,
      phone: phone,
      avatarUrl: avatarUrl,
    );
    result.fold((_) => null, (updated) => state = AsyncData(updated));
    return result;
  }
}

final userProvider = AsyncNotifierProvider<UserNotifier, UserProfile?>(
  UserNotifier.new,
);
