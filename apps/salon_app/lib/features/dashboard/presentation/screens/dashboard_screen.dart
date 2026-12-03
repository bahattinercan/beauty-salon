import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/l10n/error_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../auth/data/auth_provider.dart';
import '../../../salon/data/salon_provider.dart';
import '../../../dashboard/data/dashboard_provider.dart';
import '../../../notifications/presentation/screens/notifications_screen.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final s = S.of(context);
    final salonAsync = ref.watch(salonProvider);
    final dashAsync = ref.watch(dashboardProvider);

    // #23 — oturum açık ama salon YOK (silinmiş/atanmamış): sıfır dolu panel
    // yerine açık bir durum + çıkış yolu gösterilir.
    final loggedIn = ref.watch(authProvider).asData?.value.isLoggedIn ?? false;
    if (loggedIn && salonAsync.hasValue && salonAsync.value == null) {
      return _NoSalonScreen(
        onRetry: () => ref.read(salonProvider.notifier).refresh(),
        onSignOut: () => ref.read(authProvider.notifier).logout(),
      );
    }

    return Scaffold(
      backgroundColor: c.background,
      body: RefreshIndicator(
        color: c.primary,
        onRefresh: () => ref.read(dashboardProvider.notifier).refresh(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            _GradientHeader(salonAsync: salonAsync, s: s),
            SliverPadding(
              // Alt dolgu 24: gezinme çubuğu gerçek `bottomNavigationBar`, gövde
              // yüksekliğinden zaten düşüyor. Eski 100 değeri içeriği gereksiz
              // uzatıp boş durumu ekran sınırında yarım bırakıyordu.
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  dashAsync.when(
                    loading: () => _StatsShimmer(),
                    error: (e, _) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: InlineError(
                        message: errorText(s, e),
                        onRetry: () => ref.read(dashboardProvider.notifier).refresh(),
                      ),
                    ),
                    data: (data) => Column(
                      children: [
                        Row(children: [
                          Expanded(child: _StatCard(title: s.today, value: '${data.todayCount}', subtitle: s.appointment, icon: Icons.calendar_today_rounded, gradient: c.primaryGradient)),
                          const SizedBox(width: 12),
                          Expanded(child: _StatCard(title: s.thisWeek, value: '${data.weekCount}', subtitle: s.appointment, icon: Icons.date_range_rounded, gradient: c.infoGradient)),
                        const SizedBox(width: 12),
                        Expanded(child: _StatCard(title: s.monthlyRevenue, value: '${data.monthRevenue.toStringAsFixed(0)}₺', subtitle: s.appointment, icon: Icons.attach_money_rounded, gradient: c.successGradient)),
                        ]),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(child: _StatCard(title: s.average, value: data.avgRating.toStringAsFixed(1), subtitle: s.rating, icon: Icons.star_rounded, gradient: c.warningGradient)),
                          const SizedBox(width: 12),
                          Expanded(child: _StatCard(title: s.totalReviews, value: '${salonAsync.asData?.value?.reviewCount ?? 0}', subtitle: s.total, icon: Icons.reviews_rounded, gradient: c.successGradient)),
                        ]),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(s.weeklyChart, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: c.textPrimary)),
                  const SizedBox(height: 12),
                  dashAsync.when(
                    loading: () => Container(height: 200, decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(2))),
                    // #20 — boş grafik alanı yerine açıklama + tekrar dene.
                    error: (e, _) => Container(
                      height: 200,
                      alignment: Alignment.center,
                      child: InlineError(
                        message: errorText(s, e),
                        onRetry: () => ref.read(dashboardProvider.notifier).refresh(),
                      ),
                    ),
                    data: (data) => Container(
                      height: 200,
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(2),
                        boxShadow: [BoxShadow(color: c.primary.withValues(alpha: 0.08), blurRadius: 20, offset: Offset(0, 4))],
                      ),
                      child: BarChart(BarChartData(
                        alignment: BarChartAlignment.spaceAround,
                        maxY: _chartMaxY(data.weeklyChart),
                        barGroups: List.generate(7, (i) => _makeBarGroup(i, data.weeklyChart[i].toDouble(), c)),
                        borderData: FlBorderData(show: false),
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          getDrawingHorizontalLine: (_) => FlLine(color: c.surfaceVariant, strokeWidth: 1),
                        ),
                        titlesData: FlTitlesData(
                          topTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 24,
                              getTitlesWidget: (value, meta) {
                                final i = value.toInt();
                                if (i < 0 || i > 6) return const SizedBox.shrink();
                                final v = data.weeklyChart[i];
                                return Text('$v', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: v > 0 ? c.primary : c.textHint));
                              },
                            ),
                          ),
                          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              getTitlesWidget: (value, meta) {
                                final days = s.dayAbbreviations;
                                return Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(days[value.toInt()], style: TextStyle(fontSize: 11, color: c.textSecondary, fontWeight: FontWeight.w500)),
                                );
                              },
                            ),
                          ),
                        ),
                      )),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(s.todayAppointments, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      TextButton(
                        onPressed: () => context.go('/appointments'),
                        child: Text(s.all, style: TextStyle(color: c.primary, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  dashAsync.when(
                    loading: () => Center(child: CircularProgressIndicator(color: c.primary)),
                    error: (e, _) => InlineError(
                      message: errorText(s, e),
                      onRetry: () => ref.read(dashboardProvider.notifier).refresh(),
                    ),
                    data: (data) => data.todayAppointments.isEmpty
                        ? _EmptyState(message: s.noAppointmentsToday, c: c)
                        : Column(
                            children: data.todayAppointments
                                .map((a) => Padding(padding: const EdgeInsets.only(bottom: 10), child: _AppointmentTile(appointment: a, s: s)))
                                .toList(),
                          ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  BarChartGroupData _makeBarGroup(int x, double y, AppColors c) => BarChartGroupData(
    x: x,
    barRods: [
      BarChartRodData(
        toY: y,
        gradient: c.primaryGradient,
        width: 26,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
      ),
    ],
  );

  /// Çubuklar en yüksek güne göre ölçeklenir; aksi halde tek günlük veri grafikte
  /// ince bir çizgi gibi kalıyor.
  double _chartMaxY(List<int> chart) {
    final maxVal = chart.isEmpty ? 0 : chart.reduce((a, b) => a > b ? a : b);
    return maxVal < 1 ? 1 : maxVal.toDouble();
  }
}

class _GradientHeader extends StatelessWidget {
  final AsyncValue<SalonInfo?> salonAsync;
  final S s;
  const _GradientHeader({required this.salonAsync, required this.s});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final salon = salonAsync.asData?.value;
    return SliverToBoxAdapter(
      child: Container(
        decoration: BoxDecoration(
          gradient: c.headerGradient,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(8)),
        ),
        padding: EdgeInsets.only(
          top: MediaQuery.of(context).padding.top + 20,
          left: 20,
          right: 20,
          bottom: 28,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.helloOwner, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: c.onBanner)),
                  const SizedBox(height: 4),
                  Text(salon?.name ?? '...', style: TextStyle(fontSize: 14, color: c.onBanner.withValues(alpha: 0.82))),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: c.onBanner.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(4),
              ),
              // Okunmamış bildirim sayacı rozeti + /notifications girişi.
              child: const NotificationBellButton(),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String message;
  final AppColors c;
  const _EmptyState({required this.message, required this.c});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    // Kompakt: boş durum ekranın alt sınırında yarım kalmasın (ölçüm: 900px
    // yükseklikte eski 160px'lik blok gövde sınırını aşıyordu).
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        children: [
          Container(
            width: 48, height: 48,
            decoration: BoxDecoration(color: c.secondary, borderRadius: BorderRadius.circular(2)),
            child: Icon(Icons.event_available_rounded, size: 24, color: c.primary),
          ),
          const SizedBox(height: 8),
          Text(message, style: TextStyle(color: c.textSecondary, fontSize: 14)),
        ],
      ),
    );
  }
}

class _AppointmentTile extends StatelessWidget {
  final DashboardAppointment appointment;
  final S s;
  const _AppointmentTile({required this.appointment, required this.s});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final (color, bgColor, label) = switch (appointment.status) {
      'COMPLETED' => (c.success, c.success.withValues(alpha: 0.12), s.statusLabel('COMPLETED')),
      'CONFIRMED' => (c.primary, c.primary.withValues(alpha: 0.12), s.statusLabel('CONFIRMED')),
      _ => (c.warning, c.warning.withValues(alpha: 0.12), s.statusLabel(appointment.status)),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(2),
        boxShadow: [BoxShadow(color: c.primary.withValues(alpha: 0.06), blurRadius: 12, offset: Offset(0, 3))],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              gradient: c.softGradient,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(appointment.startTime, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c.primary)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appointment.customerName.isEmpty ? s.customerFallback : appointment.customerName,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  '${appointment.serviceName}${appointment.staffName != null ? ' • ${appointment.staffName}' : ''}',
                  style: TextStyle(fontSize: 12, color: c.textSecondary),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(6)),
            child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
          ),
        ],
      ),
    );
  }
}

class _StatsShimmer extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(children: [
      Row(children: [Expanded(child: _box(c)), const SizedBox(width: 12), Expanded(child: _box(c))]),
      const SizedBox(height: 12),
      Row(children: [Expanded(child: _box(c)), const SizedBox(width: 12), Expanded(child: _box(c))]),
    ]);
  }

  Widget _box(AppColors c) => Container(
    height: 90,
    decoration: BoxDecoration(color: c.surfaceVariant, borderRadius: BorderRadius.circular(2)),
  );
}

class _StatCard extends StatelessWidget {
  final String title, value, subtitle;
  final IconData icon;
  final LinearGradient gradient;
  const _StatCard({required this.title, required this.value, required this.subtitle, required this.icon, required this.gradient});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(2),
        boxShadow: [BoxShadow(color: gradient.colors.first.withValues(alpha: 0.3), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    maxLines: 1,
                    style: TextStyle(fontSize: 12, color: c.onPrimary.withValues(alpha: 0.82), fontWeight: FontWeight.w500),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 32, height: 32,
                decoration: BoxDecoration(color: c.onPrimary.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(6)),
                child: Icon(icon, size: 16, color: c.onPrimary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: c.onPrimary)),
          ),
          Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.onPrimary.withValues(alpha: 0.82))),
        ],
      ),
    );
  }
}

/// #23 — `salon == null` durumu: panel sıfırlarla dolmaz, kullanıcı ne olduğunu
/// görür ve iki çıkış yolu olur (yeniden kontrol / çıkış).
class _NoSalonScreen extends ConsumerWidget {
  final VoidCallback onRetry;
  final Future<void> Function() onSignOut;

  const _NoSalonScreen({required this.onRetry, required this.onSignOut});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final s = S.of(context);

    return Scaffold(
      backgroundColor: c.background,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.storefront_outlined, size: 56, color: c.textHint),
              const SizedBox(height: 16),
              Text(
                s.noSalonTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                s.noSalonBody,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: c.textSecondary),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(s.noSalonRetry),
                style: ElevatedButton.styleFrom(backgroundColor: c.primary),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  await onSignOut();
                  if (context.mounted) context.go('/login');
                },
                icon: Icon(Icons.logout, size: 18, color: c.error),
                label: Text(s.signOut, style: TextStyle(color: c.error)),
                style: OutlinedButton.styleFrom(side: BorderSide(color: c.error)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
