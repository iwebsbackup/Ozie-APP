/// Models for:
///   GET  v1/distributor/orders    (approved orders)
///   GET  v1/distributor/dispatch  (paid + approved orders, pending/dispatched)
///   POST v1/distributor/dispatch  (mark dispatched)
library;

double _d(dynamic v) => v == null ? 0 : (double.tryParse('$v') ?? 0);
int _i(dynamic v) => v == null ? 0 : (int.tryParse('$v') ?? 0);
String _s(dynamic v) => v == null ? '' : v.toString();
String? _sn(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

Map<String, dynamic> _m(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

class FulfillPagination {
  final int page;
  final int limit;
  final int total;
  final int totalPages;
  final bool hasMore;
  const FulfillPagination({
    required this.page,
    required this.limit,
    required this.total,
    required this.totalPages,
    required this.hasMore,
  });

  factory FulfillPagination.fromJson(Map<String, dynamic> j) =>
      FulfillPagination(
        page: _i(j['page']),
        limit: _i(j['limit']),
        total: _i(j['total']),
        totalPages: _i(j['total_pages']),
        hasMore: j['has_more'] == true,
      );
}

class FulfillOrder {
  final int orderId;
  final String? orderNumber;
  final String? invoiceNumber;
  final String invoiceStatus;
  final String orderStatus;

  final String retailerName;
  final String? retailerMobile;
  final String? city;
  final String? state;

  final double total;
  final String paymentStatus;
  final String? paymentMethod;
  final double? paidAmount;
  final double? dueAmount;

  final String dispatchStatus; // Pending | Dispatched
  final String packingStatus;
  final String? warehouse;
  final String? carrier;
  final String? trackingNumber;
  final String? eta;
  final String? dispatchedAt;

  final bool invoiceAvailable;
  final String? invoicePdfUrl;

  final int itemsCount;
  final String? createdAt;

  const FulfillOrder({
    required this.orderId,
    required this.orderNumber,
    required this.invoiceNumber,
    required this.invoiceStatus,
    required this.orderStatus,
    required this.retailerName,
    required this.retailerMobile,
    required this.city,
    required this.state,
    required this.total,
    required this.paymentStatus,
    required this.paymentMethod,
    required this.paidAmount,
    required this.dueAmount,
    required this.dispatchStatus,
    required this.packingStatus,
    required this.warehouse,
    required this.carrier,
    required this.trackingNumber,
    required this.eta,
    required this.dispatchedAt,
    required this.invoiceAvailable,
    required this.invoicePdfUrl,
    required this.itemsCount,
    required this.createdAt,
  });

  /// Invoice no. if present, else order no., else #id.
  String get title => invoiceNumber ?? orderNumber ?? '#$orderId';

  bool get isDispatched => dispatchStatus.toLowerCase() == 'dispatched';
  bool get isPaid => paymentStatus.toLowerCase() == 'paid';

  /// Dispatch allowed only for approved + paid + not yet dispatched.
  bool get canDispatch =>
      invoiceStatus.toLowerCase() == 'approved' && isPaid && !isDispatched;

  factory FulfillOrder.fromJson(Map<String, dynamic> j) {
    final r = _m(j['retailer']);
    final p = _m(j['payment']);
    final d = _m(j['dispatch']);
    final inv = _m(j['invoice']);
    return FulfillOrder(
      orderId: _i(j['order_id'] ?? j['id']),
      orderNumber: _sn(j['order_number']),
      invoiceNumber: _sn(j['invoice_number']),
      invoiceStatus: _s(j['invoice_status']),
      orderStatus: _s(j['order_status']),
      retailerName: _sn(r['name']) ?? 'Retailer',
      retailerMobile: _sn(r['mobile']),
      city: _sn(r['city']),
      state: _sn(r['state']),
      total: _d(j['total']),
      paymentStatus: _s(p['status']),
      paymentMethod: _sn(p['method']),
      paidAmount: p['paid_amount'] == null ? null : _d(p['paid_amount']),
      dueAmount: p['due_amount'] == null ? null : _d(p['due_amount']),
      dispatchStatus: _sn(d['status']) ?? 'Pending',
      packingStatus: _sn(d['packing_status']) ?? 'Pending',
      warehouse: _sn(d['warehouse']),
      carrier: _sn(d['carrier']),
      trackingNumber: _sn(d['tracking_number']),
      eta: _sn(d['eta']),
      dispatchedAt: _sn(d['dispatched_at']),
      invoiceAvailable: inv['available'] == true,
      invoicePdfUrl: _sn(inv['pdf_url']),
      itemsCount: _i(j['items_count']),
      createdAt: _sn(j['created_at']),
    );
  }
}

class FulfillPage {
  final List<FulfillOrder> orders;
  final FulfillPagination pagination;
  const FulfillPage({required this.orders, required this.pagination});

  factory FulfillPage.fromJson(Map<String, dynamic> j) => FulfillPage(
        orders: (j['orders'] as List? ?? [])
            .map((e) => FulfillOrder.fromJson(_m(e)))
            .toList(),
        pagination: FulfillPagination.fromJson(_m(j['pagination'])),
      );
}

class DispatchResult {
  final int orderId;
  final String? invoiceNumber;
  final String carrier;
  final String trackingNo;
  final bool notificationCreated;
  const DispatchResult({
    required this.orderId,
    required this.invoiceNumber,
    required this.carrier,
    required this.trackingNo,
    required this.notificationCreated,
  });

  factory DispatchResult.fromJson(Map<String, dynamic> j) => DispatchResult(
        orderId: _i(j['order_id']),
        invoiceNumber: _sn(j['invoice_number']),
        carrier: _s(j['carrier']),
        trackingNo: _s(j['tracking_no']),
        notificationCreated: j['notification_created'] == true,
      );
}
