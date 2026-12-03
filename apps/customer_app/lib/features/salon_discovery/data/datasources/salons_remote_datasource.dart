import 'package:injectable/injectable.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../domain/entities/salon_filter.dart';
import '../models/salon_model.dart';
import '../models/salon_page_model.dart';

abstract class SalonsRemoteDataSource {
  /// #37 — `meta` (`total`, `totalPages`) korunur: sayfalama ve gerçek toplam
  /// buradan gelir. Eski imza yalnız `data.data`yı döndürdüğü için uygulama
  /// 50 sonuçtan sonrasının varlığını bilemiyordu.
  Future<SalonPageModel> getSalons(SalonFilter filter, {int page});

  Future<List<SalonModel>> getNearbySalons({
    required double latitude,
    required double longitude,
    int radius = 10,
  });
}

@Injectable(as: SalonsRemoteDataSource)
class SalonsRemoteDataSourceImpl implements SalonsRemoteDataSource {
  final ApiClient _apiClient;
  SalonsRemoteDataSourceImpl(this._apiClient);

  @override
  Future<SalonPageModel> getSalons(SalonFilter filter, {int page = 1}) async {
    final response = await _apiClient.get(
      ApiConstants.salons,
      queryParameters: filter.toQueryParameters(page: page),
    );
    final outer = response.data['data'];
    final meta = outer is Map ? outer['meta'] : null;
    final List items = outer is Map
        ? (outer['data'] as List? ?? [])
        : (outer as List? ?? []);

    return SalonPageModel(
      models: items
          .map((e) => SalonModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      // `meta` yoksa (düz liste yanıtı) tek sayfa kabul edilir: eski sözleşme
      // bozulmadan çalışmaya devam eder.
      page: meta is Map ? (meta['page'] as int? ?? page) : page,
      totalPages: meta is Map ? (meta['totalPages'] as int? ?? 1) : 1,
      total: meta is Map
          ? (meta['total'] as int? ?? items.length)
          : items.length,
    );
  }

  @override
  Future<List<SalonModel>> getNearbySalons({
    required double latitude,
    required double longitude,
    int radius = 10,
  }) async {
    final response = await _apiClient.get(
      ApiConstants.nearbySalons,
      queryParameters: {
        'latitude': latitude,
        'longitude': longitude,
        'radius': radius,
      },
    );
    // Backend paginated yanıt döner: { success, data: { data: [...], meta } }
    final outer = response.data['data'];
    final List items = outer is Map
        ? (outer['data'] as List? ?? [])
        : (outer as List? ?? []);
    return items
        .map((e) => SalonModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
