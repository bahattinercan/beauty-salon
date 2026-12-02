import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../app/environment.dart';
import '../constants/api_constants.dart';

/// #34 — Gövde logu varsayılan olarak KAPALI. Yalnız hata ayıklarken
/// `--dart-define=API_LOG_BODIES=true` verilerek açılır. `kDebugMode` false olan
/// release/profile derlemelerinde hiçbir log interceptor'ı takılmaz.
const bool kLogHttpBodies = bool.fromEnvironment('API_LOG_BODIES');

const String kLogMask = '***';

// Parola ve token değerleri: `Authorization` başlığı, JSON gövdesi ve
// `key: value` / `key=value` biçimleri.
final RegExp _jsonSecretPattern = RegExp(
  r'''("(?:password|newPassword|currentPassword|token|refreshToken|accessToken|passwordResetToken)"\s*:\s*)"[^"]*"''',
  caseSensitive: false,
);
final RegExp _assignmentSecretPattern = RegExp(
  r'((?:password|newPassword|currentPassword|token|refreshToken|accessToken)[\s:=]+)(?!["\s*])[^\s,"&}]+',
  caseSensitive: false,
);
final RegExp _bearerPattern = RegExp(r'(Bearer\s+)[A-Za-z0-9._~+/=-]+');

/// Log satırındaki gizli değerleri maskeler. Gövde logu açıkken bile parola ve
/// token değerleri düz metin olarak günlüğe düşmez.
String redactSensitiveLogLine(String line) {
  final maskedBearer = line.replaceAllMapped(
    _bearerPattern,
    (m) => '${m[1]}$kLogMask',
  );
  final maskedJson = maskedBearer.replaceAllMapped(
    _jsonSecretPattern,
    (m) => '${m[1]}"$kLogMask"',
  );
  return maskedJson.replaceAllMapped(
    _assignmentSecretPattern,
    (m) => '${m[1]}$kLogMask',
  );
}


class ApiClient {
  late final Dio _dio;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;

  ApiClient._internal() {
    _dio = Dio(BaseOptions(
      baseUrl: ApiEnvironment.baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ));

    _dio.interceptors.add(_AuthInterceptor(_storage, _dio));

    // #34 — Log interceptor'ı yalnız debug'da ve gövde logu varsayılan kapalı.
    final logInterceptor = buildLogInterceptor(isDebug: kDebugMode);
    if (logInterceptor != null) {
      _dio.interceptors.add(logInterceptor);
    }
  }

  /// Release/profile'da `null` döner: hiçbir istek/yanıt gövdesi loglanmaz.
  /// Debug'da gövde logu `--dart-define=API_LOG_BODIES=true` verilmedikçe kapalı,
  /// başlıklar her durumda kapalı (Bearer token günlüğe düşmez).
  @visibleForTesting
  static LogInterceptor? buildLogInterceptor({required bool isDebug}) {
    if (!isDebug) return null;
    return LogInterceptor(
      requestBody: kLogHttpBodies,
      responseBody: kLogHttpBodies,
      requestHeader: false,
      responseHeader: false,
      error: true,
      logPrint: (obj) => debugPrint(redactSensitiveLogLine('$obj')),
    );
  }

  Dio get dio => _dio;

  // GET
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) {
    return _dio.get(path, queryParameters: queryParameters);
  }

  // POST
  Future<Response> post(String path, {dynamic data}) {
    return _dio.post(path, data: data);
  }

  // PATCH
  Future<Response> patch(String path, {dynamic data}) {
    return _dio.patch(path, data: data);
  }

  // DELETE
  Future<Response> delete(String path) {
    return _dio.delete(path);
  }

  // Upload single file
  Future<Response> uploadFile(String path, String filePath, {String fieldName = 'file'}) {
    final formData = FormData.fromMap({
      fieldName: MultipartFile.fromFileSync(filePath),
    });
    return _dio.post(path, data: formData);
  }

  // Multiple files upload
  Future<List<String>> uploadFiles(String path, List<String> filePaths) async {
    final formData = FormData();
    for (final fp in filePaths) {
      formData.files.add(MapEntry(
        'files',
        await MultipartFile.fromFile(fp),
      ));
    }
    final response = await _dio.post(path, data: formData);
    final data = (response.data as Map<String, dynamic>?)?['data'] as List?;
    return (data ?? const <dynamic>[])
        .map((item) => (item as Map<String, dynamic>)['url']?.toString() ?? '')
        .where((url) => url.isNotEmpty)
        .toList();
  }
}

class _AuthInterceptor extends Interceptor {
  final FlutterSecureStorage _storage;
  final Dio _dio;
  bool _isRefreshing = false;

  _AuthInterceptor(this._storage, this._dio);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    final token = await _storage.read(key: 'access_token');
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final isRefreshRequest = err.requestOptions.path.contains('/auth/refresh');

    if (err.response?.statusCode == 401 && !_isRefreshing && !isRefreshRequest) {
      _isRefreshing = true;
      try {
        final refreshToken = await _storage.read(key: 'refresh_token');
        if (refreshToken != null) {
          final response = await _dio.post(
            ApiConstants.refresh,
            data: {'refreshToken': refreshToken},
          );
          final newAccessToken = response.data['data']['accessToken'];
          final newRefreshToken = response.data['data']['refreshToken'];
          await _storage.write(key: 'access_token', value: newAccessToken);
          await _storage.write(key: 'refresh_token', value: newRefreshToken);
          err.requestOptions.headers['Authorization'] = 'Bearer $newAccessToken';
          final retryResponse = await _dio.fetch(err.requestOptions);
          return handler.resolve(retryResponse);
        }
      } catch (_) {
        await _storage.deleteAll();
      } finally {
        _isRefreshing = false;
      }
    }
    handler.next(err);
  }
}
