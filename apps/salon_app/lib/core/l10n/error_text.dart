import '../network/api_error.dart';
import 'app_strings.dart';

/// #20 — API/ağ hatasını aktif dile çevirir; ham istisna metni kullanıcıya gitmez.
///
/// Sunucu bir açıklama döndürdüyse (`data.message` / `errors`) o gösterilir:
/// kullanıcı neyi düzelteceğini görsün ve bildirim akışının eski davranışı
/// korunsun. Sunucu metni yoksa cümle hata sınıfından ve aktif dilden gelir.
/// (API metni "kullanıcı verisi" sayılır, çevrilmez — bkz. #21.)
String errorText(S s, Object? error) {
  if (error == null) return s.errUnknown;

  final api = ApiError.from(error);
  final message = api.serverMessage;

  if (message != null) return message;

  return switch (api.kind) {
    ApiErrorKind.badRequest => s.errBadRequest,
    ApiErrorKind.unauthorized => s.errUnauthorized,
    ApiErrorKind.forbidden => s.errForbidden,
    ApiErrorKind.notFound => s.errNotFound,
    ApiErrorKind.conflict => s.errConflict,
    ApiErrorKind.validation => s.errValidation,
    ApiErrorKind.server => s.errServer,
    ApiErrorKind.connection => s.errConnection,
    ApiErrorKind.timeout => s.errTimeout,
    ApiErrorKind.parse => s.errParse,
    ApiErrorKind.ownerOnly => s.ownerOnly,
    ApiErrorKind.unknown => s.errUnknown,
  };
}
