import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/core/network/api_client.dart';
import 'package:salon_app/core/network/api_provider.dart';
import 'package:salon_app/features/appointments/data/appointment_creation_provider.dart';
import 'package:salon_app/features/appointments/presentation/screens/salon_appointments_screen.dart';
import 'package:salon_app/features/appointments/presentation/widgets/create_appointment_sheet.dart';
import 'package:salon_app/features/salon/data/salon_provider.dart';

/// #2 — salon adına randevu akışı: sahte istemci hem listeyi hem uygunluk
/// ucunu besler, `POST /appointments` gövdesini kaydeder.
class _FakeBookingApi {
  _FakeBookingApi({
    List<Map<String, Object?>>? appointments,
    this.customers = const [],
    this.services = const [],
    this.staff = const [],
    this.slots = const [],
  }) : appointments = appointments ?? [];

  List<Map<String, Object?>> appointments;
  final List<Map<String, Object?>> customers;
  final List<Map<String, Object?>> services;
  final List<Map<String, Object?>> staff;
  final List<Map<String, Object?>> slots;

  int createStatus = 201;
  String createMessage = 'Hata';
  Map<String, dynamic>? lastCreateBody;
  final List<String> requests = [];

  bool called(String method, String path) => requests.contains('$method $path');

  int calls(String method, String path) =>
      requests.where((r) => r == '$method $path').length;

  ApiClient client() {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3000/api/v1'));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      requests.add('${options.method} ${options.path}');
      final path = options.path;

      if (options.method == 'POST' && path == '/appointments') {
        lastCreateBody = Map<String, dynamic>.from(options.data as Map);
        if (createStatus >= 400) {
          return handler.reject(DioException(
            requestOptions: options,
            type: DioExceptionType.badResponse,
            response: Response(
              requestOptions: options,
              statusCode: createStatus,
              data: {'success': false, 'message': createMessage},
            ),
          ));
        }
        final created = {
          'id': 'apt-new',
          'date': lastCreateBody!['date'],
          'startTime': lastCreateBody!['startTime'],
          'endTime': '10:45',
          'status': 'PENDING',
          'customer': {'fullName': 'Zeynep Kaya'},
          'staff': {'fullName': 'Merve Demir'},
          'services': [
            {'name': 'Saç Kesimi', 'price': 250}
          ],
        };
        appointments = [created, ...appointments];
        return handler.resolve(Response(
          requestOptions: options,
          statusCode: 201,
          data: {'success': true, 'data': created},
        ));
      }

      final body = switch (path) {
        '/appointments/salon/salon-1' => {'success': true, 'data': appointments},
        '/salons/salon-1/customers' => {'success': true, 'data': customers},
        '/salons/salon-1/services' => {'success': true, 'data': services},
        '/salons/salon-1/staff' => {'success': true, 'data': staff},
        '/appointments/available-slots' => {'success': true, 'data': slots},
        _ => null,
      };

      if (body == null) {
        return handler.reject(DioException(
          requestOptions: options,
          response: Response(
            requestOptions: options,
            statusCode: 404,
            data: {'success': false, 'message': 'Test: bilinmeyen yol $path'},
          ),
        ));
      }

      return handler.resolve(Response(
        requestOptions: options,
        statusCode: 200,
        data: body,
      ));
    }));
    return ApiClient(dio: dio);
  }
}

class _FakeSalonNotifier extends SalonNotifier {
  @override
  Future<SalonInfo?> build() async => const SalonInfo(
        id: 'salon-1',
        name: 'Elegance Beauty Studio',
        ratingAvg: 4.5,
        reviewCount: 3,
        workingHours: {},
      );
}

const _customer = {
  'id': 'cust-1',
  'fullName': 'Zeynep Kaya',
  'email': 'zeynep@test.com',
  'phone': '+905339876543',
  'appointmentCount': 2,
  'lastVisitDate': '2026-12-01',
};

const _service = {
  'id': 'svc-1',
  'name': 'Saç Kesimi',
  'durationMinutes': 45,
  'price': 250,
  'isActive': true,
};

const _staff = {
  'id': 'stf-1',
  'fullName': 'Merve Demir',
  'isActive': true,
  'services': [
    {'id': 'svc-1', 'name': 'Saç Kesimi'}
  ],
};

Map<String, Object?> _appointment({String id = 'apt-1', String customerName = 'Zeynep Kaya'}) {
  final now = DateTime.now();
  return {
    'id': id,
    'date': '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
    'startTime': '09:00',
    'endTime': '09:45',
    'status': 'PENDING',
    'customer': {'fullName': customerName},
    'staff': {'fullName': 'Merve Demir'},
    'services': [
      {'name': 'Saç Kesimi', 'price': 250}
    ],
  };
}

Widget _harness(_FakeBookingApi api) => ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(api.client()),
        salonProvider.overrideWith(_FakeSalonNotifier.new),
      ],
      child: const MaterialApp(
        locale: Locale('tr'),
        supportedLocales: [Locale('tr'), Locale('en')],
        localizationsDelegates: [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: SalonAppointmentsScreen(),
      ),
    );

/// Yükleme iskeletleri sonsuz animasyonlu: `pumpAndSettle` yerine sabit pompalama.
Future<void> _settle(WidgetTester tester, [int rounds = 12]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(CreateAppointmentKeys.openButton));
  await _settle(tester);
}

Future<void> _tap(WidgetTester tester, Key key) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await _settle(tester);
}

/// Müşteri → hizmet → çalışan → saat seçimini baştan sona yapar.
Future<void> _selectWholeSlot(WidgetTester tester) async {
  await _tap(tester, CreateAppointmentKeys.customer('cust-1'));
  await _tap(tester, CreateAppointmentKeys.service('svc-1'));
  await _tap(tester, CreateAppointmentKeys.staff('stf-1'));
  await _tap(tester, CreateAppointmentKeys.slot('10:00'));
}

void main() {
  setUp(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher
        .views.first;
    view.physicalSize = const Size(1000, 2200);
    view.devicePixelRatio = 1.0;
  });

  tearDown(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  _FakeBookingApi buildApi({int createStatus = 201}) => _FakeBookingApi(
        appointments: [_appointment()],
        customers: const [_customer],
        services: const [_service],
        staff: const [_staff],
        slots: const [
          {'time': '10:00', 'available': true},
          {'time': '10:30', 'available': false},
        ],
      )..createStatus = createStatus;

  testWidgets('müşteri adına randevu oluşturur, listeyi tazeler ve onay gösterir',
      (tester) async {
    final api = buildApi();

    await tester.pumpWidget(_harness(api));
    await _settle(tester);

    await _openSheet(tester);
    expect(find.text('Randevu Oluştur'), findsOneWidget);

    // Yalnız o salonun müşterisi listelenir (uç: /salons/salon-1/customers)
    expect(api.called('GET', '/salons/salon-1/customers'), isTrue);
    expect(find.text('Zeynep Kaya'), findsWidgets);

    await _selectWholeSlot(tester);

    // Uygun olmayan saat seçilebilir bir çip olarak gösterilmez
    expect(find.byKey(CreateAppointmentKeys.slot('10:30')), findsNothing);

    await tester.ensureVisible(find.byKey(CreateAppointmentKeys.noteField));
    await tester.enterText(find.byKey(CreateAppointmentKeys.noteField), 'Telefonla alındı');
    await _settle(tester);

    final listCallsBefore = api.calls('GET', '/appointments/salon/salon-1');

    await _tap(tester, CreateAppointmentKeys.submitButton);

    expect(api.called('POST', '/appointments'), isTrue);
    expect(api.lastCreateBody!['salonId'], 'salon-1');
    expect(api.lastCreateBody!['customerId'], 'cust-1');
    expect(api.lastCreateBody!['serviceId'], 'svc-1');
    expect(api.lastCreateBody!['staffId'], 'stf-1');
    expect(api.lastCreateBody!['startTime'], '10:00');
    expect(api.lastCreateBody!['note'], 'Telefonla alındı');
    expect(api.lastCreateBody!['date'], matches(r'^\d{4}-\d{2}-\d{2}$'));

    // Kayıt sonrası liste tazelendi ve onay gösterildi
    expect(api.calls('GET', '/appointments/salon/salon-1'),
        greaterThan(listCallsBefore));
    expect(find.text('Randevu oluşturuldu'), findsOneWidget);
    expect(find.text('Randevu Oluştur'), findsNothing);
  });

  testWidgets('dolu slotta API\'nin çakışma mesajı gösterilir, liste tazelenmez',
      (tester) async {
    final api = buildApi(createStatus: 409)
      ..createMessage = 'Seçilen saatte çalışanın başka bir randevusu var (saat çakışması)';

    await tester.pumpWidget(_harness(api));
    await _settle(tester);

    await _openSheet(tester);
    await _selectWholeSlot(tester);

    final listCallsBefore = api.calls('GET', '/appointments/salon/salon-1');

    await _tap(tester, CreateAppointmentKeys.submitButton);

    expect(api.called('POST', '/appointments'), isTrue);

    // Sunucu metni olduğu gibi görünür: çakışma genel hataya dönüşmez
    expect(
      find.text('Seçilen saatte çalışanın başka bir randevusu var (saat çakışması)'),
      findsOneWidget,
    );
    expect(find.byKey(CreateAppointmentKeys.errorBox), findsOneWidget);
    // Form açık kalır, liste yenilenmez
    expect(find.byKey(CreateAppointmentKeys.submitButton), findsOneWidget);
    expect(api.calls('GET', '/appointments/salon/salon-1'), listCallsBefore);
    expect(find.text('Randevu oluşturuldu'), findsNothing);
  });

  testWidgets('seçim eksikse istek atılmaz, uyarı gösterilir', (tester) async {
    final api = buildApi();

    await tester.pumpWidget(_harness(api));
    await _settle(tester);

    await _openSheet(tester);
    await _tap(tester, CreateAppointmentKeys.submitButton);

    expect(
      find.descendant(
        of: find.byKey(CreateAppointmentKeys.errorBox),
        matching: find.text('Müşteri, hizmet, çalışan ve saat seçin'),
      ),
      findsOneWidget,
    );
    expect(api.called('POST', '/appointments'), isFalse);
  });

  test('salonCustomersProvider yalnız salonun müşterilerini çözer', () async {
    final api = buildApi();
    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(api.client()),
        salonProvider.overrideWith(_FakeSalonNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    final customers = await container.read(salonCustomersProvider.future);

    expect(api.requests, contains('GET /salons/salon-1/customers'));
    expect(customers, hasLength(1));
    expect(customers.single.id, 'cust-1');
    expect(customers.single.fullName, 'Zeynep Kaya');
    expect(customers.single.email, 'zeynep@test.com');
    expect(customers.single.appointmentCount, 2);
  });

  test('availableSlotsProvider uygunluk bayrağını API yanıtından taşır', () async {
    final api = buildApi();
    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(api.client()),
        salonProvider.overrideWith(_FakeSalonNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    final slots = await container.read(availableSlotsProvider(
      const SlotQuery(serviceId: 'svc-1', staffId: 'stf-1', date: '2026-12-05'),
    ).future);

    expect(api.requests, contains('GET /appointments/available-slots'));
    expect(slots.map((slot) => slot.time), ['10:00', '10:30']);
    expect(slots.first.available, isTrue);
    expect(slots.last.available, isFalse);
  });
}
