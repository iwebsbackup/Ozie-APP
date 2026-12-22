/// Models for the Manufacturer Panel (`ManufacturerShell`, `ManufacturerHomeTab`,
/// and `ManufacturerService`).
library;

import '../../core/config.dart';

int _mfgInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? ''}'.trim()) ?? 0;
}

double _mfgDouble(dynamic v) {
  if (v is double) return v;
  if (v is num) return v.toDouble();
  final clean = '${v ?? ''}'.replaceAll(',', '').trim();
  return double.tryParse(clean) ?? 0;
}

String _mfgStr(dynamic v) => v == null ? '' : v.toString().trim();

String? _mfgUrl(dynamic v) {
  final raw = _mfgStr(v);
  if (raw.isEmpty || raw.toLowerCase() == 'null') return null;
  if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
  final origin = Uri.parse(AppConfig.baseUrl).origin;
  if (raw.startsWith('/')) return '$origin$raw';
  return '$origin/$raw';
}

Map<String, dynamic> _mfgMap(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

dynamic _mfgFirst(Map<String, dynamic> m, List<String> keys) {
  for (final k in keys) {
    if (m.containsKey(k) && m[k] != null) return m[k];
  }
  return null;
}

/// Top-level business overview KPIs shown in Business Overview (2x3 grid).
class ManufacturerBusinessOverview {
  final int totalOrders;
  final double totalOrderValue;
  final int todaysOrders;
  final double todaysOrderValue;
  final int readyForDispatch;
  final int dispatchedOrders;
  final int receivedOrders;
  final int manufacturerStockUnits;
  final double manufacturerStockValue;

  const ManufacturerBusinessOverview({
    this.totalOrders = 0,
    this.totalOrderValue = 0,
    this.todaysOrders = 0,
    this.todaysOrderValue = 0,
    this.readyForDispatch = 0,
    this.dispatchedOrders = 0,
    this.receivedOrders = 0,
    this.manufacturerStockUnits = 0,
    this.manufacturerStockValue = 0,
  });

  factory ManufacturerBusinessOverview.fromJson(Map<String, dynamic> j) =>
      ManufacturerBusinessOverview(
        totalOrders: _mfgInt(_mfgFirst(j, ['total_orders', 'orders_count'])),
        totalOrderValue: _mfgDouble(
          _mfgFirst(j, ['total_order_value', 'order_value', 'total_sales']),
        ),
        todaysOrders: _mfgInt(
          _mfgFirst(j, ['todays_orders', 'today_orders', 'orders_today']),
        ),
        todaysOrderValue: _mfgDouble(
          _mfgFirst(
            j,
            ['todays_order_value', 'today_order_value', 'today_sales'],
          ),
        ),
        readyForDispatch: _mfgInt(
          _mfgFirst(
            j,
            ['ready_for_dispatch', 'ready_to_dispatch', 'approved_paid_orders'],
          ),
        ),
        dispatchedOrders: _mfgInt(
          _mfgFirst(j, ['dispatched_orders', 'dispatched_count']),
        ),
        receivedOrders: _mfgInt(
          _mfgFirst(j, ['received_orders', 'received_count']),
        ),
        manufacturerStockUnits: _mfgInt(
          _mfgFirst(
            j,
            [
              'manufacturer_stock',
              'manufacturer_stock_units',
              'manufacturer_stock_qty',
              'total_stock_units',
              'inventory_units',
              'stock_units',
              'total_stock',
              'stock_qty',
              'stock_count',
              'total_units',
            ],
          ),
        ),
        manufacturerStockValue: _mfgDouble(
          _mfgFirst(
            j,
            ['manufacturer_stock_value', 'stock_value', 'total_stock_value'],
          ),
        ),
      );
}

/// Counts shown in Mapped Network (2x2 grid).
class ManufacturerMappedNetwork {
  final int mappedRetailers;
  final int mappedDistributors;
  final int mappedSalesmen;
  final int? totalMappedUsersOverride;

  const ManufacturerMappedNetwork({
    this.mappedRetailers = 0,
    this.mappedDistributors = 0,
    this.mappedSalesmen = 0,
    this.totalMappedUsersOverride,
  });

  int get totalMappedUsers =>
      totalMappedUsersOverride ??
      (mappedRetailers + mappedDistributors + mappedSalesmen);

  factory ManufacturerMappedNetwork.fromJson(Map<String, dynamic> j) {
    final totalRaw = _mfgFirst(
      j,
      ['total_mapped_users', 'total_users', 'mapped_users', 'mapped_users_count'],
    );
    return ManufacturerMappedNetwork(
      mappedRetailers: _mfgInt(
        _mfgFirst(
          j,
          ['mapped_retailers', 'retailers_count', 'retailer_count', 'retailers'],
        ),
      ),
      mappedDistributors: _mfgInt(
        _mfgFirst(
          j,
          [
            'mapped_distributors',
            'distributors_count',
            'distributor_count',
            'distributors',
          ],
        ),
      ),
      mappedSalesmen: _mfgInt(
        _mfgFirst(
          j,
          ['mapped_salesmen', 'salesmen_count', 'salesman_count', 'salesmen'],
        ),
      ),
      totalMappedUsersOverride: totalRaw != null ? _mfgInt(totalRaw) : null,
    );
  }
}

/// Brand inventory summary card shown in Your Brands & Inventory.
class ManufacturerBrandSummary {
  final String name;
  final double inventoryValue;
  final int productCount;
  final int stockUnits;
  final String colorHex;
  final int distributorStockUnits;
  final double distributorStockValue;
  final List<ManufacturerBrandCampaign> activeCampaigns;

  const ManufacturerBrandSummary({
    required this.name,
    this.inventoryValue = 0,
    this.productCount = 0,
    this.stockUnits = 0,
    this.colorHex = '',
    this.distributorStockUnits = 0,
    this.distributorStockValue = 0,
    this.activeCampaigns = const [],
  });

  factory ManufacturerBrandSummary.fromJson(Map<String, dynamic> j) {
    final mfgStock = _mfgMap(j['manufacturer_stock']);
    final distStock = _mfgMap(j['distributor_stock']);
    final rawCampaigns = j['active_campaigns'] ?? j['campaigns'];
    return ManufacturerBrandSummary(
      name: _mfgStr(_mfgFirst(j, ['name', 'brand', 'brand_name'])),
      inventoryValue: _mfgDouble(
        _mfgFirst(
              j,
              ['total_inventory_value', 'inventory_value', 'stock_value', 'value'],
            ) ??
            mfgStock['value'],
      ),
      productCount: _mfgInt(_mfgFirst(j, ['product_count', 'products_count'])),
      stockUnits: _mfgInt(
        _mfgFirst(j, ['stock_units', 'stock', 'total_stock']) ??
            mfgStock['units'],
      ),
      colorHex: _mfgStr(j['color']),
      distributorStockUnits: _mfgInt(
        _mfgFirst(j, ['distributor_stock_units']) ?? distStock['units'],
      ),
      distributorStockValue: _mfgDouble(
        _mfgFirst(j, ['distributor_stock_value']) ?? distStock['value'],
      ),
      activeCampaigns: rawCampaigns is List
          ? rawCampaigns
              .whereType<Map>()
              .map(
                (campaign) => ManufacturerBrandCampaign.fromJson(
                  Map<String, dynamic>.from(campaign),
                ),
              )
              .where(
                (campaign) =>
                    campaign.status.isEmpty ||
                    campaign.status.toLowerCase() == 'active',
              )
              .toList()
          : const [],
    );
  }
}

class ManufacturerBrandCampaign {
  final String name;
  final String status;
  final String date;
  final double amount;

  const ManufacturerBrandCampaign({
    required this.name,
    this.status = '',
    this.date = '',
    this.amount = 0,
  });

  factory ManufacturerBrandCampaign.fromJson(Map<String, dynamic> json) =>
      ManufacturerBrandCampaign(
        name: _mfgStr(
          _mfgFirst(json, ['campaign_name', 'name', 'title']),
        ),
        status: _mfgStr(json['status']),
        date: _mfgStr(
          _mfgFirst(json, ['start_date', 'created_at', 'date']),
        ),
        amount: _mfgDouble(
          _mfgFirst(json, ['total_cost', 'amount', 'budget']),
        ),
      );
}

/// Distributor or dispatch order row inside Recent Orders, Orders Register, and Dispatch Queue.
class ManufacturerDistributorOrder {
  final int orderId;
  final String invoiceNumber;
  final String orderNumber;
  final String displayNumber;
  final double amount;
  final double paidAmount;
  final double dueAmount;
  final double totalCases;
  final int itemsCount;
  final String createdAt;
  final String orderStatus;
  final String paymentStatus;
  final String distributorName;
  final String city;
  final String invoiceUrl;
  final bool canDispatch;

  const ManufacturerDistributorOrder({
    this.orderId = 0,
    this.invoiceNumber = '',
    this.orderNumber = '',
    this.displayNumber = '',
    this.amount = 0,
    this.paidAmount = 0,
    this.dueAmount = 0,
    this.totalCases = 0,
    this.itemsCount = 0,
    this.createdAt = '',
    this.orderStatus = '',
    this.paymentStatus = '',
    this.distributorName = '',
    this.city = '',
    this.invoiceUrl = '',
    this.canDispatch = false,
  });

  String get displayCode {
    if (displayNumber.isNotEmpty) {
      return displayNumber.startsWith('#') ? displayNumber : '#$displayNumber';
    }
    if (invoiceNumber.isNotEmpty) {
      return invoiceNumber.startsWith('#') ? invoiceNumber : '#$invoiceNumber';
    }
    if (orderNumber.isNotEmpty) {
      return orderNumber.startsWith('#') ? orderNumber : '#$orderNumber';
    }
    return orderId > 0 ? '#ORD-$orderId' : '#ORDER';
  }

  factory ManufacturerDistributorOrder.fromJson(Map<String, dynamic> j) {
    var canDispatch = false;
    final rawActions = j['actions'];
    if (rawActions is List) {
      for (final a in rawActions.whereType<Map>()) {
        if ('${a['key'] ?? ''}'.trim() == 'dispatch' &&
            a['enabled'] == true) {
          canDispatch = true;
          break;
        }
      }
    }
    return ManufacturerDistributorOrder(
      orderId: _mfgInt(_mfgFirst(j, ['order_id', 'id'])),
      invoiceNumber: _mfgStr(
        _mfgFirst(j, ['invoice_number_display', 'invoice_number', 'invoice_no']),
      ),
      orderNumber: _mfgStr(_mfgFirst(j, ['order_number', 'order_no'])),
      displayNumber: _mfgStr(_mfgFirst(j, ['display_number'])),
      amount: _mfgDouble(
        _mfgFirst(j, ['amount', 'total_amount', 'grand_total', 'total']),
      ),
      paidAmount: _mfgDouble(j['paid_amount']),
      dueAmount: _mfgDouble(j['due_amount']),
      totalCases: _mfgDouble(_mfgFirst(j, ['total_cases', 'cases'])),
      itemsCount: _mfgInt(_mfgFirst(j, ['items_count', 'item_count'])),
      createdAt: _mfgStr(
        _mfgFirst(
          j,
          [
            'order_date_display',
            'formatted_date',
            'created_at',
            'order_date',
            'date',
          ],
        ),
      ),
      orderStatus: _mfgStr(
        _mfgFirst(j, ['order_status', 'dispatch_status', 'status']),
      ),
      paymentStatus: _mfgStr(_mfgFirst(j, ['payment_status'])),
      distributorName: _mfgStr(
        _mfgFirst(
          j,
          [
            'party_name',
            'distributor_name',
            'customer_name',
            'shop_name',
            'buyer_name',
          ],
        ),
      ),
      city: _mfgStr(j['city']),
      invoiceUrl: _mfgUrl(
            _mfgFirst(j, [
              'invoice_url',
              'invoice_view_url',
              'view_invoice_url',
              'invoice_pdf_url',
              'pdf_url',
            ]),
          ) ??
          '',
      canDispatch: canDispatch,
    );
  }
}

/// Line item returned by `GET v1/manufacturer/orders?order_id=...`.
class ManufacturerOrderLineItem {
  final int id;
  final int productId;
  final String productName;
  final String productCode;
  final int quantity;
  final double unitPrice;
  final double lineTotal;

  const ManufacturerOrderLineItem({
    this.id = 0,
    this.productId = 0,
    required this.productName,
    this.productCode = '',
    this.quantity = 0,
    this.unitPrice = 0,
    this.lineTotal = 0,
  });

  factory ManufacturerOrderLineItem.fromJson(Map<String, dynamic> j) =>
      ManufacturerOrderLineItem(
        id: _mfgInt(j['id']),
        productId: _mfgInt(j['product_id']),
        productName: _mfgStr(_mfgFirst(j, ['product_name', 'name'])),
        productCode: _mfgStr(_mfgFirst(j, ['product_code', 'sku'])),
        quantity: _mfgInt(_mfgFirst(j, ['display_quantity', 'quantity', 'qty'])),
        unitPrice: _mfgDouble(
          _mfgFirst(j, ['display_unit_price', 'unit_price', 'price']),
        ),
        lineTotal: _mfgDouble(
          _mfgFirst(j, ['display_line_total', 'subtotal', 'line_total']),
        ),
      );
}

/// Order detail response from `v1/manufacturer/orders?order_id=...` or
/// `v1/manufacturer/dispatch-orders?tab=...&order_id=...`.
class ManufacturerOrderDetailData {
  final ManufacturerDistributorOrder order;
  final List<ManufacturerOrderLineItem> items;

  const ManufacturerOrderDetailData({
    required this.order,
    this.items = const [],
  });

  factory ManufacturerOrderDetailData.fromResponse(Map<String, dynamic> res) {
    final rawData = res['data'];
    final map = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : Map<String, dynamic>.from(res);
    final orderMap = _mfgMap(_mfgFirst(map, ['order', 'record', 'detail']));
    final order = ManufacturerDistributorOrder.fromJson(
      orderMap.isNotEmpty ? orderMap : map,
    );
    final rawItems = _mfgFirst(map, ['items', 'order_items', 'products']);
    final items = rawItems is List
        ? rawItems
            .whereType<Map>()
            .map((e) => ManufacturerOrderLineItem.fromJson(
                  Map<String, dynamic>.from(e),
                ))
            .toList()
        : const <ManufacturerOrderLineItem>[];
    return ManufacturerOrderDetailData(order: order, items: items);
  }
}

/// Paginated response for `GET v1/manufacturer/orders`.
class ManufacturerOrdersPage {
  final int totalInvoices;
  final double totalCases;
  final int paidInvoices;
  final double realizedValue;
  final double invoiceValue;
  final List<ManufacturerDistributorOrder> orders;
  final Map<String, int> filterCounts;
  final int page;
  final int total;
  final bool hasMore;

  const ManufacturerOrdersPage({
    this.totalInvoices = 0,
    this.totalCases = 0,
    this.paidInvoices = 0,
    this.realizedValue = 0,
    this.invoiceValue = 0,
    this.orders = const [],
    this.filterCounts = const {},
    this.page = 1,
    this.total = 0,
    this.hasMore = false,
  });

  factory ManufacturerOrdersPage.fromResponse(Map<String, dynamic> res) {
    final rawData = res['data'];
    final map = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : Map<String, dynamic>.from(res);
    final summary = _mfgMap(map['summary']);
    final table = _mfgMap(map['table']);
    final rawRows = table['rows'] ?? map['orders'] ?? map['items'];
    final orders = rawRows is List
        ? rawRows
            .whereType<Map>()
            .map((e) => ManufacturerDistributorOrder.fromJson(
                  Map<String, dynamic>.from(e),
                ))
            .toList()
        : const <ManufacturerDistributorOrder>[];
    final filterCounts = <String, int>{};
    final rawFilters = map['filters'];
    if (rawFilters is List) {
      for (final f in rawFilters.whereType<Map>()) {
        final key = _mfgStr(f['key']).toLowerCase();
        if (key.isNotEmpty) filterCounts[key] = _mfgInt(f['count']);
      }
    }
    final pg = _mfgMap(map['pagination']);
    final page = _mfgInt(pg['page']);
    final total = _mfgInt(_mfgFirst(pg, ['total', 'total_items']));
    return ManufacturerOrdersPage(
      totalInvoices: _mfgInt(summary['total_invoices']),
      totalCases: _mfgDouble(summary['total_cases']),
      paidInvoices: _mfgInt(summary['paid_invoices']),
      realizedValue: _mfgDouble(summary['realized_value']),
      invoiceValue: _mfgDouble(summary['invoice_value']),
      orders: orders,
      filterCounts: filterCounts,
      page: page > 0 ? page : 1,
      total: total > 0 ? total : orders.length,
      hasMore: pg['has_more'] == true,
    );
  }
}

/// Tab metadata inside `GET v1/manufacturer/dispatch-orders`.
class ManufacturerDispatchTabInfo {
  final String key;
  final String title;
  final int count;

  const ManufacturerDispatchTabInfo({
    required this.key,
    required this.title,
    this.count = 0,
  });
}

/// Paginated response for `GET v1/manufacturer/dispatch-orders`.
class ManufacturerDispatchPage {
  final String selectedTab;
  final List<ManufacturerDispatchTabInfo> tabs;
  final int openOrders;
  final double totalCases;
  final double orderValue;
  final int paidOrders;
  final List<ManufacturerDistributorOrder> orders;
  final int page;
  final int total;
  final bool hasMore;

  const ManufacturerDispatchPage({
    this.selectedTab = 'distributor',
    this.tabs = const [],
    this.openOrders = 0,
    this.totalCases = 0,
    this.orderValue = 0,
    this.paidOrders = 0,
    this.orders = const [],
    this.page = 1,
    this.total = 0,
    this.hasMore = false,
  });

  factory ManufacturerDispatchPage.fromResponse(Map<String, dynamic> res) {
    final rawData = res['data'];
    final map = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : Map<String, dynamic>.from(res);
    final summary = _mfgMap(map['summary']);
    final table = _mfgMap(map['table']);
    final rawRows = table['rows'] ?? map['orders'] ?? map['items'];
    final orders = rawRows is List
        ? rawRows
            .whereType<Map>()
            .map((e) => ManufacturerDistributorOrder.fromJson(
                  Map<String, dynamic>.from(e),
                ))
            .toList()
        : const <ManufacturerDistributorOrder>[];
    final tabs = <ManufacturerDispatchTabInfo>[];
    final rawTabs = map['tabs'];
    if (rawTabs is List) {
      for (final t in rawTabs.whereType<Map>()) {
        final key = _mfgStr(t['key']);
        final title = _mfgStr(t['title']);
        if (key.isNotEmpty) {
          tabs.add(
            ManufacturerDispatchTabInfo(
              key: key,
              title: title.isNotEmpty ? title : key,
              count: _mfgInt(t['count']),
            ),
          );
        }
      }
    }
    final pg = _mfgMap(map['pagination']);
    final page = _mfgInt(pg['page']);
    final total = _mfgInt(_mfgFirst(pg, ['total', 'total_items']));
    return ManufacturerDispatchPage(
      selectedTab: _mfgStr(map['selected_tab']).isNotEmpty
          ? _mfgStr(map['selected_tab'])
          : 'distributor',
      tabs: tabs,
      openOrders: _mfgInt(summary['open_orders']),
      totalCases: _mfgDouble(summary['total_cases']),
      orderValue: _mfgDouble(summary['order_value']),
      paidOrders: _mfgInt(summary['paid_orders']),
      orders: orders,
      page: page > 0 ? page : 1,
      total: total > 0 ? total : orders.length,
      hasMore: pg['has_more'] == true,
    );
  }
}

/// Product row from `GET v1/manufacturer/inventory` (or `v1/manage/products`).
class ManufacturerInventoryItem {
  final int id;
  final String sku;
  final String name;
  final String brand;
  final int categoryId;
  final String categoryName;
  final String availabilityStatus;
  final int stock;
  final double price;
  final double billingCase;
  final double mrpCase;
  final double mrpBottle;
  final int units;
  final String packingType;
  final String unitSize;
  final String photo;
  final String photoUrl;
  final String details;
  final int manufacturerId;
  final String manufacturerCode;
  final String manufacturerName;
  final double billingBottle;
  final String metaRetailerId;
  final bool isLowStock;
  final String updatedAt;

  const ManufacturerInventoryItem({
    required this.id,
    this.sku = '',
    required this.name,
    this.brand = '',
    this.categoryId = 0,
    this.categoryName = '',
    this.availabilityStatus = 'Available',
    this.stock = 0,
    this.price = 0,
    this.billingCase = 0,
    this.mrpCase = 0,
    this.mrpBottle = 0,
    this.units = 0,
    this.packingType = '',
    this.unitSize = '',
    this.photo = '',
    this.photoUrl = '',
    this.details = '',
    this.manufacturerId = 0,
    this.manufacturerCode = '',
    this.manufacturerName = '',
    this.billingBottle = 0,
    this.metaRetailerId = '',
    this.isLowStock = false,
    this.updatedAt = '',
  });

  double get unitValue => billingCase > 0 ? billingCase : price;

  double get stockValue => stock * unitValue;

  bool get isHidden => availabilityStatus.trim().toLowerCase() == 'hidden';

  bool get isAvailable =>
      availabilityStatus.trim().toLowerCase() == 'available';

  String get packSummary {
    final parts = <String>[
      if (units > 0) '$units units/case',
      if (unitSize.isNotEmpty) unitSize,
      if (packingType.isNotEmpty) packingType,
    ];
    return parts.join(' • ');
  }

  static String _mfgMediaString(dynamic v) {
    if (v == null) return '';
    if (v is String) {
      final s = v.trim();
      if (s.isEmpty) return '';
      final lower = s.toLowerCase();
      if (lower == 'null' || lower == 'none' || lower == 'n/a' || lower == '-') {
        return '';
      }
      return s;
    }
    if (v is Map) {
      for (final k in const [
        'url',
        'src',
        'photo_url',
        'image_url',
        'thumbnail_url',
        'product_image_url',
        'path',
        'photo',
        'image',
        'thumbnail',
        'file',
        'link',
        'href',
      ]) {
        if (v.containsKey(k)) {
          final found = _mfgMediaString(v[k]);
          if (found.isNotEmpty) return found;
        }
      }
      return '';
    }
    if (v is List) {
      for (final item in v) {
        final found = _mfgMediaString(item);
        if (found.isNotEmpty) return found;
      }
      return '';
    }
    return '';
  }

  static String _pickMedia(Map<String, dynamic> j, List<String> keys) {
    for (final k in keys) {
      if (j.containsKey(k)) {
        final found = _mfgMediaString(j[k]);
        if (found.isNotEmpty) return found;
      }
    }
    return '';
  }

  static String _encodePathSegments(String path) {
    final segments = path.split('/').where((s) => s.isNotEmpty);
    return segments.map((seg) {
      try {
        return Uri.encodeComponent(Uri.decodeComponent(seg));
      } catch (_) {
        return Uri.encodeComponent(seg);
      }
    }).join('/');
  }

  static String _normalizeSinglePhotoUrl(String raw) {
    var s = raw.replaceAll('\\', '/').trim();
    if (s.isEmpty) return '';
    final lower = s.toLowerCase();
    if (lower == 'null' || lower == 'none' || lower == 'n/a' || lower == '-') {
      return '';
    }
    if (s.startsWith('//')) {
      s = 'https:$s';
    } else if (lower.startsWith('www.')) {
      s = 'https://$s';
    }

    if (s.toLowerCase().startsWith('http://') ||
        s.toLowerCase().startsWith('https://')) {
      final uri = Uri.tryParse(s);
      if (uri != null && uri.hasAuthority) {
        final isDemoHost = uri.host.toLowerCase() == 'demo.orderezee.com';
        final scheme = (isDemoHost && uri.scheme.toLowerCase() == 'http')
            ? 'https'
            : uri.scheme;
        final normalized = uri.normalizePath();
        final decodedSegments = normalized.pathSegments
            .where((seg) => seg.isNotEmpty)
            .toList();
        return normalized
            .replace(
              scheme: scheme,
              pathSegments:
                  decodedSegments.isEmpty ? normalized.pathSegments : decodedSegments,
            )
            .toString();
      }
      return s;
    }

    while (s.startsWith('./')) {
      s = s.substring(2);
    }
    while (s.startsWith('../')) {
      s = s.substring(3);
    }
    if (s.startsWith('/')) {
      final rel = s.replaceFirst(RegExp(r'^/+'), '');
      if (rel.isEmpty) return '';
      final relLower = rel.toLowerCase();
      if (relLower.startsWith('upload/')) {
        final fixed = 'uploads/${rel.substring('upload/'.length)}';
        return 'https://demo.orderezee.com/${_encodePathSegments(fixed)}';
      }
      return 'https://demo.orderezee.com/${_encodePathSegments(rel)}';
    }
    final relLower = s.toLowerCase();
    if (relLower.startsWith('uploads/')) {
      return 'https://demo.orderezee.com/${_encodePathSegments(s)}';
    }
    if (relLower.startsWith('upload/')) {
      final fixed = 'uploads/${s.substring('upload/'.length)}';
      return 'https://demo.orderezee.com/${_encodePathSegments(fixed)}';
    }
    if (relLower.startsWith('products/')) {
      return 'https://demo.orderezee.com/uploads/${_encodePathSegments(s)}';
    }
    if (s.contains('/')) {
      return 'https://demo.orderezee.com/${_encodePathSegments(s)}';
    }
    return 'https://demo.orderezee.com/uploads/${_encodePathSegments(s)}';
  }

  static String _resolvePhotoUrl(String explicitUrl, String rawPhoto) {
    final u = _normalizeSinglePhotoUrl(explicitUrl);
    if (u.isNotEmpty) return u;
    return _normalizeSinglePhotoUrl(rawPhoto);
  }

  factory ManufacturerInventoryItem.fromJson(Map<String, dynamic> j) {
    final statusRaw = _mfgStr(
      _mfgFirst(j, ['availability_status', 'status']),
    );
    final explicitUrl = _pickMedia(j, const [
      'photo_url',
      'image_url',
      'thumbnail_url',
      'product_image_url',
      'product_photo_url',
      'media_url',
      'img_url',
      'thumb_url',
      'photoUrl',
      'imageUrl',
      'thumbnailUrl',
      'image_full_url',
      'full_image_url',
    ]);
    final rawPhoto = _pickMedia(j, const [
      'photo',
      'image',
      'thumbnail',
      'product_image',
      'product_photo',
      'productImage',
      'image_path',
      'photo_path',
      'img',
      'thumb',
      'picture',
      'cover_image',
      'images',
      'photos',
      'media',
      'file',
    ]);
    final stock = _mfgInt(_mfgFirst(j, ['stock', 'qty', 'quantity', 'available_stock']));
    final threshold = _mfgInt(_mfgFirst(j, ['low_stock_threshold', 'min_stock']));
    final lowStockFlag = j['is_low_stock'] == true ||
        j['is_low_stock'] == 1 ||
        j['low_stock'] == true ||
        (threshold > 0 ? stock <= threshold : stock <= 10);
    return ManufacturerInventoryItem(
      id: _mfgInt(_mfgFirst(j, ['id', 'product_id'])),
      sku: _mfgStr(_mfgFirst(j, ['sku', 'product_code', 'code'])),
      name: _mfgStr(_mfgFirst(j, ['name', 'product_name'])),
      brand: _mfgStr(j['brand']),
      categoryId: _mfgInt(_mfgFirst(j, ['category_id', 'cat_id'])),
      categoryName: _mfgStr(_mfgFirst(j, ['category_name', 'category'])),
      availabilityStatus: statusRaw.isNotEmpty ? statusRaw : 'Available',
      stock: stock,
      price: _mfgDouble(j['price']),
      billingCase: _mfgDouble(
        _mfgFirst(j, ['billing_case', 'billing_rate', 'rate']),
      ),
      mrpCase: _mfgDouble(j['mrp_case']),
      mrpBottle: _mfgDouble(_mfgFirst(j, ['mrp_bottle', 'mrp'])),
      units: _mfgInt(_mfgFirst(j, ['units', 'units_per_case'])),
      packingType: _mfgStr(j['packing_type']),
      unitSize: _mfgStr(_mfgFirst(j, ['unit_size', 'unit_label'])),
      photo: rawPhoto,
      photoUrl: _resolvePhotoUrl(explicitUrl, rawPhoto),
      details: _mfgStr(_mfgFirst(j, ['details', 'description'])),
      manufacturerId: _mfgInt(_mfgFirst(j, ['manufacturer_id', 'mfg_id'])),
      manufacturerCode: _mfgStr(j['manufacturer_code']),
      manufacturerName: _mfgStr(
        _mfgFirst(j, ['manufacturer_name', 'brand_partner', 'partner_name']),
      ),
      billingBottle: _mfgDouble(
        _mfgFirst(j, ['billing_bottle', 'billing_unit']),
      ),
      metaRetailerId: _mfgStr(_mfgFirst(j, ['meta_retailer_id', 'alias'])),
      isLowStock: lowStockFlag,
      updatedAt: _mfgStr(_mfgFirst(j, ['updated_at', 'created_at'])),
    );
  }
}

/// Category entry returned by `GET v1/manufacturer/inventory`.
class ManufacturerInventoryCategory {
  final int id;
  final String name;
  final int count;

  const ManufacturerInventoryCategory({
    required this.id,
    required this.name,
    this.count = 0,
  });

  factory ManufacturerInventoryCategory.fromJson(Map<String, dynamic> j) =>
      ManufacturerInventoryCategory(
        id: _mfgInt(_mfgFirst(j, ['id', 'category_id'])),
        name: _mfgStr(_mfgFirst(j, ['name', 'category_name', 'title'])),
        count: _mfgInt(j['count']),
      );
}

/// Action permissions returned by `GET v1/manufacturer/inventory`.
class ManufacturerInventoryPermissions {
  final bool canCreate;
  final bool canUpdate;
  final bool canDelete;
  final bool canToggleStatus;
  final bool canAddCategory;

  const ManufacturerInventoryPermissions({
    this.canCreate = true,
    this.canUpdate = true,
    this.canDelete = true,
    this.canToggleStatus = true,
    this.canAddCategory = true,
  });

  factory ManufacturerInventoryPermissions.fromJson(Map<String, dynamic> j) {
    if (j.isEmpty) return const ManufacturerInventoryPermissions();
    bool flag(String k, bool fallback) =>
        j.containsKey(k) ? j[k] == true || j[k] == 1 : fallback;
    return ManufacturerInventoryPermissions(
      canCreate: flag('can_create', true),
      canUpdate: flag('can_update', true),
      canDelete: flag('can_delete', true),
      canToggleStatus: flag('can_toggle_status', true),
      canAddCategory: flag('can_add_category', true),
    );
  }
}

/// Paginated response for `GET v1/manufacturer/inventory`.
class ManufacturerInventoryPage {
  final String inventoryType;
  final String ownerName;
  final List<ManufacturerInventoryItem> items;
  final List<String> brands;
  final List<ManufacturerInventoryCategory> categories;
  final Map<String, int> statusCounts;
  final int total;
  final int totalStockUnits;
  final double totalStockValue;
  final int lowStockCount;
  final List<ManufacturerInventoryItem> lowStockItems;
  final List<ManufacturerRecordItem> stockTransfers;
  final int availableCount;
  final int outOfStockCount;
  final int page;
  final int totalPages;
  final bool hasMore;
  final ManufacturerInventoryPermissions permissions;

  const ManufacturerInventoryPage({
    this.inventoryType = 'manufacturer',
    this.ownerName = '',
    this.items = const [],
    this.brands = const [],
    this.categories = const [],
    this.statusCounts = const {},
    this.total = 0,
    this.totalStockUnits = 0,
    this.totalStockValue = 0,
    this.lowStockCount = 0,
    this.lowStockItems = const [],
    this.stockTransfers = const [],
    this.availableCount = 0,
    this.outOfStockCount = 0,
    this.page = 1,
    this.totalPages = 1,
    this.hasMore = false,
    this.permissions = const ManufacturerInventoryPermissions(),
  });

  factory ManufacturerInventoryPage.fromResponse(Map<String, dynamic> res) {
    final rawData = res['data'];
    final map = rawData is Map
        ? {...res, ...Map<String, dynamic>.from(rawData)}
        : Map<String, dynamic>.from(res);
    final table = _mfgMap(map['table']);
    final rawProducts = _mfgFirst(map, ['products', 'items', 'inventory']) ??
        table['rows'];
    final items = rawProducts is List
        ? rawProducts
            .whereType<Map>()
            .map((e) => ManufacturerInventoryItem.fromJson(
                  Map<String, dynamic>.from(e),
                ))
            .toList()
        : const <ManufacturerInventoryItem>[];

    final brands = <String>[];
    final rawBrands =
        _mfgFirst(map, ['brand_partners', 'partners', 'brands']);
    if (rawBrands is List) {
      for (final b in rawBrands) {
        final name = b is Map
            ? _mfgStr(_mfgFirst(Map<String, dynamic>.from(b), ['name', 'brand', 'title']))
            : _mfgStr(b);
        if (name.isNotEmpty &&
            name.toLowerCase() != 'all' &&
            name.toLowerCase() != 'all partners' &&
            !brands.contains(name)) {
          brands.add(name);
        }
      }
    }

    final categories = <ManufacturerInventoryCategory>[];
    final rawCats = map['categories'];
    if (rawCats is List) {
      for (final c in rawCats.whereType<Map>()) {
        final parsed = ManufacturerInventoryCategory.fromJson(
          Map<String, dynamic>.from(c),
        );
        if (parsed.id > 0 && parsed.name.isNotEmpty) {
          categories.add(parsed);
        }
      }
    }

    final statusCounts = <String, int>{};
    final rawFilters = map['filters'];
    if (rawFilters is List) {
      for (final f in rawFilters.whereType<Map>()) {
        final key = _mfgStr(_mfgFirst(Map<String, dynamic>.from(f), ['key', 'status']))
            .toLowerCase();
        if (key.isNotEmpty) {
          statusCounts[key] = _mfgInt(f['count']);
        }
      }
    }

    final owner = _mfgMap(map['owner']);
    final summary = _mfgMap(map['summary']);
    final pg = _mfgMap(map['pagination']);
    final page = _mfgInt(pg['page']) > 0 ? _mfgInt(pg['page']) : 1;
    final total = _mfgInt(_mfgFirst(pg, ['total', 'total_items'])) > 0
        ? _mfgInt(_mfgFirst(pg, ['total', 'total_items']))
        : (_mfgInt(_mfgFirst(summary, ['total_products', 'total'])) > 0
            ? _mfgInt(_mfgFirst(summary, ['total_products', 'total']))
            : items.length);
    final totalPages = _mfgInt(pg['total_pages']) > 0
        ? _mfgInt(pg['total_pages'])
        : 1;
    final hasMore = pg.containsKey('has_more')
        ? pg['has_more'] == true
        : (page < totalPages && items.isNotEmpty);

    final summaryUnits = _mfgInt(
      _mfgFirst(summary, ['total_units', 'total_stock', 'stock_units', 'manufacturer_stock_units']),
    );
    final summaryValue = _mfgDouble(
      _mfgFirst(summary, ['total_value', 'stock_value', 'inventory_value', 'manufacturer_stock_value']),
    );
    final computedUnits = items.fold<int>(0, (s, p) => s + p.stock);
    final computedValue = items.fold<double>(0, (s, p) => s + p.stockValue);

    final lowStockSection = _mfgFirst(map, [
          'low_stock',
          'low_stock_alert',
          'low_stock_data',
        ]) ??
        _mfgFirst(summary, ['low_stock', 'low_stock_alert']);
    final lowStockMap = _mfgMap(lowStockSection);
    final rawLowList = lowStockSection is List
        ? lowStockSection
        : (_mfgFirst(map, [
              'low_stock_items',
              'low_stock_products',
              'low_stock_list',
            ]) ??
            _mfgFirst(lowStockMap, ['items', 'products', 'list', 'rows']));
    final lowStockItems = rawLowList is List
        ? rawLowList
            .whereType<Map>()
            .map((e) => ManufacturerInventoryItem.fromJson(
                  Map<String, dynamic>.from(e),
                ))
            .toList()
        : items.where((p) => p.isLowStock).toList();
    final rawLowStockCount = _mfgFirst(summary, [
          'low_stock_count',
          'low_stock_total',
        ]) ??
        _mfgFirst(map, ['low_stock_count', 'low_stock_total']) ??
        _mfgFirst(lowStockMap, ['count', 'total', 'total_items']);
    final parsedLowStockCount = _mfgInt(rawLowStockCount);
    final lowStockCount = parsedLowStockCount > 0
        ? parsedLowStockCount
        : lowStockItems.length;

    final transferSection = _mfgFirst(map, [
      'stock_transfers',
      'stock_transfer_records',
      'stock_transfer',
      'transfers',
      'transfer_history',
    ]);
    final transferMap = _mfgMap(
      transferSection is Map
          ? transferSection
          : _mfgFirst(map, ['stock_transfer_data']),
    );
    final rawTransfers = transferSection is List
        ? transferSection
        : _mfgFirst(transferMap, ['items', 'transfers', 'records', 'rows']);
    final stockTransfers = rawTransfers is List
        ? rawTransfers
            .whereType<Map>()
            .map((e) => ManufacturerRecordItem.fromJson(
                  Map<String, dynamic>.from(e),
                ))
            .toList()
        : const <ManufacturerRecordItem>[];

    final invType = _mfgStr(
      _mfgFirst(map, ['inventory_type', 'selected_inventory', 'view']),
    ).toLowerCase();

    return ManufacturerInventoryPage(
      inventoryType: invType == 'distributor' ? 'distributor' : 'manufacturer',
      ownerName: _mfgStr(owner['name']),
      items: items,
      brands: brands,
      categories: categories,
      statusCounts: statusCounts,
      total: total,
      totalStockUnits: summaryUnits > 0 ? summaryUnits : computedUnits,
      totalStockValue: summaryValue > 0 ? summaryValue : computedValue,
      lowStockCount: lowStockCount,
      lowStockItems: lowStockItems,
      stockTransfers: stockTransfers,
      availableCount: _mfgInt(summary['available_count']),
      outOfStockCount: _mfgInt(summary['out_of_stock_count']),
      page: page,
      totalPages: totalPages,
      hasMore: hasMore,
      permissions: ManufacturerInventoryPermissions.fromJson(
        _mfgMap(map['permissions']),
      ),
    );
  }
}

/// Connected account entry shown in Mapped Network -> View accounts.
class ManufacturerNetworkAccount {
  final int id;
  final String name;
  final String role;
  final String mobile;
  final String email;
  final String city;
  final String status;
  final String lastLoginDisplay;

  const ManufacturerNetworkAccount({
    this.id = 0,
    required this.name,
    required this.role,
    this.mobile = '',
    this.email = '',
    this.city = '',
    this.status = 'active',
    this.lastLoginDisplay = '',
  });

  factory ManufacturerNetworkAccount.fromJson(
    Map<String, dynamic> j, {
    String defaultRole = '',
  }) =>
      ManufacturerNetworkAccount(
        id: _mfgInt(
          _mfgFirst(j, ['id', 'user_id', 'distributor_id', 'account_id']),
        ),
        name: _mfgStr(
          _mfgFirst(j, ['shop_name', 'company_name', 'name', 'display_name']),
        ),
        role: _mfgStr(_mfgFirst(j, ['role', 'user_type', 'account_type']))
                .isNotEmpty
            ? _mfgStr(_mfgFirst(j, ['role', 'user_type', 'account_type']))
            : defaultRole,
        mobile: _mfgStr(_mfgFirst(j, ['mobile', 'contact_number', 'phone'])),
        email: _mfgStr(j['email']),
        city: _mfgStr(_mfgFirst(j, ['city', 'area_locality'])),
        status: _mfgStr(j['status']).isNotEmpty ? _mfgStr(j['status']) : 'active',
        lastLoginDisplay: _mfgStr(
          _mfgFirst(j, ['last_login_display', 'last_login_at']),
        ),
      );
}

/// Return / Stock transfer record for Manufacturer sub-screens.
class ManufacturerStockTransferLine {
  final int productId;
  final int quantity;

  const ManufacturerStockTransferLine({
    required this.productId,
    required this.quantity,
  });
}

class ManufacturerRecordItem {
  final int id;
  final String title;
  final String subtitle;
  final double amount;
  final int quantity;
  final String status;
  final String createdAt;

  const ManufacturerRecordItem({
    this.id = 0,
    required this.title,
    this.subtitle = '',
    this.amount = 0,
    this.quantity = 0,
    this.status = '',
    this.createdAt = '',
  });

  factory ManufacturerRecordItem.fromJson(Map<String, dynamic> j) =>
      ManufacturerRecordItem(
        id: _mfgInt(_mfgFirst(j, ['id', 'return_id', 'transfer_id'])),
        title: _mfgStr(
          _mfgFirst(
            j,
            [
              'title',
              'transfer_number',
              'transfer_no',
              'transfer_code',
              'reference_no',
              'invoice_number',
              'product_name',
              'name',
            ],
          ),
        ),
        subtitle: _mfgStr(
          _mfgFirst(
            j,
            [
              'distributor_name',
              'retailer_name',
              'destination_name',
              'to_name',
              'from_name',
              'reason',
              'remarks',
              'notes',
            ],
          ),
        ),
        amount: _mfgDouble(_mfgFirst(j, ['amount', 'total_amount', 'value'])),
        quantity: _mfgInt(
          _mfgFirst(j, ['quantity', 'qty', 'stock', 'cases', 'units']),
        ),
        status: _mfgStr(
          _mfgFirst(j, ['status', 'return_status', 'transfer_status']),
        ),
        createdAt: _mfgStr(
          _mfgFirst(j, ['created_at', 'transfer_date', 'date']),
        ),
      );
}

/// Full dashboard payload for [ManufacturerHomeTab].
class ManufacturerDashboardData {
  final String manufacturerName;
  final String manufacturerCode;
  final String greeting;
  final ManufacturerBusinessOverview businessOverview;
  final ManufacturerMappedNetwork mappedNetwork;
  final List<ManufacturerBrandSummary> brands;
  final List<ManufacturerDistributorOrder> recentOrders;
  final List<ManufacturerInventoryItem> inventory;
  final List<ManufacturerNetworkAccount> networkAccounts;
  final bool hasServerOverview;

  const ManufacturerDashboardData({
    this.manufacturerName = '',
    this.manufacturerCode = '',
    this.greeting = '',
    this.businessOverview = const ManufacturerBusinessOverview(),
    this.mappedNetwork = const ManufacturerMappedNetwork(),
    this.brands = const [],
    this.recentOrders = const [],
    this.inventory = const [],
    this.networkAccounts = const [],
    this.hasServerOverview = false,
  });

  factory ManufacturerDashboardData.fromResponse(Map<String, dynamic> res) {
    final rawData = res['data'];
    final map = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : Map<String, dynamic>.from(res);

    final mfgMap = _mfgMap(
      _mfgFirst(map, ['manufacturer', 'owner', 'workspace', 'profile']),
    );
    final name = _mfgStr(
      _mfgFirst(mfgMap, ['manufacturer_name', 'company_name', 'name']) ??
          _mfgFirst(map, ['manufacturer_name', 'company_name']),
    );
    final code = _mfgStr(
      _mfgFirst(mfgMap, ['manufacturer_code', 'code']) ??
          map['manufacturer_code'],
    );

    final overviewMap = <String, dynamic>{
      ...map,
      ..._mfgMap(map['summary']),
      ..._mfgMap(map['overview']),
      ..._mfgMap(map['business_overview']),
    };
    final businessOverview = ManufacturerBusinessOverview.fromJson(overviewMap);

    final mappedNetworkRaw = _mfgMap(map['mapped_network']);
    final netMap = <String, dynamic>{
      ...map,
      ...mappedNetworkRaw,
      ..._mfgMap(mappedNetworkRaw['counts']),
      ..._mfgMap(map['network']),
      ..._mfgMap(map['network_summary']),
      ..._mfgMap(map['accounts_summary']),
    };
    final mappedNetwork = ManufacturerMappedNetwork.fromJson(netMap);

    final rawBrands = _mfgFirst(
      map,
      [
        'brands',
        'brand_inventory',
        'brands_summary',
        'brand_summary',
        'brands_inventory',
        'inventory_by_brand',
        'your_brands',
      ],
    );
    final brands = <ManufacturerBrandSummary>[];
    if (rawBrands is List) {
      for (final e in rawBrands.whereType<Map>()) {
        final b = ManufacturerBrandSummary.fromJson(Map<String, dynamic>.from(e));
        if (b.name.isNotEmpty) brands.add(b);
      }
    } else if (rawBrands is Map) {
      rawBrands.forEach((k, v) {
        final name = _mfgStr(k);
        if (name.isEmpty) return;
        if (v is Map) {
          final parsed = ManufacturerBrandSummary.fromJson({
            'name': name,
            ...Map<String, dynamic>.from(v),
          });
          brands.add(parsed);
        } else {
          brands.add(
            ManufacturerBrandSummary(
              name: name,
              inventoryValue: _mfgDouble(v),
            ),
          );
        }
      });
    }

    final rawOrders = _mfgFirst(
      map,
      ['recent_distributor_orders', 'recent_orders', 'orders'],
    );
    final recentOrders = rawOrders is List
        ? rawOrders
            .whereType<Map>()
            .map((e) => ManufacturerDistributorOrder.fromJson(
                  Map<String, dynamic>.from(e),
                ))
            .toList()
        : const <ManufacturerDistributorOrder>[];

    final rawInv = _mfgFirst(map, ['products', 'inventory']);
    final inventory = rawInv is List
        ? rawInv
            .whereType<Map>()
            .map((e) => ManufacturerInventoryItem.fromJson(
                  Map<String, dynamic>.from(e),
                ))
            .toList()
        : const <ManufacturerInventoryItem>[];

    final rawAccounts = _mfgFirst(map, ['network_accounts', 'accounts']);
    final accounts = rawAccounts is List
        ? rawAccounts
            .whereType<Map>()
            .map((e) => ManufacturerNetworkAccount.fromJson(
                  Map<String, dynamic>.from(e),
                ))
            .toList()
        : const <ManufacturerNetworkAccount>[];

    return ManufacturerDashboardData(
      manufacturerName: name,
      manufacturerCode: code,
      greeting: _mfgStr(map['greeting']),
      businessOverview: businessOverview,
      mappedNetwork: mappedNetwork,
      brands: brands,
      recentOrders: recentOrders,
      inventory: inventory,
      networkAccounts: accounts,
      hasServerOverview: true,
    );
  }
}
