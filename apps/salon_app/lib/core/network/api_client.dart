import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../app/environment.dart';
import 'session_credentials.dart';

class ApiClient {
  late final Dio dio;
  final FlutterSecureStorage _storage;

  /// `dio` testlerde sahte (fake) bir transport enjekte edebilmek için verilir;
  /// verilmediğinde gerçek API istemcisi kurulur.
  ///
  /// [attachAuthInterceptor] enjekte edilen Dio'ya da ortak token
  /// interceptor'ını takar; testler gerçek yenileme akışını sahte transport ile
  /// koşturabilir. Verilmediğinde gerçek istemcide takılıdır.
  ApiClient({
    FlutterSecureStorage? storage,
    Dio? dio,
    bool? attachAuthInterceptor,
  }) : _storage = storage ?? const FlutterSecureStorage() {
    this.dio = dio ??
        Dio(
          BaseOptions(
            baseUrl: ApiEnvironment.baseUrl,
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 10),
            headers: {'Content-Type': 'application/json'},
          ),
        );
    if (attachAuthInterceptor ?? dio == null) {
      this.dio.interceptors.add(AuthInterceptor(_storage, this.dio));
    }
  }
}

class AuthInterceptor extends Interceptor {
  /// Tekrar denemeyi işaretleyen anahtar: bir istek yenilemeden sonra en fazla
  /// bir kez tekrar edilir (#7).
  static const retriedKey = 'auth_retry_attempted';

  static const refreshPath = '/auth/refresh';

  final FlutterSecureStorage _storage;
  final Dio _dio;

  AuthInterceptor(this._storage, this._dio);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    final token = await _storage.read(key: SessionCredentials.accessToken);
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    if (err.response?.statusCode != 401) {
      handler.next(err);
      return;
    }

    final options = err.requestOptions;

    // Döngü kapısı: yenilenmiş bir istek yeniden 401 dönerse ya da yenileme
    // ucunun kendisi 401 dönerse tekrar yenileme denenmez, hata üst katmana
    // iletilir.
    if (options.extra[retriedKey] == true || options.path == refreshPath) {
      handler.next(err);
      return;
    }

    final refreshToken =
        await _storage.read(key: SessionCredentials.refreshToken);
    if (refreshToken == null) {
      handler.next(err);
      return;
    }

    try {
      final response = await _dio.post(
        refreshPath,
        data: {'refreshToken': refreshToken},
      );

      final newAccessToken = response.data['data']['accessToken'];
      final newRefreshToken = response.data['data']['refreshToken'];

      await _storage.write(
        key: SessionCredentials.accessToken,
        value: newAccessToken,
      );
      await _storage.write(
        key: SessionCredentials.refreshToken,
        value: newRefreshToken,
      );

      options.extra[retriedKey] = true;
      options.headers['Authorization'] = 'Bearer $newAccessToken';
    } catch (_) {
      // Yenileme başarısız: oturum kimlik bilgileri temizlenir, tercihler
      // korunur; hata üst katmana iletilir.
      await SessionCredentials.clear(_storage);
      handler.next(err);
      return;
    }

    // Tekrar deneme bilinçli olarak try/catch dışında: yeniden 401 dönerse
    // yukarıdaki işaret kapısı devreye girer ve hata çağırana iletilir.
    final retryResponse = await _dio.fetch(options);
    handler.resolve(retryResponse);
  }
}
