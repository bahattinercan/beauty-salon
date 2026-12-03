import '../l10n/app_strings.dart';

extension DateTimeX on DateTime {
  /// Göreli zaman, dile göre: "Bugün"/"Today", "3 gün önce"/"3 days ago",
  /// "2 hafta önce"/"2 weeks ago", "1 ay önce"/"1 month ago".
  ///
  /// #40 — metinler `S`'ten gelir; eski `timeAgoTr` yalnız Türkçe üretiyordu.
  String timeAgo(S s) {
    final diff = DateTime.now().difference(this);
    if (diff.inDays >= 30) return s.timeMonthsAgo(diff.inDays ~/ 30);
    if (diff.inDays >= 7) return s.timeWeeksAgo(diff.inDays ~/ 7);
    if (diff.inDays >= 1) return s.timeDaysAgo(diff.inDays);
    return s.timeToday;
  }

  /// Short relative time: "1y", "2mo", "5d", "3h", "10m" — dile bağlı değil.
  String get timeAgoShort {
    final diff = DateTime.now().difference(this);
    if (diff.inDays >= 365) return '${diff.inDays ~/ 365}y';
    if (diff.inDays >= 30) return '${diff.inDays ~/ 30}mo';
    if (diff.inDays >= 1) return '${diff.inDays}d';
    if (diff.inHours >= 1) return '${diff.inHours}h';
    return '${diff.inMinutes}m';
  }
}
