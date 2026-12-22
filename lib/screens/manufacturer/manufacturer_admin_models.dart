import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';

double _maDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse('${value ?? ''}'.replaceAll(',', '').trim()) ?? 0;
}

int _maInt(dynamic value) {
  if (value is num) return value.toInt();
  final raw = '${value ?? ''}'.replaceAll(',', '').trim();
  return int.tryParse(raw) ?? double.tryParse(raw)?.toInt() ?? 0;
}

String _maStr(dynamic value) => value?.toString().trim() ?? '';

bool _maBool(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  final s = _maStr(value).toLowerCase();
  return s == '1' || s == 'true' || s == 'yes' || s == 'active';
}

Map<String, dynamic> _maMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};

dynamic _maFirst(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value != null) {
      if (value is String && value.trim().isEmpty) continue;
      return value;
    }
  }
  return null;
}

List<Map<String, dynamic>> _maRows(dynamic value) => value is List
    ? value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : const [];

String? _maUrl(dynamic value) {
  final raw = _maStr(value);
  if (raw.isEmpty || raw.toLowerCase() == 'null') return null;
  if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
  final origin = Uri.parse(AppConfig.baseUrl).origin;
  if (raw.startsWith('/')) return '$origin$raw';
  if (raw.startsWith('uploads/') || raw.startsWith('upload/')) {
    return '$origin/$raw';
  }
  return '$origin/uploads/$raw';
}

Map<String, dynamic> _maUnwrap(Map<String, dynamic> response) {
  var data = _maMap(response['data'] ?? response);
  if (data['data'] is Map &&
      !data.containsKey('items') &&
      !data.containsKey('rows') &&
      !data.containsKey('transfers') &&
      !data.containsKey('tickets') &&
      !data.containsKey('retailers') &&
      !data.containsKey('salesmen') &&
      !data.containsKey('distributors')) {
    data = _maMap(data['data']);
  }
  return data;
}

List<Map<String, dynamic>> _maExtractList(
  Map<String, dynamic> data,
  Map<String, dynamic> response,
  List<String> keys,
) {
  for (final key in keys) {
    final v = data[key];
    if (v is List) return _maRows(v);
    if (v is Map && v['rows'] is List) return _maRows(v['rows']);
    if (v is Map && v['items'] is List) return _maRows(v['items']);
  }
  final table = _maMap(data['table']);
  if (table['rows'] is List) return _maRows(table['rows']);
  for (final key in keys) {
    final v = response[key];
    if (v is List) return _maRows(v);
  }
  if (response['data'] is List) return _maRows(response['data']);
  return const [];
}

class ManufacturerPager {
  final int page;
  final int limit;
  final int total;
  final int totalPages;
  final bool hasMore;

  const ManufacturerPager({
    this.page = 1,
    this.limit = 20,
    this.total = 0,
    this.totalPages = 1,
    this.hasMore = false,
  });

  factory ManufacturerPager.fromMap(
    Map<String, dynamic> data, {
    required int fallbackPage,
    required int fallbackLimit,
    required int itemCount,
  }) {
    final p = _maMap(_maFirst(data, ['pagination', 'pager', 'meta']));
    final page = _maInt(_maFirst(p, ['page', 'current_page']) ?? data['page']);
    final limit = _maInt(
      _maFirst(p, ['limit', 'per_page']) ?? data['limit'] ?? data['per_page'],
    );
    final total = _maInt(
      _maFirst(p, ['total', 'total_records', 'total_count']) ?? data['total'],
    );
    final totalPages = _maInt(
      _maFirst(p, ['total_pages', 'last_page', 'pages']) ?? data['total_pages'],
    );
    final resolvedPage = page > 0 ? page : fallbackPage;
    final resolvedLimit = limit > 0 ? limit : fallbackLimit;
    final resolvedTotal = total > 0 ? total : itemCount;
    final resolvedPages = totalPages > 0
        ? totalPages
        : (resolvedTotal / resolvedLimit).ceil().clamp(1, 999999);
    final explicitHasMore = _maFirst(p, ['has_more', 'has_next', 'hasMore']);
    final hasMore = explicitHasMore != null
        ? _maBool(explicitHasMore)
        : resolvedPage < resolvedPages;
    return ManufacturerPager(
      page: resolvedPage,
      limit: resolvedLimit,
      total: resolvedTotal,
      totalPages: resolvedPages,
      hasMore: hasMore,
    );
  }
}

// ───────────────── Stock Transfer History ─────────────────

class ManufacturerTransferItem {
  final int productId;
  final String productName;
  final String productCode;
  final String brand;
  final int quantity;
  final double unitPrice;
  final double lineTotal;
  final String? imageUrl;

  const ManufacturerTransferItem({
    this.productId = 0,
    required this.productName,
    this.productCode = '',
    this.brand = '',
    this.quantity = 0,
    this.unitPrice = 0,
    this.lineTotal = 0,
    this.imageUrl,
  });

  factory ManufacturerTransferItem.fromJson(Map<String, dynamic> j) {
    final qty = _maInt(
      _maFirst(j, ['quantity', 'qty', 'requested_qty', 'transfer_qty', 'units', 'cases']),
    );
    final price = _maDouble(
      _maFirst(j, ['unit_price', 'price', 'rate', 'billing_price', 'cost_price']),
    );
    final total = _maDouble(
      _maFirst(j, ['line_total', 'total_price', 'total_amount', 'subtotal', 'amount']),
    );
    return ManufacturerTransferItem(
      productId: _maInt(_maFirst(j, ['product_id', 'id'])),
      productName: _maStr(
        _maFirst(j, ['product_name', 'name', 'title', 'item_name']),
      ),
      productCode: _maStr(_maFirst(j, ['product_code', 'sku', 'code'])),
      brand: _maStr(_maFirst(j, ['brand', 'brand_name'])),
      quantity: qty,
      unitPrice: price,
      lineTotal: total > 0 ? total : (price * qty),
      imageUrl: _maUrl(_maFirst(j, ['image_url', 'product_image', 'image', 'photo'])),
    );
  }
}

class ManufacturerTransferRecord {
  final int id;
  final String transferNumber;
  final int distributorId;
  final String distributorName;
  final String manufacturerName;
  final String fromName;
  final String toName;
  final String status;
  final int totalItems;
  final int totalUnits;
  final double totalAmount;
  final String remarks;
  final String createdAt;
  final String updatedAt;
  final String receivedAt;
  final String? noteUrl;
  final List<ManufacturerTransferItem> items;
  final Map<String, String> extraFields;

  const ManufacturerTransferRecord({
    this.id = 0,
    required this.transferNumber,
    this.distributorId = 0,
    this.distributorName = '',
    this.manufacturerName = '',
    this.fromName = '',
    this.toName = '',
    this.status = '',
    this.totalItems = 0,
    this.totalUnits = 0,
    this.totalAmount = 0,
    this.remarks = '',
    this.createdAt = '',
    this.updatedAt = '',
    this.receivedAt = '',
    this.noteUrl,
    this.items = const [],
    this.extraFields = const {},
  });

  String get displayNumber =>
      transferNumber.isNotEmpty ? transferNumber : 'TRN-$id';

  String get counterpartyName {
    if (distributorName.isNotEmpty) return distributorName;
    if (toName.isNotEmpty) return toName;
    if (fromName.isNotEmpty) return fromName;
    return 'Distributor';
  }

  factory ManufacturerTransferRecord.fromJson(Map<String, dynamic> j) {
    final nestedDist = _maMap(j['distributor']);
    final nestedMfg = _maMap(j['manufacturer']);
    final rawItems = _maFirst(
      j,
      ['items', 'products', 'line_items', 'lines', 'transfer_items'],
    );
    final items = rawItems is List
        ? _maRows(rawItems).map(ManufacturerTransferItem.fromJson).toList()
        : const <ManufacturerTransferItem>[];

    final sumUnits = items.fold<int>(0, (sum, e) => sum + e.quantity);
    final sumAmount = items.fold<double>(0, (sum, e) => sum + e.lineTotal);
    final explicitItems = _maInt(
      _maFirst(j, ['total_items', 'item_count', 'items_count', 'product_count']),
    );
    final explicitUnits = _maInt(
      _maFirst(j, ['total_units', 'total_quantity', 'total_qty', 'quantity', 'qty', 'units']),
    );
    final explicitAmount = _maDouble(
      _maFirst(j, ['total_amount', 'total_value', 'amount', 'value', 'grand_total']),
    );

    final extras = <String, String>{};
    for (final entry in const [
      ('approved_by', 'Approved By'),
      ('approved_at', 'Approved At'),
      ('dispatched_at', 'Dispatched At'),
      ('received_at', 'Received At'),
      ('reference_no', 'Reference #'),
      ('invoice_number', 'Invoice #'),
      ('vehicle_no', 'Vehicle #'),
      ('transport_name', 'Transport'),
      ('city', 'City'),
      ('mobile', 'Mobile'),
    ]) {
      final v = _maStr(j[entry.$1]);
      if (v.isNotEmpty) extras[entry.$2] = v;
    }

    return ManufacturerTransferRecord(
      id: _maInt(_maFirst(j, ['id', 'transfer_id'])),
      transferNumber: _maStr(
        _maFirst(j, [
          'transfer_number',
          'transfer_no',
          'transfer_code',
          'reference_no',
          'display_number',
          'stn_number',
        ]),
      ),
      distributorId: _maInt(
        _maFirst(j, ['distributor_id', 'to_user_id']) ?? nestedDist['id'],
      ),
      distributorName: _maStr(
        _maFirst(j, [
              'distributor_name',
              'company_name',
              'to_name',
              'party_name',
              'destination_name',
            ]) ??
            _maFirst(nestedDist, ['shop_name', 'company_name', 'name']),
      ),
      manufacturerName: _maStr(
        _maFirst(j, ['manufacturer_name', 'from_name', 'source_name']) ??
            _maFirst(nestedMfg, ['name', 'company_name']),
      ),
      fromName: _maStr(_maFirst(j, ['from_name', 'from_location', 'source_name'])),
      toName: _maStr(_maFirst(j, ['to_name', 'to_location', 'destination_name'])),
      status: _maStr(_maFirst(j, ['status', 'transfer_status'])),
      totalItems: explicitItems > 0 ? explicitItems : items.length,
      totalUnits: explicitUnits > 0 ? explicitUnits : sumUnits,
      totalAmount: explicitAmount > 0 ? explicitAmount : sumAmount,
      remarks: _maStr(_maFirst(j, ['remarks', 'notes', 'note', 'reason', 'comment'])),
      createdAt: _maStr(
        _maFirst(j, [
          'created_at_display',
          'transfer_date_display',
          'date_display',
          'created_at',
          'transfer_date',
          'date',
        ]),
      ),
      updatedAt: _maStr(_maFirst(j, ['updated_at_display', 'updated_at'])),
      receivedAt: _maStr(
        _maFirst(j, ['received_at_display', 'received_at', 'completed_at_display', 'completed_at']),
      ),
      noteUrl: _maUrl(
        _maFirst(j, [
          'note_url',
          'delivery_note_url',
          'transfer_note_url',
          'invoice_url',
          'invoice_pdf_url',
          'document_url',
          'pdf_url',
          'stn_url',
          'print_url',
          'slip_url',
          'receipt_url',
          'challan_url',
          'file_url',
        ]),
      ),
      items: items,
      extraFields: extras,
    );
  }
}

class ManufacturerTransferHistoryPage {
  final List<ManufacturerTransferRecord> items;
  final Map<String, dynamic> summary;
  final ManufacturerPager pagination;

  const ManufacturerTransferHistoryPage({
    this.items = const [],
    this.summary = const {},
    this.pagination = const ManufacturerPager(limit: 12),
  });

  int summaryInt(List<String> keys) => _maInt(_maFirst(summary, keys));
  double summaryDouble(List<String> keys) => _maDouble(_maFirst(summary, keys));

  factory ManufacturerTransferHistoryPage.fromResponse(
    Map<String, dynamic> response, {
    int fallbackPage = 1,
    int fallbackLimit = 12,
  }) {
    final data = _maUnwrap(response);
    final rows = _maExtractList(data, response, const [
      'transfers',
      'stock_transfers',
      'history',
      'transfer_history',
      'records',
      'items',
      'rows',
      'list',
    ]);
    final items = rows.map(ManufacturerTransferRecord.fromJson).toList();
    final summary = _maMap(_maFirst(data, ['summary', 'stats', 'overview', 'totals']));
    return ManufacturerTransferHistoryPage(
      items: items,
      summary: summary,
      pagination: ManufacturerPager.fromMap(
        data,
        fallbackPage: fallbackPage,
        fallbackLimit: fallbackLimit,
        itemCount: items.length,
      ),
    );
  }
}

// ───────────────── Support Tickets ─────────────────

class ManufacturerSupportTicket {
  final int id;
  final String ticketNumber;
  final int userId;
  final String userName;
  final String userType;
  final String userMobile;
  final String userEmail;
  final String ticketType;
  final String subject;
  final String description;
  final String orderId;
  final String status;
  final String priority;
  final String solutionComment;
  final String solvedBy;
  final String solvedAt;
  final String satisfactionRating;
  final String? attachmentUrl;
  final String? solutionAttachmentUrl;
  final String createdAt;
  final String updatedAt;

  const ManufacturerSupportTicket({
    this.id = 0,
    required this.ticketNumber,
    this.userId = 0,
    this.userName = '',
    this.userType = '',
    this.userMobile = '',
    this.userEmail = '',
    this.ticketType = '',
    this.subject = '',
    this.description = '',
    this.orderId = '',
    this.status = 'Open',
    this.priority = '',
    this.solutionComment = '',
    this.solvedBy = '',
    this.solvedAt = '',
    this.satisfactionRating = '',
    this.attachmentUrl,
    this.solutionAttachmentUrl,
    this.createdAt = '',
    this.updatedAt = '',
  });

  String get displayNumber =>
      ticketNumber.isNotEmpty ? ticketNumber : 'TK-$id';

  factory ManufacturerSupportTicket.fromJson(Map<String, dynamic> j) =>
      ManufacturerSupportTicket(
        id: _maInt(_maFirst(j, ['id', 'ticket_id'])),
        ticketNumber: _maStr(_maFirst(j, ['ticket_number', 'ticket_no', 'number'])),
        userId: _maInt(j['user_id']),
        userName: _maStr(
          _maFirst(j, ['user_name', 'raised_by', 'customer_name', 'shop_name', 'name']),
        ),
        userType: _maStr(_maFirst(j, ['user_type', 'role', 'account_type'])),
        userMobile: _maStr(_maFirst(j, ['user_mobile', 'mobile', 'phone'])),
        userEmail: _maStr(_maFirst(j, ['user_email', 'email'])),
        ticketType: _maStr(_maFirst(j, ['ticket_type', 'category', 'type'])),
        subject: _maStr(_maFirst(j, ['subject', 'title'])),
        description: _maStr(_maFirst(j, ['description', 'message', 'details'])),
        orderId: _maStr(_maFirst(j, ['order_id', 'order_number', 'invoice_number'])),
        status: _maStr(j['status']).isNotEmpty ? _maStr(j['status']) : 'Open',
        priority: _maStr(j['priority']),
        solutionComment: _maStr(_maFirst(j, ['solution_comment', 'resolution', 'reply'])),
        solvedBy: _maStr(j['solved_by']),
        solvedAt: _maStr(_maFirst(j, ['solved_at_display', 'solved_at'])),
        satisfactionRating: _maStr(_maFirst(j, ['satisfaction_rating', 'rating'])),
        attachmentUrl: _maUrl(_maFirst(j, ['attachment_url', 'attachment'])),
        solutionAttachmentUrl: _maUrl(
          _maFirst(j, ['solution_attachment_url', 'solution_attachment']),
        ),
        createdAt: _maStr(
          _maFirst(j, ['created_at_display', 'date_display', 'created_at', 'date']),
        ),
        updatedAt: _maStr(_maFirst(j, ['updated_at_display', 'updated_at'])),
      );
}

class ManufacturerSupportSummary {
  final int total;
  final int open;
  final int pending;
  final int solved;

  const ManufacturerSupportSummary({
    this.total = 0,
    this.open = 0,
    this.pending = 0,
    this.solved = 0,
  });

  factory ManufacturerSupportSummary.fromJson(Map<String, dynamic> j) =>
      ManufacturerSupportSummary(
        total: _maInt(_maFirst(j, ['total', 'total_tickets', 'all'])),
        open: _maInt(_maFirst(j, ['open_count', 'open'])),
        pending: _maInt(_maFirst(j, ['pending_count', 'pending'])),
        solved: _maInt(_maFirst(j, ['solved_count', 'solved', 'resolved_count', 'closed_count'])),
      );
}

class ManufacturerSupportTicketsPage {
  final List<ManufacturerSupportTicket> tickets;
  final ManufacturerSupportSummary summary;
  final ManufacturerPager pagination;
  final bool canUpdateStatus;

  const ManufacturerSupportTicketsPage({
    this.tickets = const [],
    this.summary = const ManufacturerSupportSummary(),
    this.pagination = const ManufacturerPager(limit: 20),
    this.canUpdateStatus = true,
  });

  factory ManufacturerSupportTicketsPage.fromResponse(
    Map<String, dynamic> response, {
    int fallbackPage = 1,
    int fallbackLimit = 20,
  }) {
    final data = _maUnwrap(response);
    final rows = _maExtractList(data, response, const [
      'tickets',
      'support_tickets',
      'items',
      'rows',
      'records',
      'list',
    ]);
    final tickets = rows.map(ManufacturerSupportTicket.fromJson).toList();
    final rawSummary = _maMap(_maFirst(data, ['summary', 'counts', 'stats']));
    final summary = rawSummary.isNotEmpty
        ? ManufacturerSupportSummary.fromJson(rawSummary)
        : ManufacturerSupportSummary(
            total: tickets.length,
            open: tickets.where((t) => t.status.toLowerCase() == 'open').length,
            pending: tickets.where((t) => t.status.toLowerCase() == 'pending').length,
            solved: tickets
                .where((t) =>
                    t.status.toLowerCase() == 'solved' ||
                    t.status.toLowerCase() == 'resolved' ||
                    t.status.toLowerCase() == 'closed')
                .length,
          );
    final perms = _maMap(data['permissions']);
    return ManufacturerSupportTicketsPage(
      tickets: tickets,
      summary: summary,
      pagination: ManufacturerPager.fromMap(
        data,
        fallbackPage: fallbackPage,
        fallbackLimit: fallbackLimit,
        itemCount: tickets.length,
      ),
      canUpdateStatus: perms.containsKey('can_update_status')
          ? _maBool(perms['can_update_status'])
          : true,
    );
  }
}

// ───────────────── Admin Directory (Retailers / Salesmen / Distributors) ─────────────────

enum ManufacturerDirectoryType {
  retailer,
  salesman,
  distributor;

  String get title => switch (this) {
        retailer => 'Manage Retailers',
        salesman => 'Manage Salesman',
        distributor => 'Manage Distributor',
      };

  String get singular => switch (this) {
        retailer => 'Retailer',
        salesman => 'Salesman',
        distributor => 'Distributor',
      };

  String get addLabel => switch (this) {
        retailer => 'Add Retailer',
        salesman => 'Add Salesman',
        distributor => 'Add Distributor',
      };

  bool get supportsCategoryFilter => this == retailer;

  String get route => switch (this) {
        retailer => 'v1/manufacturer/admin-retailers',
        salesman => 'v1/manufacturer/admin-salesmen',
        distributor => 'v1/manufacturer/admin-distributors',
      };

  String get idParam => switch (this) {
        retailer => 'retailer_id',
        salesman => 'salesman_id',
        distributor => 'distributor_id',
      };

  List<String> get listKeys => switch (this) {
        retailer => const ['retailers', 'items', 'rows', 'records', 'users', 'list'],
        salesman => const ['salesmen', 'salesman', 'items', 'rows', 'records', 'users', 'list'],
        distributor => const ['distributors', 'items', 'rows', 'records', 'users', 'list'],
      };

  IconData get icon => switch (this) {
        retailer => Icons.storefront_outlined,
        salesman => Icons.badge_outlined,
        distributor => Icons.domain_outlined,
      };

  Color get color => switch (this) {
        retailer => const Color(0xFF7C3AED),
        salesman => const Color(0xFFF97316),
        distributor => const Color(0xFF0D9488),
      };

  Color get bgColor => switch (this) {
        retailer => const Color(0xFFF5F3FF),
        salesman => const Color(0xFFFFF7ED),
        distributor => const Color(0xFFF0FDFA),
      };

  String get searchHint => switch (this) {
        retailer => 'Search by name, code, mobile...',
        salesman => 'Search by name, mobile, email...',
        distributor => 'Search by name, code, mobile...',
      };
}

class ManufacturerDirectoryPermissions {
  final bool canView;
  final bool canAdd;
  final bool canEdit;
  final bool canDelete;

  const ManufacturerDirectoryPermissions({
    this.canView = true,
    this.canAdd = true,
    this.canEdit = true,
    this.canDelete = true,
  });

  factory ManufacturerDirectoryPermissions.fromJson(Map<String, dynamic> j) {
    if (j.isEmpty) return const ManufacturerDirectoryPermissions();
    bool flag(List<String> keys, {bool fallback = true}) {
      final v = _maFirst(j, keys);
      return v == null ? fallback : _maBool(v);
    }

    return ManufacturerDirectoryPermissions(
      canView: flag(const ['can_view', 'view']),
      canAdd: flag(const ['can_add', 'can_create', 'add', 'create']),
      canEdit: flag(const ['can_edit', 'can_update', 'edit', 'update']),
      canDelete: flag(const ['can_delete', 'can_remove', 'delete', 'remove']),
    );
  }
}

class ManufacturerDirectoryItem {
  final int id;
  final int userId;
  final int distributorId;
  final int salesmanId;
  final String code;
  final String name;
  final String shopName;
  final String postName;
  final String email;
  final String mobile;
  final String city;
  final String state;
  final String pincode;
  final String address;
  final String gst;
  final String pan;
  final String category;
  final String status;
  final bool hasLoggedIn;
  final String loginStatus;
  final bool hasLoginInfo;
  final String? photoUrl;
  final String managerName;
  final String distributorName;
  final String salesmanName;
  final String leaderName;
  final String territory;
  final String region;
  final String areaLocality;
  final String beatRoute;
  final String routeDays;
  final int retailersCount;
  final int salesmenCount;
  final int totalOrders;
  final double orderValue;
  final double creditLimit;
  final int creditDuration;
  final double currentBalance;
  final double overdueAmount;
  final double discount;
  final double targetAmount;
  final double collectionAmount;
  final int visits;
  final String lastOrderDate;
  final double lastOrderAmount;
  final String lastOrderStatus;
  final String dateReg;
  final String lastLoginDisplay;
  final Map<String, String> extraDetails;

  const ManufacturerDirectoryItem({
    this.id = 0,
    this.userId = 0,
    this.distributorId = 0,
    this.salesmanId = 0,
    this.code = '',
    required this.name,
    this.shopName = '',
    this.postName = '',
    this.email = '',
    this.mobile = '',
    this.city = '',
    this.state = '',
    this.pincode = '',
    this.address = '',
    this.gst = '',
    this.pan = '',
    this.category = '',
    this.status = 'active',
    this.hasLoggedIn = false,
    this.loginStatus = '',
    this.hasLoginInfo = false,
    this.photoUrl,
    this.managerName = '',
    this.distributorName = '',
    this.salesmanName = '',
    this.leaderName = '',
    this.territory = '',
    this.region = '',
    this.areaLocality = '',
    this.beatRoute = '',
    this.routeDays = '',
    this.retailersCount = 0,
    this.salesmenCount = 0,
    this.totalOrders = 0,
    this.orderValue = 0,
    this.creditLimit = 0,
    this.creditDuration = 0,
    this.currentBalance = 0,
    this.overdueAmount = 0,
    this.discount = 0,
    this.targetAmount = 0,
    this.collectionAmount = 0,
    this.visits = 0,
    this.lastOrderDate = '',
    this.lastOrderAmount = 0,
    this.lastOrderStatus = '',
    this.dateReg = '',
    this.lastLoginDisplay = '',
    this.extraDetails = const {},
  });

  String get displayTitle {
    if (shopName.isNotEmpty) return shopName;
    if (name.isNotEmpty) return name;
    return '#$id';
  }

  String get ownerSubtitle {
    if (shopName.isNotEmpty && name.isNotEmpty && shopName != name) return name;
    return '';
  }

  bool get isActive {
    final s = status.toLowerCase();
    return s == 'active' || s == 'approved' || s == '1' || s == 'enabled';
  }

  /// Matches the website's `LOGIN STATUS` column (`ACTIVE` / `INACTIVE`).
  /// Falls back to account [status] when login metadata is absent in payload.
  bool get isLoginActive {
    final ls = loginStatus.toLowerCase();
    if (ls.isNotEmpty) {
      return ls == 'active' || ls == 'logged_in' || ls == 'online' || ls == '1' || ls == 'true';
    }
    if (hasLoginInfo) return hasLoggedIn;
    return isActive;
  }

  String get loginStatusLabel => isLoginActive ? 'ACTIVE' : 'INACTIVE';

  String get categoryBadge {
    final c = category.trim().toUpperCase();
    if (c.isEmpty) return '';
    return c.startsWith('CAT ') ? c : 'CAT $c';
  }

  bool matchesStatusFilter(String filter) {
    final f = filter.trim().toLowerCase();
    if (f == 'active') return isLoginActive;
    if (f == 'inactive') return !isLoginActive;
    return true;
  }

  bool matchesCategoryFilter(String filter) {
    final f = filter.trim().toUpperCase();
    if (f.isEmpty || f == 'ALL') return true;
    final c = category.trim().toUpperCase().replaceFirst('CAT ', '').trim();
    return c == f;
  }

  bool matchesSearch(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        shopName.toLowerCase().contains(q) ||
        code.toLowerCase().contains(q) ||
        mobile.toLowerCase().contains(q) ||
        email.toLowerCase().contains(q) ||
        city.toLowerCase().contains(q) ||
        state.toLowerCase().contains(q);
  }

  String get locationText => [city, state].where((e) => e.isNotEmpty).join(', ');

  bool get canDial {
    final cleaned = mobile.trim();
    return cleaned.isNotEmpty && !cleaned.contains('*') && RegExp(r'\d{6,}').hasMatch(cleaned);
  }

  factory ManufacturerDirectoryItem.fromJson(Map<String, dynamic> j) {
    final hasLoginKey = j.containsKey('has_logged_in') ||
        j.containsKey('login_status') ||
        j.containsKey('is_logged_in');
    final rawLoginStatus = _maStr(j['login_status']);
    final hasLoggedIn = j.containsKey('has_logged_in')
        ? _maBool(j['has_logged_in'])
        : (j.containsKey('is_logged_in')
            ? _maBool(j['is_logged_in'])
            : rawLoginStatus.toLowerCase() == 'active');

    final extras = <String, String>{};
    for (final entry in const [
      ('distributor_name', 'Distributor'),
      ('salesman_name', 'Salesman'),
      ('leader_name', 'Team Leader'),
      ('territory', 'Territory'),
      ('region', 'Region'),
      ('area_locality', 'Locality'),
      ('beats', 'Beats'),
      ('beat_route', 'Beat Route'),
      ('route_days', 'Route Days'),
      ('retailers_count', 'Retailers'),
      ('mapped_retailers', 'Mapped Retailers'),
      ('assigned_retailers', 'Assigned Retailers'),
      ('salesmen_count', 'Salesmen'),
      ('target_amount', 'Target'),
      ('collection_amount', 'Collection'),
      ('credit_duration', 'Credit Days'),
      ('last_order_date', 'Last Order'),
      ('last_order_status', 'Last Order Status'),
    ]) {
      final v = _maStr(j[entry.$1]);
      if (v.isNotEmpty && v != '0' && v != '0.00') extras[entry.$2] = v;
    }

    return ManufacturerDirectoryItem(
      id: _maInt(_maFirst(j, ['id', 'retailer_id', 'salesman_id', 'distributor_id', 'user_id'])),
      userId: _maInt(_maFirst(j, ['user_id', 'id'])),
      distributorId: _maInt(j['distributor_id']),
      salesmanId: _maInt(j['salesman_id']),
      code: _maStr(_maFirst(j, [
        'retailer_code',
        'distributor_code',
        'salesman_code',
        'employee_code',
        'code',
      ])),
      name: _maStr(_maFirst(j, ['name', 'full_name', 'owner_name', 'display_name', 'contact_person'])),
      shopName: _maStr(_maFirst(j, ['shop_name', 'company_name', 'firm_name', 'business_name'])),
      postName: _maStr(_maFirst(j, ['post_name', 'designation', 'role_name'])),
      email: _maStr(j['email']),
      mobile: _maStr(_maFirst(j, ['mobile', 'phone', 'contact_number', 'contact_no'])),
      city: _maStr(_maFirst(j, ['city', 'district'])),
      state: _maStr(j['state']),
      pincode: _maStr(_maFirst(j, ['pincode', 'pin_code', 'zip'])),
      address: _maStr(_maFirst(j, ['address', 'full_address', 'street_address'])),
      gst: _maStr(_maFirst(j, ['gst', 'gstin', 'gst_number'])),
      pan: _maStr(_maFirst(j, ['pan', 'pan_number'])),
      category: _maStr(_maFirst(j, ['category', 'tier', 'grade'])),
      status: _maStr(j['status']).isNotEmpty ? _maStr(j['status']) : 'active',
      hasLoggedIn: hasLoggedIn,
      loginStatus: rawLoginStatus,
      hasLoginInfo: hasLoginKey,
      photoUrl: _maUrl(_maFirst(j, ['photo_url', 'profile_photo', 'avatar_url', 'photo', 'image_url'])),
      managerName: _maStr(_maFirst(j, ['salesman_name', 'distributor_name', 'leader_name'])),
      distributorName: _maStr(j['distributor_name']),
      salesmanName: _maStr(j['salesman_name']),
      leaderName: _maStr(j['leader_name']),
      territory: _maStr(j['territory']),
      region: _maStr(j['region']),
      areaLocality: _maStr(j['area_locality']),
      beatRoute: _maStr(_maFirst(j, ['beat_route', 'beats'])),
      routeDays: _maStr(j['route_days']),
      retailersCount: _maInt(_maFirst(j, ['retailers_count', 'assigned_retailers', 'mapped_retailers'])),
      salesmenCount: _maInt(j['salesmen_count']),
      totalOrders: _maInt(_maFirst(j, ['total_orders', 'orders_count', 'order_count'])),
      orderValue: _maDouble(_maFirst(j, ['lifetime_order_value', 'total_order_value', 'total_sales', 'total_revenue', 'monthly_purchase'])),
      creditLimit: _maDouble(j['credit_limit']),
      creditDuration: _maInt(j['credit_duration']),
      currentBalance: _maDouble(_maFirst(j, ['current_balance', 'outstanding_amount', 'balance'])),
      overdueAmount: _maDouble(j['overdue_amount']),
      discount: _maDouble(j['discount']),
      targetAmount: _maDouble(j['target_amount']),
      collectionAmount: _maDouble(_maFirst(j, ['collection_amount', 'today_collections'])),
      visits: _maInt(_maFirst(j, ['total_visits', 'visits_count', 'visits', 'today_visits'])),
      lastOrderDate: _maStr(j['last_order_date']),
      lastOrderAmount: _maDouble(j['last_order_amount']),
      lastOrderStatus: _maStr(j['last_order_status']),
      dateReg: _maStr(_maFirst(j, ['date_reg', 'created_at_display', 'created_at', 'joined_at'])),
      lastLoginDisplay: _maStr(_maFirst(j, ['last_login_display', 'last_login_at'])),
      extraDetails: extras,
    );
  }
}

class ManufacturerDirectorySummary {
  final int total;
  final int active;
  final int inactive;
  final Map<String, dynamic> raw;

  const ManufacturerDirectorySummary({
    this.total = 0,
    this.active = 0,
    this.inactive = 0,
    this.raw = const {},
  });

  factory ManufacturerDirectorySummary.fromJson(
    Map<String, dynamic> j, {
    required List<ManufacturerDirectoryItem> fallbackItems,
  }) {
    final totalRaw = _maFirst(j, [
      'total',
      'all_total',
      'total_count',
      'total_retailers',
      'total_salesmen',
      'total_distributors',
    ]);
    final activeRaw = _maFirst(j, [
      'active',
      'active_count',
      'active_retailers',
      'active_salesmen',
      'active_distributors',
    ]);
    final inactiveRaw = _maFirst(j, [
      'inactive',
      'inactive_count',
      'inactive_retailers',
      'inactive_salesmen',
      'inactive_distributors',
    ]);
    final totalVal = _maInt(totalRaw);
    return ManufacturerDirectorySummary(
      total: totalVal > 0 ? totalVal : fallbackItems.length,
      active: activeRaw != null
          ? _maInt(activeRaw)
          : fallbackItems.where((e) => e.isLoginActive).length,
      inactive: inactiveRaw != null
          ? _maInt(inactiveRaw)
          : fallbackItems.where((e) => !e.isLoginActive).length,
      raw: j,
    );
  }
}

class ManufacturerDirectoryPage {
  final List<ManufacturerDirectoryItem> items;
  final ManufacturerDirectorySummary summary;
  final ManufacturerPager pagination;
  final ManufacturerDirectoryPermissions permissions;

  const ManufacturerDirectoryPage({
    this.items = const [],
    this.summary = const ManufacturerDirectorySummary(),
    this.pagination = const ManufacturerPager(limit: 20),
    this.permissions = const ManufacturerDirectoryPermissions(),
  });

  factory ManufacturerDirectoryPage.fromResponse(
    Map<String, dynamic> response,
    ManufacturerDirectoryType type, {
    int fallbackPage = 1,
    int fallbackLimit = 20,
  }) {
    final data = _maUnwrap(response);
    final rows = _maExtractList(data, response, type.listKeys);
    final items = rows.map(ManufacturerDirectoryItem.fromJson).toList();
    final rawSummary = _maMap(
      _maFirst(data, ['summary', 'overview_cards', 'counts', 'stats', 'overview']),
    );
    final rawPerms = _maMap(_maFirst(data, ['permissions', 'access']));
    return ManufacturerDirectoryPage(
      items: items,
      summary: ManufacturerDirectorySummary.fromJson(
        rawSummary,
        fallbackItems: items,
      ),
      pagination: ManufacturerPager.fromMap(
        data,
        fallbackPage: fallbackPage,
        fallbackLimit: fallbackLimit,
        itemCount: items.length,
      ),
      permissions: ManufacturerDirectoryPermissions.fromJson(rawPerms),
    );
  }
}
