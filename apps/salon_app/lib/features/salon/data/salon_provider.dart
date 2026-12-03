import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_provider.dart';
import '../../../core/storage/salon_selection_store.dart';
import '../../auth/data/auth_provider.dart';

class WorkingDay {
  final String open;
  final String close;
  final bool isClosed;

  const WorkingDay({required this.open, required this.close, required this.isClosed});

  factory WorkingDay.fromJson(Map<String, dynamic> j) => WorkingDay(
        open: j['open']?.toString() ?? '09:00',
        close: j['close']?.toString() ?? '18:00',
        isClosed: j['isClosed'] as bool? ?? false,
      );

  /// #21 — metin TAŞIMAZ: kapalı gün `null` döner, "Kapalı" cümlesini sunum
  /// katmanı aktif dile göre (`S.closed`) kurar.
  String? get displayTimeRange {
    if (isClosed) return null;
    return '$open - $close';
  }

  Map<String, dynamic> toJson() => {'open': open, 'close': close, 'isClosed': isClosed};

  static WorkingDay get defaultOpen => const WorkingDay(open: '09:00', close: '18:00', isClosed: false);
  static WorkingDay get defaultClosed => const WorkingDay(open: '09:00', close: '18:00', isClosed: true);
}

const kDayKeys = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];

class SalonInfo {
  final String id;
  final String name;
  final String? address;
  final String? phone;
  final String? email;
  final String? description;
  final double ratingAvg;
  final int reviewCount;
  final Map<String, WorkingDay> workingHours;
  final bool isVerified;
  final String? logoUrl;
  final String? coverImageUrl;
  final List<String> galleryImages;

  const SalonInfo({
    required this.id,
    required this.name,
    this.address,
    this.phone,
    this.email,
    this.description,
    required this.ratingAvg,
    required this.reviewCount,
    required this.workingHours,
    this.isVerified = false,
    this.logoUrl,
    this.coverImageUrl,
    this.galleryImages = const [],
  });

  factory SalonInfo.fromJson(Map<String, dynamic> j) {
    final raw = j['workingHours'];
    final Map<String, WorkingDay> hours = {};
    if (raw is Map) {
      for (final key in kDayKeys) {
        if (raw[key] is Map) {
          hours[key] = WorkingDay.fromJson(Map<String, dynamic>.from(raw[key] as Map));
        }
      }
    }
    return SalonInfo(
      id: j['id']?.toString() ?? '',
      name: j['name']?.toString() ?? '',
      address: j['address']?.toString(),
      phone: j['phone']?.toString(),
      email: j['email']?.toString(),
      description: j['description']?.toString(),
      ratingAvg: (j['ratingAvg'] as num?)?.toDouble() ?? 0.0,
      reviewCount: (j['reviewCount'] as num?)?.toInt() ?? 0,
      workingHours: hours,
      isVerified: (j['isVerified'] as bool?) ?? false,
      logoUrl: j['logoUrl']?.toString(),
      coverImageUrl: j['coverImageUrl']?.toString(),
      galleryImages: (j['galleryImages'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList(),
    );
  }
}

final salonProvider = AsyncNotifierProvider<SalonNotifier, SalonInfo?>(SalonNotifier.new);

/// Sahibin TÜM salonları — salon seçicinin listesi ve seçim doğrulamasının kaynağı.
///
/// `/salons/owner/my-salons` yanıtı TEK yerde çözümlenir; `salonProvider` seçili
/// salonu bu listenin içinden seçer. Oturum kapandığında (`authProvider` değişimi)
/// liste boşalır.
final ownedSalonsProvider = AsyncNotifierProvider<OwnedSalonsNotifier, List<SalonInfo>>(
  OwnedSalonsNotifier.new,
  // Otomatik yeniden deneme YOK: liste çekilemezse ekranlar kendi "tekrar dene"
  // düğmesini gösterir. Aksi hâlde `.future` yeni bir deneme beklerken asılı
  // kalıyor ve hata üst katmana hiç ulaşmıyordu.
  retry: (_, _) => null,
);

class OwnedSalonsNotifier extends AsyncNotifier<List<SalonInfo>> {
  @override
  Future<List<SalonInfo>> build() => _fetch();

  Future<List<SalonInfo>> _fetch() async {
    final auth = await ref.watch(authProvider.future);
    if (!auth.isLoggedIn) return const [];

    final response = await ref.read(apiClientProvider).dio.get('/salons/owner/my-salons');
    // Sınır doğrulaması: gövde beklenen biçimde değilse liste boş sayılır.
    final body = response.data;
    final list = body is Map ? body['data'] as List? : null;
    if (list == null) return const [];
    return list
        .map((e) => SalonInfo.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_fetch);
  }
}

/// Seçili salon: `AsyncNotifier<SalonInfo?>`. Tip DEĞİŞMEDİ — salon kapsamlı
/// provider'lar (`staff`, `services`, `appointments`, `reviews`, `dashboard`,
/// `products`) ve ekranlar bu durumu okur; seçim değişince yeniden kurulurlar.
class SalonNotifier extends AsyncNotifier<SalonInfo?> {
  /// Seçili salon kimliği; salon yokken `null`.
  String? get selectedSalonId => state.asData?.value?.id;

  @override
  Future<SalonInfo?> build() => _fetch();

  /// #3 — seçim sırası: cihazda saklanan kimlik → (yoksa) listenin ilki.
  ///
  /// Saklanan kimlik listede yoksa (salon silinmiş veya hesap değişmiş) bayat
  /// değer SİLİNİR ve ilk salona düşülür; böylece bir sonraki açılış da tutarlı olur.
  Future<SalonInfo?> _fetch() async {
    // `read` (watch değil): mevcut sözleşme korunur — seçili salon yalnız kendi
    // yenilemesinde (`build`/`refresh`) hesaplanır, liste değişimi seçimi kendi
    // başına DEĞİŞTİRMEZ (geçiş tek yol: `selectSalon`).
    final salons = await ref.read(ownedSalonsProvider.future);
    if (salons.isEmpty) {
      // Hesapta salon yok (#23): saklanan seçim anlamsız kalmasın.
      await _store.clear();
      return null;
    }

    final storedId = await _store.read();
    if (storedId == null) return salons.first;

    for (final salon in salons) {
      if (salon.id == storedId) return salon;
    }
    await _store.clear();
    return salons.first;
  }

  SalonSelectionStore get _store => ref.read(salonSelectionStoreProvider);

  /// #3 — salonlar arasında geçiş: seçim cihaza yazılır, durum güncellenir ve
  /// `salonProvider`'ı izleyen tüm salon kapsamlı provider'lar yeni salonun
  /// verisini çeker. Bilinmeyen kimlik sessizce yok sayılır (liste dışı seçim olmaz).
  Future<void> selectSalon(String salonId) async {
    final salons = ref.read(ownedSalonsProvider).asData?.value ?? const <SalonInfo>[];
    SalonInfo? target;
    for (final salon in salons) {
      if (salon.id == salonId) target = salon;
    }
    if (target == null || target.id == state.asData?.value?.id) return;

    await _store.write(target.id);
    // AsyncLoading ara adımı YOK: geçişte ekranlar boş duruma düşmesin, yalnız
    // yeni salonun verisi gelsin.
    state = AsyncData(target);
  }

  /// Seçili salonu yeniden okur. Sahibin listesi de tazelenir (yeni salon
  /// eklendiyse seçici ve saklanan seçim aynı turda güncellenir).
  Future<void> refresh() async {
    ref.invalidate(ownedSalonsProvider);
    state = const AsyncLoading();
    state = await AsyncValue.guard(_fetch);
  }

  Future<void> updateInfo(Map<String, dynamic> data) async {
    final id = state.asData?.value?.id;
    if (id == null) return;
    await ref.read(apiClientProvider).dio.patch('/salons/$id', data: data);
    // Liste de tazelenir: seçicide salonun adı eski kalmasın.
    ref.invalidate(ownedSalonsProvider);
    state = await AsyncValue.guard(_fetch);
  }

  Future<void> requestEmailChange(String newEmail, {String verifyVia = 'email'}) async {
    final id = state.asData?.value?.id;
    if (id == null) return;
    await ref.read(apiClientProvider).dio.post('/salons/$id/request-email-change', data: {'newEmail': newEmail, 'verifyVia': verifyVia});
  }

  Future<void> confirmEmailChange(String token) async {
    final id = state.asData?.value?.id;
    if (id == null) return;
    await ref.read(apiClientProvider).dio.post('/salons/$id/confirm-email-change', data: {'token': token});
    ref.invalidate(ownedSalonsProvider);
    state = await AsyncValue.guard(_fetch);
  }

  Future<void> requestPhoneChange(String newPhone, {String verifyVia = 'sms'}) async {
    final id = state.asData?.value?.id;
    if (id == null) return;
    await ref.read(apiClientProvider).dio.post('/salons/$id/request-phone-change', data: {'newPhone': newPhone, 'verifyVia': verifyVia});
  }

  Future<void> confirmPhoneChange(String token) async {
    final id = state.asData?.value?.id;
    if (id == null) return;
    await ref.read(apiClientProvider).dio.post('/salons/$id/confirm-phone-change', data: {'token': token});
    ref.invalidate(ownedSalonsProvider);
    state = await AsyncValue.guard(_fetch);
  }

  // SA-003: Salon soft delete
  Future<void> deleteSalon(String salonId) async {
    final api = ref.read(apiClientProvider);
    await api.dio.delete('/salons/$salonId');
    // #3 — silinen salon saklanan seçimse kayıt temizlenir; aksi hâlde bir
    // sonraki açılışta bayat kimlik okunurdu.
    if (await _store.read() == salonId) await _store.clear();
    state = const AsyncData(null);
  }

  /// #23 — Silme sonrası TEK sözleşme: kayıt silinir VE oturum kapatılır.
  ///
  /// Önceki hali yalnız `state = null` yapıp `/login`e gidiyordu; router oturumu
  /// hâlâ açık gördüğü için kullanıcıyı boş dashboard'a geri atıyordu. Oturum
  /// kapatılınca `/login` kalıcı olur ve hesap başka hesapla değiştirilebilir.
  Future<void> deleteSalonAndSignOut(String salonId) async {
    await deleteSalon(salonId);
    await ref.read(authProvider.notifier).logout();
  }
}
