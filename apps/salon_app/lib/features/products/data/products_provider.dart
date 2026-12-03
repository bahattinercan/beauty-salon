import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_provider.dart';
import '../../../core/utils/number_parse.dart';
import '../../salon/data/salon_provider.dart';

/// A product as returned by `GET /salons/:salonId/products`.
///
/// `category` is a free-text string in the API (products have no category
/// table), so it is carried as nullable text rather than an entity.
class SalonProduct {
  final String id;
  final String name;
  final String? description;
  final double price;
  final int stockQuantity;
  final String? category;
  final bool isActive;

  const SalonProduct({
    required this.id,
    required this.name,
    this.description,
    required this.price,
    required this.stockQuantity,
    this.category,
    required this.isActive,
  });

  /// Postgres `DECIMAL` reaches the app as a string on some deployments, so a
  /// numeric string (`"150.00"`) and a plain number are both accepted.
  static double _price(Object? raw) {
    if (raw is num) return raw.toDouble();
    return parseDecimal(raw?.toString()) ?? 0;
  }

  factory SalonProduct.fromJson(Map<String, dynamic> j) => SalonProduct(
        id: j['id']?.toString() ?? '',
        name: j['name']?.toString() ?? '',
        description: j['description']?.toString(),
        price: _price(j['price']),
        stockQuantity: (j['stockQuantity'] as num?)?.toInt() ?? 0,
        category: j['category']?.toString(),
        isActive: j['isActive'] as bool? ?? true,
      );

  bool get hasCategory => (category ?? '').trim().isNotEmpty;
  bool get hasDescription => (description ?? '').trim().isNotEmpty;
}

/// The salon's product list plus the owner-only write operations.
///
/// The API surface is exactly: `GET /salons/:salonId/products`,
/// `POST /salons/:salonId/products`, `PATCH /products/:id` and
/// `DELETE /products/:id` (soft delete = `isActive: false`). Deactivation is
/// therefore the remove operation; the API keeps inactive products out of the
/// salon listing, so a deactivated product leaves this list.
///
/// Automatic retry is off: this screen renders an `ErrorState` with its own
/// retry button, and Riverpod's silent backoff would otherwise keep the state
/// in `AsyncLoading` and never show the failure to the owner.
final productsProvider = AsyncNotifierProvider<ProductsNotifier, List<SalonProduct>>(
  ProductsNotifier.new,
  retry: (retryCount, error) => null,
);

class ProductsNotifier extends AsyncNotifier<List<SalonProduct>> {
  @override
  Future<List<SalonProduct>> build() => _fetch();

  Future<List<SalonProduct>> _fetch() async {
    final salon = await ref.watch(salonProvider.future);
    if (salon == null) return const [];
    final res = await ref.read(apiClientProvider).dio.get('/salons/${salon.id}/products');
    final list = (res.data['data'] as List?) ?? const [];
    return list
        .map((e) => SalonProduct.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_fetch);
  }

  Future<void> create(Map<String, dynamic> data) async {
    final salon = ref.read(salonProvider).asData?.value;
    if (salon == null) return;
    await ref.read(apiClientProvider).dio.post('/salons/${salon.id}/products', data: data);
    state = await AsyncValue.guard(_fetch);
  }

  Future<void> editProduct(String id, Map<String, dynamic> data) async {
    await ref.read(apiClientProvider).dio.patch('/products/$id', data: data);
    state = await AsyncValue.guard(_fetch);
  }

  /// Deactivate = the API's soft delete (`isActive: false`).
  Future<void> deactivate(String id) async {
    await ref.read(apiClientProvider).dio.delete('/products/$id');
    state = await AsyncValue.guard(_fetch);
  }
}
