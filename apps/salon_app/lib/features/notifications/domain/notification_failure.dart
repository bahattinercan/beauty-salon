import '../../../../core/network/api_error.dart';

/// Bildirim akışındaki kullanıcıya gösterilebilir hata.
///
/// salon_app'te `fpdart`/`Either` yok (yeni bağımlılık yasak); veri katmanı bu
/// istisnayı fırlatır, `AsyncValue.guard` yakalar. #20/#21 — metin TAŞIMAZ:
/// sınıflandırılmış [ApiError] taşır, cümle sunum katmanında (`errorText`)
/// aktif dile göre kurulur.
class NotificationFailure implements Exception, ApiErrorCarrier {
  @override
  final ApiError apiError;

  const NotificationFailure(this.apiError);

  @override
  String toString() => 'NotificationFailure(${apiError.kind.name})';
}
