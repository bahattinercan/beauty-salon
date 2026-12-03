import 'dart:async';

import 'package:customer_app/core/di/injection.dart';
import 'package:customer_app/core/error/failures.dart';
import 'package:customer_app/features/booking/domain/entities/booking_slot.dart';
import 'package:customer_app/features/booking/domain/repositories/booking_repository.dart';
import 'package:customer_app/features/booking/domain/usecases/create_booking_usecase.dart';
import 'package:customer_app/features/booking/domain/usecases/get_available_slots_usecase.dart';
import 'package:customer_app/features/booking/presentation/providers/booking_provider.dart';
import 'package:customer_app/features/booking/presentation/screens/booking_screen.dart';
import 'package:customer_app/features/salon_detail/domain/entities/review_page.dart';
import 'package:customer_app/features/salon_detail/domain/entities/salon_detail.dart';
import 'package:customer_app/features/salon_detail/domain/repositories/salon_detail_repository.dart';
import 'package:customer_app/features/salon_detail/domain/usecases/get_salon_detail_usecase.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

/// Üç çalışan da `s1` hizmetini sunuyor: "Fark etmez" seçildiğinde eski kod
/// üç ayrı availability isteği atıyordu (#38).
const SalonDetail tSalon = SalonDetail(
  id: 'salon-1',
  name: 'Elegance',
  address: 'Adres',
  ratingAvg: 4.5,
  reviewCount: 10,
  services: [
    SalonDetailService(id: 's1', name: 'Saç Kesimi', price: 250, durationMinutes: 45),
    SalonDetailService(id: 's2', name: 'Cilt Bakımı', price: 400, durationMinutes: 60),
  ],
  staff: [
    SalonDetailStaff(id: 'st1', fullName: 'Ada', serviceIds: ['s1']),
    SalonDetailStaff(id: 'st2', fullName: 'Bora', serviceIds: ['s1']),
    SalonDetailStaff(id: 'st3', fullName: 'Ceren', serviceIds: ['s1']),
  ],
);

/// Availability çağrılarını sayan ve istenen yanıtı döndüren sahte depo.
class CountingBookingRepository implements BookingRepository {
  int availabilityCalls = 0;
  final List<String?> requestedStaffIds = [];
  final List<String> requestedDates = [];

  /// Uçuştaki isteği askıda tutmak için (dedupe testi).
  Completer<void>? gate;

  /// Bir sonraki availability yanıtı; null ise tek boş saat döner.
  Either<Failure, List<BookingSlot>>? response;

  @override
  Future<Either<Failure, List<BookingSlot>>> getAvailableSlots({
    required String salonId,
    String? staffId,
    required List<String> serviceIds,
    required String date,
  }) async {
    availabilityCalls++;
    requestedStaffIds.add(staffId);
    requestedDates.add(date);

    if (gate != null) await gate!.future;

    return response ??
        const Right([BookingSlot(time: '10:00', available: true)]);
  }

  @override
  Future<Either<Failure, String>> createBooking({
    required String salonId,
    String? staffId,
    required List<String> serviceIds,
    required String date,
    required String startTime,
    String? note,
  }) async =>
      const Right('appointment-1');
}

class FakeSalonDetailRepository implements SalonDetailRepository {
  @override
  Future<Either<Failure, SalonDetail>> getSalonDetail(String salonId) async =>
      const Right(tSalon);

  @override
  Future<Either<Failure, ReviewPage>> getSalonReviews({
    required String salonId,
    int page = 1,
    int limit = 20,
  }) async =>
      const Right(ReviewPage(reviews: [], page: 1, totalPages: 1, total: 0));
}

void main() {
  late CountingBookingRepository bookingRepo;
  late ProviderContainer container;

  final provider = bookingProvider('salon-1');

  setUp(() async {
    await getIt.reset();
    bookingRepo = CountingBookingRepository();
    getIt.registerSingleton<GetAvailableSlotsUseCase>(
      GetAvailableSlotsUseCase(bookingRepo),
    );
    getIt.registerSingleton<GetSalonDetailUseCase>(
      GetSalonDetailUseCase(FakeSalonDetailRepository()),
    );
    getIt.registerSingleton<CreateBookingUseCase>(CreateBookingUseCase(bookingRepo));
    container = ProviderContainer();
    container.listen(provider, (_, _) {});
    await container.read(provider.future);
  });

  tearDown(() async {
    container.dispose();
    await getIt.reset();
  });

  BookingNotifier notifier() => container.read(provider.notifier);

  group('availability istek sayısı (#38)', () {
    test('"fark etmez" için tarih seçimi TEK istek atar (3 yetkin çalışan)', () async {
      final sut = notifier();
      sut.toggleService(0);
      sut.selectStaff(-1);

      await sut.setDate(DateTime(2026, 2, 10));

      expect(bookingRepo.availabilityCalls, 1,
          reason: 'çalışan sayısı istek sayısını çarpmamalı; sunucu birleşimi hesaplar');
      expect(bookingRepo.requestedStaffIds, [null],
          reason: '"fark etmez" seçiminde staffId gönderilmez');
      expect(bookingRepo.requestedDates, ['2026-02-10']);
      expect(container.read(provider).asData?.value.slots.length, 1);
    });

    test('seçilen çalışan için tek istek ve o çalışanın staffId`si gider', () async {
      final sut = notifier();
      sut.toggleService(0);
      sut.selectStaff(1);

      await sut.setDate(DateTime(2026, 2, 11));

      expect(bookingRepo.availabilityCalls, 1);
      expect(bookingRepo.requestedStaffIds, ['st2']);
    });

    test('zaman adımına ilk geçiş TEK tur atar', () async {
      final sut = notifier();
      sut.toggleService(0);
      sut.selectStaff(-1);

      sut.nextStep(); // 0 -> 1
      sut.nextStep(); // 1 -> 2 (loadSlots'u kendisi tetikler)
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(container.read(provider).asData?.value.step, 2);
      expect(bookingRepo.availabilityCalls, 1,
          reason: 'nextStep() yüklerken ekranın ayrıca loadSlots() çağırması ikiye katlıyordu');
    });

    test('aynı slot değişimi uçuştayken ikinci çağrı yok sayılır', () async {
      final sut = notifier();
      sut.toggleService(0);
      sut.selectStaff(-1);
      bookingRepo.gate = Completer<void>();

      final first = sut.loadSlots();
      await sut.loadSlots(); // aynı (date, services, staff): yok sayılır

      expect(bookingRepo.availabilityCalls, 1);

      bookingRepo.gate!.complete();
      bookingRepo.gate = null;
      await first;

      expect(container.read(provider).asData?.value.loadingSlots, isFalse);
      expect(container.read(provider).asData?.value.slots, isNotEmpty);
    });

    test('tarih değişince yeni tur atılır (1 istek/dokunuş)', () async {
      final sut = notifier();
      sut.toggleService(0);
      sut.selectStaff(-1);

      await sut.setDate(DateTime(2026, 2, 12));
      await sut.setDate(DateTime(2026, 2, 13));

      expect(bookingRepo.availabilityCalls, 2);
      expect(bookingRepo.requestedDates, ['2026-02-12', '2026-02-13']);
    });

    test('hata boş listeden ayrılır: error dolu, slot boş, tekrar deneme çalışır', () async {
      final sut = notifier();
      sut.toggleService(0);
      sut.selectStaff(-1);
      bookingRepo.response = const Left(ServerFailure('429 too many requests'));

      await sut.setDate(DateTime(2026, 2, 14));

      final failed = container.read(provider).asData!.value;
      expect(failed.slots, isEmpty);
      expect(failed.error, isNotNull, reason: '429/ağ hatası "müsait saat yok" gibi görünmemeli');

      bookingRepo.response = null;
      await sut.loadSlots();

      final retried = container.read(provider).asData!.value;
      expect(retried.error, isNull);
      expect(retried.slots, isNotEmpty);
      expect(bookingRepo.availabilityCalls, 2);
    });

    test('yetkin çalışan yoksa istek atılmaz', () async {
      final sut = notifier();
      sut.toggleService(0);
      sut.toggleService(1); // s1 + s2: hiçbir çalışan ikisini birden sunmuyor

      await sut.setDate(DateTime(2026, 2, 15));

      expect(bookingRepo.availabilityCalls, 0);
      expect(container.read(provider).asData?.value.slots, isEmpty);
    });
  });

  group('BookingScreen — ilk geçişte tek tur (#38)', () {
    testWidgets('hizmet + "Fark Etmez" sonrası zaman adımı 1 istek atar', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: BookingScreen(salonId: 'salon-1')),
        ),
      );
      // İlk yükleme (salon detayı) ve animasyonlar için sınırlı pompa:
      // yükleme iskeleti sonsuz animasyon olduğu için pumpAndSettle kullanılmaz.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Saç Kesimi'));
      await tester.pump(const Duration(milliseconds: 250));

      await tester.tap(find.text('Next'));
      await tester.pump(const Duration(milliseconds: 250));

      await tester.tap(find.text('Any Staff'));
      await tester.pump(const Duration(milliseconds: 250));

      expect(bookingRepo.availabilityCalls, 0,
          reason: 'personel adımında henüz availability istenmez');

      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));

      expect(bookingRepo.availabilityCalls, 1,
          reason: 'zaman adımına ilk geçiş tek tur olmalı');
    });
  });
}
