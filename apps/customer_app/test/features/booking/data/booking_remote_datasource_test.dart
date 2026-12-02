import 'package:customer_app/core/constants/api_constants.dart';
import 'package:customer_app/core/error/failures.dart';
import 'package:customer_app/core/network/api_client.dart';
import 'package:customer_app/features/booking/data/datasources/booking_remote_datasource.dart';
import 'package:customer_app/features/booking/data/repositories/booking_repository_impl.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockApiClient extends Mock implements ApiClient {}

Response<dynamic> _response(Object? data) => Response<dynamic>(
      requestOptions: RequestOptions(path: ApiConstants.appointments),
      data: data,
      statusCode: 201,
    );

void main() {
  late MockApiClient apiClient;
  late BookingRemoteDataSourceImpl dataSource;

  setUp(() {
    apiClient = MockApiClient();
    dataSource = BookingRemoteDataSourceImpl(apiClient);
  });

  void stubCreate(Object? payload) {
    when(() => apiClient.post(ApiConstants.appointments, data: any(named: 'data')))
        .thenAnswer((_) async => _response(payload));
  }

  Future<String> create({String? staffId}) => dataSource.createBooking(
        salonId: 'salon-1',
        staffId: staffId,
        serviceIds: const ['s1'],
        date: '2026-01-01',
        startTime: '10:00',
      );

  group('createBooking — yanıt zarfı (#33)', () {
    test('appointment id zarfın içinden (data.id) okunur', () async {
      stubCreate({
        'success': true,
        'data': {'id': 'abc', 'salonId': 'salon-1'},
        'timestamp': '2026-01-01T10:00:00.000Z',
      });

      expect(await create(), 'abc');
    });

    test('zarf içinde id yoksa salon id`sine düşmez, hata verir', () async {
      stubCreate({
        'success': true,
        'data': {'salonId': 'salon-1'},
        'timestamp': '2026-01-01T10:00:00.000Z',
      });

      expect(create, throwsA(isA<MissingAppointmentIdException>()));
    });

    test('data zarfı hiç yoksa hata verir', () async {
      stubCreate({'success': true, 'timestamp': '2026-01-01T10:00:00.000Z'});

      expect(create, throwsA(isA<MissingAppointmentIdException>()));
    });

    test('repository eksik id`yi Left(ServerFailure) olarak yüzeye çıkarır', () async {
      stubCreate({
        'success': true,
        'data': {'salonId': 'salon-1'},
        'timestamp': '2026-01-01T10:00:00.000Z',
      });

      final repository = BookingRepositoryImpl(dataSource);
      final result = await repository.createBooking(
        salonId: 'salon-1',
        serviceIds: const ['s1'],
        date: '2026-01-01',
        startTime: '10:00',
      );

      final failure = result.fold((failure) => failure, (_) => null);
      expect(failure, isA<ServerFailure>());
      expect(
        result.fold((failure) => failure.message, (id) => id),
        isNot('salon-1'),
        reason: 'eksik id asla salon id`sine düşmemeli',
      );
    });

    test('repository id`yi Right(appointmentId) olarak döner', () async {
      stubCreate({
        'success': true,
        'data': {'id': 'abc'},
        'timestamp': '2026-01-01T10:00:00.000Z',
      });

      final repository = BookingRepositoryImpl(dataSource);
      final result = await repository.createBooking(
        salonId: 'salon-1',
        serviceIds: const ['s1'],
        date: '2026-01-01',
        startTime: '10:00',
      );

      expect(result.fold((failure) => failure.message, (id) => id), 'abc');
    });
  });

  group('createBooking — istek gövdesi (#39)', () {
    Map<dynamic, dynamic> sentBody() => verify(
          () => apiClient.post(
            ApiConstants.appointments,
            data: captureAny(named: 'data'),
          ),
        ).captured.single as Map<dynamic, dynamic>;

    test('herhangi bir personel seçilince gövdede staffId olmaz', () async {
      stubCreate({
        'success': true,
        'data': {'id': 'abc'},
      });

      await create();

      expect(
        sentBody().containsKey('staffId'),
        isFalse,
        reason: 'istemci çalışan sabitlemez; o saatte boş olanı sunucu seçer',
      );
    });

    test('açıkça seçilen çalışanın id`si gönderilir', () async {
      stubCreate({
        'success': true,
        'data': {'id': 'abc'},
      });

      await create(staffId: 'st2');

      expect(sentBody()['staffId'], 'st2');
    });
  });
}
