import 'package:flutter_test/flutter_test.dart';
import 'package:customer_app/features/appointments/data/models/appointment_model.dart';
import 'package:customer_app/features/booking/presentation/providers/booking_provider.dart';
import 'package:customer_app/features/salon_detail/domain/entities/salon_detail.dart';

SalonDetail buildSalon() => const SalonDetail(
      id: 'salon-1',
      name: 'Elegance',
      address: 'Adres',
      ratingAvg: 4.5,
      reviewCount: 10,
      workingHours: {},
      services: [
        SalonDetailService(id: 's1', name: 'Saç Kesimi', price: 250, durationMinutes: 45),
        SalonDetailService(id: 's2', name: 'Cilt Bakımı', price: 400, durationMinutes: 60),
      ],
      staff: [
        SalonDetailStaff(id: 'st1', fullName: 'Merve', serviceNames: ['Saç Kesimi']),
        SalonDetailStaff(id: 'st2', fullName: 'Selin', serviceNames: ['Saç Kesimi', 'Cilt Bakımı']),
      ],
    );

void main() {
  group('BookingState — çoklu hizmet', () {
    test('seçilen hizmetlerin toplam fiyat ve süresini verir', () {
      final state = BookingState(
        salon: buildSalon(),
        serviceIndexes: const [0, 1],
        date: DateTime(2026, 1, 1),
      );

      expect(state.services.length, 2);
      expect(state.totalPrice, 650);
      expect(state.totalDurationMinutes, 105);
      expect(state.servicesLabel, 'Saç Kesimi + Cilt Bakımı');
      expect(state.service?.id, 's1', reason: 'ana hizmet ilk seçilen olmalı');
    });

    test('hizmet seçilmeden ilerlenemez, seçilince ilerlenebilir', () {
      final empty = BookingState(salon: buildSalon(), date: DateTime(2026, 1, 1));
      final selected = empty.copyWith(serviceIndexes: const [1]);

      expect(empty.canProceed(), isFalse);
      expect(selected.canProceed(), isTrue);
      expect(selected.isServiceSelected(1), isTrue);
      expect(selected.isServiceSelected(0), isFalse);
    });

    test('copyWith null ile saat/çalışan alanlarını temizler', () {
      final state = BookingState(
        salon: buildSalon(),
        serviceIndexes: const [0],
        staffIndex: 1,
        time: '10:00',
        date: DateTime(2026, 1, 1),
      );

      final cleared = state.copyWith(time: null, staffIndex: null);

      expect(cleared.time, isNull);
      expect(cleared.staffIndex, isNull);
      expect(cleared.serviceIndexes, const [0], reason: 'hizmet seçimi korunur');
    });
  });

  group('AppointmentModel — çoklu hizmet ayrıştırma', () {
    test('services[] ve toplamları okur', () {
      final model = AppointmentModel.fromJson({
        'id': 'a1',
        'date': '2026-01-01',
        'startTime': '10:00',
        'endTime': '11:45',
        'status': 'PENDING',
        'services': [
          {'id': 's1', 'name': 'Saç Kesimi', 'price': 250, 'durationMinutes': 45},
          {'id': 's2', 'name': 'Cilt Bakımı', 'price': 400, 'durationMinutes': 60},
        ],
        'totalPrice': 650,
        'totalDurationMinutes': 105,
        'service': {'id': 's1', 'name': 'Saç Kesimi', 'price': 250, 'durationMinutes': 45},
      });

      final entity = model.toEntity();
      expect(entity.services.length, 2);
      expect(entity.servicesLabel, 'Saç Kesimi + Cilt Bakımı');
      expect(entity.totalPrice, 650);
      expect(entity.totalDurationMinutes, 105);
      expect(entity.service?.id, 's1');
    });

    test('eski tek hizmetli yanıtı tek elemanlı listeye çevirir', () {
      final model = AppointmentModel.fromJson({
        'id': 'a2',
        'date': '2026-01-01',
        'startTime': '10:00',
        'endTime': '10:45',
        'status': 'CONFIRMED',
        'service': {'id': 's1', 'name': 'Saç Kesimi', 'price': 250, 'durationMinutes': 45},
      });

      final entity = model.toEntity();
      expect(entity.services.length, 1);
      expect(entity.servicesLabel, 'Saç Kesimi');
      expect(entity.totalPrice, 250);
      expect(entity.totalDurationMinutes, 45);
    });
  });
}
