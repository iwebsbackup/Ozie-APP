int _dppInt(dynamic v) {
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? ''}') ?? 0;
}

double _dppDouble(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse('${v ?? ''}') ?? 0;
}

String _dppStr(dynamic v) => (v ?? '').toString().trim();

bool _dppBool(dynamic v) {
  if (v is bool) return v;
  final s = '${v ?? ''}'.trim().toLowerCase();
  return s == '1' || s == 'true' || s == 'yes';
}

Map<String, dynamic> _dppMap(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

/// One pending payment / invoice row from GET v1/distributor/pending-payments.
class DistributorPendingPaymentItem {
  final int id;
  final int orderId;
  final String invoiceNumber;
  final String invoiceDate;
  final String dueDate;
  final String paymentStatus;
  final String statusLabel;
  final String paymentMethod;
  final double totalAmount;
  final double paidAmount;
  final double dueAmount;
  final bool isOverdue;
  final int retailerId;
  final String retailerName;
  final String shopName;
  final String retailerMobile;
  final String retailerCity;
  final String retailerCode;
  final String invoicePdfUrl;

  const DistributorPendingPaymentItem({
    required this.id,
    this.orderId = 0,
    this.invoiceNumber = '',
    this.invoiceDate = '',
    this.dueDate = '',
    this.paymentStatus = 'Pending',
    this.statusLabel = '',
    this.paymentMethod = '',
    this.totalAmount = 0,
    this.paidAmount = 0,
    this.dueAmount = 0,
    this.isOverdue = false,
    this.retailerId = 0,
    this.retailerName = '',
    this.shopName = '',
    this.retailerMobile = '',
    this.retailerCity = '',
    this.retailerCode = '',
    this.invoicePdfUrl = '',
  });

  factory DistributorPendingPaymentItem.fromJson(Map<String, dynamic> j) {
    final r = _dppMap(j['retailer']);
    final payment = _dppMap(j['payment']);
    final invoice = _dppMap(j['invoice']);

    final id = _dppInt(j['invoice_id'] ?? j['id'] ?? invoice['id']);
    final total = _dppDouble(
      j['invoice_total'] ??
          j['subtotal'] ??
          j['total'] ??
          j['total_amount'] ??
          j['amount'],
    );
    final paid = _dppDouble(j['paid_amount'] ?? payment['paid_amount']);
    final rawDue = _dppDouble(
      j['due_amount'] ??
          j['outstanding_amount'] ??
          j['pending_amount'] ??
          payment['due_amount'],
    );
    final status = _dppStr(
      j['payment_status'] ?? payment['status'] ?? 'Pending',
    );
    final due = (rawDue <= 0 &&
            total > paid &&
            status.toLowerCase() != 'paid' &&
            status.toLowerCase() != 'cancelled')
        ? (total - paid)
        : rawDue;

    final rawDueDate = _dppStr(j['due_date']);
    final dueDate = rawDueDate == '0000-00-00' ? '' : rawDueDate;
    final overdue = _dppBool(j['is_overdue']);
    final rawLabel = _dppStr(j['status_label']);
    final label = rawLabel.isNotEmpty
        ? rawLabel
        : (overdue ? 'Overdue' : (status.isEmpty ? 'Pending' : status));

    return DistributorPendingPaymentItem(
      id: id,
      orderId: _dppInt(j['order_id']),
      invoiceNumber: _dppStr(j['invoice_number'] ?? invoice['invoice_number']),
      invoiceDate: _dppStr(j['invoice_date'] ?? j['created_at']),
      dueDate: dueDate,
      paymentStatus: status.isEmpty ? 'Pending' : status,
      statusLabel: label,
      paymentMethod: _dppStr(j['payment_method'] ?? payment['method']),
      totalAmount: total,
      paidAmount: paid,
      dueAmount: due,
      isOverdue: overdue || label.toLowerCase() == 'overdue',
      retailerId: _dppInt(j['retailer_id'] ?? r['id']),
      retailerName: _dppStr(j['retailer_name'] ?? r['name']),
      shopName: _dppStr(j['shop_name'] ?? r['shop_name']),
      retailerMobile: _dppStr(
        j['retailer_mobile'] ?? j['mobile'] ?? r['mobile'],
      ),
      retailerCity: _dppStr(j['retailer_city'] ?? j['city'] ?? r['city']),
      retailerCode: _dppStr(j['retailer_code'] ?? r['retailer_code']),
      invoicePdfUrl: _dppStr(
        j['invoice_pdf_url'] ?? j['pdf_url'] ?? invoice['pdf_url'],
      ),
    );
  }

  String get retailer {
    if (shopName.isNotEmpty) return shopName;
    if (retailerName.isNotEmpty) return retailerName;
    return 'Retailer';
  }

  String get title => invoiceNumber.isNotEmpty ? invoiceNumber : 'Invoice #$id';
  bool get isPaid => paymentStatus.toLowerCase() == 'paid';
  bool get isPartial => paidAmount > 0 && dueAmount > 0.01;
  bool get canCollect =>
      id > 0 &&
      !isPaid &&
      dueAmount > 0.01 &&
      paymentStatus.toLowerCase() != 'cancelled';
}

/// Page response of GET v1/distributor/pending-payments.
class DistributorPendingPaymentsPage {
  final double totalAmount;
  final int totalCount;
  final int overdueCount;
  final double overdueAmount;
  final int page;
  final int totalPages;
  final List<DistributorPendingPaymentItem> items;

  const DistributorPendingPaymentsPage({
    this.totalAmount = 0,
    this.totalCount = 0,
    this.overdueCount = 0,
    this.overdueAmount = 0,
    this.page = 1,
    this.totalPages = 1,
    this.items = const [],
  });

  factory DistributorPendingPaymentsPage.fromJson(Map<String, dynamic> j) {
    final s = _dppMap(j['summary']);
    final pg = _dppMap(j['pagination']);
    final rawList = j['pending_payments'] ??
        j['invoices'] ??
        j['payments'] ??
        j['items'] ??
        j['records'] ??
        j['list'] ??
        j['rows'] ??
        (j['data'] is List ? j['data'] : null);
    final list = rawList is List ? rawList : const [];
    final items = list
        .whereType<Map>()
        .map((e) =>
            DistributorPendingPaymentItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final parsedPage = _dppInt(pg['page'] ?? pg['current_page'] ?? j['page']);
    final parsedTotal = _dppInt(
      s['total_pending_count'] ??
          s['pending_payments_count'] ??
          s['pending_invoice_count'] ??
          s['total_count'] ??
          s['total'] ??
          pg['total'] ??
          pg['total_items'] ??
          pg['total_records'] ??
          j['total'],
    );
    final limit = _dppInt(pg['limit']);
    var parsedPages = _dppInt(pg['total_pages']);
    if (parsedPages < 1 && parsedTotal > 0 && limit > 0) {
      parsedPages = (parsedTotal / limit).ceil();
    }

    final parsedAmount = _dppDouble(
      s['total_pending_amount'] ??
          s['pending_payments_amount'] ??
          s['outstanding_total'] ??
          s['total_due'] ??
          s['due_amount'] ??
          s['total_amount'] ??
          j['total_pending_amount'] ??
          j['outstanding_total'],
    );

    final parsedOverdueCount = _dppInt(
      s['overdue_count'] ?? s['overdue_invoice_count'],
    );
    final parsedOverdueAmount = _dppDouble(
      s['overdue_amount'] ?? s['overdue_total'],
    );

    return DistributorPendingPaymentsPage(
      totalAmount: parsedAmount == 0 && items.isNotEmpty
          ? items.fold(0.0, (sum, item) => sum + item.dueAmount)
          : parsedAmount,
      totalCount:
          parsedTotal == 0 && items.isNotEmpty ? items.length : parsedTotal,
      overdueCount: parsedOverdueCount,
      overdueAmount: parsedOverdueAmount,
      page: parsedPage < 1 ? 1 : parsedPage,
      totalPages: parsedPages < 1 ? 1 : parsedPages,
      items: items,
    );
  }
}
