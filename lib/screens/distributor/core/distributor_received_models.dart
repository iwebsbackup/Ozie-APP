int _drInt(dynamic v) {
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? ''}') ?? 0;
}

double _drDouble(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse('${v ?? ''}') ?? 0;
}

String _drStr(dynamic v) => (v ?? '').toString().trim();

/// data.orders[].tracking
class DistReceivedTracking {
  final String carrier;
  final String trackingNo;
  final String warehouse;
  const DistReceivedTracking(
      {this.carrier = '', this.trackingNo = '', this.warehouse = ''});

  factory DistReceivedTracking.fromJson(Map<String, dynamic> j) =>
      DistReceivedTracking(
        carrier: _drStr(j['carrier']),
        trackingNo: _drStr(j['tracking_no']),
        warehouse: _drStr(j['warehouse']),
      );
}

/// One row of GET v1/distributor/received-history -> data.orders[].
class DistReceivedOrder {
  final int orderId;
  final String invoiceNumber; // display_invoice_number
  final String retailerName;
  final String city;
  final String address;
  final double totalAmount;
  final String paymentMethod;
  final String paymentStatus;
  final String receivedDate;
  final String dispatchedDate;
  final String orderDate;
  final DistReceivedTracking tracking;
  final String invoicePdfUrl;

  const DistReceivedOrder({
    required this.orderId,
    required this.invoiceNumber,
    this.retailerName = '',
    this.city = '',
    this.address = '',
    this.totalAmount = 0,
    this.paymentMethod = '',
    this.paymentStatus = '',
    this.receivedDate = '',
    this.dispatchedDate = '',
    this.orderDate = '',
    this.tracking = const DistReceivedTracking(),
    this.invoicePdfUrl = '',
  });

  factory DistReceivedOrder.fromJson(Map<String, dynamic> j) {
    final id = _drInt(j['order_id'] ?? j['id']);
    final inv = _drStr(j['display_invoice_number']).isNotEmpty
        ? _drStr(j['display_invoice_number'])
        : _drStr(j['invoice_number']);
    return DistReceivedOrder(
      orderId: id,
      invoiceNumber: inv.isEmpty ? 'ORD-$id' : inv,
      retailerName: _drStr(j['retailer_name']),
      city: _drStr(j['city']),
      address: _drStr(j['shipping_address']),
      totalAmount: _drDouble(j['total_amount'] ?? j['order_total']),
      paymentMethod: _drStr(j['payment_method']),
      paymentStatus: _drStr(j['payment_status']),
      receivedDate: _drStr(j['received_date']),
      dispatchedDate: _drStr(j['dispatched_date']),
      orderDate: _drStr(j['order_date']),
      tracking: j['tracking'] is Map
          ? DistReceivedTracking.fromJson(
              Map<String, dynamic>.from(j['tracking'] as Map))
          : const DistReceivedTracking(),
      invoicePdfUrl: _drStr(j['invoice_pdf_url']),
    );
  }
}

/// GET v1/distributor/received-history -> data.
class DistReceivedPage {
  final int totalOrders;
  final int page;
  final int totalPages;
  final List<DistReceivedOrder> orders;

  const DistReceivedPage({
    this.totalOrders = 0,
    this.page = 1,
    this.totalPages = 1,
    this.orders = const [],
  });

  factory DistReceivedPage.fromJson(Map<String, dynamic> j) {
    final pg = j['pagination'] is Map
        ? Map<String, dynamic>.from(j['pagination'] as Map)
        : const <String, dynamic>{};
    final list = j['orders'] is List ? j['orders'] as List : const [];
    final page = _drInt(pg['current_page']);
    final pages = _drInt(pg['total_pages']);
    return DistReceivedPage(
      totalOrders: _drInt(j['total_received_orders']),
      page: page == 0 ? 1 : page,
      totalPages: pages == 0 ? 1 : pages,
      orders: list
          .whereType<Map>()
          .map((e) => DistReceivedOrder.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}
