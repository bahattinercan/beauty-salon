import 'package:customer_app/core/error/failures.dart';
import 'package:customer_app/core/network/api_client.dart';
import 'package:customer_app/features/appointments/data/datasources/appointments_remote_datasource.dart';
import 'package:customer_app/features/appointments/data/repositories/appointments_repository_impl.dart';
import 'package:customer_app/features/appointments/domain/entities/appointment.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockApiClient extends Mock implements ApiClient {}

class MockAppointmentsRemoteDataSource extends Mock
    implements AppointmentsRemoteDataSource {}

const _cancelPath = '/appointments/a1/cancel';

RequestOptions _options() => RequestOptions(path: _cancelPath);

DioException _badResponse(int status, Object? body) => DioException(
      requestOptions: _options(),
      type: DioExceptionType.badResponse,
      response: Response<dynamic>(
        requestOptions: _options(),
        statusCode: status,
        data: body,
      ),
    );

void main() {
  group('AppointmentsRemoteDataSourceImpl.cancelAppointment (#32)', () {
    late MockApiClient apiClient;
    late AppointmentsRemoteDataSourceImpl dataSource;

    setUp(() {
      apiClient = MockApiClient();
      dataSource = AppointmentsRemoteDataSourceImpl(apiClient);
      when(() => apiClient.patch(any(), data: any(named: 'data')))
          .thenAnswer((_) async => Response<dynamic>(
                requestOptions: _options(),
                statusCode: 200,
                data: const {'success': true},
              ));
    });

    test('sends the cancellation reason in the body', () async {
      await dataSource.cancelAppointment('a1', reason: 'Planım değişti');

      verify(() => apiClient.patch(
            _cancelPath,
            data: {'reason': 'Planım değişti'},
          )).called(1);
    });

    test('trims the reason before sending it', () async {
      await dataSource.cancelAppointment('a1', reason: '  Araba bozuldu ');

      verify(() => apiClient.patch(_cancelPath, data: {'reason': 'Araba bozuldu'}))
          .called(1);
    });

    test('sends no body when the optional reason is skipped', () async {
      await dataSource.cancelAppointment('a1');

      verify(() => apiClient.patch(_cancelPath, data: null)).called(1);
    });

    test('sends no body when the reason is blank', () async {
      await dataSource.cancelAppointment('a1', reason: '   ');

      verify(() => apiClient.patch(_cancelPath, data: null)).called(1);
    });
  });

  group('AppointmentsRepositoryImpl.cancelAppointment (#32)', () {
    late MockAppointmentsRemoteDataSource remote;
    late AppointmentsRepositoryImpl repository;

    setUp(() {
      remote = MockAppointmentsRemoteDataSource();
      repository = AppointmentsRepositoryImpl(remote);
    });

    test('a successful cancel is Right(unit) and forwards the reason',
        () async {
      when(() => remote.cancelAppointment(any(), reason: any(named: 'reason')))
          .thenAnswer((_) async {});

      final result = await repository.cancelAppointment('a1', reason: 'Geç kaldım');

      expect(result, const Right(unit));
      verify(() => remote.cancelAppointment('a1', reason: 'Geç kaldım'))
          .called(1);
    });

    test('a 400 body message becomes a ServerFailure instead of a success',
        () async {
      when(() => remote.cancelAppointment(any(), reason: any(named: 'reason')))
          .thenThrow(_badResponse(400, {
        'success': false,
        'message': 'Bu randevu iptal edilemez',
      }));

      final result = await repository.cancelAppointment('a1');

      expect(result.fold((f) => f, (_) => null),
          isA<ServerFailure>().having((f) => f.message, 'message',
              'Bu randevu iptal edilemez'));
    });

    test('a 403 body message becomes a ServerFailure', () async {
      when(() => remote.cancelAppointment(any(), reason: any(named: 'reason')))
          .thenThrow(_badResponse(403, {
        'success': false,
        'message': 'Bu randevu üzerinde işlem yapılamaz',
      }));

      expect(
        (await repository.cancelAppointment('a1')).fold((f) => f, (_) => null),
        isA<ServerFailure>().having((f) => f.message, 'message',
            'Bu randevu üzerinde işlem yapılamaz'),
      );
    });

    test('a 401 becomes an UnauthorizedFailure', () async {
      when(() => remote.cancelAppointment(any(), reason: any(named: 'reason')))
          .thenThrow(_badResponse(401, {'success': false}));

      expect(
        (await repository.cancelAppointment('a1')).fold((f) => f, (_) => null),
        isA<UnauthorizedFailure>(),
      );
    });

    test('a connection error becomes a NetworkFailure', () async {
      when(() => remote.cancelAppointment(any(), reason: any(named: 'reason')))
          .thenThrow(DioException(
            requestOptions: _options(),
            type: DioExceptionType.connectionError,
          ));

      expect(
        (await repository.cancelAppointment('a1')).fold((f) => f, (_) => null),
        isA<NetworkFailure>(),
      );
    });

    test('loading appointments maps the API message too', () async {
      when(() => remote.getMyAppointments())
          .thenThrow(_badResponse(500, {'message': 'Sunucu bakımda'}));

      expect(
        (await repository.getMyAppointments()).fold((f) => f, (_) => null),
        isA<ServerFailure>()
            .having((f) => f.message, 'message', 'Sunucu bakımda'),
      );
    });

    test('a raw string body is used as the failure message', () async {
      when(() => remote.cancelAppointment(any(), reason: any(named: 'reason')))
          .thenThrow(_badResponse(400, 'Bu randevu iptal edilemez'));

      expect(
        (await repository.cancelAppointment('a1')).fold((f) => f, (_) => null),
        isA<ServerFailure>().having(
            (f) => f.message, 'message', 'Bu randevu iptal edilemez'),
      );
    });
  });

  group('AppointmentsRepositoryImpl.getMyAppointments', () {
    late MockAppointmentsRemoteDataSource remote;
    late AppointmentsRepositoryImpl repository;

    const appointment = Appointment(
      id: 'a1',
      date: '2026-01-01',
      startTime: '10:00',
      endTime: '11:00',
      status: 'PENDING',
      salon: AppointmentSalon(id: 's1', name: 'Salon A'),
    );

    setUp(() {
      remote = MockAppointmentsRemoteDataSource();
      repository = AppointmentsRepositoryImpl(remote);
    });

    test('returns the list on the happy path', () async {
      when(() => remote.getMyAppointments())
          .thenAnswer((_) async => const [appointment]);

      expect(await repository.getMyAppointments(), const Right([appointment]));
    });
  });
}
