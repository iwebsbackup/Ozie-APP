import '../../../core/api_client.dart';
import '../core/distributor_catalog_models.dart';

class _CatalogCacheEntry {
  final CatalogPage page;
  final DateTime cachedAt;
  const _CatalogCacheEntry(this.page, this.cachedAt);
}

class DistributorCatalogService {
  DistributorCatalogService._();
  static final ApiClient _api = ApiClient.instance;

  /// Quick action "Catalog": distributor's own products (read-only here).
  static const String manageRoute = 'v1/manage/products';

  /// Quick action "Place Order": manufacturer catalog, orderable via cart.
  static const String orderRoute = 'v1/distributor/catalog';

  static const Duration _cacheTtl = Duration(minutes: 2);
  static final Map<String, _CatalogCacheEntry> _cache = {};
  static final Map<String, Future<CatalogPage>> _inflight = {};

  static String _key({
    required bool orderMode,
    required int page,
    required int limit,
    required String search,
    required int categoryId,
    required String brand,
    required bool includeUnavailable,
  }) =>
      '$orderMode|$page|$limit|$search|$categoryId|$brand|$includeUnavailable';

  /// Synchronous cache lookup so catalog opens with zero spinner when warm.
  static CatalogPage? cached({
    required bool orderMode,
    int page = 1,
    int limit = 16,
    String search = '',
    int categoryId = 0,
    String brand = '',
    bool includeUnavailable = false,
  }) {
    final k = _key(
      orderMode: orderMode,
      page: page,
      limit: limit,
      search: search,
      categoryId: categoryId,
      brand: brand,
      includeUnavailable: includeUnavailable,
    );
    final entry = _cache[k];
    if (entry == null) return null;
    if (DateTime.now().difference(entry.cachedAt) > _cacheTtl) {
      _cache.remove(k);
      return null;
    }
    return entry.page;
  }

  /// Clears cached catalog pages (e.g. after pull-to-refresh or checkout).
  static void invalidateCache() => _cache.clear();

  /// Silently warms page 1 of Place Order catalog so opening it feels instant.
  static Future<void> prefetchOrderCatalog({int limit = 16}) async {
    try {
      await get(orderMode: true, limit: limit);
    } catch (_) {}
  }

  /// GET [route]. [orderMode] true -> order catalog (`available_only`),
  /// false -> manage products (`availability_status=Available`).
  static Future<CatalogPage> get({
    required bool orderMode,
    int page = 1,
    int limit = 16,
    String search = '',
    int categoryId = 0,
    String brand = '',
    bool includeUnavailable = false,
    bool force = false,
  }) async {
    final k = _key(
      orderMode: orderMode,
      page: page,
      limit: limit,
      search: search,
      categoryId: categoryId,
      brand: brand,
      includeUnavailable: includeUnavailable,
    );
    if (!force) {
      final hit = cached(
        orderMode: orderMode,
        page: page,
        limit: limit,
        search: search,
        categoryId: categoryId,
        brand: brand,
        includeUnavailable: includeUnavailable,
      );
      if (hit != null) return hit;
      final existing = _inflight[k];
      if (existing != null) return existing;
    }

    final future = () async {
      final res = await _api.get(orderMode ? orderRoute : manageRoute, query: {
        'page': page,
        'limit': limit,
        if (search.isNotEmpty) 'search': search,
        if (categoryId > 0) 'category_id': categoryId,
        if (brand.isNotEmpty) 'brand': brand,
        if (!includeUnavailable)
          if (orderMode)
            'available_only': 1
          else
            'availability_status': 'Available',
      });
      final data = res['data'];
      if (data is Map) {
        final parsed = CatalogPage.fromJson(Map<String, dynamic>.from(data));
        if (_cache.length >= 32) {
          _cache.remove(_cache.keys.first);
        }
        _cache[k] = _CatalogCacheEntry(parsed, DateTime.now());
        return parsed;
      }
      throw ApiException('Unexpected server response.');
    }();

    _inflight[k] = future;
    try {
      return await future;
    } finally {
      _inflight.remove(k);
    }
  }
}