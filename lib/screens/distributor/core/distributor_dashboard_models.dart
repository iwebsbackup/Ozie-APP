/// Models for GET v1/distributor/dashboard.
library;

double _d(dynamic v) => v == null ? 0 : (double.tryParse('$v') ?? 0);
int _i(dynamic v) => v == null ? 0 : (int.tryParse('$v') ?? 0);
String _s(dynamic v) => v == null ? '' : v.toString();
String? _sn(dynamic v) {
  final s = v?.toString().trim();
  return (s == null || s.isEmpty) ? null : s;
}

class DashboardDistributor {
  final int id;
  final String name;
  final String firstName;
  final String? city;
  final String? state;

  const DashboardDistributor({
    required this.id,
    required this.name,
    required this.firstName,
    this.city,
    this.state,
  });

  String get location => [city, state].whereType<String>().join(', ');

  factory DashboardDistributor.fromJson(Map<String, dynamic> j) =>
      DashboardDistributor(
        id: _i(j['id']),
        name: _s(j['name']),
        firstName: _s(j['first_name']),
        city: _sn(j['city']),
        state: _sn(j['state']),
      );
}

class DashboardSummary {
  final int todayOrders;
  final double todayOrderValue;
  final int pendingDrafts;
  final int dispatchCount;
  final int pendingPaymentsCount;
  final double pendingPaymentsAmount;

  const DashboardSummary({
    this.todayOrders = 0,
    this.todayOrderValue = 0,
    this.pendingDrafts = 0,
    this.dispatchCount = 0,
    this.pendingPaymentsCount = 0,
    this.pendingPaymentsAmount = 0,
  });

  factory DashboardSummary.fromJson(Map<String, dynamic> j) => DashboardSummary(
        todayOrders: _i(j['today_orders']),
        todayOrderValue: _d(j['today_order_value']),
        pendingDrafts: _i(j['pending_drafts']),
        dispatchCount: _i(j['dispatch_count']),
        pendingPaymentsCount: _i(j['pending_payments_count']),
        pendingPaymentsAmount: _d(j['pending_payments_amount']),
      );
}

class DashboardAction {
  final String key;
  final String title;
  final String subtitle;

  const DashboardAction({
    required this.key,
    required this.title,
    required this.subtitle,
  });

  factory DashboardAction.fromJson(Map<String, dynamic> j) => DashboardAction(
        key: _s(j['key']),
        title: _s(j['title']),
        subtitle: _s(j['subtitle']),
      );
}

class DashboardOrder {
  final int orderId;
  final String orderNumber;
  final String? poNumber;
  final String retailerName;
  final String? retailerMobile;
  final String? city;
  final double total;
  final String? paymentStatus;
  final String? createdAt;

  const DashboardOrder({
    required this.orderId,
    required this.orderNumber,
    required this.retailerName,
    required this.total,
    this.poNumber,
    this.retailerMobile,
    this.city,
    this.paymentStatus,
    this.createdAt,
  });

  factory DashboardOrder.fromJson(Map<String, dynamic> j) => DashboardOrder(
        orderId: _i(j['order_id']),
        orderNumber: _s(j['order_number']),
        poNumber: _sn(j['po_number']),
        retailerName: _s(j['retailer_name']),
        retailerMobile: _sn(j['retailer_mobile']),
        city: _sn(j['city']),
        total: _d(j['total']),
        paymentStatus: _sn(j['payment_status']),
        createdAt: _sn(j['created_at']),
      );
}

class DashboardPendingPayment {
  final int invoiceId;
  final String invoiceNumber;
  final int? orderId;
  final String retailerName;
  final String? retailerMobile;
  final String? city;
  final double dueAmount;
  final String? dueDate;
  final bool isOverdue;
  final String statusLabel;

  const DashboardPendingPayment({
    required this.invoiceId,
    required this.invoiceNumber,
    required this.retailerName,
    required this.dueAmount,
    required this.isOverdue,
    required this.statusLabel,
    this.orderId,
    this.retailerMobile,
    this.city,
    this.dueDate,
  });

  factory DashboardPendingPayment.fromJson(Map<String, dynamic> j) =>
      DashboardPendingPayment(
        invoiceId: _i(j['invoice_id']),
        invoiceNumber: _s(j['invoice_number']),
        orderId: j['order_id'] == null ? null : _i(j['order_id']),
        retailerName: _s(j['retailer_name']),
        retailerMobile: _sn(j['retailer_mobile']),
        city: _sn(j['city']),
        dueAmount: _d(j['due_amount']),
        dueDate: _sn(j['due_date']),
        isOverdue: j['is_overdue'] == true || '${j['is_overdue']}' == '1',
        statusLabel: _s(j['status_label']),
      );
}

class DistributorDashboard {
  final DashboardDistributor distributor;
  final DashboardSummary summary;
  final List<DashboardAction> quickActions;
  final List<DashboardOrder> latestOrders;
  final List<DashboardPendingPayment> pendingPayments;

  const DistributorDashboard({
    required this.distributor,
    required this.summary,
    required this.quickActions,
    required this.latestOrders,
    required this.pendingPayments,
  });

  static List<T> _list<T>(
          dynamic v, T Function(Map<String, dynamic>) f) =>
      v is List
          ? v.whereType<Map>().map((e) => f(Map<String, dynamic>.from(e))).toList()
          : <T>[];

  factory DistributorDashboard.fromJson(Map<String, dynamic> j) =>
      DistributorDashboard(
        distributor: DashboardDistributor.fromJson(
            Map<String, dynamic>.from((j['distributor'] as Map?) ?? {})),
        summary: DashboardSummary.fromJson(
            Map<String, dynamic>.from((j['summary'] as Map?) ?? {})),
        quickActions: _list(j['quick_actions'], DashboardAction.fromJson),
        latestOrders:
            _list(j['latest_approved_orders'], DashboardOrder.fromJson),
        pendingPayments:
            _list(j['pending_payments'], DashboardPendingPayment.fromJson),
      );
}
