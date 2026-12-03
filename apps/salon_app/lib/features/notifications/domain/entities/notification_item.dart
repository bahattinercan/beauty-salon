/// Tek bildirim.
///
/// `type` backend ENUM'undan gelir: APPOINTMENT, REVIEW, ORDER, SYSTEM.
/// Domain katmanı Flutter'a erişmez; ikon/etiket eşlemesi presentation'da yapılır.
class NotificationItem {
  final String id;
  final String title;
  final String body;
  final String type;
  final Map<String, dynamic>? data;
  final bool isRead;

  /// Backend `createdAt` alanı; bozuk/eksikse `null` kalır.
  final DateTime? createdAt;

  const NotificationItem({
    required this.id,
    required this.title,
    required this.body,
    this.type = 'SYSTEM',
    this.data,
    this.isRead = false,
    this.createdAt,
  });

  bool get isUnread => !isRead;

  /// #4 — sunucunun `data.event` anahtarı; eski kayıtlarda `null`.
  String? get event {
    final value = data?['event'];
    return value is String && value.isNotEmpty ? value : null;
  }

  /// Yerelleştirilmiş olay metni için `data` içindeki parametreler.
  String? dataString(String key) => data?[key]?.toString();

  NotificationItem copyWith({bool? isRead}) => NotificationItem(
        id: id,
        title: title,
        body: body,
        type: type,
        data: data,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
      );
}
