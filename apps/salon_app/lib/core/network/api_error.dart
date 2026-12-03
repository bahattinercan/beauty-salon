import 'package:dio/dio.dart';

/// Hata sınıfları: kullanıcıya gösterilecek metin ÜRETMEZ.
///
/// #20 — salon_app'te her ekran `error.toString()` bastığı için kullanıcı
/// `DioException [bad response]: ...` görüyordu ve API'nin `data.message`
/// alanındaki doğrulama mesajı kayboluyordu. Burada tek bir haritalama var:
/// Dio/parse hatası → [ApiError]. Yerelleştirme sunum katmanında yapılır
/// (`core/l10n/error_text.dart`), böylece veri katmanında metin durmaz.
enum ApiErrorKind {
  /// 400 — istek reddedildi (gövdede alan mesajı olabilir).
  badRequest,

  /// 401 — oturum geçersiz/süresi dolmuş.
  unauthorized,

  /// 403 — rol/yetki yok.
  forbidden,

  /// 404 — kayıt yok.
  notFound,

  /// 409 — çakışma (ör. aynı isim).
  conflict,

  /// 422 — doğrulama hatası (alan listesi).
  validation,

  /// 5xx — sunucu hatası.
  server,

  /// Bağlantı kurulamadı (offline, DNS, socket).
  connection,

  /// Zaman aşımı.
  timeout,

  /// Yanıt beklenen biçimde değil (parse/format hatası).
  parse,

  /// Uygulama kuralı: bu uygulama yalnız salon sahipleri içindir (SALON_OWNER).
  ownerOnly,

  /// Sınıflandırılamayan hata.
  unknown,
}

/// Veri katmanı kendi istisnasıyla hata taşıyabilir (ör. [NotificationFailure]);
/// çekirdek katman o feature'ı import etmeden açar.
abstract interface class ApiErrorCarrier {
  ApiError get apiError;
}

class ApiError implements Exception {
  final ApiErrorKind kind;

  /// HTTP durum kodu (yalnız `badResponse` için dolu).
  final int? statusCode;

  /// API'nin kendi açıklaması: `{message: '...'}` ya da doğrulama listesi.
  final String? serverMessage;

  const ApiError(this.kind, {this.statusCode, this.serverMessage});

  /// Herhangi bir hatayı sınıflandırır. Bilinmeyen tip [ApiErrorKind.unknown] olur.
  factory ApiError.from(Object error) {
    if (error is ApiError) return error;
    if (error is ApiErrorCarrier) return error.apiError;
    if (error is DioException) return ApiError.fromDio(error);
    if (error is TypeError || error is FormatException) {
      return const ApiError(ApiErrorKind.parse);
    }
    return const ApiError(ApiErrorKind.unknown);
  }

  factory ApiError.fromDio(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const ApiError(ApiErrorKind.timeout);
      case DioExceptionType.connectionError:
        return const ApiError(ApiErrorKind.connection);
      case DioExceptionType.badResponse:
        return ApiError._fromResponse(error);
      case DioExceptionType.cancel:
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        return const ApiError(ApiErrorKind.unknown);
    }
  }

  static ApiError _fromResponse(DioException error) {
    final status = error.response?.statusCode;
    final data = error.response?.data;
    final message = serverMessageOf(data);
    final hasFieldErrors = data is Map && data['errors'] is List && (data['errors'] as List).isNotEmpty;

    final kind = switch (status) {
      400 => hasFieldErrors ? ApiErrorKind.validation : ApiErrorKind.badRequest,
      401 => ApiErrorKind.unauthorized,
      403 => ApiErrorKind.forbidden,
      404 => ApiErrorKind.notFound,
      409 => ApiErrorKind.conflict,
      422 => ApiErrorKind.validation,
      final int code when code >= 500 => ApiErrorKind.server,
      _ => ApiErrorKind.unknown,
    };
    return ApiError(kind, statusCode: status, serverMessage: message);
  }

  /// API hata gövdesinden okunabilir tek satır çıkarır:
  /// `{message: 'x'}`, `{message: ['a','b']}`, `{errors: ['a']}` (express-validator)
  /// ve `{errors: [{field, message}]}` biçimlerini destekler.
  static String? serverMessageOf(Object? data) {
    if (data is! Map) return null;

    final fields = data['errors'];
    if (fields is List) {
      final messages = fields
          .map((item) => switch (item) {
                final Map map => _text(map['message']),
                _ => _text(item),
              })
          .whereType<String>()
          .toList();
      if (messages.isNotEmpty) return messages.join('\n');
    }

    final list = data['message'];
    if (list is List) {
      final messages = list.map(_text).whereType<String>().toList();
      if (messages.isNotEmpty) return messages.join('\n');
    }
    return _text(list);
  }

  static String? _text(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  /// Kullanıcı metni DEĞİL, log/test için kısa tanım.
  @override
  String toString() =>
      'ApiError(${kind.name}${statusCode == null ? '' : ', status: $statusCode'})';
}
