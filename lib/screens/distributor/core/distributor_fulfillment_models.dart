/// Models for:
///   GET  v1/distributor/orders          (approved orders)
///   GET  v1/distributor/dispatch-orders (approved orders ready / dispatched)
///   POST v1/distributor/dispatch-orders (mark dispatched)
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

  factory FulfillPagination.fromJson(Map<String, dynamic> j) {
    final p = _i(j['page'] ?? j['current_page']);
    final page = p < 1 ? 1 : p;
    final limit = _i(j['limit']);
    final total = _i(j['total'] ?? j['total_items']);
    final tp = _i(j['total_pages']);
    final totalPages = tp < 1 ? 1 : tp;
    final hasMore = j['has_more'] == true ||
        j['has_next'] == true ||
        (tp > 0 && page < totalPages);
    return FulfillPagination(
      page: page,
      limit: limit,
      total: total,
      totalPages: totalPages,
      hasMore: hasMore,
    );
  }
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
  final bool requiresPaidToDispatch;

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
    this.requiresPaidToDispatch = true,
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

  bool get isDispatched {
    final s = dispatchStatus.toLowerCase();
    return s == 'dispatched' || s == 'received';
  }

  bool get isPaid => paymentStatus.toLowerCase() == 'paid';

  /// Dispatch allowed for approved + not yet dispatched (and paid when enforced).
  bool get canDispatch =>
      invoiceStatus.toLowerCase() == 'approved' &&
      !isDispatched &&
      (!requiresPaidToDispatch || isPaid);

  factory FulfillOrder.fromJson(Map<String, dynamic> j) {
    final hasNestedPayment = j['payment'] is Map;
    final r = _m(j['retailer']);
    final p = _m(j['payment']);
    final d = _m(j['dispatch']);
    final inv = _m(j['invoice']);
    final rawPdfUrl = _sn(inv['pdf_url'] ?? j['invoice_pdf']);
    final rawInvStatus = _s(j['invoice_status']);
    // dispatch_orders.php only lists Approved orders and omits invoice_status.
    final invoiceStatus =
        rawInvStatus.isEmpty && !j.containsKey('invoice_status')
            ? 'Approved'
            : rawInvStatus;
    return FulfillOrder(
      orderId: _i(j['order_id'] ?? j['id']),
      orderNumber: _sn(j['order_number'] ?? j['invoice_number']),
      invoiceNumber: _sn(j['invoice_number']),
      invoiceStatus: invoiceStatus,
      orderStatus: _s(j['order_status']),
      retailerName: _sn(r['name'] ?? j['retailer_name']) ?? 'Retailer',
      retailerMobile: _sn(r['mobile'] ?? j['retailer_mobile']),
      city: _sn(r['city'] ?? j['city']),
      state: _sn(r['state'] ?? j['state']),
      total: _d(j['total'] ?? j['total_amount']),
      paymentStatus: _s(p['status'] ?? j['payment_status']),
      paymentMethod: _sn(p['method'] ?? j['payment_method']),
      paidAmount: p['paid_amount'] == null ? null : _d(p['paid_amount']),
      dueAmount: p['due_amount'] == null ? null : _d(p['due_amount']),
      requiresPaidToDispatch: hasNestedPayment,
      dispatchStatus:
          _sn(d['status'] ?? j['dispatch_status']) ?? 'Pending',
      packingStatus: _sn(d['packing_status'] ?? j['packing_status']) ?? 'Pending',
      warehouse: _sn(d['warehouse'] ?? j['warehouse']),
      carrier: _sn(d['carrier'] ?? j['carrier']),
      trackingNumber: _sn(d['tracking_number'] ?? j['tracking_no']),
      eta: _sn(d['eta'] ?? j['eta']),
      dispatchedAt: _sn(d['dispatched_at'] ?? j['dispatched_at']),
      invoiceAvailable: inv['available'] == true || rawPdfUrl != null,
      invoicePdfUrl: rawPdfUrl,
      itemsCount: _i(j['items_count']),
      createdAt: _sn(j['formatted_date'] ?? j['created_at']),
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
