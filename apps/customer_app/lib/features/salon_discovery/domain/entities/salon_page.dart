import 'salon.dart';

/// Sayfalı salon listesi (#37).
///
/// Discover ekranı eskiden tek istekte `limit=50` çekip `meta`yı atıyordu:
/// 50'den fazla sonuç erişilemiyordu ve başlıktaki sayı "bulunan salon" gibi
/// gösterilse de yüklenmiş satır sayısıydı. Bu değer `GET /salons` yanıtındaki
/// `meta.total` / `meta.totalPages` alanlarını taşır; `loadMore()` sayfaları
/// birleştirir (bkz. `SalonsNotifier`).
class SalonPage {
  final List<Salon> items;
  final int page;
  final int totalPages;

  /// Backend'in `meta.total` değeri — filtrelenmiş kümenin TAMAMI.
  final int total;

  /// Load-more isteği sürüyor mu (alt göstergede kullanılır).
  final bool loadingMore;

  const SalonPage({
    required this.items,
    this.page = 1,
    this.totalPages = 1,
    this.total = 0,
    this.loadingMore = false,
  });

  const SalonPage.empty()
    : items = const <Salon>[],
      page = 1,
      totalPages = 1,
      total = 0,
      loadingMore = false;

  bool get hasNextPage => page < totalPages;

  /// Başlıkta gösterilecek sayı: backend `meta.total` varsa **o**, yoksa
  /// (meta göndermeyen düz liste yanıtı) yüklenen satır sayısı.
  int get resultCount => total > 0 ? total : items.length;

  SalonPage copyWith({
    List<Salon>? items,
    int? page,
    int? totalPages,
    int? total,
    bool? loadingMore,
  }) => SalonPage(
    items: items ?? this.items,
    page: page ?? this.page,
    totalPages: totalPages ?? this.totalPages,
    total: total ?? this.total,
    loadingMore: loadingMore ?? this.loadingMore,
  );
}
