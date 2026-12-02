import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/core/network/api_client.dart';
import 'package:salon_app/core/network/api_provider.dart';
import 'package:salon_app/features/auth/data/auth_provider.dart';
import 'package:salon_app/features/services/presentation/screens/service_management_screen.dart';
import 'package:salon_app/features/staff/presentation/screens/staff_management_screen.dart';

import '../core/fake_api.dart';

/// Yapılan istekleri tam URI (query dahil) olarak kaydeden sahte API.
/// `test/core/fake_api.dart` yalnız path tutuyor; #15'te bayrağın gerçekten
/// gönderildiğini doğrulamak için query string'i de kaydediyoruz.
class _RecordingApi {
  final Map<String, Object?> responses;
  final List<Uri> requests = [];

  _RecordingApi(this.responses);

  ApiClient client() {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3000/api/v1'));
    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        requests.add(options.uri);
        handler.resolve(Response(
          requestOptions: options,
          statusCode: 200,
          data: responses[options.path],
        ));
      },
    ));
    return ApiClient(dio: dio);
  }

  // `uri.path` baseUrl prefix'ini (`/api/v1`) içerir; endpoint sonuyla eşleştiriyoruz.
  bool requestedInactive(String path) => requests.any(
        (uri) =>
            uri.path.endsWith(path) &&
            uri.queryParameters['includeInactive'] == 'true',
      );
}

Widget _harness(_RecordingApi api, Widget child) => ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(api.client()),
        authProvider.overrideWith(() => FakeAuthNotifier()),
      ],
      child: MaterialApp(
        locale: const Locale('tr'),
        supportedLocales: const [Locale('tr'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: child,
      ),
    );

const _salonResponses = salonResponses;

final _staffResponses = {
  '/salons/owner/my-salons': _salonResponses,
  '/salons/salon-1/staff': {
    'data': [
      {
        'id': 'staff-1',
        'fullName': 'Merve Demir',
        'title': 'Kıdemli Kuaför',
        'isActive': true,
        'services': <Object>[],
      },
      {
        'id': 'staff-2',
        'fullName': 'Selin Arslan',
        'title': 'Güzellik Uzmanı',
        'isActive': false,
        'services': [
          {'id': 'svc-1', 'name': 'Saç kesimi'},
        ],
      },
    ],
  },
};

final _serviceResponses = {
  '/salons/owner/my-salons': _salonResponses,
  '/salons/salon-1/services': {
    'data': [
      {
        'id': 'svc-1',
        'name': 'Saç kesimi',
        'durationMinutes': 45,
        'price': 350,
        'isActive': true,
        'category': {'id': 'cat-1', 'name': 'Saç'},
      },
      {
        'id': 'svc-2',
        'name': 'Masaj',
        'durationMinutes': 60,
        'price': 600,
        'isActive': false,
        'category': {'id': 'cat-1', 'name': 'Saç'},
      },
    ],
  },
};

void main() {
  group('Yönetim ekranları pasif kayıtları korur (#15)', () {
    testWidgets('pasif çalışan listede kalır ve pasif rozetiyle çizilir',
        (tester) async {
      final api = _RecordingApi(_staffResponses);

      await tester.pumpWidget(_harness(api, const StaffManagementScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Merve Demir'), findsOneWidget);
      expect(find.text('Selin Arslan'), findsOneWidget);
      expect(find.text('Pasif'), findsOneWidget);
      expect(api.requestedInactive('/salons/salon-1/staff'), isTrue);
    });

    testWidgets('pasif hizmet listede kalır ve pasif rozetiyle çizilir',
        (tester) async {
      final api = _RecordingApi(_serviceResponses);

      await tester.pumpWidget(_harness(api, const ServiceManagementScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Saç kesimi'), findsOneWidget);
      expect(find.text('Masaj'), findsOneWidget);
      expect(find.text('Pasif'), findsOneWidget);
      expect(api.requestedInactive('/salons/salon-1/services'), isTrue);
    });
  });
}
