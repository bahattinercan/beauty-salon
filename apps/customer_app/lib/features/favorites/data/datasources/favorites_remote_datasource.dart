import 'package:injectable/injectable.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../../salon_discovery/data/models/salon_model.dart';
import '../../../salon_discovery/domain/entities/salon.dart';

abstract class FavoritesRemoteDataSource {
  Future<Set<String>> getFavoriteIds();

  /// #35 — `GET /favorites` favori salonların tamamını (id, ad, logo, kapak,
  /// adres, puan, yorum sayısı) döner; favoriler ekranı bu uçtan beslenir.
  Future<List<Salon>> getFavoriteSalons();

  Future<void> toggle(String salonId);
}

@Injectable(as: FavoritesRemoteDataSource)
class FavoritesRemoteDataSourceImpl implements FavoritesRemoteDataSource {
  final ApiClient _apiClient;
  FavoritesRemoteDataSourceImpl(this._apiClient);

  @override
  Future<Set<String>> getFavoriteIds() async {
    final salons = await getFavoriteSalons();
    return salons.map((salon) => salon.id).toSet();
  }

  @override
  Future<List<Salon>> getFavoriteSalons() async {
    final response = await _apiClient.get(ApiConstants.favorites);
    final items = response.data['data'] as List? ?? [];
    return items
        .whereType<Map<String, dynamic>>()
        .map((json) => SalonModel.fromJson(json).toEntity())
        .toList();
  }

  @override
  Future<void> toggle(String salonId) async {
    await _apiClient.post('${ApiConstants.favorites}/$salonId');
  }
}
