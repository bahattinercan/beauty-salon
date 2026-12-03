import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/core/network/api_provider.dart';
import 'package:salon_app/core/storage/salon_selection_store.dart';
import 'package:salon_app/features/appointments/data/appointments_provider.dart';
import 'package:salon_app/features/auth/data/auth_provider.dart';
import 'package:salon_app/features/dashboard/data/dashboard_provider.dart';
import 'package:salon_app/features/reviews/data/reviews_provider.dart';
import 'package:salon_app/features/salon/data/salon_provider.dart';
import 'package:salon_app/features/services/data/services_provider.dart';
import 'package:salon_app/features/staff/data/staff_provider.dart';

import '../../core/fake_api.dart';

/// #3 — çok salonlu sahip: seçim, kalıcılık ve salon kapsamlı verilerin tazelenmesi.
///
/// Kapsam:
///  - çok salonlu hesapta varsayılan ilk salon; geçişte seçim cihaza yazılır ve
///    salon kapsamlı provider'lar (staff/services/appointments/reviews/dashboard)
///    YENİ salonun verisini çeker,
///  - tek salonlu hesapta davranış bugünkü gibi (saklanan seçim yok, geçiş yok),
///  - bayat saklanan kimlik ilk salona düşer VE temizlenir,
///  - saklanan kimlik uygulama açılışında geri yüklenir.

/// Bellek içi depo: `FlutterSecureStorage` platform kanalına çıkmadan aynı sözleşme.
class _MemoryStore implements SalonSelectionStore {
  _MemoryStore([this.value]);

  String? value;
  int writes = 0;
  int clears = 0;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String salonId) async {
    value = salonId;
    writes++;
  }

  @override
  Future<void> clear() async {
    value = null;
    clears++;
  }
}

const _twoSalons = {
  'success': true,
  'data': [
    {
      'id': 'salon-1',
      'name': 'Güzellik Merkezi',
      'address': 'Kadıköy',
      'ratingAvg': 4.5,
      'reviewCount': 12,
    },
    {
      'id': 'salon-2',
      'name': 'Kuaför Dünya',
      'address': 'Beşiktaş',
      'ratingAvg': 4.0,
      'reviewCount': 3,
    },
  ],
};

const _oneSalon = {
  'success': true,
  'data': [
    {
      'id': 'salon-1',
      'name': 'Güzellik Merkezi',
      'ratingAvg': 4.5,
      'reviewCount': 12,
    },
  ],
};

Map<String, Object?> _twoSalonResponses() => {
      '/salons/owner/my-salons': _twoSalons,
      '/salons/salon-1/staff': {
        'data': [
          {'id': 'staff-1', 'fullName': 'Ayşe Yılmaz'},
        ],
      },
      '/salons/salon-2/staff': {
        'data': [
          {'id': 'staff-2', 'fullName': 'Burak Demir'},
        ],
      },
      '/salons/salon-1/services': {
        'data': [
          {'id': 'svc-1', 'name': 'Saç Kesimi', 'price': 300},
        ],
      },
      '/salons/salon-2/services': {
        'data': [
          {'id': 'svc-2', 'name': 'Manikür', 'price': 200},
        ],
      },
      '/appointments/salon/salon-1': {
        'data': [
          {
            'id': 'apt-1',
            'date': '2026-12-03',
            'startTime': '10:00',
            'endTime': '10:30',
            'status': 'PENDING',
            'customer': {'fullName': 'Salon Bir Müşterisi'},
          },
        ],
      },
      '/appointments/salon/salon-2': {
        'data': [
          {
            'id': 'apt-2',
            'date': '2026-12-03',
            'startTime': '11:00',
            'endTime': '11:30',
            'status': 'PENDING',
            'customer': {'fullName': 'Salon İki Müşterisi'},
          },
        ],
      },
      '/reviews/salon/salon-1': {
        'data': [
          {'id': 'rev-1', 'rating': 5, 'customer': {'fullName': 'Bir Yorumcu'}},
        ],
      },
      '/reviews/salon/salon-2': {
        'data': [
          {'id': 'rev-2', 'rating': 3, 'customer': {'fullName': 'İki Yorumcu'}},
        ],
      },
    };

ProviderContainer _container(FakeApi api, SalonSelectionStore store) => ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(api.client()),
        authProvider.overrideWith(() => FakeAuthNotifier()),
        salonSelectionStoreProvider.overrideWithValue(store),
      ],
    );

/// Geçiş sonrası provider'ı OKUYARAK yeniden kurar (Riverpod tembeldir: geçersiz
/// kılınan provider ancak okunduğunda — uygulamada `ref.watch` ile — yeniden
/// çalışır) ve yeni değeri bekler. `settle` yalnız ilk çözümü görür.
Future<void> _waitForValue<T>(
  AsyncValue<T> Function() readValue,
  bool Function(T value) matches,
  String reason,
) async {
  for (var i = 0; i < 300; i++) {
    final value = readValue();
    if (value.hasValue && matches(value.requireValue)) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('zaman aşımı: $reason');
}

/// Okuma gerektirmeyen koşullar (ör. istek sayacı) için bekleyici.
Future<void> _waitUntil(bool Function() done, String reason) async {
  for (var i = 0; i < 300; i++) {
    if (done()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('zaman aşımı: $reason');
}

Future<void> _bootstrapScoped(ProviderContainer container) async {
  await settle(container, authProvider);
  await settle(container, salonProvider);
  await settle(container, staffProvider);
  await settle(container, servicesProvider);
  await settle(container, salonAppointmentsProvider);
  await settle(container, reviewsProvider);
  await settle(container, dashboardProvider);
}

void main() {
  group('Çok salonlu hesap (#3)', () {
    test('varsayılan olarak listenin ilk salonu seçilir, depo boş kalır', () async {
      final store = _MemoryStore();
      final container = _container(FakeApi(responses: _twoSalonResponses()), store);
      addTearDown(container.dispose);

      await _bootstrapScoped(container);

      expect(container.read(ownedSalonsProvider).requireValue.length, 2);
      expect(container.read(salonProvider).requireValue!.id, 'salon-1');
      expect(container.read(salonProvider.notifier).selectedSalonId, 'salon-1');
      expect(store.value, isNull, reason: 'ilk salon zaten varsayılan; yazmaya gerek yok');
    });

    test('geçiş seçimi cihaza yazar ve tüm salon kapsamlı provider yeni salonu çeker', () async {
      final store = _MemoryStore();
      final api = FakeApi(responses: _twoSalonResponses());
      final container = _container(api, store);
      addTearDown(container.dispose);

      await _bootstrapScoped(container);
      expect(container.read(staffProvider).requireValue.single.fullName, 'Ayşe Yılmaz');
      expect(container.read(salonAppointmentsProvider).requireValue.single.customerName,
          'Salon Bir Müşterisi');
      expect(container.read(reviewsProvider).requireValue.reviews.single.customerName,
          'Bir Yorumcu');

      await container.read(salonProvider.notifier).selectSalon('salon-2');

      expect(container.read(salonProvider).requireValue!.id, 'salon-2');
      expect(store.value, 'salon-2', reason: 'seçim cihazda saklanır');

      // Her salon kapsamlı provider yeni salonun verisini çeker.
      await _waitForValue(
        () => container.read(staffProvider),
        (v) => v.single.fullName == 'Burak Demir',
        'staff yeni salonun çalışanını gösterir',
      );
      await _waitForValue(
        () => container.read(servicesProvider),
        (v) => v.single.name == 'Manikür',
        'services yeni salonun hizmetini gösterir',
      );
      await _waitForValue(
        () => container.read(salonAppointmentsProvider),
        (v) => v.single.customerName == 'Salon İki Müşterisi',
        'appointments yeni salonun randevusunu gösterir',
      );
      await _waitForValue(
        () => container.read(reviewsProvider),
        (v) => v.reviews.single.customerName == 'İki Yorumcu',
        'reviews yeni salonun yorumunu gösterir',
      );

      expect(api.called('GET', '/salons/salon-2/staff'), true);
      expect(api.called('GET', '/salons/salon-2/services'), true);
      expect(api.called('GET', '/reviews/salon/salon-2'), true);
      // Dashboard da seçili salonu izler: okunduğunda yeni salonun randevu ucunu
      // (appointments provider'ının isteğine EK olarak) çağırır.
      container.read(dashboardProvider);
      await _waitUntil(
        () => api.requests.where((r) => r == 'GET /appointments/salon/salon-2').length >= 2,
        'dashboard yeni salon için istek atar',
      );
      expect(container.read(dashboardProvider).hasError, false);

      // Geri dönüş de aynı sözleşmeyle çalışır.
      await container.read(salonProvider.notifier).selectSalon('salon-1');
      expect(store.value, 'salon-1');
      await _waitForValue(
        () => container.read(staffProvider),
        (v) => v.single.fullName == 'Ayşe Yılmaz',
        'geri dönüşte staff ilk salonun çalışanını gösterir',
      );
      expect(container.read(salonProvider).requireValue!.id, 'salon-1');
    });

    test('bilinmeyen salon kimliği yok sayılır (liste dışı seçim olmaz)', () async {
      final store = _MemoryStore();
      final container = _container(FakeApi(responses: _twoSalonResponses()), store);
      addTearDown(container.dispose);

      await _bootstrapScoped(container);
      await container.read(salonProvider.notifier).selectSalon('salon-yok');

      expect(container.read(salonProvider).requireValue!.id, 'salon-1');
      expect(store.value, isNull);
    });
  });

  group('Saklanan seçim (#3)', () {
    test('uygulama açılışında saklanan salon geri yüklenir', () async {
      final store = _MemoryStore('salon-2');
      final container = _container(FakeApi(responses: _twoSalonResponses()), store);
      addTearDown(container.dispose);

      await _bootstrapScoped(container);

      expect(container.read(salonProvider).requireValue!.id, 'salon-2');
      expect(container.read(staffProvider).requireValue.single.fullName, 'Burak Demir');
      expect(store.value, 'salon-2', reason: 'geçerli seçim korunur');
    });

    test('bayat saklanan kimlik ilk salona düşer ve temizlenir', () async {
      final store = _MemoryStore('silinmis-salon');
      final container = _container(FakeApi(responses: _twoSalonResponses()), store);
      addTearDown(container.dispose);

      await _bootstrapScoped(container);

      expect(container.read(salonProvider).requireValue!.id, 'salon-1');
      expect(store.value, isNull, reason: 'bayat kayıt silinir');
      expect(store.clears, greaterThan(0));
      expect(store.writes, 0, reason: 'bayat değer yeni kimlikle ezilmez, temizlenir');
    });
  });

  group('Tek salonlu hesap (#3)', () {
    test('tek salon seçili kalır, depo boş kalır ve geçiş yapacak ikinci salon yoktur', () async {
      final store = _MemoryStore();
      final container = _container(
        FakeApi(responses: {
          '/salons/owner/my-salons': _oneSalon,
          '/salons/salon-1/staff': {
            'data': [
              {'id': 'staff-1', 'fullName': 'Ayşe Yılmaz'},
            ],
          },
        }),
        store,
      );
      addTearDown(container.dispose);

      await settle(container, authProvider);
      await settle(container, salonProvider);
      await settle(container, staffProvider);

      expect(container.read(ownedSalonsProvider).requireValue.length, 1);
      expect(container.read(salonProvider).requireValue!.id, 'salon-1');
      expect(container.read(staffProvider).requireValue.single.fullName, 'Ayşe Yılmaz');
      expect(store.value, isNull);
      expect(store.writes, 0);

      // Aynı salonu yeniden seçmek gereksiz yazma üretmez.
      await container.read(salonProvider.notifier).selectSalon('salon-1');
      expect(store.writes, 0);
    });
  });
}
