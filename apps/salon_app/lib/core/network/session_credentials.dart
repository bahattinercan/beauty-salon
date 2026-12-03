import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Oturum kimlik bilgileri.
///
/// Kalıcı kullanıcı tercihleri (`app_locale`, `app_theme`) bu listede yer
/// almaz: çıkış ve yenileme hatası yalnız bu anahtarları temizler, tercihler
/// sonraki girişte korunur (#8).
class SessionCredentials {
  const SessionCredentials._();

  static const accessToken = 'access_token';
  static const refreshToken = 'refresh_token';
  static const userId = 'user_id';
  static const userName = 'user_name';

  static const keys = <String>[accessToken, refreshToken, userId, userName];

  static Future<void> clear(FlutterSecureStorage storage) async {
    for (final key in keys) {
      await storage.delete(key: key);
    }
  }
}
