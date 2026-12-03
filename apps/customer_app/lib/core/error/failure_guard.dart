import 'package:fpdart/fpdart.dart';
import 'failures.dart';

/// #36 — one pattern for every data provider in the app:
///
/// * the provider returns the data on `Right` and throws the [Failure] on
///   `Left`, so Riverpod stores an `AsyncError` instead of silently replacing
///   the data with an empty list / `null` ("you have no data" lie);
/// * the screen renders the `ErrorState` branch with `error.displayMessage`
///   (see `core/extensions/error_extensions.dart`) and a retry callback, and
///   keeps `EmptyState` for a genuinely empty result.
T valueOrThrow<T>(Either<Failure, T> result) =>
    result.fold((failure) => throw failure, (value) => value);
