import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Seçili salon kimliğinin cihazda tutulduğu anahtar (#3).
///
/// Bilinçli olarak `SessionCredentials.keys` listesinde DEĞİL: çıkış yalnız oturum
/// anahtarlarını siler, tercihler (`app_theme`, `app_locale`) gibi bu seçim de
/// sonraki girişte korunur (#8). Başka bir hesap giriş yaparsa saklanan kimlik
/// listede bulunmaz; `SalonNotifier` bayat değeri silip ilk salona düşer.
const kSelectedSalonKey = 'selected_salon_id';

/// Depo çağrısı için üst sınır: keychain/keystore yanıt vermezse salon listesi
/// ve seçim akışı KİLİTLENMEZ; o oturumda seçim yalnız bellekte kalır.
const _kStorageTimeout = Duration(milliseconds: 500);

/// Seçili salon kimliğinin cihaz deposu.
///
/// Tek sorumluluk: `String?` oku / yaz / sil. Provider'lar depoyu doğrudan
/// `FlutterSecureStorage` ile konuşmaz; testler `salonSelectionStoreProvider`'ı
/// bellek içi sahte ile değiştirir (bkz. `test/features/salon/salon_selection_test.dart`).
abstract class SalonSelectionStore {
  Future<String?> read();
  Future<void> write(String salonId);
  Future<void> clear();
}

/// `FlutterSecureStorage` üzerinde çalışan gerçek depo (tema/dil tercihleriyle
/// aynı mekanizma — yeni paket yok).
///
/// Platform erişilemezse (Flutter binding kurulmamış birim testi ya da eklentinin
/// desteklenmediği hedef) depo "kayıt yok" davranır: seçim yalnız bellekte tutulur
/// ve uygulama ilk salona düşer. Sessizce yutulan bir VERİ hatası değil; kanalın
/// hiç açılmadığı durum. Alternatifi, salon listesini komple hata ekranına
/// düşürmek olurdu — bu, kalıcılıktan daha önemli bir yeteneği bozardı.
class SecureSalonSelectionStore implements SalonSelectionStore {
  const SecureSalonSelectionStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  /// `MethodChannel` çağrısı binding olmadan anında hata fırlatır; önce onu yokla.
  bool get _platformReady {
    try {
      ServicesBinding.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Platform çağrısını sınırlar: yanıt yoksa `null` (kayıt yok) sayılır.
  Future<String?> _read(String key) async {
    try {
      return await _storage.read(key: key).timeout(_kStorageTimeout);
    } on TimeoutException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<String?> read() async {
    if (!_platformReady) return null;
    final value = await _read(kSelectedSalonKey);
    return (value == null || value.isEmpty) ? null : value;
  }

  @override
  Future<void> write(String salonId) async {
    if (!_platformReady) return;
    try {
      await _storage.write(key: kSelectedSalonKey, value: salonId).timeout(_kStorageTimeout);
    } on TimeoutException {
      // Seçim bellekte kalır; kalıcılık yanıt vermedi.
    } on MissingPluginException {
      // Seçim bellekte kalır; kalıcılık bu platformda yok.
    }
  }

  @override
  Future<void> clear() async {
    if (!_platformReady) return;
    try {
      await _storage.delete(key: kSelectedSalonKey).timeout(_kStorageTimeout);
    } on TimeoutException {
      // Yanıt yok; sonraki açılışta bayat kimlik zaten ilk salona düşer.
    } on MissingPluginException {
      // Silinecek kalıcı kayıt yok.
    }
  }
}

/// Depoyu enjekte edilebilir kılar: testler `overrideWithValue` ile sahte depo verir.
final salonSelectionStoreProvider =
    Provider<SalonSelectionStore>((ref) => const SecureSalonSelectionStore());
