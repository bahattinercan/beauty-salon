import '../../domain/entities/salon_page.dart';
import 'salon_model.dart';

/// `GET /salons` sayfalı yanıtının veri katmanı karşılığı.
///
/// Zarf: `{ success, data: { data: [...], meta: { page, limit, total,
/// totalPages } } }` (bkz. `apps/api/src/utils/helpers.js` → `paginatedResponse`).
/// Eski `data` düz liste de olabildiği için `meta` yoksa tek sayfa kabul edilir.
class SalonPageModel {
  final List<SalonModel> models;
  final int page;
  final int totalPages;
  final int total;

  const SalonPageModel({
    required this.models,
    this.page = 1,
    this.totalPages = 1,
    this.total = 0,
  });

  SalonPage toEntity() => SalonPage(
    items: models.map((m) => m.toEntity()).toList(),
    page: page,
    totalPages: totalPages,
    total: total,
  );
}
