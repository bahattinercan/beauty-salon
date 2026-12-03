import 'package:customer_app/app/theme/app_colors.dart';
import 'package:customer_app/core/error/failures.dart';
import 'package:customer_app/features/appointments/domain/entities/appointment.dart';
import 'package:customer_app/features/appointments/presentation/providers/appointments_provider.dart';
import 'package:customer_app/features/appointments/presentation/screens/appointments_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

const _appointment = Appointment(
  id: 'a1',
  date: '2099-01-01',
  startTime: '10:00',
  endTime: '11:00',
  status: 'PENDING',
  salon: AppointmentSalon(id: 's1', name: 'Salon A'),
);

/// Deterministic notifier: no getIt, no notification plugin, records the reason.
class _FakeAppointmentsNotifier extends AppointmentsNotifier {
  _FakeAppointmentsNotifier(this.cancelResult);

  final Either<Failure, Unit> cancelResult;
  String? lastReason;
  int cancelCalls = 0;

  @override
  Future<List<Appointment>> build() async => const [_appointment];

  @override
  Future<Either<Failure, Unit>> cancel(String id, {String? reason}) async {
    cancelCalls++;
    lastReason = reason;
    return cancelResult;
  }
}

void main() {
  Future<_FakeAppointmentsNotifier> pumpScreen(
    WidgetTester tester, {
    required Either<Failure, Unit> cancelResult,
  }) async {
    final notifier = _FakeAppointmentsNotifier(cancelResult);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appointmentsProvider.overrideWith(() => notifier),
        ],
        child: const MaterialApp(home: AppointmentsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    return notifier;
  }

  Future<void> openCancelDialog(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
  }

  Future<void> confirmCancel(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('cancel-confirm-button')));
    await tester.pumpAndSettle();
  }

  SnackBar singleSnackBar(WidgetTester tester) {
    expect(find.byType(SnackBar), findsOneWidget);
    return tester.widget<SnackBar>(find.byType(SnackBar));
  }

  // #32 — a refused cancellation must never look like a success.
  testWidgets('a rejected cancel shows the API message and no success toast',
      (tester) async {
    await pumpScreen(
      tester,
      cancelResult: const Left(ServerFailure('Bu randevu iptal edilemez')),
    );

    await openCancelDialog(tester);
    await confirmCancel(tester);

    final snackBar = singleSnackBar(tester);
    final text = ((snackBar.content as Text).data)!;
    expect(text, contains('Bu randevu iptal edilemez'));
    expect(text.contains('Randevu iptal edildi'), isFalse);
    expect(text.contains('Appointment cancelled'), isFalse);
    expect(snackBar.backgroundColor, AppColors.light.error);
  });

  testWidgets('an accepted cancel shows the success snackbar', (tester) async {
    await pumpScreen(tester, cancelResult: const Right(unit));

    await openCancelDialog(tester);
    await confirmCancel(tester);

    final snackBar = singleSnackBar(tester);
    final text = ((snackBar.content as Text).data)!;
    expect(text.contains('Bu randevu iptal edilemez'), isFalse);
    expect(text, isNotEmpty);
    expect(snackBar.backgroundColor, AppColors.light.success);
  });

  testWidgets('the entered reason reaches the notifier (#32)', (tester) async {
    final notifier = await pumpScreen(
      tester,
      cancelResult: const Left(ServerFailure('Bu randevu iptal edilemez')),
    );

    await openCancelDialog(tester);
    await tester.enterText(
        find.byKey(const Key('cancel-reason-field')), ' Planım değişti ');
    await confirmCancel(tester);

    expect(notifier.lastReason, 'Planım değişti');
    expect(notifier.cancelCalls, 1);
  });

  testWidgets('leaving the reason empty calls cancel without a reason',
      (tester) async {
    final notifier =
        await pumpScreen(tester, cancelResult: const Right(unit));

    await openCancelDialog(tester);
    await confirmCancel(tester);

    expect(notifier.lastReason, isNull);
  });

  testWidgets('dismissing the dialog cancels nothing', (tester) async {
    final notifier =
        await pumpScreen(tester, cancelResult: const Right(unit));

    await openCancelDialog(tester);
    await tester.tap(find.byKey(const Key('cancel-keep-button')));
    await tester.pumpAndSettle();

    expect(notifier.cancelCalls, 0);
    expect(find.byType(SnackBar), findsNothing);
  });
}
