/// Models for the distributor management APIs:
/// retailers, payments (invoices), support tickets, notifications, salesmen.
library;

double _d(dynamic v) => v == null ? 0 : (double.tryParse('$v') ?? 0);
int _i(dynamic v) => v == null ? 0 : (int.tryParse('$v') ?? 0);
String _s(dynamic v) => v == null ? '' : v.toString().trim();
bool _b(dynamic v) =>
    v == true || '$v' == '1' || '$v'.toLowerCase() == 'true';
Map<String, dynamic> _m(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(dynamic v) => [
      if (v is List)
        for (final e in v)
          if (e is Map) Map<String, dynamic>.from(e),
    ];

class PagerInfo {
  final int page;
  final int totalPages;
  final int total;
  const PagerInfo({this.page = 1, this.totalPages = 1, this.total = 0});

  bool get hasNext => page < totalPages;

  factory PagerInfo.fromJson(dynamic j) {
    final m = _m(j);
    return PagerInfo(
      page: _i(m['page']) < 1 ? 1 : _i(m['page']),
      totalPages: _i(m['total_pages']) < 1 ? 1 : _i(m['total_pages']),
      total: _i(m['total']),
    );
  }
}

// ───────────────────────────── Retailers ─────────────────────────────

class RetailerItem {
  final int id;
  final int userId;
  final String name;
  final String shopName;
  final String code;
  final String mobile;
  final String email;
  final String address;
  final String city;
  final String state;
  final String pincode;
  final String gst;
  final String pan;
  final String photoUrl;
  final String status;
  final String category;
  final double creditLimit;
  final double creditDuration;
  final double discount;
  final double currentBalance;
  final double overdueAmount;
  final double monthlyPurchase;
  final String lastOrderDate;
  final double lastOrderAmount;
  final String lastOrderStatus;
  final String salesmanName;
  final String dateReg;
  final int totalOrders;
  final double lifetimeOrderValue;
  final bool hasLoggedIn;

  const RetailerItem({
    required this.id,
    this.userId = 0,
    this.name = '',
    this.shopName = '',
    this.code = '',
    this.mobile = '',
    this.email = '',
    this.address = '',
    this.city = '',
    this.state = '',
    this.pincode = '',
    this.gst = '',
    this.pan = '',
    this.photoUrl = '',
    this.status = '',
    this.category = '',
    this.creditLimit = 0,
    this.creditDuration = 0,
    this.discount = 0,
    this.currentBalance = 0,
    this.overdueAmount = 0,
    this.monthlyPurchase = 0,
    this.lastOrderDate = '',
    this.lastOrderAmount = 0,
    this.lastOrderStatus = '',
    this.salesmanName = '',
    this.dateReg = '',
    this.totalOrders = 0,
    this.lifetimeOrderValue = 0,
    this.hasLoggedIn = false,
  });

  factory RetailerItem.fromJson(Map<String, dynamic> j) => RetailerItem(
        id: _i(j['id']),
        userId: _i(j['user_id']),
        name: _s(j['name']),
        shopName: _s(j['shop_name']),
        code: _s(j['retailer_code']),
        mobile: _s(j['mobile']),
        email: _s(j['email']),
        address: _s(j['address']),
        city: _s(j['city']),
        state: _s(j['state']),
        pincode: _s(j['pincode']),
        gst: _s(j['gst']),
        pan: _s(j['pan']),
        photoUrl: _s(j['photo_url']),
        status: _s(j['status']),
        category: _s(j['category']),
        creditLimit: _d(j['credit_limit']),
        creditDuration: _d(j['credit_duration']),
        discount: _d(j['discount']),
        currentBalance: _d(j['current_balance']),
        overdueAmount: _d(j['overdue_amount']),
        monthlyPurchase: _d(j['monthly_purchase']),
        lastOrderDate: _s(j['last_order_date']),
        lastOrderAmount: _d(j['last_order_amount']),
        lastOrderStatus: _s(j['last_order_status']),
        salesmanName: _s(j['salesman_name']),
        dateReg: _s(j['date_reg']),
        totalOrders: _i(j['total_orders']),
        lifetimeOrderValue: _d(j['lifetime_order_value']),
        hasLoggedIn: _b(j['has_logged_in']),
      );

  String get title => shopName.isNotEmpty ? shopName : name;
  bool get isActive => status.toLowerCase() == 'active';
  String get place => [city, state].where((e) => e.isNotEmpty).join(', ');
}

class RetailerPage {
  final int total;
  final int active;
  final int inactive;
  final double currentBalance;
  final double overdueAmount;
  final List<RetailerItem> items;
  final PagerInfo page;
  final bool canAdd;

  const RetailerPage({
    this.total = 0,
    this.active = 0,
    this.inactive = 0,
    this.currentBalance = 0,
    this.overdueAmount = 0,
    this.items = const [],
    this.page = const PagerInfo(),
    this.canAdd = true,
  });

  factory RetailerPage.fromJson(Map<String, dynamic> j) {
    final s = _m(j['summary']);
    return RetailerPage(
      total: _i(s['total']),
      active: _i(s['active']),
      inactive: _i(s['inactive']),
      currentBalance: _d(s['current_balance']),
      overdueAmount: _d(s['overdue_amount']),
      items: _list(j['retailers']).map(RetailerItem.fromJson).toList(),
      page: PagerInfo.fromJson(j['pagination']),
      canAdd: j['permissions'] is Map
          ? _b(_m(j['permissions'])['can_add'])
          : true,
    );
  }
}

// ───────────────────────────── Payments ─────────────────────────────

class InvoiceItem {
  final int id;
  final int orderId;
  final String invoiceNumber;
  final String invoiceDate;
  final String paymentStatus;
  final String statusLabel;
  final String paymentMethod;
  final double subtotal;
  final double paidAmount;
  final double dueAmount;
  final String dueDate;
  final bool isOverdue;
  final String retailerName;
  final String shopName;
  final String retailerMobile;
  final String retailerCity;
  final String retailerCode;

  const InvoiceItem({
    required this.id,
    this.orderId = 0,
    this.invoiceNumber = '',
    this.invoiceDate = '',
    this.paymentStatus = '',
    this.statusLabel = '',
    this.paymentMethod = '',
    this.subtotal = 0,
    this.paidAmount = 0,
    this.dueAmount = 0,
    this.dueDate = '',
    this.isOverdue = false,
    this.retailerName = '',
    this.shopName = '',
    this.retailerMobile = '',
    this.retailerCity = '',
    this.retailerCode = '',
  });

  factory InvoiceItem.fromJson(Map<String, dynamic> j) => InvoiceItem(
        id: _i(j['id']),
        orderId: _i(j['order_id']),
        invoiceNumber: _s(j['invoice_number']),
        invoiceDate: _s(j['invoice_date']),
        paymentStatus: _s(j['payment_status']),
        statusLabel: _s(j['status_label']),
        paymentMethod: _s(j['payment_method']),
        subtotal: _d(j['subtotal']),
        paidAmount: _d(j['paid_amount']),
        dueAmount: _d(j['due_amount']),
        dueDate: _s(j['due_date']),
        isOverdue: _b(j['is_overdue']),
        retailerName: _s(j['retailer_name']),
        shopName: _s(j['shop_name']),
        retailerMobile: _s(j['retailer_mobile']),
        retailerCity: _s(j['retailer_city']),
        retailerCode: _s(j['retailer_code']),
      );

  String get retailer => shopName.isNotEmpty ? shopName : retailerName;
  bool get isPaid => paymentStatus.toLowerCase() == 'paid';
  bool get canCollect => !isPaid && dueAmount > 0.01 &&
      paymentStatus.toLowerCase() != 'cancelled';
  String get label => statusLabel.isNotEmpty ? statusLabel : paymentStatus;
}

class Collection {
  final String invoiceNumber;
  final double amount;
  final String mode;
  final String date;
  const Collection({
    this.invoiceNumber = '',
    this.amount = 0,
    this.mode = '',
    this.date = '',
  });

  factory Collection.fromJson(Map<String, dynamic> j) => Collection(
        invoiceNumber: _s(j['invoice_number']),
        amount: _d(j['amount_paid']),
        mode: _s(j['payment_mode']),
        date: _s(j['payment_date']),
      );
}

/// One DSR collection log (salesman field collection).
class DsrItem {
  final int id;
  final String shopName;
  final String salesmanName;
  final double amount;
  final String mode; // cash / cheque
  final String comments;
  final String visitDate;
  final int invoiceId;
  final String invoiceNumber;
  final String invoiceStatus;
  final bool hasReceipt;

  const DsrItem({
    required this.id,
    this.shopName = '',
    this.salesmanName = '',
    this.amount = 0,
    this.mode = '',
    this.comments = '',
    this.visitDate = '',
    this.invoiceId = 0,
    this.invoiceNumber = '',
    this.invoiceStatus = '',
    this.hasReceipt = false,
  });

  factory DsrItem.fromJson(Map<String, dynamic> j) {
    final receipt = _s(j['receipt']);
    return DsrItem(
      id: _i(j['id']),
      shopName: _s(j['shop_name']),
      salesmanName: _s(j['salesman_name']),
      amount: _d(j['amount']),
      mode: _s(j['collection_type']),
      comments: _s(j['comments']),
      visitDate: _s(j['visit_date']),
      invoiceId: _i(j['invoice_id']),
      invoiceNumber: _s(j['selected_invoice_num']),
      invoiceStatus: _s(j['target_invoice_status']),
      hasReceipt: receipt.isNotEmpty && receipt != '[]',
    );
  }

  bool get isLinked => invoiceId > 0;
  bool get isPaid => invoiceStatus.toLowerCase() == 'paid';
  String get modeLabel => mode.isEmpty
      ? ''
      : mode.substring(0, 1).toUpperCase() + mode.substring(1).toLowerCase();
}

class InvoicePage {
  final int invoiceCount;
  final int pendingCount;
  final double paidTotal;
  final double outstandingTotal;
  final int fieldCollectionCount;
  final double fieldCollectionTotal;
  final List<InvoiceItem> items;
  final List<Collection> collections; // reconciled payment ledger
  final List<DsrItem> dsr; // DSR collection logs
  final PagerInfo page;
  final PagerInfo dsrPage;

  const InvoicePage({
    this.invoiceCount = 0,
    this.pendingCount = 0,
    this.paidTotal = 0,
    this.outstandingTotal = 0,
    this.fieldCollectionCount = 0,
    this.fieldCollectionTotal = 0,
    this.items = const [],
    this.collections = const [],
    this.dsr = const [],
    this.page = const PagerInfo(),
    this.dsrPage = const PagerInfo(),
  });

  factory InvoicePage.fromJson(Map<String, dynamic> j) {
    final s = _m(j['summary']);
    return InvoicePage(
      invoiceCount: _i(s['invoice_count']),
      pendingCount: _i(s['pending_invoice_count']),
      paidTotal: _d(s['paid_total']),
      outstandingTotal: _d(s['outstanding_total']),
      fieldCollectionCount: _i(s['field_collection_count']),
      fieldCollectionTotal: _d(s['field_collection_total']),
      items: _list(j['invoices']).map(InvoiceItem.fromJson).toList(),
      collections:
          _list(j['recent_collections']).map(Collection.fromJson).toList(),
      dsr: _list(j['collections']).map(DsrItem.fromJson).toList(),
      page: PagerInfo.fromJson(j['pagination']),
      dsrPage: PagerInfo.fromJson(j['collection_pagination']),
    );
  }
}

// ───────────────────────────── Support tickets ─────────────────────────────

class Ticket {
  final int id;
  final String number;
  final String type;
  final String subject;
  final String description;
  final String orderId;
  final String attachmentUrl;
  final String status;
  final String createdAt;
  final String solution;
  final String solvedAt;
  final String rating;

  const Ticket({
    required this.id,
    this.number = '',
    this.type = '',
    this.subject = '',
    this.description = '',
    this.orderId = '',
    this.attachmentUrl = '',
    this.status = '',
    this.createdAt = '',
    this.solution = '',
    this.solvedAt = '',
    this.rating = '',
  });

  factory Ticket.fromJson(Map<String, dynamic> j) => Ticket(
        id: _i(j['id']),
        number: _s(j['ticket_number']),
        type: _s(j['ticket_type']),
        subject: _s(j['subject']),
        description: _s(j['description']),
        orderId: _s(j['order_id']),
        attachmentUrl: _s(j['attachment_url']),
        status: _s(j['status']),
        createdAt: _s(j['created_at']),
        solution: _s(j['solution_comment']),
        solvedAt: _s(j['solved_at']),
        rating: _s(j['satisfaction_rating']),
      );

  bool get isSolved => status.toLowerCase() == 'solved';
  bool get canRate => isSolved && rating.isEmpty;
}

class TicketPage {
  final int open;
  final int pending;
  final int solved;
  final List<Ticket> items;
  final PagerInfo page;

  const TicketPage({
    this.open = 0,
    this.pending = 0,
    this.solved = 0,
    this.items = const [],
    this.page = const PagerInfo(),
  });

  factory TicketPage.fromJson(Map<String, dynamic> j) {
    final s = _m(j['summary']);
    return TicketPage(
      open: _i(s['open_count']),
      pending: _i(s['pending_count']),
      solved: _i(s['solved_count']),
      items: _list(j['tickets']).map(Ticket.fromJson).toList(),
      page: PagerInfo.fromJson(j['pagination']),
    );
  }
}

// ───────────────────────────── Notifications ─────────────────────────────

class AppNotice {
  final int id;
  final String type;
  final String message;
  final int? relatedId;
  final bool isRead;
  final bool isMutable;
  final String createdAt;

  const AppNotice({
    required this.id,
    this.type = '',
    this.message = '',
    this.relatedId,
    this.isRead = false,
    this.isMutable = true,
    this.createdAt = '',
  });

  factory AppNotice.fromJson(Map<String, dynamic> j) => AppNotice(
        id: _i(j['id']),
        type: _s(j['type']),
        message: _s(j['message']),
        relatedId: j['related_id'] == null ? null : _i(j['related_id']),
        isRead: _b(j['is_read']),
        isMutable: j['is_mutable'] == null ? true : _b(j['is_mutable']),
        createdAt: _s(j['created_at']),
      );

  AppNotice copyWith({bool? isRead}) => AppNotice(
        id: id,
        type: type,
        message: message,
        relatedId: relatedId,
        isRead: isRead ?? this.isRead,
        isMutable: isMutable,
        createdAt: createdAt,
      );
}

class NoticePage {
  final int unread;
  final int total;
  final List<AppNotice> items;
  final PagerInfo page;

  const NoticePage({
    this.unread = 0,
    this.total = 0,
    this.items = const [],
    this.page = const PagerInfo(),
  });

  factory NoticePage.fromJson(Map<String, dynamic> j) {
    final s = _m(j['summary']);
    return NoticePage(
      unread: _i(s['unread_count']),
      total: _i(s['total']),
      items: _list(j['notifications']).map(AppNotice.fromJson).toList(),
      page: PagerInfo.fromJson(j['pagination']),
    );
  }
}

// ───────────────────────────── Salesmen ─────────────────────────────

class SalesmanItem {
  final int id;
  final String code;
  final String name;
  final String email;
  final String mobile;
  final String city;
  final String state;
  final String postName;
  final String status;
  final String beatRoute;
  final String routeDays;
  final String photoUrl;
  final bool hasLoggedIn;
  final int assignedRetailers;
  final int todayVisits;
  final double todayCollections;

  const SalesmanItem({
    required this.id,
    this.code = '',
    this.name = '',
    this.email = '',
    this.mobile = '',
    this.city = '',
    this.state = '',
    this.postName = '',
    this.status = '',
    this.beatRoute = '',
    this.routeDays = '',
    this.photoUrl = '',
    this.hasLoggedIn = false,
    this.assignedRetailers = 0,
    this.todayVisits = 0,
    this.todayCollections = 0,
  });

  factory SalesmanItem.fromJson(Map<String, dynamic> j) => SalesmanItem(
        id: _i(j['id']),
        code: _s(j['salesmanid']),
        name: _s(j['name']),
        email: _s(j['email']),
        mobile: _s(j['mobile']),
        city: _s(j['city']),
        state: _s(j['state']),
        postName: _s(j['post_name']),
        status: _s(j['status']),
        beatRoute: _s(j['beat_route_code']),
        routeDays: _s(j['route_days']),
        photoUrl: _s(j['photo_url']),
        hasLoggedIn: _b(j['has_logged_in']),
        assignedRetailers: _i(j['assigned_retailers']),
        todayVisits: _i(j['today_visits']),
        todayCollections: _d(j['today_collections']),
      );

  bool get isActive => status.toLowerCase() == 'active';
  String get place => [city, state].where((e) => e.isNotEmpty).join(', ');
}

class SalesmanPage {
  final int total; // filtered total (search / status)
  final int? teamTotal; // whole team, from summary.all_total
  final int? active; // whole team, from summary.active
  final int? inactive; // whole team, from summary.inactive
  final List<SalesmanItem> items;
  final PagerInfo page;

  const SalesmanPage({
    this.total = 0,
    this.teamTotal,
    this.active,
    this.inactive,
    this.items = const [],
    this.page = const PagerInfo(),
  });

  factory SalesmanPage.fromJson(Map<String, dynamic> j) {
    final sm = _m(j['summary']);
    int? opt(String k) => sm.containsKey(k) ? _i(sm[k]) : null;
    return SalesmanPage(
      total: _i(sm['total']),
      teamTotal: opt('all_total'),
      active: opt('active'),
      inactive: opt('inactive'),
      items: _list(j['salesmen']).map(SalesmanItem.fromJson).toList(),
      page: PagerInfo.fromJson(j['pagination']),
    );
  }
}


// ───────────────────────────── Create invoice ─────────────────────────────

class InvoiceRetailer {
  final int retailerId; // user_id, sent back as retailer_id
  final String name;
  final String shopName;
  final String mobile;
  final String address;
  final String city;
  final String state;
  final String pincode;
  final int salesmanId;
  final String salesmanName;

  const InvoiceRetailer({
    required this.retailerId,
    this.name = '',
    this.shopName = '',
    this.mobile = '',
    this.address = '',
    this.city = '',
    this.state = '',
    this.pincode = '',
    this.salesmanId = 0,
    this.salesmanName = '',
  });

  factory InvoiceRetailer.fromJson(Map<String, dynamic> j) => InvoiceRetailer(
        retailerId: _i(j['retailer_id']),
        name: _s(j['name']),
        shopName: _s(j['shop_name']),
        mobile: _s(j['mobile']),
        address: _s(j['address']),
        city: _s(j['city']),
        state: _s(j['state']),
        pincode: _s(j['pincode']),
        salesmanId: _i(j['salesman_id']),
        salesmanName: _s(j['salesman_name']),
      );

  String get title => shopName.isNotEmpty ? shopName : name;
  String get subtitle => [
        if (shopName.isNotEmpty && name.isNotEmpty) name,
        if (mobile.isNotEmpty) mobile,
      ].join(' · ');
}

class InvoiceProduct {
  final int id;
  final String name;
  final double price;
  const InvoiceProduct({required this.id, this.name = '', this.price = 0});

  factory InvoiceProduct.fromJson(Map<String, dynamic> j) => InvoiceProduct(
        id: _i(j['id']),
        name: _s(j['name']),
        price: _d(j['price']),
      );
}

class InvoiceFormData {
  final List<InvoiceRetailer> retailers;
  final List<InvoiceProduct> products;
  const InvoiceFormData(
      {this.retailers = const [], this.products = const []});

  factory InvoiceFormData.fromJson(Map<String, dynamic> j) => InvoiceFormData(
        retailers:
            _list(j['retailers']).map(InvoiceRetailer.fromJson).toList(),
        products: _list(j['products']).map(InvoiceProduct.fromJson).toList(),
      );
}

class CreatedInvoice {
  final int orderId;
  final int invoiceId;
  final String invoiceNumber;
  final String retailerName;
  final double subtotal;
  final String paymentStatus;
  final String paymentMethod;

  const CreatedInvoice({
    this.orderId = 0,
    this.invoiceId = 0,
    this.invoiceNumber = '',
    this.retailerName = '',
    this.subtotal = 0,
    this.paymentStatus = '',
    this.paymentMethod = '',
  });

  factory CreatedInvoice.fromJson(Map<String, dynamic> j) => CreatedInvoice(
        orderId: _i(j['order_id']),
        invoiceId: _i(j['invoice_id']),
        invoiceNumber: _s(j['invoice_number']),
        retailerName: _s(j['retailer_name']),
        subtotal: _d(j['subtotal']),
        paymentStatus: _s(j['payment_status']),
        paymentMethod: _s(j['payment_method']),
      );
}

// ───────────────────────────── Broadcast ─────────────────────────────

class BroadcastItem {
  final int id;
  final String targetMode;
  final String targetCategories;
  final int recipientCount;
  final String title;
  final String body;
  final String url;
  final String photoUrl;
  final String videoUrl;
  final double? latitude;
  final double? longitude;
  final String locationAddress;
  final String locationUrl;
  final String createdAt;

  const BroadcastItem({
    required this.id,
    this.targetMode = 'category',
    this.targetCategories = '',
    this.recipientCount = 0,
    this.title = '',
    this.body = '',
    this.url = '',
    this.photoUrl = '',
    this.videoUrl = '',
    this.latitude,
    this.longitude,
    this.locationAddress = '',
    this.locationUrl = '',
    this.createdAt = '',
  });

  factory BroadcastItem.fromJson(Map<String, dynamic> j) => BroadcastItem(
        id: _i(j['id']),
        targetMode: _s(j['target_mode']),
        targetCategories: _s(j['target_categories']),
        recipientCount: _i(j['recipient_count']),
        title: _s(j['title']),
        body: _s(j['body']).isNotEmpty ? _s(j['body']) : _s(j['message']),
        url: _s(j['url']),
        photoUrl: _s(j['photo_url']),
        videoUrl: _s(j['video_url']),
        latitude: j['latitude'] == null ? null : _d(j['latitude']),
        longitude: j['longitude'] == null ? null : _d(j['longitude']),
        locationAddress: _s(j['location_address']),
        locationUrl: _s(j['location_url']),
        createdAt: _s(j['created_at']),
      );
}

class BroadcastOverview {
  final Map<String, int> categoryCounts;
  final List<BroadcastItem> items;

  const BroadcastOverview({
    this.categoryCounts = const {},
    this.items = const [],
  });

  factory BroadcastOverview.fromJson(Map<String, dynamic> j) {
    final counts = <String, int>{};
    final rawCounts = _m(j['category_counts']);
    rawCounts.forEach((k, v) => counts[k] = _i(v));
    return BroadcastOverview(
      categoryCounts: counts,
      items: _list(j['broadcasts']).map(BroadcastItem.fromJson).toList(),
    );
  }
}

class BroadcastSendResult {
  final int broadcastId;
  final int recipientCount;
  final String message;

  const BroadcastSendResult({
    this.broadcastId = 0,
    this.recipientCount = 0,
    this.message = '',
  });
}