/// Hatanın **türü**. Kullanıcıya gösterilen metin türden üretilir
/// (`core/extensions/error_extensions.dart` → `localizedIn`), böylece veri
/// katmanında dil bilinmeden `Failure` üretilebilir (#40).
enum FailureKind {
  network,
  unauthorized,
  location,
  locationDenied,
  imagePick,
  cache,
  server,
  unknown,
}

abstract class Failure {
  final FailureKind kind;

  /// Sunucudan/katmandan gelen ham ayrıntı: teknik mesaj ya da API'nin kendi
  /// (bugün tek dilli) metni. Kullanıcı metni `kind` üzerinden üretilir.
  final String? detail;

  const Failure(this.kind, [this.detail]);

  /// Geriye dönük alan: `detail` yoksa boş string.
  String get message => detail ?? '';
}

class ServerFailure extends Failure {
  const ServerFailure([String? detail]) : super(FailureKind.server, detail);
}

class CacheFailure extends Failure {
  const CacheFailure([String? detail]) : super(FailureKind.cache, detail);
}

class NetworkFailure extends Failure {
  const NetworkFailure([String? detail]) : super(FailureKind.network, detail);
}

class UnauthorizedFailure extends Failure {
  const UnauthorizedFailure([String? detail])
      : super(FailureKind.unauthorized, detail);
}

class LocationFailure extends Failure {
  const LocationFailure([String? detail]) : super(FailureKind.location, detail);
}

class LocationPermissionDeniedFailure extends Failure {
  const LocationPermissionDeniedFailure([String? detail])
      : super(FailureKind.locationDenied, detail);
}

class ImagePickFailure extends Failure {
  const ImagePickFailure([String? detail]) : super(FailureKind.imagePick, detail);
}
