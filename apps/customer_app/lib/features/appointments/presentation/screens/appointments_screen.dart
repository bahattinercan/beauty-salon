import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/route_names.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/widgets/pill_bottom_nav.dart';
import '../../../../core/extensions/error_extensions.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/utils/snackbar.dart';
import '../../../../core/widgets/state_view.dart';
import '../../domain/entities/appointment.dart';
import '../l10n/appointments_strings.dart';
import '../providers/appointments_provider.dart';
import '../widgets/appointment_card.dart';

class AppointmentsScreen extends ConsumerStatefulWidget {
  const AppointmentsScreen({super.key});

  @override
  ConsumerState<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends ConsumerState<AppointmentsScreen>
    with SingleTickerProviderStateMixin {
  late TabController tabController;

  @override
  void initState() {
    super.initState();
    tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final s = S.of(context);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(s.appointmentsTitle),
        bottom: TabBar(
          controller: tabController,
          labelColor: colors.primary,
          unselectedLabelColor: colors.textSecondary,
          indicatorColor: colors.primary,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          tabs: [
            Tab(text: s.appointmentsUpcoming),
            Tab(text: s.appointmentsPast),
            Tab(text: s.appointmentsCancelled),
          ],
        ),
      ),
      body: TabBarView(
        controller: tabController,
        children: [
          _buildAppointmentList('upcoming'),
          _buildAppointmentList('past'),
          _buildAppointmentList('cancelled'),
        ],
      ),
    );
  }

  Widget _buildAppointmentList(String type) {
    final s = S.of(context);
    final appointmentsAsync = ref.watch(appointmentsProvider);

    return appointmentsAsync.when(
      loading: () => const SkeletonList(count: 3, itemHeight: 90),
      error: (e, _) => ErrorState(
        message: '${s.appointmentsLoadFailed}: ${e.displayMessage}',
        onRetry: () => ref.read(appointmentsProvider.notifier).refresh(),
      ),
      data: (all) {
        final List<Appointment> items;
        if (type == 'upcoming') {
          items = all.where((a) => a.isUpcoming).toList();
        } else if (type == 'past') {
          items = all.where((a) => a.isPast).toList();
        } else {
          items = all.where((a) => a.isCancelled).toList();
        }

        if (items.isEmpty) {
          return EmptyState(
            message: type == 'upcoming'
                ? s.appointmentsNoUpcoming
                : type == 'past'
                    ? s.appointmentsNoPast
                    : s.appointmentsNoCancelled,
            icon: type == 'cancelled'
                ? Icons.cancel_outlined
                : Icons.calendar_today_outlined,
            actionLabel: type == 'upcoming' ? s.appointmentsExplore : null,
            onAction: type == 'upcoming'
                ? () => context.goNamed(RouteNames.discover)
                : null,
          );
        }

        return ListView.builder(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, 20 + PillBottomNav.insetOf(context)),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final a = items[index];
            return AppointmentCard(
              salonName: a.salon.name,
              serviceName: a.servicesLabel,
              staffName: a.staff?.fullName ?? '-',
              date: a.formattedDate,
              time: a.formattedTime,
              status: a.status,
              onTap: () => context.pushNamed(RouteNames.salonDetail,
                  pathParameters: {'id': a.salon.id}),
              onCancel: type == 'upcoming' ? () => _showCancelDialog(a) : null,
              onReview: type == 'past' && a.status == 'COMPLETED'
                  ? () => context.pushNamed(RouteNames.writeReview,
                      pathParameters: {'appointmentId': a.id})
                  : null,
              onRebook: type == 'past'
                  ? () => context.pushNamed(RouteNames.booking,
                      pathParameters: {'salonId': a.salon.id})
                  : null,
            );
          },
        );
      },
    );
  }

  Future<void> _showCancelDialog(Appointment a) async {
    final s = S.of(context);

    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _CancelDialog(salonName: a.salon.name),
    );
    // Dismissed without confirming: nothing to cancel.
    if (reason == null) return;

    // #32 — the outcome decides which message is shown: the old code always
    // reported success, even when the API refused the cancellation.
    final result = await ref
        .read(appointmentsProvider.notifier)
        .cancel(a.id, reason: reason.isEmpty ? null : reason);
    if (!mounted) return;

    result.fold(
      (failure) => showAppSnackBar(
        context,
        '${s.appointmentsCancelFailed}: ${failure.message}',
        isError: true,
      ),
      (_) => showAppSnackBar(context, s.appointmentsCancelled2),
    );
  }
}

/// Cancel confirmation with the optional reason the API forwards to the salon.
/// Pops the trimmed reason (possibly empty) on confirm and `null` on dismiss.
class _CancelDialog extends StatefulWidget {
  final String salonName;

  const _CancelDialog({required this.salonName});

  @override
  State<_CancelDialog> createState() => _CancelDialogState();
}

class _CancelDialogState extends State<_CancelDialog> {
  final TextEditingController _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final s = S.of(context);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
      title: Text(s.appointmentsCancelTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${widget.salonName} ${s.appointmentsCancelContent}'),
          const SizedBox(height: 8),
          TextField(
            key: const Key('cancel-reason-field'),
            controller: _reasonController,
            maxLength: 200,
            decoration: InputDecoration(
              hintText: s.appointmentsCancelReasonHint,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('cancel-keep-button'),
          onPressed: () => Navigator.pop(context),
          child: Text(s.appointmentsCancelKeep),
        ),
        ElevatedButton(
          key: const Key('cancel-confirm-button'),
          onPressed: () => Navigator.pop(context, _reasonController.text.trim()),
          style: ElevatedButton.styleFrom(backgroundColor: colors.error),
          child: Text(s.appointmentsCancelDo,
              style: const TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
