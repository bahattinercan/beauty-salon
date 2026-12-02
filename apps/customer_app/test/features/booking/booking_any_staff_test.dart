import 'package:customer_app/features/booking/domain/staff_capability.dart';
import 'package:customer_app/features/booking/presentation/providers/booking_provider.dart';
import 'package:customer_app/features/booking/presentation/widgets/staff_step.dart';
import 'package:customer_app/features/salon_detail/domain/entities/salon_detail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// İki hizmet AYNI adı taşıyor ama farklı kimlikler: `s2` ve `s3`.
/// Yetkinlik kimlikle eşleşmezse Merve `Cilt Bakımı (s3)` için de "yetkin"
/// sanılıyordu (#39).
SalonDetail buildSalon() => const SalonDetail(
      id: 'salon-1',
      name: 'Elegance',
      address: 'Adres',
      ratingAvg: 4.5,
      reviewCount: 10,
      services: [
        SalonDetailService(id: 's1', name: 'Saç Kesimi', price: 250, durationMinutes: 45),
        SalonDetailService(id: 's2', name: 'Cilt Bakımı', price: 400, durationMinutes: 60),
        SalonDetailService(id: 's3', name: 'Cilt Bakımı', price: 500, durationMinutes: 30),
      ],
      staff: [
        // Ada: hem saç kesimi hem (s2) cilt bakımı sunuyor.
        SalonDetailStaff(
          id: 'st1',
          fullName: 'Ada Yılmaz',
          serviceNames: ['Saç Kesimi', 'Cilt Bakımı'],
          serviceIds: ['s1', 's2'],
        ),
        // Bora: yalnız saç kesimi + (s3) cilt bakımı.
        SalonDetailStaff(
          id: 'st2',
          fullName: 'Bora Demir',
          serviceNames: ['Saç Kesimi', 'Cilt Bakımı'],
          serviceIds: ['s1', 's3'],
        ),
        // Ceren: adı iki hizmete de uyuyor ama kimlik olarak yalnız s1'i sunuyor.
        // Ada göre eşleşme onu yanlışlıkla yetkin gösterirdi.
        SalonDetailStaff(
          id: 'st3',
          fullName: 'Ceren Ak',
          serviceNames: ['Saç Kesimi', 'Cilt Bakımı'],
          serviceIds: ['s1'],
        ),
      ],
    );

void main() {
  group('staffServesAllServices — kimlikle eşleşme', () {
    final salon = buildSalon();
    final ada = salon.staff[0];
    final bora = salon.staff[1];

    test('aynı adlı başka hizmetin kimliği yetkinlik vermez', () {
      final ciltBakimiS3 = [salon.services[2]];

      expect(
        staffServesAllServices(ada, ciltBakimiS3),
        isFalse,
        reason: 'Ada s3 kimliğini sunmuyor; ada göre eşleşme yanlış yetkinlik verirdi',
      );
      expect(staffServesAllServices(bora, ciltBakimiS3), isTrue);
    });

    test('seçilen tüm hizmetlerin kimliği gerekir', () {
      final sacVeS2 = [salon.services[0], salon.services[1]];

      expect(staffServesAllServices(ada, sacVeS2), isTrue);
      expect(staffServesAllServices(bora, sacVeS2), isFalse);
    });

    test('kimlik taşımayan eski yanıtta ada göre eşleşmeye düşer', () {
      const legacy = SalonDetailStaff(
        id: 'st9',
        fullName: 'Deniz',
        serviceNames: ['Saç Kesimi'],
      );

      expect(staffServesAllServices(legacy, [salon.services[0]]), isTrue);
    });

    test('capableStaffIndexes yalnız kimliği uyan çalışanları verir', () {
      expect(capableStaffIndexes(salon, [salon.services[0], salon.services[1]]), [0]);
      expect(capableStaffIndexes(salon, [salon.services[0], salon.services[2]]), [1]);
      expect(capableStaffIndexes(salon, []), isEmpty);
    });
  });

  group('resolveStaffIdForRequest — any-staff sabitlenmez', () {
    final salon = buildSalon();

    test('herhangi bir personel seçilince null döner (capable.first değil)', () {
      expect(
        resolveStaffIdForRequest(salon: salon, staffIndex: -1),
        isNull,
        reason: 'istemci çalışan sabitlememeli; boş olanı sunucu seçer',
      );
    });

    test('henüz seçim yoksa null döner', () {
      expect(resolveStaffIdForRequest(salon: salon, staffIndex: null), isNull);
    });

    test('açıkça seçilen çalışanın id`si gönderilir', () {
      expect(resolveStaffIdForRequest(salon: salon, staffIndex: 1), 'st2');
    });

    test('aralık dışı indeks null döner', () {
      expect(resolveStaffIdForRequest(salon: salon, staffIndex: 7), isNull);
    });
  });

  group('StaffStep — seçenekler', () {
    Future<void> pump(WidgetTester tester, List<int> selected, void Function(int) onSelect) async {
      final state = BookingState(
        salon: buildSalon(),
        serviceIndexes: const [0, 1],
        staffIndex: selected.isEmpty ? null : selected.first,
        date: DateTime(2026, 1, 1),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: StaffStep(state: state, onSelect: onSelect)),
        ),
      );
      await tester.pump();
    }

    testWidgets('yalnız seçilen hizmetleri sunan çalışanlar listelenir', (tester) async {
      await pump(tester, const [], (_) {});

      // s1 + s2 isteniyor: Ada (s1,s2) uygun; Bora (s1,s3) değil; Ceren (s1) değil.
      expect(find.text('Ada Yılmaz'), findsOneWidget);
      expect(find.text('Bora Demir'), findsNothing);
      expect(find.text('Ceren Ak'), findsNothing);
    });

    testWidgets('"herhangi bir personel" seçeneği -1 gönderir', (tester) async {
      int? selected;
      await pump(tester, const [-1], (index) => selected = index);

      // Varsayılan (İngilizce) metin; `S.bookingAnyStaff`.
      final anyStaff = find.text('Any Staff');
      expect(anyStaff, findsOneWidget);

      await tester.tap(anyStaff);
      await tester.pump();

      expect(selected, -1);
    });
  });
}
