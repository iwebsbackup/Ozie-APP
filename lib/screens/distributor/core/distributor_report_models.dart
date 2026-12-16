/// Models for GET v1/distributor/reports?period=<0|1|3|6|12|24>&limit=<1-50>.
library;

double _d(dynamic v) => v == null ? 0 : (double.tryParse('$v') ?? 0);
int _i(dynamic v) => v == null ? 0 : (int.tryParse('$v') ?? 0);
String _s(dynamic v) => v == null ? '' : v.toString();
String? _sn(dynamic v) {
  final s = v?.toString().trim();
  return (s == null || s.isEmpty) ? null : s;
}

List<T> _list<T>(dynamic v, T Function(Map<String, dynamic>) f) {
  if (v is! List) return const [];
  return [
    for (final e in v)
      if (e is Map) f(Map<String, dynamic>.from(e)),
  ];
}

class ReportSummary {
  final int totalOrders;
  final double totalSales;
  final double averageOrderValue;
  final int retailersServed;
  final int pendingInvoices;
  final double outstandingAmount;

  const ReportSummary({
    this.totalOrders = 0,
    this.totalSales = 0,
    this.averageOrderValue = 0,
    this.retailersServed = 0,
    this.pendingInvoices = 0,
    this.outstandingAmount = 0,
  });

  factory ReportSummary.fromJson(Map<String, dynamic> j) => ReportSummary(
        totalOrders: _i(j['total_orders']),
        totalSales: _d(j['total_sales']),
        averageOrderValue: _d(j['average_order_value']),
        retailersServed: _i(j['retailers_served']),
        pendingInvoices: _i(j['pending_invoices']),
        outstandingAmount: _d(j['outstanding_amount']),
      );
}

class ReportRetailerSales {
  final int retailerUserId;
  final String name;
  final String? city;
  final double totalSales;
  final int orderCount;
  final double averageOrderValue;

  const ReportRetailerSales({
    required this.retailerUserId,
    required this.name,
    this.city,
    this.totalSales = 0,
    this.orderCount = 0,
    this.averageOrderValue = 0,
  });

  factory ReportRetailerSales.fromJson(Map<String, dynamic> j) =>
      ReportRetailerSales(
        retailerUserId: _i(j['retailer_user_id']),
        name: _s(j['retailer_name']),
        city: _sn(j['city']),
        totalSales: _d(j['total_sales']),
        orderCount: _i(j['order_count']),
        averageOrderValue: _d(j['average_order_value']),
      );
}

class ReportRetailerOutstanding {
  final int retailerUserId;
  final String name;
  final String? city;
  final double outstandingAmount;
  final int unpaidInvoices;

  const ReportRetailerOutstanding({
    required this.retailerUserId,
    required this.name,
    this.city,
    this.outstandingAmount = 0,
    this.unpaidInvoices = 0,
  });

  factory ReportRetailerOutstanding.fromJson(Map<String, dynamic> j) =>
      ReportRetailerOutstanding(
        retailerUserId: _i(j['retailer_user_id']),
        name: _s(j['retailer_name']),
        city: _sn(j['city']),
        outstandingAmount: _d(j['outstanding_amount']),
        unpaidInvoices: _i(j['unpaid_invoices']),
      );
}

class ReportProduct {
  final int productId;
  final String name;
  final double totalQuantity;
  final double totalRevenue;
  final int orderCount;

  const ReportProduct({
    required this.productId,
    required this.name,
    this.totalQuantity = 0,
    this.totalRevenue = 0,
    this.orderCount = 0,
  });

  factory ReportProduct.fromJson(Map<String, dynamic> j) => ReportProduct(
        productId: _i(j['product_id']),
        name: _s(j['product_name']),
        totalQuantity: _d(j['total_quantity']),
        totalRevenue: _d(j['total_revenue']),
        orderCount: _i(j['order_count']),
      );
}

/// One month: sales + outstanding (monthly_sales_vs_outstanding).
class ReportMonth {
  final String month; // 2026-11
  final String label; // Nov 2026
  final double sales;
  final int orders;
  final double outstanding;

  const ReportMonth({
    required this.month,
    required this.label,
    this.sales = 0,
    this.orders = 0,
    this.outstanding = 0,
  });

  factory ReportMonth.fromJson(Map<String, dynamic> j) => ReportMonth(
        month: _s(j['month']),
        label: _s(j['label']),
        sales: _d(j['sales']),
        orders: _i(j['orders']),
        outstanding: _d(j['outstanding']),
      );
}

class ReportSalesforce {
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

  const ReportSalesforce({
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

  factory ReportSalesforce.fromJson(Map<String, dynamic> j) => ReportSalesforce(
        totalSalesmen: _i(j['total_salesmen']),
        totalSalesmanOrders: _i(j['total_salesman_orders']),
        totalSalesmanRevenue: _d(j['total_salesman_revenue']),
        totalVisits: _i(j['total_visits']),
        todayVisits: _i(j['today_visits']),
        freshOrderVisits: _i(j['fresh_order_visits']),
        collectionVisits: _i(j['collection_visits']),
        totalCollection: _d(j['total_collection']),
        cashCollection: _d(j['cash_collection']),
        chequeCollection: _d(j['cheque_collection']),
      );
}

class ReportSalesman {
  final int userId;
  final String name;
  final String? mobile;
  final int totalOrders;
  final int uniqueCustomers;
  final double totalRevenue;
  final int totalVisits;
  final double totalCollection;

  const ReportSalesman({
    required this.userId,
    required this.name,
    this.mobile,
    this.totalOrders = 0,
    this.uniqueCustomers = 0,
    this.totalRevenue = 0,
    this.totalVisits = 0,
    this.totalCollection = 0,
  });

  factory ReportSalesman.fromJson(Map<String, dynamic> j) => ReportSalesman(
        userId: _i(j['salesman_user_id']),
        name: _s(j['salesman_name']),
        mobile: _sn(j['mobile']),
        totalOrders: _i(j['total_orders']),
        uniqueCustomers: _i(j['unique_customers']),
        totalRevenue: _d(j['total_revenue']),
        totalVisits: _i(j['total_visits']),
        totalCollection: _d(j['total_collection']),
      );
}

class ReportCampaign {
  final int id;
  final String title;
  final String type;
  final String status;
  final double totalCost;
  final int views;
  final double revenue;
  final String brand;

  const ReportCampaign({
    this.id = 0,
    this.title = '',
    this.type = '',
    this.status = '',
    this.totalCost = 0,
    this.views = 0,
    this.revenue = 0,
    this.brand = '',
  });

  factory ReportCampaign.fromJson(Map<String, dynamic> j) => ReportCampaign(
        id: _i(j['id']),
        title: _s(j['title']),
        type: _s(j['banner_type']),
        status: _s(j['status']),
        totalCost: _d(j['total_cost']),
        views: _i(j['views']),
        revenue: _d(j['revenue']),
        brand: _s(j['brand']),
      );

  String get displayName => title.isNotEmpty ? title : 'Campaign #$id';
}

/// Totals over ALL active campaigns in scope (not only the top-N list).
class ReportCampaignSummary {
  final int total;
  final int views;
  final double revenue;

  const ReportCampaignSummary({
    this.total = 0,
    this.views = 0,
    this.revenue = 0,
  });

  factory ReportCampaignSummary.fromJson(Map<String, dynamic> j) =>
      ReportCampaignSummary(
        total: _i(j['total']),
        views: _i(j['views']),
        revenue: _d(j['revenue']),
      );
}

class ReportBrandRevenue {
  final String brand;
  final double revenue;
  final int campaigns;

  const ReportBrandRevenue({
    required this.brand,
    this.revenue = 0,
    this.campaigns = 0,
  });

  factory ReportBrandRevenue.fromJson(Map<String, dynamic> j) =>
      ReportBrandRevenue(
        brand: _s(j['brand']),
        revenue: _d(j['revenue']),
        campaigns: _i(j['campaigns']),
      );
}

/// One product in one month (product_monthly_sales).
class ReportProductMonth {
  final String month; // 2026-11
  final int productId;
  final String name;
  final double quantity;
  final double revenue;

  const ReportProductMonth({
    required this.month,
    required this.productId,
    required this.name,
    this.quantity = 0,
    this.revenue = 0,
  });

  factory ReportProductMonth.fromJson(Map<String, dynamic> j) =>
      ReportProductMonth(
        month: _s(j['month_key']),
        productId: _i(j['product_id']),
        name: _s(j['product_name']),
        quantity: _d(j['quantity']),
        revenue: _d(j['revenue']),
      );
}

/// One month of salesforce activity (monthly_salesman_performance).
class ReportSalesmanMonth {
  final String month; // 2026-11
  final String label; // Nov 2026
  final int orders;
  final double revenue;
  final int visits;
  final double collection;

  const ReportSalesmanMonth({
    required this.month,
    required this.label,
    this.orders = 0,
    this.revenue = 0,
    this.visits = 0,
    this.collection = 0,
  });

  factory ReportSalesmanMonth.fromJson(Map<String, dynamic> j) =>
      ReportSalesmanMonth(
        month: _s(j['month']),
        label: _s(j['label']),
        orders: _i(j['total_orders']),
        revenue: _d(j['total_revenue']),
        visits: _i(j['total_visits']),
        collection: _d(j['total_collection']),
      );
}

class DistributorReport {
  final String periodLabel;
  final ReportSummary summary;
  final List<ReportRetailerSales> topRetailersBySales;
  final List<ReportRetailerOutstanding> topRetailersByOutstanding;
  final List<ReportProduct> fastestProducts;
  final List<ReportMonth> months;
  final ReportSalesforce salesforce;
  final List<ReportSalesman> topSalesmen;
  final List<ReportCampaign> topCampaigns;
  final ReportCampaignSummary campaignSummary;
  final List<ReportBrandRevenue> campaignRevenueByBrand;
  final List<ReportProductMonth> productMonthlySales;
  final List<ReportSalesmanMonth> monthlySalesmanPerformance;
  final List<String> warnings;

  const DistributorReport({
    this.periodLabel = '',
    this.summary = const ReportSummary(),
    this.topRetailersBySales = const [],
    this.topRetailersByOutstanding = const [],
    this.fastestProducts = const [],
    this.months = const [],
    this.salesforce = const ReportSalesforce(),
    this.topSalesmen = const [],
    this.topCampaigns = const [],
    this.campaignSummary = const ReportCampaignSummary(),
    this.campaignRevenueByBrand = const [],
    this.productMonthlySales = const [],
    this.monthlySalesmanPerformance = const [],
    this.warnings = const [],
  });

  factory DistributorReport.fromJson(Map<String, dynamic> j) {
    Map<String, dynamic> m(dynamic v) =>
        v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
    return DistributorReport(
      periodLabel: _s(m(j['filters'])['period_label']),
      summary: ReportSummary.fromJson(m(j['summary'])),
      topRetailersBySales:
          _list(j['top_retailers_by_sales'], ReportRetailerSales.fromJson),
      topRetailersByOutstanding: _list(
          j['top_retailers_by_outstanding'], ReportRetailerOutstanding.fromJson),
      fastestProducts:
          _list(j['fastest_selling_products'], ReportProduct.fromJson),
      months:
          _list(j['monthly_sales_vs_outstanding'], ReportMonth.fromJson),
      salesforce: ReportSalesforce.fromJson(m(j['salesforce_summary'])),
      topSalesmen: _list(j['top_salesmen'], ReportSalesman.fromJson),
      topCampaigns: _list(j['top_campaigns'], ReportCampaign.fromJson),
      campaignSummary: ReportCampaignSummary.fromJson(m(j['campaign_summary'])),
      campaignRevenueByBrand: _list(
          j['campaign_revenue_by_brand'], ReportBrandRevenue.fromJson),
      productMonthlySales:
          _list(j['product_monthly_sales'], ReportProductMonth.fromJson),
      monthlySalesmanPerformance: _list(
          j['monthly_salesman_performance'], ReportSalesmanMonth.fromJson),
      warnings: [
        if (j['data_warnings'] is List)
          for (final w in j['data_warnings'] as List) w.toString(),
      ],
    );
  }
}