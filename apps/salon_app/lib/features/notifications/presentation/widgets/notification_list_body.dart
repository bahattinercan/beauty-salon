import 'package:flutter/material.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/widgets/state_view.dart';
import '../../domain/entities/notification_page.dart';
import 'notification_card.dart';

/// Bildirim listesi gövdesi: boş durum, kartlar ve load-more.
class NotificationListBody extends StatelessWidget {
  final NotificationPage page;

  /// #4 — sayfadaki tüm kayıtlar cihaz tercihleriyle gizlendi mi?
  final bool hiddenByPreferences;
  final void Function(String id) onTap;
  final VoidCallback onLoadMore;

  const NotificationListBody({
    super.key,
    required this.page,
    this.hiddenByPreferences = false,
    required this.onTap,
    required this.onLoadMore,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = S.of(context);

    if (page.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 64),
        child: EmptyState(
          icon: hiddenByPreferences ? Icons.filter_alt_off : Icons.notifications_none,
          message: hiddenByPreferences ? s.notificationsHiddenByPreferences : s.notificationsEmpty,
          subMessage:
              hiddenByPreferences ? s.notificationsHiddenByPreferencesSub : s.notificationsEmptySub,
        ),
      );
    }

    return Column(
      children: [
        for (final n in page.items)
          NotificationCard(notification: n, onTap: () => onTap(n.id)),
        if (page.loadingMore)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Center(child: CircularProgressIndicator(color: c.primary)),
          )
        else if (page.hasNextPage)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: TextButton(
              onPressed: onLoadMore,
              child: Text(s.loadMoreWithCount(page.total - page.items.length)),
            ),
          ),
      ],
    );
  }
}
