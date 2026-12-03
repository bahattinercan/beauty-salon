import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/features/services/data/services_provider.dart';
import 'package:salon_app/features/services/presentation/screens/service_management_screen.dart';
import 'package:salon_app/features/staff/data/staff_provider.dart';
import 'package:salon_app/features/staff/presentation/screens/staff_management_screen.dart';

/// #22 — form doğrulaması sunucuya hiç istek atmadan engeller.

class _FakeServicesNotifier extends ServicesNotifier {
  _FakeServicesNotifier([this.items = const []]);

  final List<SalonService> items;
  final List<Map<String, dynamic>> created = [];
  final List<({String id, Map<String, dynamic> data})> updated = [];

  @override
  Future<List<SalonService>> build() async => items;

  @override
  Future<void> create(Map<String, dynamic> data) async => created.add(data);

  @override
  Future<void> editService(String id, Map<String, dynamic> data) async =>
      updated.add((id: id, data: data));

  @override
  Future<void> delete(String id) async {}

  @override
  Future<void> refresh() async {}
}

class _FakeStaffNotifier extends StaffNotifier {
  _FakeStaffNotifier([this.items = const []]);

  final List<StaffMember> items;
  final List<Map<String, dynamic>> created = [];

  @override
  Future<List<StaffMember>> build() async => items;

  @override
  Future<void> create(Map<String, dynamic> data) async => created.add(data);

  @override
  Future<void> editStaff(String id, Map<String, dynamic> data) async {}

  @override
  Future<void> delete(String id) async {}

  @override
  Future<void> refresh() async {}
}

const _service = SalonService(
  id: 'svc-1',
  name: 'Saç Kesimi',
  durationMinutes: 45,
  price: 250,
  isActive: true,
);

const _staff = StaffMember(
  id: 'staff-1',
  fullName: 'Merve Demir',
  isActive: true,
  serviceNames: ['Saç Kesimi'],
  serviceIds: ['svc-1'],
);

/// Uygulamanın gerçek yerelleştirme kurulumu: alan hataları Türkçe doğrulanır.
Widget localizedApp(Widget child) => MaterialApp(
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: child,
    );

void main() {
  group('Hizmet formu doğrulaması (#22)', () {
    Future<_FakeServicesNotifier> openSheet(WidgetTester tester) async {
      final services = _FakeServicesNotifier([_service]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            servicesProvider.overrideWith(() => services),
            categoriesProvider.overrideWith((ref) async => const <ServiceCategory>[]),
          ],
          child: localizedApp(const ServiceManagementScreen()),
        ),
      );
      // Skeleton animasyonu sonsuz döngüde: settle yerine sabit pompalar.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      return services;
    }

    testWidgets('boş form: ad/süre/fiyat alan hataları görünür, istek atılmaz', (tester) async {
      final services = await openSheet(tester);

      await tester.tap(find.text('Kaydet'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Ad zorunlu'), findsOneWidget);
      expect(find.text('Süre zorunlu'), findsOneWidget);
      expect(find.text('Fiyat zorunlu'), findsOneWidget);
      expect(services.created, isEmpty);
    });

    testWidgets('geçersiz süre (0) ve negatif fiyat reddedilir', (tester) async {
      final services = await openSheet(tester);

      await tester.enterText(find.widgetWithText(TextFormField, 'Hizmet Adı'), 'Manikür');
      await tester.enterText(find.widgetWithText(TextFormField, 'Süre (dk)'), '0');
      await tester.enterText(find.widgetWithText(TextFormField, 'Fiyat (₺)'), '-10');
      await tester.tap(find.text('Kaydet'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('5-480 dakika arasında tam sayı'), findsOneWidget);
      expect(find.text('0 veya daha büyük bir sayı girin'), findsOneWidget);
      expect(services.created, isEmpty);
    });

    testWidgets('sayı olmayan süre sessizce 30 yapılmaz', (tester) async {
      final services = await openSheet(tester);

      await tester.enterText(find.widgetWithText(TextFormField, 'Hizmet Adı'), 'Manikür');
      await tester.enterText(find.widgetWithText(TextFormField, 'Süre (dk)'), 'yarım saat');
      await tester.enterText(find.widgetWithText(TextFormField, 'Fiyat (₺)'), '100');
      await tester.tap(find.text('Kaydet'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('5-480 dakika arasında tam sayı'), findsOneWidget);
      expect(services.created, isEmpty);
    });

    testWidgets('virgüllü fiyat ve geçerli süre kaydedilir', (tester) async {
      final services = await openSheet(tester);

      await tester.enterText(find.widgetWithText(TextFormField, 'Hizmet Adı'), 'Manikür');
      await tester.enterText(find.widgetWithText(TextFormField, 'Süre (dk)'), '60');
      await tester.enterText(find.widgetWithText(TextFormField, 'Fiyat (₺)'), '149,90');
      await tester.tap(find.text('Kaydet'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(services.created, hasLength(1));
      expect(services.created.single['name'], 'Manikür');
      expect(services.created.single['durationMinutes'], 60);
      expect(services.created.single['price'], 149.9);
    });
  });

  group('Çalışan formu doğrulaması (#22)', () {
    Future<_FakeStaffNotifier> openSheet(WidgetTester tester) async {
      final staff = _FakeStaffNotifier([_staff]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            staffProvider.overrideWith(() => staff),
            servicesProvider.overrideWith(() => _FakeServicesNotifier([_service])),
          ],
          child: localizedApp(const StaffManagementScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      return staff;
    }

    testWidgets('boş ad alan hatası verir, istek atılmaz', (tester) async {
      final staff = await openSheet(tester);

      await tester.tap(find.text('Kaydet'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Ad soyad gerekli'), findsOneWidget);
      expect(staff.created, isEmpty);
    });

    testWidgets('geçersiz telefon ve e-posta reddedilir', (tester) async {
      final staff = await openSheet(tester);

      await tester.enterText(find.widgetWithText(TextFormField, 'Ad Soyad'), 'Ayşe Kaya');
      await tester.enterText(find.widgetWithText(TextFormField, 'Telefon'), '123');
      await tester.enterText(find.widgetWithText(TextFormField, 'E-posta'), 'bozuk@');
      await tester.tap(find.text('Kaydet'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.textContaining('Geçerli bir telefon girin'), findsOneWidget);
      expect(find.text('Enter a valid email'), findsNothing);
      expect(find.textContaining('Geçerli bir e-posta'), findsOneWidget);
      expect(staff.created, isEmpty);
    });

    testWidgets('hizmet seçilmeden kaydedilmez', (tester) async {
      final staff = await openSheet(tester);

      await tester.enterText(find.widgetWithText(TextFormField, 'Ad Soyad'), 'Ayşe Kaya');
      await tester.tap(find.text('Kaydet'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('En az bir hizmet seçin'), findsOneWidget);
      expect(staff.created, isEmpty);
    });

    testWidgets('geçerli form (hizmet seçili) kaydedilir', (tester) async {
      final staff = await openSheet(tester);

      await tester.enterText(find.widgetWithText(TextFormField, 'Ad Soyad'), 'Ayşe Kaya');
      await tester.enterText(find.widgetWithText(TextFormField, 'Telefon'), '+90 555 111 22 33');
      await tester.enterText(find.widgetWithText(TextFormField, 'E-posta'), 'ayse@salon.com');
      // Aynı ad listede (kart) ve seçicide de var: sheet içindeki chip seçilir.
      await tester.tap(find.text('Saç Kesimi').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Kaydet'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(staff.created, hasLength(1));
      expect(staff.created.single['fullName'], 'Ayşe Kaya');
      expect(staff.created.single['serviceIds'], ['svc-1']);
    });
  });
}
