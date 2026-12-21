import '../../../core/api_client.dart';
import '../core/distributor_catalog_models.dart';

class DistributorCatalogService {
  DistributorCatalogService._();
  static final ApiClient _api = ApiClient.instance;

  /// Quick action "Catalog": distributor's own products (read-only here).
  static const String manageRoute = 'v1/manage/products';

  /// Quick action "Place Order": manufacturer catalog, orderable via cart.
  static const String orderRoute = 'v1/distributor/catalog';

  /// GET [route]. [orderMode] true -> order catalog (`available_only`),
  /// false -> manage products (`availability_status=Available`).
  static Future<CatalogPage> get({
    required bool orderMode,
    int page = 1,
    int limit = 20,
    String search = '',
    int categoryId = 0,
    String brand = '',
    bool includeUnavailable = false,
  }) async {
    final res = await _api.get(orderMode ? orderRoute : manageRoute, query: {
      'page': page,
      'limit': limit,
      if (search.isNotEmpty) 'search': search,
      if (categoryId > 0) 'category_id': categoryId,
      if (brand.isNotEmpty) 'brand': brand,
      if (!includeUnavailable)
        if (orderMode) 'available_only': 1 else 'availability_status': 'Available',
    });
    final data = res['data'];
    if (data is Map) {
      return CatalogPage.fromJson(Map<String, dynamic>.from(data));
    }
    throw ApiException('Unexpected server response.');
  }
}