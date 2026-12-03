import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/l10n/error_text.dart';
import '../../../../core/widgets/state_view.dart';
import '../../data/notification_preferences_store.dart';

/// Widget anahtarları: testler anahtarları ve satırları bunlarla sürer.
class NotificationSettingsKeys {
  const NotificationSettingsKeys._();

  static const appointmentCreated = Key('notification-pref-appointment-created');
  static const appointmentCancelled = Key('notification-pref-appointment-cancelled');
  static const reviewCreated = Key('notification-pref-review-created');
}

/// #4 — Profildeki "Bildirim Ayarları" satırının açtığı ekran.
///
/// Tercihler cihazda saklanır (cihaz deposu: `flutter_secure_storage`); sunucuda
/// hesap ayarı yok. Kapatılan olaylar bildirim merkezinde görünmez.
class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final s = S.of(context);
    final preferencesAsync = ref.watch(notificationPreferencesProvider);

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(title: Text(s.notificationSettings)),
      body: preferencesAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(20),
          child: SkeletonList(count: 3, itemHeight: 64),
        ),
        error: (error, _) => ErrorState(
          message: errorText(s, error),
          onRetry: () => ref.invalidate(notificationPreferencesProvider),
        ),
        data: (preferences) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              s.notificationPreferencesHint,
              style: TextStyle(fontSize: 13, height: 1.4, color: c.textSecondary),
            ),
            const SizedBox(height: 16),
            _PreferenceTile(
              tileKey: NotificationSettingsKeys.appointmentCreated,
              icon: Icons.event_available,
              title: s.notifPrefAppointmentCreated,
              subtitle: s.notifPrefAppointmentCreatedSub,
              value: preferences.appointmentCreated,
              onChanged: (value) => ref
                  .read(notificationPreferencesProvider.notifier)
                  .setAppointmentCreated(value),
            ),
            const Divider(height: 1),
            _PreferenceTile(
              tileKey: NotificationSettingsKeys.appointmentCancelled,
              icon: Icons.event_busy,
              title: s.notifPrefAppointmentCancelled,
              subtitle: s.notifPrefAppointmentCancelledSub,
              value: preferences.appointmentCancelled,
              onChanged: (value) => ref
                  .read(notificationPreferencesProvider.notifier)
                  .setAppointmentCancelled(value),
            ),
            const Divider(height: 1),
            _PreferenceTile(
              tileKey: NotificationSettingsKeys.reviewCreated,
              icon: Icons.rate_review_outlined,
              title: s.notifPrefReviewCreated,
              subtitle: s.notifPrefReviewCreatedSub,
              value: preferences.reviewCreated,
              onChanged: (value) =>
                  ref.read(notificationPreferencesProvider.notifier).setReviewCreated(value),
            ),
          ],
        ),
      ),
    );
  }
}

/// Profil ve bildirim merkezinden aynı yolla açılır (router'a rota eklenmez).
void pushNotificationSettingsScreen(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const NotificationSettingsScreen()),
  );
}

class _PreferenceTile extends StatelessWidget {
  final Key tileKey;
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _PreferenceTile({
    required this.tileKey,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return SwitchListTile(
      key: tileKey,
      value: value,
      onChanged: onChanged,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      secondary: Icon(icon, color: c.primary, size: 22),
      title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: TextStyle(fontSize: 12, color: c.textSecondary)),
      activeThumbColor: c.primary,
    );
  }
}
