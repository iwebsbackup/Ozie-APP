double _mrDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse('${value ?? ''}'.replaceAll(',', '').trim()) ?? 0;
}

int _mrInt(dynamic value) {
  if (value is num) return value.toInt();
  final raw = '${value ?? ''}'.replaceAll(',', '').trim();
  return int.tryParse(raw) ?? double.tryParse(raw)?.toInt() ?? 0;
}

String _mrString(dynamic value) => value?.toString().trim() ?? '';

String? _mrNullableString(dynamic value) {
  final text = _mrString(value);
  return text.isEmpty ? null : text;
}

Map<String, dynamic> _mrMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};

dynamic _mrFirst(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value != null) return value;
  }
  return null;
}

List<T> _mrList<T>(dynamic value, T Function(Map<String, dynamic>) fromJson) =>
    value is List
        ? value
            .whereType<Map>()
            .map((row) => fromJson(Map<String, dynamic>.from(row)))
            .toList()
        : const [];

List<ManufacturerReportMonth> _mrParseMonths(Map<String, dynamic> data) {
  final vsOutstanding = data['monthly_sales_vs_outstanding'];
  if (vsOutstanding is List && vsOutstanding.isNotEmpty) {
    return _mrList(vsOutstanding, ManufacturerReportMonth.fromJson);
  }

  final raw = _mrFirst(data, [
    'monthly_sales',
    'monthly_orders',
    'sales_trend',
  ]);
  if (raw is List) {
    return _mrList(raw, ManufacturerReportMonth.fromJson);
  }
  if (raw is Map) {
    final map = Map<String, dynamic>.from(raw);
    final labels = map['labels'];
    final values = map['values'];
    if (labels is List && values is List) {
      final count = labels.length < values.length ? labels.length : values.length;
      return [
        for (var i = 0; i < count; i++)
          ManufacturerReportMonth(
            month: _mrString(labels[i]),
            label: _mrString(labels[i]),
            sales: _mrDouble(values[i]),
          ),
      ];
    }
  }
  return const [];
}

class ManufacturerReportData {
  final String periodLabel;
  final Map<String, dynamic> summary;
  final List<ManufacturerReportRetailerSales> topRetailersBySales;
  final List<ManufacturerReportRetailerOutstanding> topRetailersByOutstanding;
  final List<ManufacturerReportProduct> topProducts;
  final List<ManufacturerReportProductMonth> productMonthlySales;
  final List<ManufacturerReportOrder> recentOrders;
  final List<ManufacturerReportBrand> brands;
  final List<ManufacturerReportMonth> months;
  final ManufacturerReportCampaignSummary campaignSummary;
  final List<ManufacturerReportBrandRevenue> campaignRevenueByBrand;
  final List<ManufacturerReportCampaign> topCampaigns;
  final ManufacturerReportSalesforce salesforce;
  final List<ManufacturerReportSalesman> topSalesmen;
  final List<ManufacturerReportSalesmanMonth> monthlySalesmanPerformance;
  final List<String> warnings;

  const ManufacturerReportData({
    this.periodLabel = '',
    this.summary = const {},
    this.topRetailersBySales = const [],
    this.topRetailersByOutstanding = const [],
    this.topProducts = const [],
    this.productMonthlySales = const [],
    this.recentOrders = const [],
    this.brands = const [],
    this.months = const [],
    this.campaignSummary = const ManufacturerReportCampaignSummary(),
    this.campaignRevenueByBrand = const [],
    this.topCampaigns = const [],
    this.salesforce = const ManufacturerReportSalesforce(),
    this.topSalesmen = const [],
    this.monthlySalesmanPerformance = const [],
    this.warnings = const [],
  });

  factory ManufacturerReportData.fromResponse(Map<String, dynamic> response) {
    var data = _mrMap(response['data'] ?? response);
    if (data['data'] is Map) data = _mrMap(data['data']);
    final filters = _mrMap(data['filters']);
    final summary = _mrMap(
      _mrFirst(data, ['summary', 'overview', 'totals', 'order_summary']),
    );
    final reportRows = _mrFirst(data, ['reports', 'report_rows']);
    final topCampaigns = _mrList(
      _mrFirst(data, ['top_campaigns', 'active_campaigns_list', 'campaigns']),
      ManufacturerReportCampaign.fromJson,
    );
    final rawCampaignSummary = _mrMap(
      _mrFirst(data, ['campaign_summary', 'campaigns_summary']),
    );
    final fallbackCampaignCount = _mrInt(
      _mrFirst(summary, ['active_campaigns', 'total_campaigns']) ??
          _mrFirst(data, ['active_campaigns_count', 'total_campaigns']),
    );
    final campaignSummary = rawCampaignSummary.isNotEmpty
        ? ManufacturerReportCampaignSummary.fromJson(rawCampaignSummary)
        : ManufacturerReportCampaignSummary(
            total: fallbackCampaignCount > 0
                ? fallbackCampaignCount
                : topCampaigns.length,
            active: fallbackCampaignCount > 0
                ? fallbackCampaignCount
                : topCampaigns
                    .where(
                      (c) =>
                          c.status.isEmpty ||
                          c.status.toLowerCase() == 'active',
                    )
                    .length,
            views: topCampaigns.fold<int>(0, (sum, c) => sum + c.views),
            revenue:
                topCampaigns.fold<double>(0, (sum, c) => sum + c.revenue),
          );

    return ManufacturerReportData(
      periodLabel: _mrString(
        _mrFirst(filters, ['period_label', 'label']) ??
            _mrFirst(data, ['period_label', 'period']),
      ),
      summary: summary.isNotEmpty ? summary : data,
      topRetailersBySales: _mrList(
        _mrFirst(data, ['top_retailers_by_sales', 'top_retailers', 'retailers']),
        ManufacturerReportRetailerSales.fromJson,
      ),
      topRetailersByOutstanding: _mrList(
        _mrFirst(data, [
          'top_retailers_by_outstanding',
          'outstanding_retailers',
          'retailer_outstanding',
        ]),
        ManufacturerReportRetailerOutstanding.fromJson,
      ),
      topProducts: _mrList(
        _mrFirst(data, [
          'fastest_selling_products',
          'top_products',
          'best_selling_products',
          'products',
        ]),
        ManufacturerReportProduct.fromJson,
      ),
      productMonthlySales: _mrList(
        _mrFirst(data, ['product_monthly_sales', 'product_trends']),
        ManufacturerReportProductMonth.fromJson,
      ),
      recentOrders: _mrList(
        _mrFirst(data, ['recent_orders', 'orders', 'order_reports']) ??
            reportRows,
        ManufacturerReportOrder.fromJson,
      ),
      brands: _mrList(
        _mrFirst(data, [
          'brand_breakdown',
          'brands',
          'top_brands',
          'sales_by_brand',
        ]),
        ManufacturerReportBrand.fromJson,
      ),
      months: _mrParseMonths(data),
      campaignSummary: campaignSummary,
      campaignRevenueByBrand: _mrList(
        _mrFirst(data, ['campaign_revenue_by_brand', 'campaigns_by_brand']),
        ManufacturerReportBrandRevenue.fromJson,
      ),
      topCampaigns: topCampaigns,
      salesforce: ManufacturerReportSalesforce.fromJson(
        _mrMap(_mrFirst(data, ['salesforce_summary', 'salesforce'])),
      ),
      topSalesmen: _mrList(
        _mrFirst(data, ['top_salesmen', 'salesmen']),
        ManufacturerReportSalesman.fromJson,
      ),
      monthlySalesmanPerformance: _mrList(
        _mrFirst(data, ['monthly_salesman_performance', 'salesforce_trend']),
        ManufacturerReportSalesmanMonth.fromJson,
      ),
      warnings: data['data_warnings'] is List
          ? (data['data_warnings'] as List)
              .map((warning) => warning.toString())
              .toList()
          : const [],
    );
  }

  double metric(List<String> aliases) => _mrDouble(_mrFirst(summary, aliases));

  int count(List<String> aliases) => _mrInt(_mrFirst(summary, aliases));

  bool hasMetric(List<String> aliases) =>
      aliases.any((alias) => summary.containsKey(alias));

  int get totalOrders =>
      count(['total_orders', 'order_count', 'total_invoices']);

  double get totalSales => metric([
        'total_sales',
        'total_revenue',
        'total_order_value',
        'sales_value',
      ]);

  double get averageOrderValue =>
      metric(['average_order_value', 'avg_order_value', 'aov']);

  int get retailersServed =>
      count(['retailers_served', 'total_retailers', 'top_retailers_count']);

  int get pendingInvoices => count(['pending_invoices', 'unpaid_invoices']);

  int get unitsSold => count([
        'total_units_sold',
        'units_sold',
        'total_quantity',
        'quantity_sold',
      ]);

  double get outstandingAmount =>
      metric(['outstanding_amount', 'pending_amount', 'total_outstanding']);

  int get activeCampaignCount {
    if (campaignSummary.active > 0) return campaignSummary.active;
    if (campaignSummary.total > 0) return campaignSummary.total;
    final fromSummary = count(['active_campaigns', 'total_campaigns']);
    if (fromSummary > 0) return fromSummary;
    return topCampaigns.length;
  }
}

class ManufacturerReportRetailerSales {
  final int retailerUserId;
  final String name;
  final String? city;
  final double totalSales;
  final int orderCount;
  final double averageOrderValue;

  const ManufacturerReportRetailerSales({
    this.retailerUserId = 0,
    required this.name,
    this.city,
    this.totalSales = 0,
    this.orderCount = 0,
    this.averageOrderValue = 0,
  });

  factory ManufacturerReportRetailerSales.fromJson(Map<String, dynamic> json) =>
      ManufacturerReportRetailerSales(
        retailerUserId: _mrInt(_mrFirst(json, ['retailer_user_id', 'id'])),
        name: _mrString(_mrFirst(json, ['retailer_name', 'shop_name', 'name'])),
        city: _mrNullableString(json['city']),
        totalSales: _mrDouble(_mrFirst(json, ['total_sales', 'sales', 'amount'])),
        orderCount: _mrInt(_mrFirst(json, ['order_count', 'total_orders', 'orders'])),
        averageOrderValue:
            _mrDouble(_mrFirst(json, ['average_order_value', 'avg_order_value'])),
      );
}

class ManufacturerReportRetailerOutstanding {
  final int retailerUserId;
  final String name;
  final String? city;
  final double outstandingAmount;
  final int unpaidInvoices;

  const ManufacturerReportRetailerOutstanding({
    this.retailerUserId = 0,
    required this.name,
    this.city,
    this.outstandingAmount = 0,
    this.unpaidInvoices = 0,
  });

  factory ManufacturerReportRetailerOutstanding.fromJson(
    Map<String, dynamic> json,
  ) =>
      ManufacturerReportRetailerOutstanding(
        retailerUserId: _mrInt(_mrFirst(json, ['retailer_user_id', 'id'])),
        name: _mrString(_mrFirst(json, ['retailer_name', 'shop_name', 'name'])),
        city: _mrNullableString(json['city']),
        outstandingAmount: _mrDouble(
          _mrFirst(json, ['outstanding_amount', 'outstanding', 'pending_amount']),
        ),
        unpaidInvoices: _mrInt(
          _mrFirst(json, ['unpaid_invoices', 'pending_invoices', 'invoices']),
        ),
      );
}

class ManufacturerReportProduct {
  final int productId;
  final String name;
  final String brand;
  final double quantity;
  final double revenue;
  final int orderCount;

  const ManufacturerReportProduct({
    this.productId = 0,
    required this.name,
    this.brand = '',
    this.quantity = 0,
    this.revenue = 0,
    this.orderCount = 0,
  });

  factory ManufacturerReportProduct.fromJson(Map<String, dynamic> json) =>
      ManufacturerReportProduct(
        productId: _mrInt(_mrFirst(json, ['product_id', 'id'])),
        name: _mrString(_mrFirst(json, ['product_name', 'name', 'title'])),
        brand: _mrString(json['brand']),
        quantity: _mrDouble(
          _mrFirst(json, [
            'total_quantity',
            'quantity_sold',
            'units_sold',
            'qty_sold',
            'quantity',
          ]),
        ),
        revenue: _mrDouble(
          _mrFirst(json, ['total_revenue', 'revenue', 'sales_value', 'amount']),
        ),
        orderCount:
            _mrInt(_mrFirst(json, ['order_count', 'total_orders', 'orders'])),
      );
}

class ManufacturerReportProductMonth {
  final String month;
  final int productId;
  final String name;
  final double quantity;
  final double revenue;

  const ManufacturerReportProductMonth({
    required this.month,
    required this.productId,
    required this.name,
    this.quantity = 0,
    this.revenue = 0,
  });

  factory ManufacturerReportProductMonth.fromJson(Map<String, dynamic> json) =>
      ManufacturerReportProductMonth(
        month: _mrString(_mrFirst(json, ['month_key', 'month'])),
        productId: _mrInt(_mrFirst(json, ['product_id', 'id'])),
        name: _mrString(_mrFirst(json, ['product_name', 'name'])),
        quantity: _mrDouble(_mrFirst(json, ['quantity', 'total_quantity'])),
        revenue: _mrDouble(_mrFirst(json, ['revenue', 'total_revenue'])),
      );
}

class ManufacturerReportOrder {
  final String number;
  final String party;
  final String date;
  final String status;
  final double amount;

  const ManufacturerReportOrder({
    required this.number,
    this.party = '',
    this.date = '',
    this.status = '',
    this.amount = 0,
  });

  factory ManufacturerReportOrder.fromJson(Map<String, dynamic> json) =>
      ManufacturerReportOrder(
        number: _mrString(
          _mrFirst(json, [
            'invoice_number',
            'order_number',
            'display_number',
            'reference',
            'id',
          ]),
        ),
        party: _mrString(
          _mrFirst(json, [
            'party_name',
            'distributor_name',
            'retailer_name',
            'customer_name',
          ]),
        ),
        date: _mrString(
          _mrFirst(json, [
            'order_date_display',
            'date_display',
            'created_at',
            'date',
          ]),
        ),
        status: _mrString(_mrFirst(json, ['order_status', 'status'])),
        amount: _mrDouble(_mrFirst(json, ['total_amount', 'amount', 'total'])),
      );
}

class ManufacturerReportBrand {
  final String name;
  final int orders;
  final double units;
  final double sales;

  const ManufacturerReportBrand({
    required this.name,
    this.orders = 0,
    this.units = 0,
    this.sales = 0,
  });

  factory ManufacturerReportBrand.fromJson(Map<String, dynamic> json) =>
      ManufacturerReportBrand(
        name: _mrString(_mrFirst(json, ['brand_name', 'brand', 'name'])),
        orders:
            _mrInt(_mrFirst(json, ['total_orders', 'orders', 'order_count'])),
        units:
            _mrDouble(_mrFirst(json, ['total_units', 'units_sold', 'quantity'])),
        sales: _mrDouble(
          _mrFirst(json, ['total_sales', 'sales', 'revenue', 'value']),
        ),
      );
}

class ManufacturerReportMonth {
  final String month;
  final String label;
  final double sales;
  final int orders;
  final double outstanding;

  const ManufacturerReportMonth({
    this.month = '',
    required this.label,
    this.sales = 0,
    this.orders = 0,
    this.outstanding = 0,
  });

  factory ManufacturerReportMonth.fromJson(Map<String, dynamic> json) =>
      ManufacturerReportMonth(
        month: _mrString(_mrFirst(json, ['month', 'month_key'])),
        label: _mrString(_mrFirst(json, ['label', 'month', 'period'])),
        sales: _mrDouble(_mrFirst(json, ['sales', 'total_sales', 'revenue'])),
        orders: _mrInt(
          _mrFirst(json, ['orders', 'total_orders', 'order_count']),
        ),
        outstanding: _mrDouble(
          _mrFirst(json, ['outstanding', 'outstanding_amount']),
        ),
      );
}

class ManufacturerReportCampaignSummary {
  final int total;
  final int active;
  final int views;
  final double revenue;

  const ManufacturerReportCampaignSummary({
    this.total = 0,
    this.active = 0,
    this.views = 0,
    this.revenue = 0,
  });

  factory ManufacturerReportCampaignSummary.fromJson(
    Map<String, dynamic> json,
  ) =>
      ManufacturerReportCampaignSummary(
        total: _mrInt(_mrFirst(json, ['total', 'total_campaigns'])),
        active: _mrInt(_mrFirst(json, ['active', 'active_campaigns', 'total'])),
        views: _mrInt(_mrFirst(json, ['views', 'total_views'])),
        revenue: _mrDouble(_mrFirst(json, ['revenue', 'total_revenue'])),
      );
}

class ManufacturerReportBrandRevenue {
  final String brand;
  final double revenue;
  final int campaigns;

  const ManufacturerReportBrandRevenue({
    required this.brand,
    this.revenue = 0,
    this.campaigns = 0,
  });

  factory ManufacturerReportBrandRevenue.fromJson(Map<String, dynamic> json) =>
      ManufacturerReportBrandRevenue(
        brand: _mrString(_mrFirst(json, ['brand', 'brand_name', 'name'])),
        revenue: _mrDouble(_mrFirst(json, ['revenue', 'total_revenue', 'sales'])),
        campaigns:
            _mrInt(_mrFirst(json, ['campaigns', 'campaign_count', 'count'])),
      );
}

class ManufacturerReportCampaign {
  final int id;
  final String title;
  final String type;
  final String status;
  final double totalCost;
  final int views;
  final double revenue;
  final String brand;

  const ManufacturerReportCampaign({
    this.id = 0,
    this.title = '',
    this.type = '',
    this.status = '',
    this.totalCost = 0,
    this.views = 0,
    this.revenue = 0,
    this.brand = '',
  });

  factory ManufacturerReportCampaign.fromJson(Map<String, dynamic> json) =>
      ManufacturerReportCampaign(
        id: _mrInt(json['id']),
        title: _mrString(_mrFirst(json, ['title', 'name', 'campaign_name'])),
        type: _mrString(_mrFirst(json, ['banner_type', 'type'])),
        status: _mrString(json['status']),
        totalCost: _mrDouble(_mrFirst(json, ['total_cost', 'cost'])),
        views: _mrInt(_mrFirst(json, ['views', 'total_views'])),
        revenue: _mrDouble(_mrFirst(json, ['revenue', 'total_revenue'])),
        brand: _mrString(_mrFirst(json, ['brand', 'brand_name'])),
      );

  String get displayName => title.isNotEmpty ? title : 'Campaign #$id';
}

class ManufacturerReportSalesforce {
  final int totalSalesmen;
  final int totalSalesmanOrders;
  final double totalSalesmanRevenue;
  final int totalVisits;
  final int todayVisits;
  final int freshOrderVisits;
  final int collectionVisits;
  final double totalCollection;
  final double cashCollection;
  final double chequeCollection;

  const ManufacturerReportSalesforce({
    this.totalSalesmen = 0,
    this.totalSalesmanOrders = 0,
    this.totalSalesmanRevenue = 0,
    this.totalVisits = 0,
    this.todayVisits = 0,
    this.freshOrderVisits = 0,
    this.collectionVisits = 0,
    this.totalCollection = 0,
    this.cashCollection = 0,
    this.chequeCollection = 0,
  });

  factory ManufacturerReportSalesforce.fromJson(Map<String, dynamic> json) =>
      ManufacturerReportSalesforce(
        totalSalesmen: _mrInt(json['total_salesmen']),
        totalSalesmanOrders: _mrInt(json['total_salesman_orders']),
        totalSalesmanRevenue: _mrDouble(json['total_salesman_revenue']),
        totalVisits: _mrInt(json['total_visits']),
        todayVisits: _mrInt(json['today_visits']),
        freshOrderVisits: _mrInt(json['fresh_order_visits']),
        collectionVisits: _mrInt(json['collection_visits']),
        totalCollection: _mrDouble(json['total_collection']),
        cashCollection: _mrDouble(json['cash_collection']),
        chequeCollection: _mrDouble(json['cheque_collection']),
      );
}

class ManufacturerReportSalesman {
  final int userId;
  final String name;
  final String? mobile;
  final int totalOrders;
  final int uniqueCustomers;
  final double totalRevenue;
  final int totalVisits;
  final double totalCollection;

  const ManufacturerReportSalesman({
    this.userId = 0,
    required this.name,
    this.mobile,
    this.totalOrders = 0,
    this.uniqueCustomers = 0,
    this.totalRevenue = 0,
    this.totalVisits = 0,
    this.totalCollection = 0,
  });

  factory ManufacturerReportSalesman.fromJson(Map<String, dynamic> json) =>
      ManufacturerReportSalesman(
        userId: _mrInt(_mrFirst(json, ['salesman_user_id', 'id'])),
        name: _mrString(_mrFirst(json, ['salesman_name', 'name'])),
        mobile: _mrNullableString(json['mobile']),
        totalOrders: _mrInt(_mrFirst(json, ['total_orders', 'orders'])),
        uniqueCustomers: _mrInt(json['unique_customers']),
        totalRevenue: _mrDouble(_mrFirst(json, ['total_revenue', 'revenue'])),
        totalVisits: _mrInt(_mrFirst(json, ['total_visits', 'visits'])),
        totalCollection:
            _mrDouble(_mrFirst(json, ['total_collection', 'collection'])),
      );
}

class ManufacturerReportSalesmanMonth {
  final String month;
  final String label;
  final int orders;
  final double revenue;
  final int visits;
  final double collection;

  const ManufacturerReportSalesmanMonth({
    this.month = '',
    required this.label,
    this.orders = 0,
    this.revenue = 0,
    this.visits = 0,
    this.collection = 0,
  });

  factory ManufacturerReportSalesmanMonth.fromJson(Map<String, dynamic> json) =>
      ManufacturerReportSalesmanMonth(
        month: _mrString(_mrFirst(json, ['month', 'month_key'])),
        label: _mrString(_mrFirst(json, ['label', 'month'])),
        orders: _mrInt(_mrFirst(json, ['total_orders', 'orders'])),
        revenue: _mrDouble(_mrFirst(json, ['total_revenue', 'revenue'])),
        visits: _mrInt(_mrFirst(json, ['total_visits', 'visits'])),
        collection:
            _mrDouble(_mrFirst(json, ['total_collection', 'collection'])),
      );
}
