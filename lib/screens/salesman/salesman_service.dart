import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import '../../core/api_client.dart';
import '../../core/dispatch_models.dart';
import '../../core/invoice_models.dart';
import '../../core/models.dart';
import '../../core/retailer_service.dart';
import '../../core/support_models.dart';
import 'salesman_models.dart';

class SalesmanService {
  SalesmanService._();

  static const String dashboardRoute = 'v1/salesman/dashboard';
  static const String portfolioRoute = 'v1/salesman/portfolio';
  static const String retailerInfoRoute = 'v1/salesman/retailer-info';
  static const String notificationsRoute = 'v1/salesman/notifications';
  static const String ordersRoute = 'v1/salesman/orders';
  static const String orderDetailRoute = 'v1/salesman/orders/detail';
  static const String collectionsRoute = 'v1/salesman/collections';
  static const String collectionDetailRoute = 'v1/salesman/collections/detail';
  static const String placeOrderRoute = 'v1/salesman/orders/place-order';
  static const String cartRoute = 'v1/salesman/cart';
  static const String dispatchHistoryRoute = 'v1/salesman/dispatch-history';
  static const String supportTicketsRoute = 'v1/salesman/support-tickets';
  static const String invoicesRoute = 'v1/salesman/invoices';
  static const String productsRoute = 'v1/retailer/products';
  static const String assignTasksRoute = 'v1/team-leader/assign-tasks';
  static const String updateTaskStatusRoute = 'v1/team-leader/tasks/status';
  static const String taskHistoryRoute = 'v1/team-leader/task-history';
  static final ApiClient _api = ApiClient.instance;

  static Map<String, dynamic> _dataMap(Map<String, dynamic> res) {
    final data = res['data'];
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return res;
  }

  /// GET v1/salesman/dashboard
  /// Loads today_overview, daily_tasks, latest_booked_orders,
  /// pending_payments_preview, notifications (counts), and quick_actions.
  static Future<SalesmanDashboard> getDashboard({int limit = 5}) async {
    final res = await _api.get(
      dashboardRoute,
      query: {'limit': limit},
    );
    final data = res['data'];
    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      final nested = map['dashboard'];
      if (nested is Map &&
          !map.containsKey('today_overview') &&
          !map.containsKey('today') &&
          !map.containsKey('overview') &&
          !map.containsKey('summary')) {
        return SalesmanDashboard.fromJson(Map<String, dynamic>.from(nested));
      }
      return SalesmanDashboard.fromJson(map);
    }
    if (res.containsKey('today_overview') ||
        res.containsKey('today') ||
        res.containsKey('overview') ||
        res.containsKey('summary') ||
        res.containsKey('quick_actions') ||
        res.containsKey('daily_tasks') ||
        res.containsKey('pending_payments_preview') ||
        res.containsKey('pending_payments')) {
      return SalesmanDashboard.fromJson(res);
    }
    throw ApiException('Unexpected server response.');
  }

  /// GET v1/salesman/portfolio
  static Future<SalesmanPortfolioPage> getPortfolio({
    int page = 1,
    int limit = 20,
    String search = '',
    String status = '',
    String category = '',
  }) async {
    final res = await _api.get(
      portfolioRoute,
      query: {
        'page': page,
        'limit': limit,
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (status.trim().isNotEmpty && status.trim().toLowerCase() != 'all')
          'status': status.trim(),
        if (category.trim().isNotEmpty &&
            category.trim().toUpperCase() != 'ALL')
          'category': category.trim(),
      },
    );
    if (res['data'] != null ||
        res.containsKey('portfolio') ||
        res.containsKey('retailers') ||
        res.containsKey('outlets') ||
        res.containsKey('addresses')) {
      return SalesmanPortfolioPage.fromResponse(res);
    }
    throw ApiException('Unexpected server response.');
  }

  /// GET v1/salesman/retailer-info (fallback: v1/salesman/portfolio).
  static Future<SalesmanRetailerInfoPage> getRetailerInfo({
    int page = 1,
    int limit = 20,
    String search = '',
    String status = '',
    String category = '',
    int? retailerId,
    int? formId,
  }) async {
    final query = <String, dynamic>{
      'page': page,
      'limit': limit,
      if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      if (formId != null && formId > 0) 'form_id': formId,
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (status.trim().isNotEmpty && status.trim().toLowerCase() != 'all')
        'status': status.trim(),
      if (category.trim().isNotEmpty &&
          category.trim().toUpperCase() != 'ALL')
        'category': category.trim(),
    };
    final res = await _getFirst(
      const [
        retailerInfoRoute,
        portfolioRoute,
      ],
      query: query,
    );
    if (res['data'] != null ||
        res.containsKey('retailer_info') ||
        res.containsKey('retailers_info') ||
        res.containsKey('retailer') ||
        res.containsKey('portfolio') ||
        res.containsKey('retailers') ||
        res.containsKey('outlets') ||
        res.containsKey('addresses') ||
        res.containsKey('salesman')) {
      return SalesmanRetailerInfoPage.fromResponse(res);
    }
    throw ApiException('Unexpected server response.');
  }

  /// Fetches single retailer details from `GET v1/salesman/retailer-info`.
  static Future<SalesmanPortfolioItem?> getRetailerInfoDetail({
    required int retailerId,
    int formId = 0,
  }) async {
    if (retailerId <= 0 && formId <= 0) return null;
    final page = await getRetailerInfo(
      page: 1,
      limit: 1,
      retailerId: retailerId > 0 ? retailerId : null,
      formId: formId > 0 ? formId : null,
    );
    for (final item in page.items) {
      if ((retailerId > 0 && item.retailerId == retailerId) ||
          (formId > 0 && item.formId == formId)) {
        return item;
      }
    }
    return page.items.isNotEmpty ? page.items.first : null;
  }

  /// POST v1/salesman/portfolio (`action=remove`)
  static Future<String> removePortfolioItem({
    required int retailerId,
    int formId = 0,
  }) async {
    final id = formId > 0 ? formId : retailerId;
    final res = await _api.post(
      portfolioRoute,
      body: {
        'action': 'remove',
        if (retailerId > 0) 'retailer_id': retailerId,
        if (formId > 0) 'form_id': formId,
        if (id > 0) 'id': id,
      },
    );
    final msg = (res['message'] as String?)?.trim() ?? '';
    return msg.isNotEmpty ? msg : 'Removed from portfolio.';
  }

  /// GET v1/salesman/addresses  (Bearer token added by ApiClient)
  static Future<SalesmanAddressPage> getAddresses({
    int page = 1,
    int limit = 20,
  }) async {
    final res = await _api.get(
      'v1/salesman/addresses',
      query: {'page': page, 'limit': limit},
    );
    final data = res['data'];
    if (data is Map) {
      return SalesmanAddressPage.fromJson(Map<String, dynamic>.from(data));
    }
    throw ApiException('Unexpected server response.');
  }

  /// Fetches EVERY assigned address (loops pages of 100 until done).
  static Future<List<SalesmanAddress>> getAllAddresses() async {
    final all = <SalesmanAddress>[];
    var page = 1;
    while (true) {
      final p = await getAddresses(page: page, limit: 100);
      all.addAll(p.addresses);
      if (!p.hasMore || p.addresses.isEmpty || page >= 50) break;
      page++;
    }
    return all;
  }

  /// POST v1/salesman/retailer-forms. The API assigns salesman/distributor IDs
  /// from the authenticated account; local image paths are uploaded as files.
  static Future<void> submitRetailerForm(Map<String, dynamic> form) async {
    final fields = <String, dynamic>{
      for (final entry in form.entries)
        if (!{
          'salesman_id',
          'salesman_name',
          'license_photo_path',
          'shop_photo_paths',
        }.contains(entry.key))
          entry.key: entry.value is List
              ? jsonEncode(entry.value)
              : entry.value,
    };

    try {
      final licensePhotoPath = form['license_photo_path'];
      if (licensePhotoPath is String && licensePhotoPath.isNotEmpty) {
        fields['license_photo'] = await MultipartFile.fromFile(
          licensePhotoPath,
          filename: licensePhotoPath.split(RegExp(r'[/\\]')).last,
        );
      }

      final shopPhotoPaths = form['shop_photo_paths'];
      if (shopPhotoPaths is List) {
        for (var i = 0; i < shopPhotoPaths.length && i < 5; i++) {
          final path = shopPhotoPaths[i];
          if (path is String && path.isNotEmpty) {
            fields['shop_photo_$i'] = await MultipartFile.fromFile(
              path,
              filename: path.split(RegExp(r'[/\\]')).last,
            );
          }
        }
      }
    } on FileSystemException {
      throw ApiException(
        'A selected retailer photo could not be read. Please choose it again.',
      );
    }

    await _api.post(
      'v1/salesman/retailer-forms',
      formData: FormData.fromMap(fields),
      receiveTimeout: const Duration(minutes: 2),
    );
  }

  /// GET v1/salesman/notifications
  static Future<NotificationsPage> getNotifications({
    int page = 1,
    int limit = 20,
  }) async {
    final res = await _api.get(
      notificationsRoute,
      query: {'page': page, 'limit': limit},
    );
    return RetailerService.parseNotifications(res);
  }

  /// POST v1/salesman/notifications -> mark_read
  static Future<void> markNotificationRead(int id) async {
    try {
      await _api.post(
        notificationsRoute,
        body: {
          'action': 'mark_read',
          'notification_ids': [id],
        },
      );
    } catch (_) {}
  }

  /// POST v1/salesman/notifications -> mark_all_read
  static Future<void> markAllNotificationsRead() async {
    await _api.post(notificationsRoute, body: {'action': 'mark_all_read'});
  }

  /// Loads retailers, products, categories, and payment methods for Place Orders.
  /// Calls `GET v1/salesman/orders/place-order` (with `retailer_id`, `page`,
  /// and `limit` when a retailer is selected); falls back to
  /// `v1/salesman/addresses` and `v1/retailer/products` if omitted.
  static Future<SalesmanPlaceOrderFormData> getPlaceOrderFormData({
    int? retailerId,
    int page = 1,
    int limit = 25,
  }) async {
    var retailers = <SalesmanAddress>[];
    final products = <SalesmanOrderProduct>[];
    final seenProductIds = <int>{};
    var categories = <ProductCategory>[];
    var brands = <String>[];
    var paymentMethods = const ['Credit', 'Cash on Delivery', 'Cash', 'Online'];
    var hasCatalogList = false;

    bool hasMorePages(Map<String, dynamic> map, int currentPage, int pageCount) {
      final pg = map['pagination'] is Map
          ? Map<String, dynamic>.from(map['pagination'] as Map)
          : (map['meta'] is Map
              ? Map<String, dynamic>.from(map['meta'] as Map)
              : map);
      final rawHasNext =
          pg['has_next_page'] ?? pg['has_next'] ?? pg['has_more'];
      if (rawHasNext is bool) return rawHasNext;
      if (rawHasNext is num) return rawHasNext != 0;
      if (rawHasNext is String) {
        final s = rawHasNext.trim().toLowerCase();
        if (s == 'true' || s == '1') return true;
        if (s == 'false' || s == '0') return false;
      }
      final totalPages = int.tryParse('${pg['total_pages'] ?? ''}') ?? 0;
      if (totalPages > 0) return currentPage < totalPages;
      return pageCount >= limit;
    }

    try {
      var currentPage = page < 1 ? 1 : page;
      final hasRetailer = retailerId != null && retailerId > 0;
      while (currentPage <= 20) {
        final res = await _api.get(
          placeOrderRoute,
          query: hasRetailer
              ? {
                  'retailer_id': retailerId,
                  'page': currentPage,
                  'limit': limit,
                }
              : null,
        );
        final rawData = res['data'];
        final map = rawData is Map
            ? Map<String, dynamic>.from(rawData)
            : res;

        if (retailers.isEmpty) {
          final rawRetailers =
              map['retailers'] ?? map['addresses'] ?? map['outlets'];
          if (rawRetailers is List) {
            retailers = rawRetailers
                .whereType<Map>()
                .map((e) =>
                    SalesmanAddress.fromJson(Map<String, dynamic>.from(e)))
                .where((r) => r.retailerId > 0)
                .toList();
          }
        }

        final pageProducts = <SalesmanOrderProduct>[];
        final rawProducts = map['products'] ?? map['items'] ?? map['catalog'];
        if (rawProducts is List) {
          hasCatalogList = true;
          for (final e in rawProducts.whereType<Map>()) {
            final p =
                SalesmanOrderProduct.fromJson(Map<String, dynamic>.from(e));
            if (p.id > 0 && p.name.isNotEmpty) {
              pageProducts.add(p);
              if (seenProductIds.add(p.id)) {
                products.add(p);
              }
            }
          }
        }

        if (categories.isEmpty) {
          final rawCats = map['categories'];
          if (rawCats is List) {
            categories = rawCats
                .whereType<Map>()
                .map(
                    (e) => ProductCategory.fromJson(Map<String, dynamic>.from(e)))
                .where((c) => c.id > 0 && c.name.isNotEmpty)
                .toList();
          }
        }

        if (brands.isEmpty) {
          final rawBrands = map['brands'];
          if (rawBrands is List) {
            brands = rawBrands
                .map((e) => '$e'.trim())
                .where((e) => e.isNotEmpty)
                .toList();
          }
        }

        final rawMethods = map['payment_methods'];
        if (rawMethods is List) {
          final parsed = rawMethods
              .map((e) => '$e'.trim())
              .where((e) => e.isNotEmpty)
              .toList();
          if (parsed.isNotEmpty) paymentMethods = parsed;
        }

        if (!hasRetailer ||
            pageProducts.isEmpty ||
            !hasMorePages(map, currentPage, pageProducts.length)) {
          break;
        }
        currentPage++;
      }
    } on ApiException {
      // Endpoint may only accept POST or may not expose preview data; fall back below.
    }

    // If place-order explicitly returned a product list for a selected retailer
    // (even an empty list when no brands/products are mapped), do not override
    // it with the unfiltered fallback catalog.
    final shouldFallbackCatalog =
        products.isEmpty && !(hasCatalogList && retailerId != null && retailerId > 0);

    if (retailers.isEmpty && shouldFallbackCatalog) {
      final results = await Future.wait<dynamic>([
        getAllAddresses(),
        getOrderCatalog(retailerId: retailerId),
      ]);
      retailers = results[0] as List<SalesmanAddress>;
      final catData = results[1] as ({
        List<SalesmanOrderProduct> products,
        List<ProductCategory> categories,
        List<String> brands,
      });
      products.addAll(catData.products);
      if (categories.isEmpty) categories = catData.categories;
      if (brands.isEmpty) brands = catData.brands;
    } else if (retailers.isEmpty) {
      retailers = await getAllAddresses();
    } else if (shouldFallbackCatalog) {
      final catData = await getOrderCatalog(retailerId: retailerId);
      products.addAll(catData.products);
      if (categories.isEmpty) categories = catData.categories;
      if (brands.isEmpty) brands = catData.brands;
    }

    return SalesmanPlaceOrderFormData(
      retailers: retailers,
      products: products,
      categories: categories,
      brands: brands,
      paymentMethods: paymentMethods,
    );
  }

  /// GET v1/salesman/cart(?retailer_id=...)
  static Future<SalesmanCart> getCart({int? retailerId}) async {
    final res = await _api.get(
      cartRoute,
      query: {
        if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      },
    );
    return SalesmanCart.fromResponse(res);
  }

  /// POST v1/salesman/cart (`action=add`)
  static Future<SalesmanCart> addToCart({
    required int productId,
    int quantity = 1,
    int? retailerId,
  }) async {
    final res = await _api.post(
      cartRoute,
      body: {
        'action': 'add',
        'product_id': productId,
        'quantity': quantity,
        if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      },
    );
    return SalesmanCart.fromResponse(res);
  }

  /// POST v1/salesman/cart (`action=update`)
  static Future<SalesmanCart> updateCartItem({
    required int productId,
    required int quantity,
    int? retailerId,
    int? cartId,
  }) async {
    final res = await _api.post(
      cartRoute,
      body: {
        'action': 'update',
        'product_id': productId,
        'quantity': quantity,
        if (cartId != null && cartId > 0) 'cart_id': cartId,
        if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      },
    );
    return SalesmanCart.fromResponse(res);
  }

  /// POST v1/salesman/cart (`action=remove`)
  static Future<SalesmanCart> removeFromCart({
    int? productId,
    int? cartId,
    int? retailerId,
  }) async {
    final res = await _api.post(
      cartRoute,
      body: {
        'action': 'remove',
        if (productId != null && productId > 0) 'product_id': productId,
        if (cartId != null && cartId > 0) 'cart_id': cartId,
        if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      },
    );
    return SalesmanCart.fromResponse(res);
  }

  /// POST v1/salesman/cart (`action=clear`)
  static Future<SalesmanCart> clearCart({int? retailerId}) async {
    final res = await _api.post(
      cartRoute,
      body: {
        'action': 'clear',
        if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      },
    );
    return SalesmanCart.fromResponse(res);
  }

  /// POST v1/salesman/cart (`action=set_retailer`)
  static Future<SalesmanCart> setCartRetailer(int retailerId) async {
    final res = await _api.post(
      cartRoute,
      body: {
        'action': 'set_retailer',
        'retailer_id': retailerId,
      },
    );
    return SalesmanCart.fromResponse(res);
  }

  /// Loads orderable products, categories, and brands via `GET v1/retailer/products`.
  static Future<
      ({
        List<SalesmanOrderProduct> products,
        List<ProductCategory> categories,
        List<String> brands,
      })> getOrderCatalog({
    int? retailerId,
    String search = '',
    int limit = 100,
  }) async {
    final all = <SalesmanOrderProduct>[];
    var categories = <ProductCategory>[];
    var brands = <String>[];
    var page = 1;
    while (page <= 5) {
      final res = await _api.get(
        productsRoute,
        query: {
          'page': page,
          'limit': limit,
          if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
          if (search.trim().isNotEmpty) 'search': search.trim(),
        },
      );
      final data = res['data'];
      if (data is! Map) break;
      final catalog = ProductsCatalog.fromJson(Map<String, dynamic>.from(data));
      if (categories.isEmpty && catalog.categories.isNotEmpty) {
        categories = catalog.categories;
      }
      if (brands.isEmpty && catalog.brands.isNotEmpty) {
        brands = catalog.brands;
      }
      all.addAll(catalog.products.map(SalesmanOrderProduct.fromProductItem));
      if (!catalog.pagination.hasNextPage || catalog.products.isEmpty) break;
      page++;
    }
    return (products: all, categories: categories, brands: brands);
  }

  /// Loads orderable products via `GET v1/retailer/products` (salesman-allowed).
  static Future<List<SalesmanOrderProduct>> getOrderProducts({
    int? retailerId,
    String search = '',
    int limit = 100,
  }) async {
    final res = await getOrderCatalog(
      retailerId: retailerId,
      search: search,
      limit: limit,
    );
    return res.products;
  }

  /// POST v1/salesman/orders/place-order
  static Future<SalesmanPlaceOrderResult> placeOrder({
    required int retailerId,
    required List<SalesmanOrderLine> items,
    String paymentMethod = 'Credit',
    String orderNotes = '',
    String billAddress = '',
    String billCity = '',
    String billState = '',
    String billPincode = '',
    String billContact = '',
    String shippingName = '',
    String shippingAddress = '',
    String shippingCity = '',
    String shippingState = '',
    String shippingPincode = '',
    String shippingContact = '',
  }) async {
    final body = <String, dynamic>{
      'retailer_id': retailerId,
      'items': items.map((e) => e.toOrderJson()).toList(),
      'payment_method': paymentMethod,
      if (orderNotes.trim().isNotEmpty) ...{
        'order_notes': orderNotes.trim(),
        'notes': orderNotes.trim(),
      },
      if (billAddress.trim().isNotEmpty) 'bill_address': billAddress.trim(),
      if (billCity.trim().isNotEmpty) 'bill_city': billCity.trim(),
      if (billState.trim().isNotEmpty) 'bill_state': billState.trim(),
      if (billPincode.trim().isNotEmpty) 'bill_pincode': billPincode.trim(),
      if (billContact.trim().isNotEmpty)
        'bill_contactnumber': billContact.trim(),
      if (shippingName.trim().isNotEmpty) 'shipping_name': shippingName.trim(),
      if (shippingAddress.trim().isNotEmpty)
        'shipping_address': shippingAddress.trim(),
      if (shippingCity.trim().isNotEmpty) 'shipping_city': shippingCity.trim(),
      if (shippingState.trim().isNotEmpty)
        'shipping_state': shippingState.trim(),
      if (shippingPincode.trim().isNotEmpty)
        'shipping_pincode': shippingPincode.trim(),
      if (shippingContact.trim().isNotEmpty)
        'shipping_contact': shippingContact.trim(),
    };

    final res = await _api.post(placeOrderRoute, body: body);
    return SalesmanPlaceOrderResult.fromResponse(res);
  }

  /// GET v1/salesman/orders (Approved Orders – List API)
  static Future<SalesmanOrdersPage> getApprovedOrders({
    int page = 1,
    int limit = 20,
    String search = '',
    String startDate = '',
    String endDate = '',
  }) async {
    final res = await _api.get(
      ordersRoute,
      query: {
        'page': page,
        'limit': limit,
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (startDate.trim().isNotEmpty) 'start_date': startDate.trim(),
        if (endDate.trim().isNotEmpty) 'end_date': endDate.trim(),
      },
    );
    if (res['data'] != null ||
        res.containsKey('orders') ||
        res.containsKey('approved_orders') ||
        res.containsKey('booked_orders')) {
      return SalesmanOrdersPage.fromResponse(res);
    }
    throw ApiException('Unexpected server response.');
  }

  /// `GET v1/salesman/orders/detail?order_id=<id>`
  /// Loads full details (items, addresses, payment, dispatch, invoice) for one order.
  static Future<SalesmanApprovedOrder?> getOrderDetail(int orderId) async {
    if (orderId <= 0) return null;
    final res = await _api.get(orderDetailRoute, query: {'order_id': orderId});
    final rawData = res['data'];
    final map = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : Map<String, dynamic>.from(res);

    final nestedOrder = map['order'];
    if (nestedOrder is Map) {
      final merged = <String, dynamic>{
        ...map,
        ...Map<String, dynamic>.from(nestedOrder),
      };
      return SalesmanApprovedOrder.fromJson(merged);
    }

    final nestedDetails = map['order_details'];
    if (nestedDetails is Map) {
      final detailsMap = Map<String, dynamic>.from(nestedDetails);
      final merged = <String, dynamic>{
        ...map,
        ...detailsMap,
        if (detailsMap['order'] is Map)
          ...Map<String, dynamic>.from(detailsMap['order'] as Map),
      };
      return SalesmanApprovedOrder.fromJson(merged);
    }

    if (map.containsKey('order_id') ||
        map.containsKey('id') ||
        map.containsKey('order_number') ||
        map.containsKey('invoice_number')) {
      return SalesmanApprovedOrder.fromJson(map);
    }

    final parsed = SalesmanOrdersPage.fromResponse(res);
    for (final o in parsed.orders) {
      if (o.orderId == orderId) return o;
    }
    return parsed.orders.isNotEmpty ? parsed.orders.first : null;
  }

  /// GET v1/salesman/collections
  /// Loads salesman collections / pending dues list with summary & pagination.
  static Future<SalesmanCollectionsPage> getCollections({
    int page = 1,
    int limit = 20,
    String search = '',
    String status = '',
    String startDate = '',
    String endDate = '',
  }) async {
    final res = await _api.get(
      collectionsRoute,
      query: {
        'page': page,
        'limit': limit,
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (status.trim().isNotEmpty && status.trim().toLowerCase() != 'all')
          'status': status.trim(),
        if (startDate.trim().isNotEmpty) 'start_date': startDate.trim(),
        if (endDate.trim().isNotEmpty) 'end_date': endDate.trim(),
      },
    );
    if (res['data'] != null ||
        res.containsKey('collections') ||
        res.containsKey('pending_payments') ||
        res.containsKey('invoices') ||
        res.containsKey('orders')) {
      return SalesmanCollectionsPage.fromResponse(res);
    }
    throw ApiException('Unexpected server response.');
  }

  /// `GET v1/salesman/collections/detail?order_id=<id>`
  /// Loads collection & payment details for one order (with graceful fallback to
  /// `v1/salesman/orders/detail` if the collection detail route returns 404).
  static Future<SalesmanCollectionItem?> getCollectionDetail({
    required int orderId,
    int invoiceId = 0,
  }) async {
    if (orderId <= 0 && invoiceId <= 0) return null;
    try {
      final res = await _api.get(
        collectionDetailRoute,
        query: {
          if (orderId > 0) 'order_id': orderId,
          if (orderId <= 0 && invoiceId > 0) 'invoice_id': invoiceId,
        },
      );
      final rawData = res['data'];
      if (rawData is List && rawData.isNotEmpty && rawData.first is Map) {
        return SalesmanCollectionItem.fromJson(
          Map<String, dynamic>.from(rawData.first as Map),
        );
      }
      final map = rawData is Map
          ? Map<String, dynamic>.from(rawData)
          : Map<String, dynamic>.from(res);

      if (map.containsKey('collection') ||
          map.containsKey('detail') ||
          map.containsKey('order') ||
          map.containsKey('order_details') ||
          map.containsKey('order_id') ||
          map.containsKey('invoice_id') ||
          map.containsKey('id') ||
          map.containsKey('invoice_number') ||
          map.containsKey('order_number')) {
        return SalesmanCollectionItem.fromJson(map);
      }

      final parsed = SalesmanCollectionsPage.fromResponse(res);
      for (final item in parsed.items) {
        if ((orderId > 0 && item.orderId == orderId) ||
            (invoiceId > 0 && item.invoiceId == invoiceId)) {
          return item;
        }
      }
      return parsed.items.isNotEmpty ? parsed.items.first : null;
    } on ApiException catch (e) {
      if (e.statusCode == 404 && orderId > 0) {
        final fallback = await getOrderDetail(orderId);
        return fallback != null
            ? SalesmanCollectionItem.fromApprovedOrder(fallback)
            : null;
      }
      rethrow;
    }
  }

  /// GET v1/salesman/dispatch-history. [tab]: orders | schemes.
  static Future<DispatchPage> getDispatchHistory({
    String tab = 'orders',
    String search = '',
    int page = 1,
    int limit = 15,
  }) async {
    final query = <String, dynamic>{'tab': tab, 'page': page, 'limit': limit};
    if (search.trim().isNotEmpty) query['search'] = search.trim();
    final res = await _api.get(dispatchHistoryRoute, query: query);
    return DispatchPage.fromJson(_dataMap(res));
  }

  /// GET v1/salesman/invoices. [status]: all | paid | pending | ...
  /// [date]: all | today | week | month.
  static Future<InvoicesPage> getInvoices({
    String search = '',
    String status = 'all',
    String date = 'all',
    int page = 1,
    int limit = 15,
  }) async {
    final query = <String, dynamic>{'page': page, 'limit': limit};
    if (search.trim().isNotEmpty) query['search'] = search.trim();
    if (status.isNotEmpty && status != 'all') query['status'] = status;
    if (date.isNotEmpty && date != 'all') query['date'] = date;
    final res = await _api.get(invoicesRoute, query: query);
    return InvoicesPage.fromJson(_dataMap(res));
  }

  /// GET v1/salesman/support-tickets (salesman ticket history, newest first).
  static Future<SupportTicketsResult> getSupportTickets() async {
    final res = await _api.get(supportTicketsRoute);
    return SupportTicketsResult.fromJson(_dataMap(res));
  }

  /// POST v1/salesman/support-tickets action=submit_ticket.
  static Future<SupportSubmitResult> submitSupportTicket({
    required String ticketType,
    required String subject,
    required String description,
    String orderId = '',
    String? attachmentBase64,
  }) async {
    final body = <String, dynamic>{
      'action': 'submit_ticket',
      'ticket_type': ticketType,
      'subject': subject,
      'description': description,
    };
    if (orderId.isNotEmpty) body['order_id'] = orderId;
    if (attachmentBase64 != null && attachmentBase64.isNotEmpty) {
      body['attachment_base64'] = attachmentBase64;
    }
    final res = await _api.post(supportTicketsRoute, body: body);
    return SupportSubmitResult.fromJson(_dataMap(res));
  }

  /// POST v1/salesman/support-tickets action=rate_ticket.
  /// [rating]: satisfied | unsatisfied.
  static Future<void> rateSupportTicket({
    required int ticketId,
    required String rating,
  }) async {
    await _api.post(supportTicketsRoute, body: {
      'action': 'rate_ticket',
      'ticket_id': ticketId,
      'rating': rating,
    });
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
        if (e.statusCode == 404 || e.statusCode == 501 || e.statusCode == 403) {
          continue;
        }
        rethrow;
      }
    }
    throw lastErr ?? ApiException('Service unavailable.');
  }

  static Future<Map<String, dynamic>> _postFirst(
    List<String> routes, {
    Map<String, dynamic>? body,
  }) async {
    ApiException? lastErr;
    for (final route in routes) {
      try {
        return await _api.post(route, body: body);
      } on ApiException catch (e) {
        lastErr = e;
        if (e.statusCode == 404 || e.statusCode == 501 || e.statusCode == 403) {
          continue;
        }
        rethrow;
      }
    }
    throw lastErr ?? ApiException('Service unavailable.');
  }

  /// GET v1/team-leader/assign-tasks (fallbacks: task-history, salesman/tasks).
  static Future<List<DsrAssignedTask>> getAssignedTasks({
    int? salesmanId,
    int page = 1,
    int limit = 50,
  }) async {
    final res = await _getFirst(
      const [
        assignTasksRoute,
        taskHistoryRoute,
        'v1/sales-team-leader/tasks',
        'v1/salesman/tasks',
      ],
      query: {
        'page': page,
        'limit': limit,
        if (salesmanId != null && salesmanId > 0) 'salesman_id': salesmanId,
      },
    );
    final rawData = res['data'];
    final map = _dataMap(res);
    final rawList = rawData is List
        ? rawData
        : (map['tasks'] ??
            map['task_history'] ??
            map['history'] ??
            map['items'] ??
            map['list'] ??
            map['rows'] ??
            map['records'] ??
            const []);
    if (rawList is! List) return const [];
    return rawList
        .whereType<Map>()
        .map((e) => DsrAssignedTask.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Assign a weekly beat route with multiple shops per day
  /// (`POST v1/team-leader/assign-tasks`).
  static Future<String> assignWeeklyRoute({
    int? salesmanId,
    required String weekSelection,
    required List<WeeklyBeatDayInput> days,
    Map<int, String> shopNames = const {},
  }) async {
    final body = buildWeeklyRoutePayload(
      salesmanId: salesmanId,
      weekSelection: weekSelection,
      days: days,
      shopNames: shopNames,
    );
    final res = await _api.post(assignTasksRoute, body: body);
    final msg = (res['message'] as String?)?.trim() ?? '';
    return msg.isNotEmpty ? msg : 'Weekly route assigned successfully.';
  }

  /// POST v1/team-leader/assign-tasks.
  static Future<String> assignTask({
    int? salesmanId,
    int? retailerId,
    required String title,
    required String priority,
    required String dueDate,
    String notes = '',
  }) async {
    final cleanDate = dueDate.trim();
    final parsedDate = DateTime.tryParse(cleanDate) ?? DateTime.now();
    final weekSelection = formatIsoWeekSelection(cleanDate);
    if (retailerId != null && retailerId > 0) {
      return assignWeeklyRoute(
        salesmanId: salesmanId,
        weekSelection: weekSelection,
        days: [
          WeeklyBeatDayInput(
            dayNumber: parsedDate.weekday,
            dayName: WeeklyBeatDayInput.weekDays[parsedDate.weekday - 1].$2,
            retailerIds: [retailerId],
            priority: priority,
            notes: notes.trim().isNotEmpty ? notes.trim() : title.trim(),
          ),
        ],
        shopNames: {retailerId: title.trim()},
      );
    }
    final cleanTitle = title.trim();
    final cleanPriority = priority.trim().toLowerCase();
    final cleanNotes = notes.trim();
    final baseBody = <String, dynamic>{
      if (salesmanId != null && salesmanId > 0) 'salesman_id': salesmanId,
      'week_selection': weekSelection,
      'title': cleanTitle,
      'task_title': cleanTitle,
      'priority': cleanPriority,
      'due_date': cleanDate,
      'task_date': cleanDate,
      'visit_date': cleanDate,
      if (cleanNotes.isNotEmpty) ...{
        'notes': cleanNotes,
        'description': cleanNotes,
      },
    };
    Map<String, dynamic> res;
    try {
      res = await _api.post(
        assignTasksRoute,
        body: {'action': 'assign_weekly_route', ...baseBody},
      );
    } on ApiException catch (e) {
      if (e.statusCode != 404 && e.statusCode != 501 && e.statusCode != 403) {
        rethrow;
      }
      res = await _postFirst(
        const [
          'v1/sales-team-leader/tasks',
          'v1/salesman/tasks',
        ],
        body: {'action': 'create', ...baseBody},
      );
    }
    final msg = (res['message'] as String?)?.trim() ?? '';
    return msg.isNotEmpty ? msg : 'Task assigned successfully.';
  }

  /// POST v1/team-leader/tasks/status (`pending | in_progress | completed`).
  static Future<String> updateTaskStatus({
    required int taskId,
    required String status,
  }) async {
    final cleanStatus = status.trim().toLowerCase();
    Map<String, dynamic> res;
    try {
      res = await _postFirst(
        const [
          updateTaskStatusRoute,
          assignTasksRoute,
        ],
        body: {
          'action': 'update_task_status',
          'task_id': taskId,
          'status': cleanStatus,
        },
      );
    } on ApiException catch (e) {
      if (e.statusCode != 404 && e.statusCode != 501 && e.statusCode != 403) {
        rethrow;
      }
      res = await _postFirst(
        const [
          'v1/sales-team-leader/tasks',
          'v1/salesman/tasks',
        ],
        body: {
          'action': 'update_status',
          'task_id': taskId,
          'status': cleanStatus,
        },
      );
    }
    final msg = (res['message'] as String?)?.trim() ?? '';
    return msg.isNotEmpty ? msg : 'Task status updated.';
  }
}
