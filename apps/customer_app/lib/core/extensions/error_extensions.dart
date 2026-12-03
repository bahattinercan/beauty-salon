import 'package:flutter/widgets.dart';

import '../error/failures.dart';
import '../l10n/app_strings.dart';

/// `AsyncValue.error` durumunda hata metnini okunur hale getirir.
///
/// #40 — metin artık `Failure.kind` üzerinden **çözümlenir**: Türkçe/İngilizce
/// metinler `S`'te durur, `Failure` yalnız tür ve ham ayrıntı taşır.
extension ErrorMessage on Object {
  /// Widget katmanı için: içinde bulunulan dilin metnini döner.
  String localizedMessage(BuildContext context) =>
      this is Failure ? (this as Failure).localizedIn(S.of(context)) : toString();

  /// Bağlam taşımayan eski çağrı yerleri için (ör. bir `AsyncValue`'nun hata
  /// dalından metni önceden hesaplayan ekranlar). Ekranlar her build'de
  /// `S.of(context)` çağırdığı için `S.current` o anki dildir; yeni kod
  /// `localizedMessage(context)` kullanmalı.
  String get displayMessage =>
      this is Failure ? (this as Failure).localizedIn(S.current) : toString();
}

extension FailureLocalization on Failure {
  /// Tür → kullanıcı metni. `server` türünde API'nin kendi mesajı varsa o
  /// korunur (aksi halde genel hata metni döner).
  String localizedIn(S s) {
    switch (kind) {
      case FailureKind.network:
        return s.failureNetwork;
      case FailureKind.unauthorized:
        return s.failureUnauthorized;
      case FailureKind.location:
        return s.failureLocation;
      case FailureKind.locationDenied:
        return s.failureLocationDenied;
      case FailureKind.imagePick:
        return s.failureImagePick;
      case FailureKind.cache:
        return s.failureCache;
      case FailureKind.server:
      case FailureKind.unknown:
        final extra = message.trim();
        return extra.isEmpty ? s.failureServer : extra;
    }
  }
}
