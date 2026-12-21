import 'package:dio/dio.dart';

import '../../core/api_client.dart';
import 'manufacturer_models.dart';

/// API service for the Manufacturer Panel.
class ManufacturerService {
  ManufacturerService._();

  static const String dashboardRoute = 'v1/manufacturer/dashboard';
  static const String overviewUsersRoute = 'v1/manufacturer/overview-users';
  static const String inventoryRoute = 'v1/manufacturer/inventory';
  static const String manageProductsRoute = 'v1/manage/products';
  static const String ordersRoute = 'v1/manufacturer/orders';
  static const String dispatchOrdersRoute = 'v1/manufacturer/dispatch-orders';
  static const String networkRoute = 'v1/manufacturer/network';
  static const String returnsRoute = 'v1/manufacturer/returns';
  static const String stockTransferRoute = 'v1/manufacturer/stock-transfer';
  static const String stockTransfersRoute = stockTransferRoute;
  static const String notificationsRoute = 'v1/retailer/notifications';

  static final ApiClient _api = ApiClient.instance;

  static bool isFallbackServerError(ApiException e) {
    final code = e.statusCode;
    return code == 403 ||
        code == 404 ||
        code == 500 ||
        code == 501 ||
        code == 502 ||
        code == 503 ||
        e.message == 'Unexpected server response.' ||
        e.message.toLowerCase().contains('server error');
  }

  static Future<Map<String, dynamic>> _getFirst(
    List<String> routes, {
    Map<String, dynamic>? query,
  }) async {
    ApiException? lastErr;
    for (final route in routes) {
      try {
        return await _api.get(route, query: query);
      } on ApiException catch (e) {
        lastErr = e;
        if (isFallbackServerError(e)) continue;
        rethrow;
      }
    }
    throw lastErr ?? ApiException('Service unavailable.');
  }

  static Future<Map<String, dynamic>> _postFirst(
    List<String> routes, {
    Map<String, dynamic>? body,
    FormData? Function()? buildFormData,
  }) async {
    ApiException? lastErr;
    for (final route in routes) {
      try {
        return await _api.post(
          route,
          body: body,
          formData: buildFormData?.call(),
        );
      } on ApiException catch (e) {
        lastErr = e;
        if (isFallbackServerError(e)) continue;
        rethrow;
      }
    }
    throw lastErr ?? ApiException('Service unavailable.');
  }

  /// Loads `ManufacturerDashboardData` from `v1/manufacturer/dashboard` (or
  /// `v1/dashboard/manufacturer`) and hydrates stock, brands, and workspace name
  /// from `v1/manage/products` when the dedicated dashboard endpoint is unavailable.
  static Future<ManufacturerDashboardData> getDashboard({
    String fallbackName = '',
    Future<Map<String, dynamic>> Function()? fetchDashboard,
    Future<({String ownerName, String ownerCode, List<ManufacturerInventoryItem> items})>
        Function()? fetchInventory,
  }) async {
    ManufacturerDashboardData? primary;
    try {
      final res = fetchDashboard != null
          ? await fetchDashboard()
          : await _getFirst(const [
              dashboardRoute,
              'v1/dashboard/manufacturer',
              'v1/manufacturer/dashboard-summary',
            ]);
      if (res['data'] != null ||
          res.containsKey('business_overview') ||
          res.containsKey('overview') ||
          res.containsKey('summary') ||
          res.containsKey('brands') ||
          res.containsKey('recent_orders')) {
        primary = ManufacturerDashboardData.fromResponse(res);
      }
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
    }

    if (primary != null &&
        primary.brands.isNotEmpty &&
        primary.businessOverview.manufacturerStockUnits > 0) {
      return fetchDashboard == null
          ? _enrichDashboardOrders(primary)
          : primary;
    }

    String ownerName = primary?.manufacturerName ?? '';
    String ownerCode = primary?.manufacturerCode ?? '';
    List<ManufacturerInventoryItem> inventory =
        primary?.inventory ?? const <ManufacturerInventoryItem>[];

    if (inventory.isEmpty) {
      try {
        final invRes = await (fetchInventory ?? _fetchAllInventory)();
        if (ownerName.isEmpty) ownerName = invRes.ownerName;
        if (ownerCode.isEmpty) ownerCode = invRes.ownerCode;
        inventory = invRes.items;
      } on ApiException catch (e) {
        if (!isFallbackServerError(e)) rethrow;
      } catch (_) {}
    }

    if (ownerName.isEmpty) {
      ownerName = fallbackName.trim();
    }

    final totalStockUnits = inventory.fold<int>(0, (s, p) => s + p.stock);
    final totalStockValue =
        inventory.fold<double>(0, (s, p) => s + p.stockValue);

    final brandGroups = <String, List<ManufacturerInventoryItem>>{};
    for (final p in inventory) {
      final key = p.brand.trim();
      if (key.isEmpty) continue;
      brandGroups.putIfAbsent(key, () => []).add(p);
    }
    final computedBrands = brandGroups.entries.map((entry) {
      final list = entry.value;
      return ManufacturerBrandSummary(
        name: entry.key,
        inventoryValue: list.fold<double>(0, (s, p) => s + p.stockValue),
        productCount: list.length,
        stockUnits: list.fold<int>(0, (s, p) => s + p.stock),
      );
    }).toList()
      ..sort((a, b) => b.inventoryValue.compareTo(a.inventoryValue));

    final existingOv = primary?.businessOverview;
    final hydrated = ManufacturerDashboardData(
      manufacturerName: ownerName,
      manufacturerCode: ownerCode,
      greeting: primary?.greeting ?? '',
      businessOverview: ManufacturerBusinessOverview(
        totalOrders: existingOv?.totalOrders ?? 0,
        totalOrderValue: existingOv?.totalOrderValue ?? 0,
        todaysOrders: existingOv?.todaysOrders ?? 0,
        todaysOrderValue: existingOv?.todaysOrderValue ?? 0,
        readyForDispatch: existingOv?.readyForDispatch ?? 0,
        dispatchedOrders: existingOv?.dispatchedOrders ?? 0,
        receivedOrders: existingOv?.receivedOrders ?? 0,
        manufacturerStockUnits: (existingOv?.manufacturerStockUnits ?? 0) > 0
            ? existingOv!.manufacturerStockUnits
            : totalStockUnits,
        manufacturerStockValue: (existingOv?.manufacturerStockValue ?? 0) > 0
            ? existingOv!.manufacturerStockValue
            : totalStockValue,
      ),
      mappedNetwork: primary?.mappedNetwork ?? const ManufacturerMappedNetwork(),
      brands: (primary?.brands.isNotEmpty ?? false)
          ? primary!.brands
          : computedBrands,
      recentOrders: primary?.recentOrders ?? const [],
      inventory: inventory,
      networkAccounts: primary?.networkAccounts ?? const [],
      hasServerOverview: primary != null,
    );
    return fetchDashboard == null
        ? _enrichDashboardOrders(hydrated)
        : hydrated;
  }

  static Future<ManufacturerDashboardData> _enrichDashboardOrders(
    ManufacturerDashboardData data,
  ) async {
    final needsValue = data.businessOverview.totalOrderValue <= 0;
    final needsOrderAmounts = data.recentOrders.isEmpty ||
        data.recentOrders.any((o) => o.amount <= 0);
    if (!needsValue && !needsOrderAmounts) return data;

    try {
      final ordersPage = await getOrdersPage(perPage: 100);
      if (ordersPage.orders.isEmpty &&
          ordersPage.invoiceValue <= 0 &&
          ordersPage.realizedValue <= 0) {
        return data;
      }

      final byId = <int, ManufacturerDistributorOrder>{};
      final byInvoice = <String, ManufacturerDistributorOrder>{};
      for (final o in ordersPage.orders) {
        if (o.orderId > 0) byId[o.orderId] = o;
        if (o.invoiceNumber.isNotEmpty) {
          byInvoice[o.invoiceNumber.toLowerCase()] = o;
        }
      }

      final updatedRecent = data.recentOrders.isEmpty
          ? ordersPage.orders.take(5).toList()
          : data.recentOrders.map((o) {
              final match = byId[o.orderId] ??
                  byInvoice[o.invoiceNumber.toLowerCase()];
              if (match == null) return o;
              return ManufacturerDistributorOrder(
                orderId: o.orderId > 0 ? o.orderId : match.orderId,
                invoiceNumber: o.invoiceNumber.isNotEmpty
                    ? o.invoiceNumber
                    : match.invoiceNumber,
                orderNumber:
                    o.orderNumber.isNotEmpty ? o.orderNumber : match.orderNumber,
                displayNumber: o.displayNumber.isNotEmpty
                    ? o.displayNumber
                    : match.displayNumber,
                amount: o.amount > 0 ? o.amount : match.amount,
                paidAmount: o.paidAmount > 0 ? o.paidAmount : match.paidAmount,
                dueAmount: o.dueAmount > 0 ? o.dueAmount : match.dueAmount,
                totalCases: o.totalCases > 0 ? o.totalCases : match.totalCases,
                itemsCount: o.itemsCount > 0 ? o.itemsCount : match.itemsCount,
                createdAt:
                    o.createdAt.isNotEmpty ? o.createdAt : match.createdAt,
                orderStatus:
                    o.orderStatus.isNotEmpty ? o.orderStatus : match.orderStatus,
                paymentStatus: o.paymentStatus.isNotEmpty
                    ? o.paymentStatus
                    : match.paymentStatus,
                distributorName: o.distributorName.isNotEmpty
                    ? o.distributorName
                    : match.distributorName,
                city: o.city.isNotEmpty ? o.city : match.city,
                invoiceUrl:
                    o.invoiceUrl.isNotEmpty ? o.invoiceUrl : match.invoiceUrl,
                canDispatch: o.canDispatch || match.canDispatch,
              );
            }).toList();

      final resolvedOrderValue = data.businessOverview.totalOrderValue > 0
          ? data.businessOverview.totalOrderValue
          : (ordersPage.invoiceValue > 0
              ? ordersPage.invoiceValue
              : ordersPage.realizedValue);

      final ov = data.businessOverview;
      return ManufacturerDashboardData(
        manufacturerName: data.manufacturerName,
        manufacturerCode: data.manufacturerCode,
        greeting: data.greeting,
        businessOverview: ManufacturerBusinessOverview(
          totalOrders: ov.totalOrders > 0 ? ov.totalOrders : ordersPage.totalInvoices,
          totalOrderValue: resolvedOrderValue,
          todaysOrders: ov.todaysOrders,
          todaysOrderValue: ov.todaysOrderValue,
          readyForDispatch: ov.readyForDispatch,
          dispatchedOrders: ov.dispatchedOrders,
          receivedOrders: ov.receivedOrders,
          manufacturerStockUnits: ov.manufacturerStockUnits,
          manufacturerStockValue: ov.manufacturerStockValue,
        ),
        mappedNetwork: data.mappedNetwork,
        brands: data.brands,
        recentOrders: updatedRecent,
        inventory: data.inventory,
        networkAccounts: data.networkAccounts,
        hasServerOverview: data.hasServerOverview,
      );
    } catch (_) {
      return data;
    }
  }

  static Future<
      ({
        String ownerName,
        String ownerCode,
        List<ManufacturerInventoryItem> items,
      })> _fetchAllInventory() async {
    final items = <ManufacturerInventoryItem>[];
    var ownerName = '';
    var ownerCode = '';
    var page = 1;
    while (page <= 5) {
      final res = await _api.get(
        manageProductsRoute,
        query: {'page': page, 'limit': 100},
      );
      final rawData = res['data'];
      final map = rawData is Map
          ? Map<String, dynamic>.from(rawData)
          : Map<String, dynamic>.from(res);
      final owner = map['owner'];
      if (owner is Map) {
        if (ownerName.isEmpty) {
          ownerName = '${owner['name'] ?? ''}'.trim();
        }
        if (ownerCode.isEmpty) {
          ownerCode = '${owner['code'] ?? ''}'.trim();
        }
      }
      final rawProducts = map['products'];
      if (rawProducts is! List || rawProducts.isEmpty) break;
      for (final p in rawProducts.whereType<Map>()) {
        items.add(
          ManufacturerInventoryItem.fromJson(Map<String, dynamic>.from(p)),
        );
      }
      final pg = map['pagination'];
      final totalPages = pg is Map
          ? (int.tryParse('${pg['total_pages'] ?? ''}') ?? 1)
          : 1;
      if (page >= totalPages) break;
      page++;
    }
    return (ownerName: ownerName, ownerCode: ownerCode, items: items);
  }

  /// Paginated manufacturer inventory from `GET v1/manufacturer/inventory`
  /// (with `v1/manage/products` fallback).
  static Future<ManufacturerInventoryPage> getInventoryPage({
    String inventoryType = 'manufacturer',
    int page = 1,
    int limit = 25,
    String search = '',
    String brand = '',
    int categoryId = 0,
    String availabilityStatus = '',
    bool lowStockOnly = false,
  }) async {
    final normalizedType =
        inventoryType.trim().toLowerCase() == 'distributor'
            ? 'distributor'
            : 'manufacturer';
    final normalizedBrand = brand.trim();
    final hasBrand = normalizedBrand.isNotEmpty &&
        normalizedBrand.toLowerCase() != 'all' &&
        normalizedBrand.toLowerCase() != 'all partners';
    try {
      final res = await _getFirst(
        const [inventoryRoute, manageProductsRoute],
        query: {
          'inventory': normalizedType,
          'inventory_type': normalizedType,
          'page': page,
          'limit': limit,
          if (search.trim().isNotEmpty) 'search': search.trim(),
          if (hasBrand) 'brand': normalizedBrand,
          if (categoryId > 0) 'category_id': categoryId,
          if (availabilityStatus.trim().isNotEmpty &&
              availabilityStatus.trim().toLowerCase() != 'all')
            'availability_status': availabilityStatus.trim(),
          if (lowStockOnly) 'stock_status': 'low_stock',
        },
      );
      return ManufacturerInventoryPage.fromResponse(res);
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
      return ManufacturerInventoryPage(inventoryType: normalizedType);
    }
  }

  /// Paginated manufacturer inventory (legacy tuple helper).
  static Future<
      ({
        List<ManufacturerInventoryItem> items,
        List<String> brands,
        int total,
        bool hasMore,
      })> getInventory({
    int page = 1,
    int limit = 25,
    String search = '',
    String brand = '',
    int categoryId = 0,
    String availabilityStatus = '',
  }) async {
    final p = await getInventoryPage(
      page: page,
      limit: limit,
      search: search,
      brand: brand,
      categoryId: categoryId,
      availabilityStatus: availabilityStatus,
    );
    return (
      items: p.items,
      brands: p.brands,
      total: p.total,
      hasMore: p.hasMore,
    );
  }

  /// Full product detail from `GET v1/manufacturer/inventory?product_id=...`.
  static Future<ManufacturerInventoryItem?> getInventoryProductDetail(
    int productId, {
    String inventoryType = 'manufacturer',
  }) async {
    if (productId <= 0) return null;
    try {
      final res = await _getFirst(
        const [inventoryRoute, manageProductsRoute],
        query: {
          'product_id': productId,
          'inventory': inventoryType,
          'inventory_type': inventoryType,
        },
      );
      final rawData = res['data'];
      final map = rawData is Map
          ? Map<String, dynamic>.from(rawData)
          : Map<String, dynamic>.from(res);
      final rawProduct = map['product'] ?? map['item'] ?? map['detail'];
      if (rawProduct is Map) {
        return ManufacturerInventoryItem.fromJson(
          Map<String, dynamic>.from(rawProduct),
        );
      }
      final table = map['table'];
      final rawList = map['products'] ??
          map['items'] ??
          map['inventory'] ??
          (table is Map ? table['rows'] : null);
      if (rawList is List) {
        for (final row in rawList.whereType<Map>()) {
          final parsed = ManufacturerInventoryItem.fromJson(
            Map<String, dynamic>.from(row),
          );
          if (parsed.id == productId) return parsed;
        }
      }
      if (map.containsKey('id') || map.containsKey('product_id')) {
        final parsed = ManufacturerInventoryItem.fromJson(map);
        if (parsed.id == productId) return parsed;
      }
      return null;
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
      return null;
    }
  }

  /// Creates or updates a product in `POST v1/manufacturer/inventory`.
  static Future<String> saveInventoryProduct({
    int? productId,
    String inventoryType = 'manufacturer',
    required String name,
    required int categoryId,
    String brand = '',
    String availabilityStatus = 'Available',
    int stock = 0,
    double price = 0,
    double billingCase = 0,
    double mrpCase = 0,
    double mrpBottle = 0,
    int units = 0,
    String packingType = 'PET Bottles per Case',
    String unitSize = '',
    String details = '',
    String? imagePath,
  }) async {
    final isEdit = productId != null && productId > 0;
    final fields = <String, dynamic>{
      'action': isEdit ? 'update' : 'create',
      'inventory': inventoryType,
      'inventory_type': inventoryType,
      if (isEdit) 'product_id': productId,
      'name': name.trim(),
      if (categoryId > 0) 'category_id': categoryId,
      if (brand.trim().isNotEmpty) 'brand': brand.trim(),
      'availability_status': availabilityStatus,
      'stock': stock,
      'price': price > 0 ? price : billingCase,
      'billing_case': billingCase > 0 ? billingCase : price,
      'mrp_case': mrpCase,
      'mrp_bottle': mrpBottle,
      'units': units,
      if (packingType.trim().isNotEmpty) 'packing_type': packingType.trim(),
      if (unitSize.trim().isNotEmpty) 'unit_size': unitSize.trim(),
      'details': details.trim(),
    };

    final hasImage = imagePath != null && imagePath.trim().isNotEmpty;
    final res = await _postFirst(
      const [inventoryRoute, manageProductsRoute],
      body: hasImage ? null : fields,
      buildFormData: hasImage
          ? () => FormData.fromMap({
                ...fields.map((k, v) => MapEntry(k, '$v')),
                'photo': MultipartFile.fromFileSync(imagePath.trim()),
              })
          : null,
    );
    final msg = '${res['message'] ?? ''}'.trim();
    return msg.isNotEmpty
        ? msg
        : (isEdit ? 'Product updated successfully.' : 'Product added successfully.');
  }

  /// Creates a manufacturer-to-distributor transfer.
  static Future<String> createStockTransfer({
    required int distributorId,
    required List<ManufacturerStockTransferLine> items,
  }) async {
    final res = await _api.post(
      stockTransferRoute,
      body: {
        'action': 'create',
        'distributor_id': distributorId,
        'items': [
          for (final item in items)
            {
              'product_id': item.productId,
              'quantity': item.quantity,
            },
        ],
      },
    );
    final rawData = res['data'];
    final data = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : const <String, dynamic>{};
    final message = '${res['message'] ?? data['message'] ?? ''}'.trim();
    final transferNumber = '${data['transfer_number'] ?? data['transfer_no'] ?? res['transfer_number'] ?? ''}'
        .trim();
    if (message.isNotEmpty) {
      return transferNumber.isNotEmpty && !message.contains(transferNumber)
          ? '$message Transfer #: $transferNumber'
          : message;
    }
    return transferNumber.isNotEmpty
        ? 'Request sent successfully! Transfer #: $transferNumber'
        : 'Stock transfer request sent successfully.';
  }

  /// Toggles product visibility (`Available` <-> `Hidden`) in `POST v1/manufacturer/inventory`.
  static Future<String> toggleInventoryStatus({
    required int productId,
    required String availabilityStatus,
    String inventoryType = 'manufacturer',
  }) async {
    final res = await _postFirst(
      const [inventoryRoute, manageProductsRoute],
      body: {
        'action': 'toggle_status',
        'inventory': inventoryType,
        'inventory_type': inventoryType,
        'product_id': productId,
        'availability_status': availabilityStatus,
      },
    );
    final msg = '${res['message'] ?? ''}'.trim();
    return msg.isNotEmpty ? msg : 'Product visibility updated.';
  }

  /// Deletes a product in `POST v1/manufacturer/inventory`.
  static Future<String> deleteInventoryProduct(
    int productId, {
    String inventoryType = 'manufacturer',
  }) async {
    final res = await _postFirst(
      const [inventoryRoute, manageProductsRoute],
      body: {
        'action': 'delete',
        'inventory': inventoryType,
        'inventory_type': inventoryType,
        'product_id': productId,
      },
    );
    final msg = '${res['message'] ?? ''}'.trim();
    return msg.isNotEmpty ? msg : 'Product deleted successfully.';
  }

  /// Updates product alias / retailer SKU mapping in `POST v1/manufacturer/inventory`.
  static Future<String> saveProductAlias({
    required int productId,
    required String alias,
    String inventoryType = 'manufacturer',
  }) async {
    final res = await _postFirst(
      const [inventoryRoute, manageProductsRoute],
      body: {
        'action': 'alias',
        'inventory': inventoryType,
        'inventory_type': inventoryType,
        'product_id': productId,
        'alias': alias.trim(),
        'meta_retailer_id': alias.trim(),
      },
    );
    final msg = '${res['message'] ?? ''}'.trim();
    return msg.isNotEmpty ? msg : 'Product alias updated.';
  }

  /// Adds a new category in `POST v1/manufacturer/inventory`.
  static Future<ManufacturerInventoryCategory> addInventoryCategory(
    String name,
  ) async {
    final res = await _postFirst(
      const [inventoryRoute, manageProductsRoute],
      body: {
        'action': 'add_category',
        'name': name.trim(),
      },
    );
    final rawData = res['data'];
    final map = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : Map<String, dynamic>.from(res);
    return ManufacturerInventoryCategory(
      id: int.tryParse('${map['category_id'] ?? map['id'] ?? ''}') ?? 0,
      name: '${map['name'] ?? name}'.trim(),
    );
  }

  /// Paginated distributor purchase orders (`GET v1/manufacturer/orders`).
  static Future<ManufacturerOrdersPage> getOrdersPage({
    String status = 'all',
    String search = '',
    int page = 1,
    int perPage = 100,
    bool fetchAll = false,
  }) async {
    try {
      Future<ManufacturerOrdersPage> loadSingle(int p) async {
        final res = await _api.get(
          ordersRoute,
          query: {
            'status': status.trim().isEmpty ? 'all' : status.trim().toLowerCase(),
            if (search.trim().isNotEmpty) 'search': search.trim(),
            'page': p,
            'per_page': perPage,
          },
        );
        return ManufacturerOrdersPage.fromResponse(res);
      }

      final first = await loadSingle(page);
      if (!fetchAll || !first.hasMore) return first;

      final combined = List<ManufacturerDistributorOrder>.from(first.orders);
      var currentPage = first.page;
      var hasMore = first.hasMore;
      while (hasMore && currentPage < 5) {
        final next = await loadSingle(currentPage + 1);
        if (next.orders.isEmpty) {
          hasMore = false;
          break;
        }
        combined.addAll(next.orders);
        currentPage = next.page > currentPage ? next.page : currentPage + 1;
        hasMore = next.hasMore;
      }
      return ManufacturerOrdersPage(
        totalInvoices: first.totalInvoices,
        totalCases: first.totalCases,
        paidInvoices: first.paidInvoices,
        realizedValue: first.realizedValue,
        invoiceValue: first.invoiceValue,
        orders: combined,
        filterCounts: first.filterCounts,
        page: currentPage,
        total: first.total,
        hasMore: hasMore,
      );
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
      return const ManufacturerOrdersPage();
    }
  }

  /// Distributor orders linked to this manufacturer (`GET v1/manufacturer/orders`).
  static Future<List<ManufacturerDistributorOrder>> getOrders({
    String status = '',
    String search = '',
  }) async {
    final page = await getOrdersPage(
      status: status.trim().isEmpty ? 'all' : status,
      search: search,
    );
    return page.orders;
  }

  /// Single order detail (`GET v1/manufacturer/orders?order_id=...` or
  /// `GET v1/manufacturer/dispatch-orders?tab=...&order_id=...`).
  static Future<ManufacturerOrderDetailData?> getOrderDetail(
    int orderId, {
    String? dispatchTab,
  }) async {
    if (orderId <= 0) return null;
    try {
      final isDispatch = dispatchTab != null && dispatchTab.trim().isNotEmpty;
      final res = await _api.get(
        isDispatch ? dispatchOrdersRoute : ordersRoute,
        query: {
          if (isDispatch) 'tab': dispatchTab.trim(),
          'order_id': orderId,
        },
      );
      return ManufacturerOrderDetailData.fromResponse(res);
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
      return null;
    }
  }

  /// Ready-to-dispatch queue (`GET v1/manufacturer/dispatch-orders`).
  static Future<ManufacturerDispatchPage> getDispatchOrdersPage({
    String tab = 'distributor',
    String paymentStatus = 'all',
    String search = '',
    int page = 1,
    int perPage = 100,
    bool fetchAll = false,
  }) async {
    try {
      Future<ManufacturerDispatchPage> loadSingle(int p) async {
        final res = await _api.get(
          dispatchOrdersRoute,
          query: {
            'tab': tab.trim().isEmpty ? 'distributor' : tab.trim().toLowerCase(),
            'payment_status': paymentStatus.trim().isEmpty
                ? 'all'
                : paymentStatus.trim().toLowerCase(),
            if (search.trim().isNotEmpty) 'search': search.trim(),
            'page': p,
            'per_page': perPage,
          },
        );
        return ManufacturerDispatchPage.fromResponse(res);
      }

      final first = await loadSingle(page);
      if (!fetchAll || !first.hasMore) return first;

      final combined = List<ManufacturerDistributorOrder>.from(first.orders);
      var currentPage = first.page;
      var hasMore = first.hasMore;
      while (hasMore && currentPage < 5) {
        final next = await loadSingle(currentPage + 1);
        if (next.orders.isEmpty) {
          hasMore = false;
          break;
        }
        combined.addAll(next.orders);
        currentPage = next.page > currentPage ? next.page : currentPage + 1;
        hasMore = next.hasMore;
      }
      return ManufacturerDispatchPage(
        selectedTab: first.selectedTab,
        tabs: first.tabs,
        openOrders: first.openOrders,
        totalCases: first.totalCases,
        orderValue: first.orderValue,
        paidOrders: first.paidOrders,
        orders: combined,
        page: currentPage,
        total: first.total,
        hasMore: hasMore,
      );
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
      return ManufacturerDispatchPage(selectedTab: tab);
    }
  }

  /// Dispatches an order (`POST v1/manufacturer/dispatch-orders`).
  static Future<String> dispatchOrder({
    required String tab,
    required int orderId,
  }) async {
    final res = await _api.post(
      dispatchOrdersRoute,
      body: {
        'action': 'dispatch',
        'tab': tab,
        'order_id': orderId,
      },
    );
    final msg = '${res['message'] ?? ''}'.trim();
    return msg.isNotEmpty ? msg : 'Order dispatched successfully.';
  }

  /// Mapped network accounts (`GET v1/manufacturer/overview-users`).
  static Future<List<ManufacturerNetworkAccount>> getNetworkAccounts({
    String role = 'all',
  }) async {
    final normalized = switch (role.trim().toLowerCase()) {
      'retailers' || 'retailer' => 'retailer',
      'distributors' || 'distributor' => 'distributor',
      'salesmen' || 'salesman' => 'salesman',
      _ => 'all',
    };
    try {
      final res = await _getFirst(
        const [overviewUsersRoute, networkRoute, 'v1/manufacturer/accounts'],
        query: {'type': normalized},
      );
      final rawData = res['data'];
      final list = rawData is List
          ? rawData
          : (rawData is Map
              ? (rawData['items'] ??
                  rawData['accounts'] ??
                  rawData['users'] ??
                  rawData['retailers'] ??
                  rawData['distributors'] ??
                  rawData['salesmen'])
              : (res['items'] ?? res['accounts']));
      if (list is! List) return const [];
      return list
          .whereType<Map>()
          .map((e) => ManufacturerNetworkAccount.fromJson(
                Map<String, dynamic>.from(e),
                defaultRole: normalized == 'all' ? '' : normalized,
              ))
          .toList();
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
      return const [];
    }
  }

  /// Manufacturer returns or stock transfers.
  static Future<List<ManufacturerRecordItem>> getSectionRecords(
    String route, {
    bool rethrowNotFound = false,
  }) async {
    try {
      final res = await _api.get(route);
      if (route == stockTransferRoute) {
        final rawData = res['data'];
        final map = rawData is Map
            ? Map<String, dynamic>.from(rawData)
            : Map<String, dynamic>.from(res);
        final rawRecords = rawData is List
            ? rawData
            : (map['stock_transfers'] ??
                map['transfers'] ??
                map['items'] ??
                map['records'] ??
                map['rows'] ??
                map['transfer']);
        final records = rawRecords is List
            ? rawRecords
            : (rawRecords is Map ? [rawRecords] : const []);
        return records
            .whereType<Map>()
            .map((e) => ManufacturerRecordItem.fromJson(
                  Map<String, dynamic>.from(e),
                ))
            .toList();
      }
      if (route == inventoryRoute) {
        return ManufacturerInventoryPage.fromResponse(res).stockTransfers;
      }
      final rawData = res['data'];
      final list = rawData is List
          ? rawData
          : (rawData is Map
              ? (rawData['items'] ??
                  rawData['returns'] ??
                  rawData['stock_transfers'] ??
                  rawData['transfers'] ??
                  rawData['rows'])
              : null);
      if (list is! List) return const [];
      return list
          .whereType<Map>()
          .map((e) => ManufacturerRecordItem.fromJson(
                Map<String, dynamic>.from(e),
              ))
          .toList();
    } on ApiException catch (e) {
      if (rethrowNotFound && e.statusCode == 404) rethrow;
      if (!isFallbackServerError(e)) rethrow;
      return const [];
    }
  }
}
