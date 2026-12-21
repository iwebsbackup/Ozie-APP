import 'dart:convert';

import '../../core/invoice_models.dart' show InvoiceListItem;
import '../../core/models.dart' show ProductCategory, ProductItem, ProductScheme;

/// Returns ISO-8601 week string (`YYYY-Www`, e.g. `2026-W50`) for [rawDate].
String formatIsoWeekSelection(String? rawDate) {
  final s = (rawDate ?? '').trim();
  final d = (s.isNotEmpty ? DateTime.tryParse(s) : null) ?? DateTime.now();
  final localDay = DateTime(d.year, d.month, d.day);
  final thursday = localDay.add(Duration(days: 4 - localDay.weekday));
  final isoYear = thursday.year;
  final jan1 = DateTime(isoYear, 1, 1);
  final dayOfYear = thursday.difference(jan1).inDays + 1;
  final isoWeek = ((dayOfYear - 1) ~/ 7) + 1;
  return '$isoYear-W${isoWeek.toString().padLeft(2, '0')}';
}

/// Returns the Monday date for an ISO week string like `2026-W51`.
DateTime isoWeekMonday(String weekSelection) {
  final m = RegExp(r'^(\d{4})-W(\d{2})$').firstMatch(weekSelection.trim());
  if (m != null) {
    final year = int.parse(m.group(1)!);
    final week = int.parse(m.group(2)!);
    final jan4 = DateTime(year, 1, 4);
    final week1Monday = jan4.subtract(Duration(days: jan4.weekday - 1));
    return week1Monday.add(Duration(days: (week - 1) * 7));
  }
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return today.subtract(Duration(days: today.weekday - 1));
}

/// One day's beat route & task assignment input (`dayNumber`: 1 = Monday .. 7 = Sunday).
class WeeklyBeatDayInput {
  final int dayNumber;
  final String dayName;
  final List<int> retailerIds;
  final String priority; // high | medium | low
  final String notes;

  const WeeklyBeatDayInput({
    required this.dayNumber,
    required this.dayName,
    this.retailerIds = const [],
    this.priority = 'medium',
    this.notes = '',
  });

  WeeklyBeatDayInput copyWith({
    List<int>? retailerIds,
    String? priority,
    String? notes,
  }) =>
      WeeklyBeatDayInput(
        dayNumber: dayNumber,
        dayName: dayName,
        retailerIds: retailerIds ?? this.retailerIds,
        priority: priority ?? this.priority,
        notes: notes ?? this.notes,
      );

  static const List<(int, String)> weekDays = [
    (1, 'Monday'),
    (2, 'Tuesday'),
    (3, 'Wednesday'),
    (4, 'Thursday'),
    (5, 'Friday'),
    (6, 'Saturday'),
    (7, 'Sunday'),
  ];

  static List<WeeklyBeatDayInput> emptyWeek() => [
        for (final (num, name) in weekDays)
          WeeklyBeatDayInput(dayNumber: num, dayName: name),
      ];
}

/// Builds the JSON payload expected by `POST v1/team-leader/assign-tasks`.
Map<String, dynamic> buildWeeklyRoutePayload({
  int? salesmanId,
  required String weekSelection,
  required List<WeeklyBeatDayInput> days,
  Map<int, String> shopNames = const {},
}) {
  final monday = isoWeekMonday(weekSelection);
  String ymd(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  final routeMap = <String, List<int>>{};
  final priorityMap = <String, String>{};
  final notesMap = <String, String>{};
  final weeklyRouteMap = <String, Map<String, dynamic>>{};
  final tasksList = <Map<String, dynamic>>[];
  final allShopIds = <int>{};

  for (final d in days) {
    final ids = d.retailerIds.where((id) => id > 0).toSet().toList();
    if (ids.isEmpty) continue;
    final key = '${d.dayNumber}';
    final dateStr = ymd(monday.add(Duration(days: d.dayNumber - 1)));
    final cleanPriority = d.priority.trim().toLowerCase();
    final cleanNotes = d.notes.trim();

    routeMap[key] = ids;
    priorityMap[key] = cleanPriority;
    notesMap[key] = cleanNotes;
    weeklyRouteMap[key] = {
      'day': d.dayNumber,
      'day_name': d.dayName,
      'retailer_ids': ids,
      'shop_ids': ids,
      'priority': cleanPriority,
      if (cleanNotes.isNotEmpty) 'notes': cleanNotes,
    };

    for (final rid in ids) {
      allShopIds.add(rid);
      final shop = shopNames[rid] ?? '';
      tasksList.add({
        'day': d.dayNumber,
        'day_number': d.dayNumber,
        'day_of_week': d.dayName,
        'weekday': d.dayNumber,
        'retailer_id': rid,
        'shop_id': rid,
        'title': shop.isNotEmpty ? 'Visit $shop' : 'Visit Shop #$rid',
        'priority': cleanPriority,
        'due_date': dateStr,
        'task_date': dateStr,
        'visit_date': dateStr,
        if (cleanNotes.isNotEmpty) 'notes': cleanNotes,
      });
    }
  }

  return <String, dynamic>{
    'action': 'assign_weekly_route',
    if (salesmanId != null && salesmanId > 0) 'salesman_id': salesmanId,
    'week_selection': weekSelection,
    'route': routeMap,
    'priority': priorityMap,
    'notes': notesMap,
    'weekly_route': weeklyRouteMap,
    'tasks': tasksList,
    'selected_shop_ids': allShopIds.toList(),
  };
}

/// Models for GET v1/salesman/addresses
///
/// Response shape:
/// { data: { salesman_id, salesman_name, total, page, limit,
///           addresses: [ { retailer_id, shop_name, ..., address: {...} } ] } }
class SalesmanAddress {
  final int retailerId;
  final String shopName;
  final String ownerName;
  final String contactNumber;
  final String fullAddress;
  final String areaLocality;
  final String city;
  final String state;
  final String pincode;
  final double latitude;
  final double longitude;
  final String outletType;
  final String finalStatus;
  final String tlReviewStatus;

  const SalesmanAddress({
    required this.retailerId,
    required this.shopName,
    required this.ownerName,
    required this.contactNumber,
    required this.fullAddress,
    required this.areaLocality,
    required this.city,
    required this.state,
    required this.pincode,
    required this.latitude,
    required this.longitude,
    required this.outletType,
    required this.finalStatus,
    required this.tlReviewStatus,
  });

  /// Route can only be drawn when the shop has a real map pin.
  bool get hasLocation => latitude != 0 && longitude != 0;

  String get displayAddress =>
      fullAddress.isNotEmpty ? fullAddress : 'Address not available';

  /// approved -> "Approved", under_review -> "Under Review" ...
  String get statusLabel {
    if (finalStatus.isEmpty) return 'Unknown';
    return finalStatus
        .split('_')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  factory SalesmanAddress.fromJson(Map<String, dynamic> j) {
    final rawAddr = j['address'];
    final a = rawAddr is Map
        ? Map<String, dynamic>.from(rawAddr)
        : <String, dynamic>{};

    var lat = _toDouble(_first(a, ['latitude']) ?? j['latitude']);
    var lng = _toDouble(_first(a, ['longitude']) ?? j['longitude']);

    // API sometimes sends latitude/longitude as 0 but fills the
    // "gps_coordinates" string ("28.70, 77.11"). Use it as fallback.
    if (lat == 0 || lng == 0) {
      final parts = _toStr(_first(a, ['gps_coordinates']) ?? j['gps_coordinates']).split(',');
      if (parts.length == 2) {
        final fLat = double.tryParse(parts[0].trim());
        final fLng = double.tryParse(parts[1].trim());
        if (fLat != null && fLng != null && fLat != 0 && fLng != 0) {
          lat = fLat;
          lng = fLng;
        }
      }
    }

    final city = _toStr(_first(a, ['city']) ?? j['city']).trim();
    final state = _toStr(_first(a, ['state']) ?? j['state']).trim();
    final pincode = _toStr(_first(a, ['pincode']) ?? j['pincode']).trim();
    final areaLocality = _toStr(_first(a, ['area_locality']) ?? j['area_locality']).trim();

    var full = rawAddr is String
        ? rawAddr.trim()
        : _toStr(_first(a, ['full_address']) ?? j['full_address']).trim();
    if (full.isEmpty) {
      full = [
        _toStr(a['building_number']),
        _toStr(a['street_name']),
        areaLocality,
        city,
        state,
        pincode,
      ].where((s) => s.isNotEmpty).join(', ');
    }

    return SalesmanAddress(
      retailerId: _toInt(_first(j, ['retailer_id', 'vendor_id', 'shop_id', 'user_id', 'id'])),
      shopName: _toStr(_first(j, ['shop_name', 'retailer_name', 'vendor_name', 'name'])).trim(),
      ownerName: _toStr(_first(j, ['license_vendor_name', 'owner_name', 'name'])).trim(),
      contactNumber: _toStr(_first(j, ['contact_number', 'mobile', 'phone'])).trim(),
      fullAddress: full,
      areaLocality: areaLocality,
      city: city,
      state: state,
      pincode: pincode,
      latitude: lat,
      longitude: lng,
      outletType: _toStr(j['outlet_type']),
      finalStatus: _toStr(_first(j, ['final_status', 'status'])),
      tlReviewStatus: _toStr(j['tl_review_status']),
    );
  }
}

class SalesmanAddressPage {
  final int salesmanId;
  final String salesmanName;
  final int total;
  final int page;
  final int limit;
  final List<SalesmanAddress> addresses;

  const SalesmanAddressPage({
    required this.salesmanId,
    required this.salesmanName,
    required this.total,
    required this.page,
    required this.limit,
    required this.addresses,
  });

  bool get hasMore => limit > 0 && page * limit < total;

  factory SalesmanAddressPage.fromJson(Map<String, dynamic> d) {
    final raw = _first(
      d,
      ['addresses', 'retailers', 'shops', 'outlets', 'vendors', 'items', 'list'],
    );
    final list = <SalesmanAddress>[];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map) {
          list.add(SalesmanAddress.fromJson(Map<String, dynamic>.from(e)));
        }
      }
    }
    return SalesmanAddressPage(
      salesmanId: _toInt(d['salesman_id']),
      salesmanName: _toStr(d['salesman_name']),
      total: _toInt(d['total']),
      page: _toInt(d['page']) == 0 ? 1 : _toInt(d['page']),
      limit: _toInt(d['limit']),
      addresses: list,
    );
  }
}

dynamic _first(Map<String, dynamic> j, List<String> keys) {
  for (final k in keys) {
    if (j.containsKey(k) && j[k] != null) return j[k];
  }
  return null;
}

Map<String, dynamic> _asMap(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

List<dynamic> _extractList(dynamic v, [int depth = 0]) {
  if (v is List) return v;
  if (v is Map && depth < 3) {
    final m = Map<String, dynamic>.from(v);
    const listKeys = [
      'items',
      'rows',
      'list',
      'records',
      'data',
      'results',
      'entries',
      'orders',
      'invoices',
      'pending_payments',
      'payments',
      'collections',
      'visits',
    ];
    for (final k in listKeys) {
      if (m.containsKey(k) && m[k] != null) {
        final extracted = _extractList(m[k], depth + 1);
        if (extracted.isNotEmpty) return extracted;
      }
    }
  }
  return const [];
}

dynamic _firstInMaps(List<Map<String, dynamic>> maps, List<String> keys) {
  for (final m in maps) {
    final hit = _first(m, keys);
    if (hit != null) return hit;
  }
  return null;
}

List<T> _toList<T>(dynamic v, T Function(Map<String, dynamic>) build) {
  final list = _extractList(v);
  if (list.isEmpty) return const [];
  return list
      .whereType<Map>()
      .map((e) => build(Map<String, dynamic>.from(e)))
      .toList();
}

const List<String> _kDuePayKeys = [
  'due_pay_amount',
  'due_pay',
  'due_amount',
  'due_pay_total',
  'due_payment',
  'due_payments',
  'due_payments_amount',
  'due_total',
  'pending_payments_total',
  'pending_payments_amount',
  'pending_amount',
  'pending_due',
  'pending_due_amount',
  'pending_pay',
  'pending_pay_amount',
  'pending_payment',
  'pending_payments',
  'total_due',
  'total_due_amount',
  'total_pending',
  'total_pending_amount',
  'total_pending_due',
  'outstanding_amount',
  'total_outstanding',
  'outstanding',
  'due_balance',
  'current_balance',
  'balance_due',
  'today_due',
  'today_due_amount',
  'today_due_pay',
  'today_due_pay_amount',
  'today_pending_amount',
  'collection_due',
  'collections_due',
  'receivable_amount',
  'receivables',
  'due',
];

const List<String> _kNestedAmountKeys = [
  'amount',
  'value',
  'total',
  'raw',
  'numeric',
  'due_amount',
  'due_pay_amount',
  'due_pay',
  'total_amount',
  'formatted',
];

double? _tryDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  if (v is Map) {
    return _firstAmount(_asMap(v), _kNestedAmountKeys);
  }
  if (v is String) {
    final cleaned = v.replaceAll(',', '').trim();
    if (cleaned.isEmpty) return null;
    final direct = double.tryParse(cleaned);
    if (direct != null) return direct;
    final match = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(cleaned);
    return match == null ? null : double.tryParse(match.group(0)!);
  }
  return null;
}

double? _firstAmount(Map<String, dynamic> j, List<String> keys) {
  double? zeroFallback;
  for (final k in keys) {
    if (!j.containsKey(k)) continue;
    final parsed = _tryDouble(j[k]);
    if (parsed == null) continue;
    if (parsed > 0) return parsed;
    zeroFallback ??= parsed;
  }
  return zeroFallback;
}

double? _firstAmountInMaps(List<Map<String, dynamic>> maps, List<String> keys) {
  double? zeroFallback;
  for (final m in maps) {
    if (m.isEmpty) continue;
    final parsed = _firstAmount(m, keys);
    if (parsed == null) continue;
    if (parsed > 0) return parsed;
    zeroFallback ??= parsed;
  }
  return zeroFallback;
}

double _toDouble(dynamic v) => _tryDouble(v) ?? 0;

int _toInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return _tryDouble(v)?.toInt() ?? 0;
}

bool _toBool(dynamic v, {bool fallback = false}) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) {
    final s = v.trim().toLowerCase();
    if (s == 'true' || s == '1' || s == 'yes') return true;
    if (s == 'false' || s == '0' || s == 'no') return false;
  }
  return fallback;
}

DateTime? _toDate(dynamic v) {
  if (v is DateTime) return v;
  final s = _toStr(v).trim();
  if (s.isEmpty || s.startsWith('0000-00-00')) return null;
  return DateTime.tryParse(s) ?? DateTime.tryParse(s.split(' ').first);
}

String _toStr(dynamic v) {
  if (v == null) return '';
  final s = v.toString();
  return s == 'null' ? '' : s;
}

/// Assigned task item shown in DSR -> Daily Visit -> Assigned Tasks
/// and in the Salesman Dashboard `daily_tasks` section.
class DsrAssignedTask {
  final int id;
  final String title;
  final String shopName;
  final String address;
  final DateTime? dueDate;
  final String status; // pending | in_progress | completed
  final String priority; // high | medium | low
  final String notes;

  const DsrAssignedTask({
    required this.id,
    required this.title,
    required this.shopName,
    this.address = '',
    this.dueDate,
    this.status = 'pending',
    this.priority = 'medium',
    this.notes = '',
  });

  DsrAssignedTask copyWith({String? status}) => DsrAssignedTask(
        id: id,
        title: title,
        shopName: shopName,
        address: address,
        dueDate: dueDate,
        status: status ?? this.status,
        priority: priority,
        notes: notes,
      );

  factory DsrAssignedTask.fromJson(Map<String, dynamic> j) {
    final title = _toStr(_first(j, [
      'title',
      'task_title',
      'subject',
      'name',
      'purpose',
      'task_name',
    ])).trim();
    final shopName = _toStr(_first(j, [
      'shop_name',
      'retailer_name',
      'outlet_name',
      'customer_name',
    ])).trim();
    final rawStatus = _toStr(_first(j, ['status', 'task_status'])).trim().toLowerCase();
    final status = rawStatus.replaceAll('-', '_').replaceAll(' ', '_');
    final priority =
        _toStr(_first(j, ['priority', 'task_priority'])).trim().toLowerCase();

    return DsrAssignedTask(
      id: _toInt(_first(j, ['id', 'task_id'])),
      title: title.isNotEmpty
          ? title
          : (shopName.isNotEmpty ? 'Visit $shopName' : 'Assigned Task'),
      shopName: shopName,
      address: _toStr(_first(j, ['address', 'full_address', 'city', 'location']))
          .trim(),
      dueDate: _toDate(_first(j, [
        'due_date',
        'task_date',
        'scheduled_date',
        'visit_date',
        'created_at',
      ])),
      status: status.isEmpty ? 'pending' : status,
      priority: priority.isEmpty ? 'medium' : priority,
      notes: _toStr(_first(j, ['notes', 'description', 'remarks'])).trim(),
    );
  }
}

/// Today's metrics from `v1/salesman/dashboard -> today_overview`.
class SalesmanTodayOverview {
  final int ordersCount;
  final double salesAmount;
  final double duePayAmount;
  final int visitsCount;
  final double collectionAmount;
  final String? date;

  const SalesmanTodayOverview({
    this.ordersCount = 0,
    this.salesAmount = 0,
    this.duePayAmount = 0,
    this.visitsCount = 0,
    this.collectionAmount = 0,
    this.date,
  });

  SalesmanTodayOverview copyWith({double? duePayAmount}) =>
      SalesmanTodayOverview(
        ordersCount: ordersCount,
        salesAmount: salesAmount,
        duePayAmount: duePayAmount ?? this.duePayAmount,
        visitsCount: visitsCount,
        collectionAmount: collectionAmount,
        date: date,
      );

  factory SalesmanTodayOverview.fromJson(Map<String, dynamic> j) {
    final date = _toStr(_first(j, ['date', 'today_date', 'formatted_date'])).trim();
    return SalesmanTodayOverview(
      ordersCount: _toInt(_first(j, [
        'orders_count',
        'today_orders',
        'today_orders_count',
        'orders',
        'total_orders',
      ])),
      salesAmount: _firstAmount(j, [
            'sales_amount',
            'today_sales',
            'today_sales_amount',
            'sales_value',
            'sales',
            'total_sales',
            'today_order_value',
          ]) ??
          0,
      duePayAmount: _firstAmount(j, _kDuePayKeys) ?? 0,
      visitsCount: _toInt(_first(j, [
        'visits_count',
        'today_visits',
        'today_visits_count',
        'visits',
      ])),
      collectionAmount: _firstAmount(j, [
            'collection_amount',
            'today_collection',
            'today_collection_amount',
            'collected_amount',
          ]) ??
          0,
      date: date.isEmpty ? null : date,
    );
  }
}

/// Order row from `v1/salesman/dashboard -> latest_booked_orders`.
class SalesmanBookedOrder {
  final int orderId;
  final String orderNumber;
  final String retailerName;
  final String? city;
  final double total;
  final String? status;
  final String? paymentStatus;
  final String? createdAt;

  const SalesmanBookedOrder({
    required this.orderId,
    required this.orderNumber,
    required this.retailerName,
    this.city,
    this.total = 0,
    this.status,
    this.paymentStatus,
    this.createdAt,
  });

  factory SalesmanBookedOrder.fromJson(Map<String, dynamic> j) {
    final id = _toInt(_first(j, ['order_id', 'id']));
    final orderNo = _toStr(_first(j, [
      'order_number',
      'invoice_number',
      'po_number',
      'display_number',
    ])).trim();
    final retailer = _toStr(_first(j, [
      'retailer_name',
      'shop_name',
      'customer_name',
      'customer',
    ])).trim();
    final city = _toStr(_first(j, ['city', 'area_locality'])).trim();
    final status = _toStr(_first(j, ['status', 'order_status', 'invoice_status'])).trim();
    final payStatus = _toStr(j['payment_status']).trim();
    final created = _toStr(_first(j, ['formatted_date', 'created_at', 'order_date'])).trim();

    return SalesmanBookedOrder(
      orderId: id,
      orderNumber: orderNo.isNotEmpty ? orderNo : (id > 0 ? 'ORD-$id' : 'Order'),
      retailerName: retailer.isNotEmpty ? retailer : 'Retailer',
      city: city.isEmpty ? null : city,
      total: _toDouble(_first(j, ['total', 'amount', 'total_amount', 'order_amount'])),
      status: status.isEmpty ? null : status,
      paymentStatus: payStatus.isEmpty ? null : payStatus,
      createdAt: created.isEmpty ? null : created,
    );
  }
}

/// Pending payment row from `v1/salesman/dashboard -> pending_payments_preview`.
class SalesmanPendingPayment {
  final int invoiceId;
  final String invoiceNumber;
  final int? orderId;
  final String retailerName;
  final String? city;
  final double dueAmount;
  final String? dueDate;
  final bool isOverdue;
  final String statusLabel;

  const SalesmanPendingPayment({
    required this.invoiceId,
    required this.invoiceNumber,
    required this.retailerName,
    this.orderId,
    this.city,
    this.dueAmount = 0,
    this.dueDate,
    this.isOverdue = false,
    this.statusLabel = 'Pending',
  });

  factory SalesmanPendingPayment.fromJson(Map<String, dynamic> j) {
    final id = _toInt(_first(j, ['invoice_id', 'id']));
    final invNo = _toStr(_first(j, [
      'invoice_number',
      'order_number',
      'reference_no',
    ])).trim();
    final retailer = _toStr(_first(j, [
      'retailer_name',
      'shop_name',
      'customer_name',
      'customer',
    ])).trim();
    final city = _toStr(_first(j, ['city', 'area_locality'])).trim();
    final dueDate = _toStr(_first(j, ['due_display', 'due_date'])).trim();
    final isOverdue = _toBool(j['is_overdue']);
    final statusLabel = _toStr(_first(j, [
      'status_label',
      'badge',
      'payment_status',
    ])).trim();

    var dueAmount = _firstAmount(j, [
          'due_amount',
          'due_pay_amount',
          'due_pay',
          'outstanding_amount',
          'pending_amount',
          'balance_amount',
          'remaining_amount',
          'payable_amount',
          'net_due',
          'amount',
          'total',
        ]) ??
        0;
    if (dueAmount <= 0) {
      final invoiceTotal = _firstAmount(j, [
        'invoice_total',
        'subtotal',
        'grand_total',
        'order_total',
        'total_amount',
      ]);
      if (invoiceTotal != null && invoiceTotal > 0) {
        final paid = _firstAmount(j, [
              'paid_amount',
              'collected_amount',
              'received_amount',
            ]) ??
            0;
        if (invoiceTotal > paid) dueAmount = invoiceTotal - paid;
      }
    }

    return SalesmanPendingPayment(
      invoiceId: id,
      invoiceNumber: invNo.isNotEmpty ? invNo : (id > 0 ? 'INV-$id' : 'Invoice'),
      orderId: j['order_id'] == null ? null : _toInt(j['order_id']),
      retailerName: retailer.isNotEmpty ? retailer : 'Retailer',
      city: city.isEmpty ? null : city,
      dueAmount: dueAmount,
      dueDate: dueDate.isEmpty ? null : dueDate,
      isOverdue: isOverdue || statusLabel.toLowerCase() == 'overdue',
      statusLabel: statusLabel.isNotEmpty
          ? statusLabel
          : (isOverdue ? 'Overdue' : 'Pending'),
    );
  }
}

/// Notification counts from `v1/salesman/dashboard -> notifications`.
class SalesmanNotificationCounts {
  final int unreadCount;
  final int totalCount;

  const SalesmanNotificationCounts({
    this.unreadCount = 0,
    this.totalCount = 0,
  });

  factory SalesmanNotificationCounts.fromDynamic(dynamic raw) {
    if (raw is num || raw is String) {
      final c = _toInt(raw);
      return SalesmanNotificationCounts(unreadCount: c, totalCount: c);
    }
    final j = _asMap(raw);
    final unread = _toInt(_first(j, [
      'unread_count',
      'unread',
      'count',
      'total_unread',
    ]));
    final total = _toInt(_first(j, ['total_count', 'total']));
    return SalesmanNotificationCounts(
      unreadCount: unread,
      totalCount: total > 0 ? total : unread,
    );
  }
}

/// Quick action item from `v1/salesman/dashboard -> quick_actions`.
class SalesmanQuickAction {
  final String key;
  final String title;
  final String subtitle;
  final String? icon;
  final String? screen;
  final int badgeCount;
  final bool enabled;

  const SalesmanQuickAction({
    required this.key,
    required this.title,
    this.subtitle = '',
    this.icon,
    this.screen,
    this.badgeCount = 0,
    this.enabled = true,
  });

  factory SalesmanQuickAction.fromJson(Map<String, dynamic> j) =>
      SalesmanQuickAction(
        key: _toStr(_first(j, ['key', 'action_key', 'slug'])).trim(),
        title: _toStr(_first(j, ['title', 'label', 'name'])).trim(),
        subtitle: _toStr(_first(j, ['subtitle', 'description'])).trim(),
        icon: _toStr(j['icon']).trim().isEmpty ? null : _toStr(j['icon']).trim(),
        screen: _toStr(_first(j, ['screen', 'route', 'web_path'])).trim().isEmpty
            ? null
            : _toStr(_first(j, ['screen', 'route', 'web_path'])).trim(),
        badgeCount: _toInt(_first(j, ['badge_count', 'count'])),
        enabled: _toBool(_first(j, ['enabled', 'is_enabled']), fallback: true),
      );
}

/// Complete response of `GET v1/salesman/dashboard`.
class SalesmanDashboard {
  final int? assignedOutletsCount;
  final SalesmanTodayOverview todayOverview;
  final List<DsrAssignedTask> dailyTasks;
  final int dailyTasksTotal;
  final List<SalesmanBookedOrder> latestBookedOrders;
  final List<SalesmanPendingPayment> pendingPaymentsPreview;
  final double pendingPaymentsTotal;
  final int pendingPaymentsCount;
  final SalesmanNotificationCounts notifications;
  final List<SalesmanQuickAction> quickActions;

  const SalesmanDashboard({
    this.assignedOutletsCount,
    this.todayOverview = const SalesmanTodayOverview(),
    this.dailyTasks = const [],
    this.dailyTasksTotal = 0,
    this.latestBookedOrders = const [],
    this.pendingPaymentsPreview = const [],
    this.pendingPaymentsTotal = 0,
    this.pendingPaymentsCount = 0,
    this.notifications = const SalesmanNotificationCounts(),
    this.quickActions = const [],
  });

  factory SalesmanDashboard.fromJson(Map<String, dynamic> j) {
    final todayMap = _asMap(_first(j, [
      'today_overview',
      'today',
      'overview',
      'summary',
      'today_stats',
      'stats',
      'metrics',
    ]));

    // daily_tasks may be a List or a Map wrapper ({ tasks/items/list, total }).
    final rawTasks = j['daily_tasks'];
    final tasksMap = _asMap(rawTasks);
    final taskList = rawTasks is List
        ? _toList(rawTasks, DsrAssignedTask.fromJson)
        : _toList(
            _first(tasksMap, ['tasks', 'items', 'list', 'rows']),
            DsrAssignedTask.fromJson,
          );
    final tasksTotal = _toInt(_first(tasksMap, ['total', 'count', 'pending_count']));

    // latest_booked_orders may be a List or Map wrapper ({ orders/items/list }).
    final rawOrders = _first(j, ['latest_booked_orders', 'booked_orders', 'latest_orders']);
    final ordersMap = _asMap(rawOrders);
    final orderList = rawOrders is List
        ? _toList(rawOrders, SalesmanBookedOrder.fromJson)
        : _toList(
            _first(ordersMap, ['orders', 'items', 'list', 'rows']),
            SalesmanBookedOrder.fromJson,
          );

    // pending_payments_preview may be a List or Map wrapper ({ items/preview/list, total_amount, count }).
    final rawPending = _first(j, [
      'pending_payments_preview',
      'pending_payments',
      'due_payments_preview',
      'due_payments',
      'collections_preview',
      'collections',
      'pending_invoices',
      'due_invoices',
    ]);
    final pendingMap = _asMap(rawPending);
    final pendingList = rawPending is List
        ? _toList(rawPending, SalesmanPendingPayment.fromJson)
        : _toList(
            _first(pendingMap, [
              'items',
              'preview',
              'payments',
              'invoices',
              'list',
              'rows',
              'data',
            ]),
            SalesmanPendingPayment.fromJson,
          );

    final summaryMaps = <Map<String, dynamic>>[
      todayMap,
      _asMap(j['summary']),
      _asMap(j['overview']),
      _asMap(j['counts']),
      _asMap(j['collections']),
      _asMap(j['dues']),
      _asMap(j['payment_summary']),
      j,
    ];
    final parsedOverview = SalesmanTodayOverview.fromJson(todayMap);
    final pendingMapTotal = _firstAmount(pendingMap, [
          'total_amount',
          'total_due',
          'total_due_amount',
          'due_pay_amount',
          'due_pay',
          'due_amount',
          'pending_amount',
          'pending_payments_total',
          'amount',
          'total',
        ]) ??
        0;
    final itemsDueSum = pendingList.fold<double>(
      0,
      (sum, item) => sum + (item.dueAmount > 0 ? item.dueAmount : 0),
    );
    final fallbackDueFromMaps = _firstAmountInMaps(summaryMaps, _kDuePayKeys) ?? 0;

    final topPendingTotal = _firstAmount(j, [
          'pending_payments_total',
          'pending_payments_amount',
        ]) ??
        0;
    final resolvedPendingTotal = [
      topPendingTotal,
      pendingMapTotal,
      parsedOverview.duePayAmount,
      fallbackDueFromMaps,
      itemsDueSum,
    ].firstWhere((v) => v > 0, orElse: () => 0.0);

    final resolvedDuePay = [
      parsedOverview.duePayAmount,
      fallbackDueFromMaps,
      resolvedPendingTotal,
    ].firstWhere((v) => v > 0, orElse: () => 0.0);
    final overview = resolvedDuePay != parsedOverview.duePayAmount
        ? parsedOverview.copyWith(duePayAmount: resolvedDuePay)
        : parsedOverview;

    final pendingCount = _toInt(
      _first(j, ['pending_payments_count']) ??
          _first(pendingMap, ['total_count', 'count']) ??
          pendingList.length,
    );

    final notifRaw = _first(j, ['notifications', 'notification_counts']) ??
        _first(j, ['unread_notifications', 'notifications_count']);

    final rawOutlets = _first(j, [
          'assigned_outlets_count',
          'assigned_count',
          'outlets_count',
        ]) ??
        _first(todayMap, ['assigned_outlets', 'assigned_outlets_count', 'outlets_count']);

    return SalesmanDashboard(
      assignedOutletsCount: rawOutlets == null ? null : _toInt(rawOutlets),
      todayOverview: overview,
      dailyTasks: taskList,
      dailyTasksTotal: tasksTotal > 0 ? tasksTotal : taskList.length,
      latestBookedOrders: orderList,
      pendingPaymentsPreview: pendingList,
      pendingPaymentsTotal: resolvedPendingTotal,
      pendingPaymentsCount: pendingCount > 0 ? pendingCount : pendingList.length,
      notifications: SalesmanNotificationCounts.fromDynamic(notifRaw),
      quickActions: _toList(j['quick_actions'], SalesmanQuickAction.fromJson)
          .where((a) => a.title.isNotEmpty && a.enabled)
          .toList(),
    );
  }
}

/// Daily visit entry recorded in DSR -> Daily Visit.
class DsrVisitEntry {
  final int? retailerId;
  final String shopName;
  final String purpose; // relation | order | payment
  final String shopType; // existing | new
  final String paymentMode; // Cash | Cheque | Online / UPI
  final double collectionAmount;
  final String invoiceNumber;
  final String photoPath;
  final String remarks;
  final DateTime visitedAt;

  const DsrVisitEntry({
    this.retailerId,
    required this.shopName,
    required this.purpose,
    this.shopType = 'existing',
    this.paymentMode = '',
    this.collectionAmount = 0,
    this.invoiceNumber = '',
    this.photoPath = '',
    this.remarks = '',
    required this.visitedAt,
  });
}

/// Product item selectable on Salesman Place Order screen.
class SalesmanOrderProduct {
  final int id;
  final String sku;
  final String name;
  final String brand;
  final int categoryId;
  final String unitSize;
  final int units;
  final String packingType;
  final String? photoUrl;
  final double price;
  final double mrp;
  final int discountPct;
  final int availableStock;
  final bool isAvailable;
  final bool isLowStock;
  final bool hasScheme;
  final List<ProductScheme> schemes;

  const SalesmanOrderProduct({
    required this.id,
    this.sku = '',
    required this.name,
    this.brand = '',
    this.categoryId = 0,
    this.unitSize = '',
    this.units = 0,
    this.packingType = '',
    this.photoUrl,
    this.price = 0,
    this.mrp = 0,
    this.discountPct = 0,
    this.availableStock = 0,
    this.isAvailable = true,
    this.isLowStock = false,
    this.hasScheme = false,
    this.schemes = const [],
  });

  bool get hasDiscount => mrp > price && price > 0;

  factory SalesmanOrderProduct.fromProductItem(ProductItem p) {
    final effectivePrice = p.billingCase > 0 ? p.billingCase : p.mrpCase;
    final computedDiscount = p.discountPct > 0
        ? p.discountPct
        : (p.mrpCase > effectivePrice && p.mrpCase > 0
            ? (((p.mrpCase - effectivePrice) / p.mrpCase) * 100).round()
            : 0);
    return SalesmanOrderProduct(
      id: p.id,
      sku: p.sku,
      name: p.name,
      brand: p.brand,
      categoryId: p.categoryId,
      unitSize: p.unitSize,
      units: p.units,
      packingType: p.packingType,
      photoUrl: p.photoUrl,
      price: effectivePrice,
      mrp: p.mrpCase > 0 ? p.mrpCase : effectivePrice,
      discountPct: computedDiscount,
      availableStock: p.availableStock > 0 ? p.availableStock : p.stock,
      isAvailable: p.isAvailable && p.canPurchase && !p.isOutOfStock,
      isLowStock: p.isLowStock,
      hasScheme: p.hasScheme || p.schemes.isNotEmpty,
      schemes: p.schemes,
    );
  }

  factory SalesmanOrderProduct.fromJson(Map<String, dynamic> j) {
    final price = _firstAmount(j, [
          'billing_case',
          'price',
          'unit_price',
          'product_price',
          'selling_price',
          'mrp_case',
          'mrp',
        ]) ??
        0;
    final mrp = _firstAmount(j, ['mrp_case', 'mrp']) ?? price;
    final stock = _toInt(_first(j, ['available_stock', 'stock']));
    final availStatus = _toStr(j['availability_status']).trim().toLowerCase();
    final isAvail = j['is_available'] != false &&
        j['can_purchase'] != false &&
        j['is_out_of_stock'] != true &&
        (availStatus.isEmpty || availStatus == 'available');
    final photo = _toStr(_first(j, ['photo_url', 'image_url', 'image'])).trim();
    final schemes = _toList(j['schemes'], ProductScheme.fromJson);
    final rawDiscount = _toInt(j['discount_pct']);
    final computedDiscount = rawDiscount > 0
        ? rawDiscount
        : (mrp > price && mrp > 0 ? (((mrp - price) / mrp) * 100).round() : 0);
    return SalesmanOrderProduct(
      id: _toInt(_first(j, ['product_id', 'id'])),
      sku: _toStr(j['sku']).trim(),
      name: _toStr(_first(j, ['name', 'product_name', 'title'])).trim(),
      brand: _toStr(j['brand']).trim(),
      categoryId: _toInt(j['category_id']),
      unitSize: _toStr(j['unit_size']).trim(),
      units: _toInt(j['units']),
      packingType: _toStr(j['packing_type']).trim(),
      photoUrl: photo.isEmpty ? null : photo,
      price: price,
      mrp: mrp > 0 ? mrp : price,
      discountPct: computedDiscount,
      availableStock: stock,
      isAvailable: isAvail,
      isLowStock: j['is_low_stock'] == true || (stock > 0 && stock <= 5),
      hasScheme: j['has_scheme'] == true || schemes.isNotEmpty,
      schemes: schemes,
    );
  }
}

/// Selected line item for `POST v1/salesman/orders/place-order`.
class SalesmanOrderLine {
  final SalesmanOrderProduct product;
  int quantity;

  SalesmanOrderLine({
    required this.product,
    this.quantity = 1,
  });

  double get lineTotal => product.price * quantity;

  Map<String, dynamic> toOrderJson() => {
        'product_id': product.id,
        'quantity': quantity,
        'product_quantity': quantity,
        'price': product.price,
        'unit_price': product.price,
      };
}

/// Combined form data for the Salesman Place Order screen.
class SalesmanPlaceOrderFormData {
  final List<SalesmanAddress> retailers;
  final List<SalesmanOrderProduct> products;
  final List<ProductCategory> categories;
  final List<String> brands;
  final List<String> paymentMethods;

  const SalesmanPlaceOrderFormData({
    this.retailers = const [],
    this.products = const [],
    this.categories = const [],
    this.brands = const [],
    this.paymentMethods = const ['Credit', 'Cash on Delivery', 'Cash', 'Online'],
  });
}

/// Response model for `POST v1/salesman/orders/place-order`.
class SalesmanPlaceOrderResult {
  final int orderId;
  final String orderNumber;
  final String retailerName;
  final double totalAmount;
  final int itemsCount;
  final String paymentMethod;
  final String status;
  final String message;

  const SalesmanPlaceOrderResult({
    this.orderId = 0,
    this.orderNumber = '',
    this.retailerName = '',
    this.totalAmount = 0,
    this.itemsCount = 0,
    this.paymentMethod = '',
    this.status = 'Pending',
    this.message = 'Order placed successfully.',
  });

  factory SalesmanPlaceOrderResult.fromResponse(Map<String, dynamic> res) {
    final rawData = res['data'];
    final dataMap = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : Map<String, dynamic>.from(res);
    final nested = _asMap(_first(dataMap, ['order', 'result']));
    final src = nested.isNotEmpty ? {...dataMap, ...nested} : dataMap;

    final id = _toInt(_first(src, ['order_id', 'id']));
    final orderNo = _toStr(_first(src, [
      'order_number',
      'po_number',
      'invoice_number',
      'reference_no',
      'display_number',
    ])).trim();
    final msg = _toStr(res['message']).trim();

    return SalesmanPlaceOrderResult(
      orderId: id,
      orderNumber: orderNo.isNotEmpty ? orderNo : (id > 0 ? 'ORD-$id' : ''),
      retailerName: _toStr(_first(src, [
        'retailer_name',
        'shop_name',
        'customer_name',
        'shipping_name',
      ])).trim(),
      totalAmount: _firstAmount(src, [
            'total_amount',
            'net_payable',
            'grand_total',
            'total',
            'amount',
            'subtotal',
          ]) ??
          0,
      itemsCount: _toInt(_first(src, [
        'items_count',
        'total_items',
        'item_count',
      ])),
      paymentMethod: _toStr(_first(src, ['payment_method'])).trim(),
      status: _toStr(_first(src, [
        'order_status',
        'status',
        'invoice_status',
        'payment_status',
      ])).trim(),
      message: msg.isNotEmpty ? msg : 'Order placed successfully.',
    );
  }
}

/// Summary metrics from `GET v1/salesman/portfolio`.
class SalesmanPortfolioSummary {
  final int totalRetailers;
  final int activeRetailers;
  final int inactiveRetailers;
  final int totalForms;
  final int pendingForms;
  final int approvedForms;
  final double totalSales;
  final double totalDue;
  final double overdueAmount;
  final int totalOrders;

  const SalesmanPortfolioSummary({
    this.totalRetailers = 0,
    this.activeRetailers = 0,
    this.inactiveRetailers = 0,
    int? totalForms,
    int? pendingForms,
    int? approvedForms,
    this.totalSales = 0,
    this.totalDue = 0,
    this.overdueAmount = 0,
    this.totalOrders = 0,
  })  : totalForms = totalForms ?? totalRetailers,
        pendingForms = pendingForms ?? inactiveRetailers,
        approvedForms = approvedForms ?? activeRetailers;

  factory SalesmanPortfolioSummary.fromJson(
    Map<String, dynamic> j, {
    List<SalesmanPortfolioItem> items = const [],
  }) {
    final total = _toInt(_first(j, [
      'total_forms',
      'forms_count',
      'total_retailer_forms',
      'total_retailers',
      'total_outlets',
      'assigned_outlets_count',
      'assigned_count',
      'all_total',
      'total',
      'outlets_count',
      'retailers_count',
      'count',
    ]));
    final activeRaw = _first(j, [
      'approved_forms',
      'approved_count',
      'approved_retailers',
      'approved',
      'active_retailers',
      'active_outlets',
      'active_count',
      'active',
    ]);
    final inactiveRaw = _first(j, [
      'pending_forms',
      'pending_count',
      'pending_retailers',
      'pending',
      'inactive_retailers',
      'inactive_outlets',
      'inactive_count',
      'inactive',
    ]);

    final computedActive = items.where((e) => e.isActive).length;
    final resolvedTotal = total > 0 ? total : items.length;
    final active = activeRaw != null ? _toInt(activeRaw) : computedActive;
    final inactive = inactiveRaw != null
        ? _toInt(inactiveRaw)
        : (resolvedTotal >= active ? resolvedTotal - active : 0);

    final formsRaw = _first(j, [
      'total_forms',
      'forms_count',
      'total_retailer_forms',
    ]);
    final approvedRaw = _first(j, [
      'approved_forms',
      'approved_count',
      'approved_retailers',
      'approved',
    ]);
    final pendingRaw = _first(j, [
      'pending_forms',
      'pending_count',
      'pending_retailers',
      'pending',
    ]);

    final resolvedTotalForms =
        formsRaw != null ? _toInt(formsRaw) : resolvedTotal;
    final resolvedApprovedForms =
        approvedRaw != null ? _toInt(approvedRaw) : active;
    final resolvedPendingForms = pendingRaw != null
        ? _toInt(pendingRaw)
        : (inactiveRaw != null
            ? inactive
            : (resolvedTotalForms >= resolvedApprovedForms
                ? resolvedTotalForms - resolvedApprovedForms
                : 0));

    final sales = _firstAmount(j, [
          'total_sales',
          'lifetime_order_value',
          'total_order_value',
          'sales_total',
          'sales_amount',
          'total_revenue',
          'monthly_purchase',
        ]) ??
        items.fold<double>(0, (s, e) => s + e.lifetimeOrderValue);

    final due = _firstAmount(j, _kDuePayKeys) ??
        items.fold<double>(0, (s, e) => s + e.dueAmount);

    final overdue = _firstAmount(j, [
          'overdue_amount',
          'total_overdue',
          'overdue',
        ]) ??
        items.fold<double>(0, (s, e) => s + e.overdueAmount);

    final orders = _toInt(_first(j, [
      'total_orders',
      'orders_count',
      'orders',
    ]));

    return SalesmanPortfolioSummary(
      totalRetailers: resolvedTotal,
      activeRetailers: active,
      inactiveRetailers: inactive,
      totalForms: resolvedTotalForms,
      pendingForms: resolvedPendingForms,
      approvedForms: resolvedApprovedForms,
      totalSales: sales,
      totalDue: due,
      overdueAmount: overdue,
      totalOrders: orders > 0
          ? orders
          : items.fold<int>(0, (s, e) => s + e.totalOrders),
    );
  }
}

List<String> _parseStringList(dynamic v) {
  if (v is List) {
    return v
        .expand((e) => e is List ? e : [e])
        .map(_toStr)
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
  final s = _toStr(v).trim();
  if (s.isEmpty) return const [];
  try {
    final decoded = jsonDecode(s);
    if (decoded is List) {
      return decoded
          .expand((e) => e is List ? e : [e])
          .map(_toStr)
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
  } catch (_) {}
  final quoted = RegExp(r'"([^"\[\]]+)"')
      .allMatches(s)
      .map((m) => m.group(1)!.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  if (quoted.isNotEmpty) return quoted;
  return s
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
}

/// Retailer / outlet entry from `GET v1/salesman/portfolio`.
class SalesmanPortfolioItem {
  final int retailerId;
  final int formId;
  final int userId;
  final int accountId;
  final String distributorName;
  final String shopName;
  final String ownerName;
  final String licenseName;
  final String licenseNumber;
  final String retailerCode;
  final String mobile;
  final String alternateContact;
  final String operatorName;
  final String operatorNumber;
  final String email;
  final String fullAddress;
  final String areaLocality;
  final String areaTerritory;
  final String city;
  final String state;
  final String pincode;
  final double latitude;
  final double longitude;
  final String gpsCoordinates;
  final String category;
  final String outletType;
  final String status;
  final String finalStatus;
  final String tlReviewStatus;
  final String tlComments;
  final String distributorStatus;
  final String distributorComments;
  final bool hasLoggedIn;
  final String? photoUrl;
  final String gst;
  final String pan;
  final double creditLimit;
  final double creditDuration;
  final double discount;
  final double currentBalance;
  final double overdueAmount;
  final double monthlyPurchase;
  final double lifetimeOrderValue;
  final int totalOrders;
  final String lastOrderDate;
  final double lastOrderAmount;
  final String lastOrderStatus;
  final String lastVisitDate;
  final int visitsCount;
  final String dateReg;
  final int avgMonthlyPurchaseCases;
  final int avgMonthlyOfftakeCases;
  final String outOfStockFrequency;
  final String ourBrandAvailability;
  final List<String> mostSellingBrands;
  final List<String> categoryPreference;
  final int stockHolding;
  final int purchasingCapacity;
  final int paymentBehavior;
  final int brandVisibility;
  final int brandSupport;
  final double averageScore;

  const SalesmanPortfolioItem({
    required this.retailerId,
    this.formId = 0,
    this.userId = 0,
    this.accountId = 0,
    this.distributorName = '',
    this.shopName = '',
    this.ownerName = '',
    this.licenseName = '',
    this.licenseNumber = '',
    this.retailerCode = '',
    this.mobile = '',
    this.alternateContact = '',
    this.operatorName = '',
    this.operatorNumber = '',
    this.email = '',
    this.fullAddress = '',
    this.areaLocality = '',
    this.areaTerritory = '',
    this.city = '',
    this.state = '',
    this.pincode = '',
    this.latitude = 0,
    this.longitude = 0,
    this.gpsCoordinates = '',
    this.category = '',
    this.outletType = '',
    this.status = '',
    this.finalStatus = '',
    this.tlReviewStatus = '',
    this.tlComments = '',
    this.distributorStatus = '',
    this.distributorComments = '',
    this.hasLoggedIn = false,
    this.photoUrl,
    this.gst = '',
    this.pan = '',
    this.creditLimit = 0,
    this.creditDuration = 0,
    this.discount = 0,
    this.currentBalance = 0,
    this.overdueAmount = 0,
    this.monthlyPurchase = 0,
    this.lifetimeOrderValue = 0,
    this.totalOrders = 0,
    this.lastOrderDate = '',
    this.lastOrderAmount = 0,
    this.lastOrderStatus = '',
    this.lastVisitDate = '',
    this.visitsCount = 0,
    this.dateReg = '',
    this.avgMonthlyPurchaseCases = 0,
    this.avgMonthlyOfftakeCases = 0,
    this.outOfStockFrequency = '',
    this.ourBrandAvailability = '',
    this.mostSellingBrands = const [],
    this.categoryPreference = const [],
    this.stockHolding = 0,
    this.purchasingCapacity = 0,
    this.paymentBehavior = 0,
    this.brandVisibility = 0,
    this.brandSupport = 0,
    this.averageScore = 0,
  });

  String get displayName {
    if (shopName.isNotEmpty) return shopName;
    if (ownerName.isNotEmpty) return ownerName;
    return retailerId > 0 ? 'Retailer #$retailerId' : 'Retailer';
  }

  String get displayLicenseName {
    if (licenseName.isNotEmpty) return licenseName;
    if (ownerName.isNotEmpty) return ownerName;
    return '';
  }

  String get displayAreaTerritory =>
      areaTerritory.isNotEmpty ? areaTerritory : areaLocality;

  String get gpsDisplay {
    if (hasLocation) return '$latitude, $longitude';
    return gpsCoordinates;
  }

  double get resolvedAverageScore {
    if (averageScore > 0) return averageScore;
    final scores = [
      stockHolding,
      purchasingCapacity,
      paymentBehavior,
      brandVisibility,
      brandSupport,
    ];
    final sum = scores.fold<int>(0, (s, e) => s + e);
    return sum > 0 ? sum / scores.length : 0;
  }

  bool get hasAnyScore =>
      stockHolding > 0 ||
      purchasingCapacity > 0 ||
      paymentBehavior > 0 ||
      brandVisibility > 0 ||
      brandSupport > 0 ||
      averageScore > 0;

  String get place =>
      [city, state].where((e) => e.trim().isNotEmpty).join(', ');

  String get displayAddress =>
      fullAddress.isNotEmpty ? fullAddress : (place.isNotEmpty ? place : 'Address not available');

  bool get hasLocation => latitude != 0 && longitude != 0;

  double get dueAmount => currentBalance > 0 ? currentBalance : overdueAmount;

  String get effectiveStatus {
    if (finalStatus.isNotEmpty) return finalStatus;
    if (distributorStatus.isNotEmpty) return distributorStatus;
    if (status.isNotEmpty) return status;
    return tlReviewStatus;
  }

  bool get isActive {
    final s = effectiveStatus.trim().toLowerCase();
    return s == 'active' || s == 'approved' || (s.isEmpty && hasLoggedIn);
  }

  String get statusLabel {
    final s = effectiveStatus.trim();
    if (s.isEmpty) return hasLoggedIn ? 'Active' : 'Assigned';
    return s
        .split(RegExp(r'[_\s]+'))
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  SalesmanAddress toSalesmanAddress() => SalesmanAddress(
        retailerId: retailerId,
        shopName: displayName,
        ownerName: ownerName,
        contactNumber: mobile,
        fullAddress: fullAddress,
        areaLocality: areaLocality,
        city: city,
        state: state,
        pincode: pincode,
        latitude: latitude,
        longitude: longitude,
        outletType: outletType.isNotEmpty ? outletType : category,
        finalStatus: effectiveStatus,
        tlReviewStatus: tlReviewStatus,
      );

  factory SalesmanPortfolioItem.fromJson(Map<String, dynamic> j) {
    final formMap = _asMap(
      _first(j, [
        'form',
        'retailer_form',
        'vendor_data_sheet',
        'details',
        'retailer',
        'retailer_info',
        'info',
        'outlet',
      ]),
    );
    final bizMap = _asMap(_first(j, ['business_info', 'business']));
    final scoreMap = _asMap(_first(j, ['scores', 'scoring', 'scoring_model']));
    final reviewMap = _asMap(_first(j, ['review', 'review_flow', 'reviews']));
    final flat = <String, dynamic>{
      ...formMap,
      ...bizMap,
      ...scoreMap,
      ...reviewMap,
      ...j,
    };

    final rawAddr = flat['address'];
    final a = rawAddr is Map
        ? Map<String, dynamic>.from(rawAddr)
        : const <String, dynamic>{};

    final rawGps = _toStr(_first(a, ['gps_coordinates']) ?? flat['gps_coordinates']).trim();
    var lat = _toDouble(_first(a, ['latitude', 'lat']) ?? _first(flat, ['latitude', 'lat']));
    var lng = _toDouble(_first(a, ['longitude', 'lng', 'lon']) ?? _first(flat, ['longitude', 'lng', 'lon']));
    if (lat == 0 || lng == 0) {
      final parts = rawGps.split(',');
      if (parts.length == 2) {
        final fLat = double.tryParse(parts[0].trim());
        final fLng = double.tryParse(parts[1].trim());
        if (fLat != null && fLng != null && fLat != 0 && fLng != 0) {
          lat = fLat;
          lng = fLng;
        }
      }
    }

    final areaLocality = _toStr(_first(a, ['area_locality', 'locality']) ?? _first(flat, ['area_locality', 'locality'])).trim();
    final areaTerritory = _toStr(_first(a, ['area_territory', 'territory']) ?? _first(flat, ['area_territory', 'territory'])).trim();
    final city = _toStr(_first(a, ['city']) ?? flat['city']).trim();
    final state = _toStr(_first(a, ['state']) ?? flat['state']).trim();
    final pincode = _toStr(_first(a, ['pincode', 'zip']) ?? _first(flat, ['pincode', 'zip'])).trim();

    var full = rawAddr is String
        ? rawAddr.trim()
        : _toStr(_first(a, ['exact_location', 'full_address']) ?? _first(flat, ['exact_location', 'full_address'])).trim();
    if (full.isEmpty) {
      full = [
        _toStr(a['building_number'] ?? flat['building_number']),
        _toStr(a['street_name'] ?? flat['street_name']),
        _toStr(a['landmark'] ?? flat['landmark']),
        areaLocality,
        city,
        state,
        pincode,
      ].where((s) => s.isNotEmpty).join(', ');
    }

    final shopName = _toStr(_first(flat, [
      'shop_name',
      'retailer_name',
      'outlet_name',
      'business_name',
      'name',
    ])).trim();
    final licenseName = _toStr(_first(flat, [
      'license_vendor_name',
      'license_retailer_name',
      'license_name',
    ])).trim();
    final ownerName = _toStr(_first(flat, [
      'owner_name',
      'license_vendor_name',
      'license_retailer_name',
      'contact_person',
      'name',
    ])).trim();

    final photo = _toStr(_first(flat, [
      'photo_url',
      'shop_photo_url',
      'image_url',
      'avatar_url',
      'photo',
    ])).trim();

    final currentBal = _firstAmount(flat, [
          'current_balance',
          'due_amount',
          'due_pay_amount',
          'due_pay',
          'outstanding_amount',
          'pending_amount',
          'balance_due',
          'due_balance',
        ]) ??
        0;
    final overdue = _firstAmount(flat, ['overdue_amount', 'overdue']) ?? 0;
    final lifetimeSales = _firstAmount(flat, [
          'lifetime_order_value',
          'total_sales',
          'total_order_value',
          'sales_amount',
          'total_amount',
          'total_purchase',
        ]) ??
        0;
    final monthlyPurchase = _firstAmount(flat, ['monthly_purchase', 'monthly_sales']) ?? 0;

    final distMap = _asMap(flat['distributor']);
    final distName = _toStr(_first(flat, [
      'distributor_name',
      'mapped_distributor',
      'company_name',
    ])).trim();
    final resolvedDistName = distName.isNotEmpty
        ? distName
        : _toStr(_first(distMap, ['name', 'company_name', 'distributor_name']) ??
                (flat['distributor'] is String ? flat['distributor'] : null))
            .trim();
    final resolvedUserId = _toInt(flat['user_id']);
    final resolvedAccountId =
        _toInt(_first(flat, ['account_id', 'user_id', 'account']));

    return SalesmanPortfolioItem(
      retailerId: _toInt(_first(flat, ['retailer_id', 'id', 'vendor_id', 'account_id', 'user_id'])),
      formId: _toInt(_first(flat, ['form_id', 'vendor_data_sheet_id', 'vds_id', 'id'])),
      userId: resolvedUserId,
      accountId: resolvedAccountId > 0 ? resolvedAccountId : resolvedUserId,
      distributorName: resolvedDistName,
      shopName: shopName,
      ownerName: ownerName == shopName ? '' : ownerName,
      licenseName: licenseName.isNotEmpty
          ? licenseName
          : (ownerName == shopName ? '' : ownerName),
      licenseNumber: _toStr(_first(flat, ['license_number', 'license_no'])).trim(),
      retailerCode: _toStr(_first(flat, ['retailer_code', 'code', 'outlet_code'])).trim(),
      mobile: _toStr(_first(flat, ['contact_number', 'mobile', 'phone'])).trim(),
      alternateContact: _toStr(_first(flat, [
        'alternate_contact_number',
        'alt_contact_number',
        'alt_contact',
        'alternate_mobile',
      ])).trim(),
      operatorName: _toStr(_first(flat, [
        'shop_operator_name',
        'operator_name',
      ])).trim(),
      operatorNumber: _toStr(_first(flat, [
        'shop_operator_number',
        'operator_number',
        'operator_no',
        'operator_contact_number',
        'salesman_contact_number',
      ])).trim(),
      email: _toStr(flat['email']).trim(),
      fullAddress: full,
      areaLocality: areaLocality,
      areaTerritory: areaTerritory,
      city: city,
      state: state,
      pincode: pincode,
      latitude: lat,
      longitude: lng,
      gpsCoordinates: rawGps,
      category: _toStr(_first(flat, ['category', 'retailer_category', 'grade'])).trim(),
      outletType: _toStr(flat['outlet_type']).trim(),
      status: _toStr(_first(flat, ['status', 'retailer_status'])).trim(),
      finalStatus: _toStr(flat['final_status']).trim(),
      tlReviewStatus: _toStr(_first(flat, ['tl_review_status', 'tl_status'])).trim(),
      tlComments: _toStr(_first(flat, ['tl_comments', 'team_leader_comments'])).trim(),
      distributorStatus: _toStr(_first(flat, ['distributor_status', 'dist_status'])).trim(),
      distributorComments: _toStr(_first(flat, ['distributor_comments', 'dist_comments'])).trim(),
      hasLoggedIn: _toBool(flat['has_logged_in']),
      photoUrl: photo.isEmpty ? null : photo,
      gst: _toStr(_first(flat, ['gst', 'gst_number'])).trim(),
      pan: _toStr(_first(flat, ['pan', 'pan_number'])).trim(),
      creditLimit: _firstAmount(flat, ['credit_limit']) ?? 0,
      creditDuration: _firstAmount(flat, ['credit_duration', 'credit_days']) ?? 0,
      discount: _firstAmount(flat, ['discount', 'discount_pct']) ?? 0,
      currentBalance: currentBal,
      overdueAmount: overdue,
      monthlyPurchase: monthlyPurchase,
      lifetimeOrderValue: lifetimeSales > 0 ? lifetimeSales : monthlyPurchase,
      totalOrders: _toInt(_first(flat, ['total_orders', 'orders_count', 'order_count'])),
      lastOrderDate: _toStr(_first(flat, ['last_order_date', 'last_ordered_at'])).trim(),
      lastOrderAmount: _firstAmount(flat, ['last_order_amount']) ?? 0,
      lastOrderStatus: _toStr(_first(flat, ['last_order_status'])).trim(),
      lastVisitDate: _toStr(_first(flat, ['last_visit_date', 'last_visited_at'])).trim(),
      visitsCount: _toInt(_first(flat, ['visits_count', 'total_visits'])),
      dateReg: _toStr(_first(flat, ['date_reg', 'created_at', 'joined_at'])).trim(),
      avgMonthlyPurchaseCases: _toInt(_first(flat, [
        'avg_monthly_purchase_cases',
        'monthly_purchase_cases',
        'avg_monthly_purchase',
      ])),
      avgMonthlyOfftakeCases: _toInt(_first(flat, [
        'avg_monthly_offtake_cases',
        'avg_monthly_offtake',
        'offtake_cases',
        'monthly_offtake_cases',
      ])),
      outOfStockFrequency: _toStr(_first(flat, [
        'out_of_stock_frequency',
        'out_of_stock_freq',
        'out_of_stock',
      ])).trim(),
      ourBrandAvailability: _toStr(_first(flat, [
        'our_brand_availability',
        'our_brand_avail',
        'brand_availability',
        'our_brand_available',
      ])).trim(),
      mostSellingBrands: _parseStringList(_first(flat, [
        'most_selling_brands',
        'top_selling_brands',
        'brands',
      ])),
      categoryPreference: _parseStringList(_first(flat, [
        'category_preference',
        'preferred_categories',
        'categories',
      ])),
      stockHolding: _toInt(_first(flat, [
        'stock_holding_capacity',
        'stock_holding',
        'stock_score',
        'stock',
      ])),
      purchasingCapacity: _toInt(_first(flat, [
        'purchasing_capacity',
        'purchasing',
        'purchase_score',
        'purchase',
      ])),
      paymentBehavior: _toInt(_first(flat, [
        'payment_behavior',
        'payment_behaviour',
        'payment_score',
        'payment',
      ])),
      brandVisibility: _toInt(_first(flat, [
        'our_brand_visibility',
        'visibility_score',
        'visibility',
      ])),
      brandSupport: _toInt(_first(flat, [
        'support_towards_brand',
        'support_score',
        'support',
      ])),
      averageScore: _tryDouble(_first(flat, [
            'average_score',
            'avg_score',
            'rating',
            'score',
          ])) ??
          0,
    );
  }
}

/// Paginated response for `GET v1/salesman/portfolio`.
class SalesmanPortfolioPage {
  final int salesmanId;
  final String salesmanName;
  final SalesmanPortfolioSummary summary;
  final List<SalesmanPortfolioItem> items;
  final int page;
  final int limit;
  final int total;
  final int totalPages;
  final bool hasMore;

  const SalesmanPortfolioPage({
    this.salesmanId = 0,
    this.salesmanName = '',
    this.summary = const SalesmanPortfolioSummary(),
    this.items = const [],
    this.page = 1,
    this.limit = 20,
    this.total = 0,
    this.totalPages = 1,
    this.hasMore = false,
  });

  factory SalesmanPortfolioPage.fromResponse(Map<String, dynamic> res) {
    final rawData = res['data'];
    if (rawData is List) {
      final list = _toList(rawData, SalesmanPortfolioItem.fromJson);
      return SalesmanPortfolioPage(
        summary: SalesmanPortfolioSummary.fromJson(const {}, items: list),
        items: list,
        total: list.length,
      );
    }

    final map = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : Map<String, dynamic>.from(res);

    final nestedPortfolio = _asMap(map['portfolio']);
    var rawItems = _first(map, [
          'portfolio',
          'retailers',
          'retailer_info',
          'retailers_info',
          'outlets',
          'addresses',
          'items',
          'list',
          'rows',
          'records',
        ]) ??
        _first(nestedPortfolio, [
          'items',
          'retailers',
          'retailer_info',
          'outlets',
          'addresses',
          'list',
          'rows',
          'records',
        ]);

    List<SalesmanPortfolioItem> items;
    if (rawItems is List) {
      items = _toList(rawItems, SalesmanPortfolioItem.fromJson);
    } else {
      final singleRaw = _first(map, [
        'retailer',
        'retailer_info',
        'info',
        'form',
        'outlet',
        'details',
      ]);
      if (singleRaw is Map) {
        items = [SalesmanPortfolioItem.fromJson(Map<String, dynamic>.from(singleRaw))];
      } else if (map.containsKey('shop_name') ||
          map.containsKey('retailer_name') ||
          map.containsKey('retailer_id') ||
          map.containsKey('license_number')) {
        items = [SalesmanPortfolioItem.fromJson(map)];
      } else {
        items = const <SalesmanPortfolioItem>[];
      }
    }

    final summarySource = <String, dynamic>{
      ...map,
      ..._asMap(map['counts']),
      ..._asMap(map['stats']),
      ..._asMap(map['overview']),
      ..._asMap(map['overview_cards']),
      ..._asMap(map['summary']),
      ..._asMap(nestedPortfolio['summary']),
    };
    final summary = SalesmanPortfolioSummary.fromJson(
      summarySource,
      items: items,
    );

    final pagination = _asMap(
      _first(map, ['pagination', 'meta']) ?? nestedPortfolio['pagination'],
    );
    final page = _toInt(_first(pagination, ['page', 'current_page']) ?? map['page']);
    final limit = _toInt(_first(pagination, ['limit', 'per_page']) ?? map['limit']);
    final total = _toInt(
      _first(pagination, ['total', 'total_items']) ??
          _first(map, ['total', 'total_retailers', 'total_outlets']) ??
          items.length,
    );
    final resolvedPage = page > 0 ? page : 1;
    final resolvedLimit = limit > 0 ? limit : (items.isNotEmpty ? items.length : 20);
    final rawTotalPages = _toInt(_first(pagination, ['total_pages', 'last_page']));
    final totalPages = rawTotalPages > 0
        ? rawTotalPages
        : (resolvedLimit > 0 ? ((total + resolvedLimit - 1) ~/ resolvedLimit).clamp(1, 999999) : 1);
    final rawHasMore = _first(pagination, ['has_more', 'has_next']) ?? map['has_more'];
    final hasMore = rawHasMore != null
        ? _toBool(rawHasMore)
        : (resolvedPage < totalPages && items.isNotEmpty);

    final salesmanMap = _asMap(map['salesman']);
    return SalesmanPortfolioPage(
      salesmanId: _toInt(_first(map, ['salesman_id']) ?? salesmanMap['id']),
      salesmanName: _toStr(_first(map, ['salesman_name']) ?? salesmanMap['name']).trim(),
      summary: summary,
      items: items,
      page: resolvedPage,
      limit: resolvedLimit,
      total: total > 0 ? total : items.length,
      totalPages: totalPages,
      hasMore: hasMore,
    );
  }
}

/// Salesman profile & territory header returned by `GET v1/salesman/retailer-info`.
class SalesmanProfileInfo {
  final int id;
  final String code;
  final String name;
  final String mobile;
  final String email;
  final String postName;
  final String city;
  final String state;
  final String beatRoute;
  final String routeDays;
  final String status;
  final int assignedRetailers;
  final int todayVisits;
  final int totalOrders;
  final double todayCollections;

  const SalesmanProfileInfo({
    this.id = 0,
    this.code = '',
    this.name = '',
    this.mobile = '',
    this.email = '',
    this.postName = '',
    this.city = '',
    this.state = '',
    this.beatRoute = '',
    this.routeDays = '',
    this.status = '',
    this.assignedRetailers = 0,
    this.todayVisits = 0,
    this.totalOrders = 0,
    this.todayCollections = 0,
  });

  bool get hasAny =>
      id > 0 ||
      code.isNotEmpty ||
      name.isNotEmpty ||
      mobile.isNotEmpty ||
      email.isNotEmpty ||
      postName.isNotEmpty ||
      beatRoute.isNotEmpty;

  String get place =>
      [city, state].where((e) => e.trim().isNotEmpty).join(', ');

  factory SalesmanProfileInfo.fromJson(Map<String, dynamic> j) {
    final s = _asMap(
      _first(j, ['salesman', 'salesman_details', 'salesman_info', 'profile']),
    );
    final stats = _asMap(_first(j, ['stats', 'overview', 'summary']));
    final src = s.isNotEmpty ? s : j;
    return SalesmanProfileInfo(
      id: _toInt(_first(src, ['id', 'salesman_id']) ?? j['salesman_id']),
      code: _toStr(_first(src, ['salesmanid', 'salesman_code', 'code'])),
      name: _toStr(_first(src, ['name', 'salesman_name', 'full_name']) ??
          j['salesman_name']),
      mobile: _toStr(_first(src, ['mobile', 'phone', 'contact_number'])),
      email: _toStr(src['email']),
      postName: _toStr(_first(src, ['post_name', 'designation'])),
      city: _toStr(src['city']),
      state: _toStr(src['state']),
      beatRoute: _toStr(_first(src, ['beat_route_code', 'beat_route'])),
      routeDays: _toStr(src['route_days']),
      status: _toStr(src['status']),
      assignedRetailers: _toInt(
        _first(src, ['assigned_retailers', 'total_retailers']) ??
            _first(stats, ['total_retailers', 'assigned_retailers']),
      ),
      todayVisits: _toInt(
        _first(src, ['today_visits', 'visits_today']) ??
            _first(stats, ['today_visits', 'visits']),
      ),
      totalOrders: _toInt(
        _first(src, ['total_orders', 'orders_count']) ??
            _first(stats, ['total_orders', 'orders']),
      ),
      todayCollections: _firstAmount(src, ['today_collections', 'today_collection']) ??
          _firstAmount(stats, ['today_collections', 'collection']) ??
          0,
    );
  }
}

/// Response wrapper for `GET v1/salesman/retailer-info`.
class SalesmanRetailerInfoPage {
  final SalesmanProfileInfo salesman;
  final SalesmanPortfolioPage portfolio;

  const SalesmanRetailerInfoPage({
    this.salesman = const SalesmanProfileInfo(),
    this.portfolio = const SalesmanPortfolioPage(),
  });

  SalesmanPortfolioSummary get summary => portfolio.summary;
  List<SalesmanPortfolioItem> get items => portfolio.items;
  int get page => portfolio.page;
  int get limit => portfolio.limit;
  int get total => portfolio.total;
  int get totalPages => portfolio.totalPages;
  bool get hasMore => portfolio.hasMore;

  factory SalesmanRetailerInfoPage.fromResponse(Map<String, dynamic> res) {
    final rawData = res['data'];
    final map = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : Map<String, dynamic>.from(res);
    return SalesmanRetailerInfoPage(
      salesman: SalesmanProfileInfo.fromJson(map),
      portfolio: SalesmanPortfolioPage.fromResponse(res),
    );
  }
}

/// Line item inside an approved order from `GET v1/salesman/orders`.
class SalesmanOrderItem {
  final int id;
  final int productId;
  final String name;
  final String? brand;
  final String? sku;
  final String? category;
  final String? unitSize;
  final int units;
  final String? packingType;
  final String? photoUrl;
  final int quantity;
  final double unitPrice;
  final double lineTotal;

  const SalesmanOrderItem({
    this.id = 0,
    this.productId = 0,
    required this.name,
    this.brand,
    this.sku,
    this.category,
    this.unitSize,
    this.units = 0,
    this.packingType,
    this.photoUrl,
    this.quantity = 0,
    this.unitPrice = 0,
    this.lineTotal = 0,
  });

  factory SalesmanOrderItem.fromJson(Map<String, dynamic> j) {
    final qty = _toInt(_first(j, ['quantity', 'product_quantity', 'qty']));
    final price = _firstAmount(j, [
          'unit_price',
          'product_price',
          'price',
          'billing_case',
        ]) ??
        0;
    final total = _firstAmount(j, [
          'line_total',
          'product_totalprice',
          'total_price',
          'total_amount',
          'total',
        ]) ??
        (qty * price);
    final brand = _toStr(j['brand']).trim();
    final sku = _toStr(_first(j, ['sku', 'meta_retailer_id'])).trim();
    final cat = _toStr(j['category']).trim();
    final unitSize = _toStr(j['unit_size']).trim();
    final packing = _toStr(j['packing_type']).trim();
    final photo = _toStr(_first(j, ['photo_url', 'image_url'])).trim();
    final name = _toStr(_first(j, ['product_name', 'name', 'title'])).trim();

    return SalesmanOrderItem(
      id: _toInt(_first(j, ['detail_id', 'item_id', 'id'])),
      productId: _toInt(j['product_id']),
      name: name.isNotEmpty ? name : 'Product',
      brand: brand.isEmpty ? null : brand,
      sku: sku.isEmpty ? null : sku,
      category: cat.isEmpty ? null : cat,
      unitSize: unitSize.isEmpty ? null : unitSize,
      units: _toInt(j['units']),
      packingType: packing.isEmpty ? null : packing,
      photoUrl: photo.isEmpty ? null : photo,
      quantity: qty,
      unitPrice: price,
      lineTotal: total,
    );
  }

  Map<String, dynamic> toDetailJson() => {
        'id': id,
        'product_id': productId,
        'product_name': name,
        'name': name,
        if (brand != null) 'brand': brand,
        if (sku != null) 'sku': sku,
        if (category != null) 'category': category,
        if (unitSize != null) 'unit_size': unitSize,
        if (units > 0) 'units': units,
        if (packingType != null) 'packing_type': packingType,
        if (photoUrl != null) 'photo_url': photoUrl,
        'quantity': quantity,
        'product_quantity': quantity,
        'unit_price': unitPrice,
        'product_price': unitPrice,
        'line_total': lineTotal,
        'product_totalprice': lineTotal,
      };
}

/// Timeline step inside `GET v1/salesman/orders/detail`.
class SalesmanOrderTimelineStep {
  final String title;
  final String? subtitle;
  final String? at;
  final bool done;

  const SalesmanOrderTimelineStep({
    required this.title,
    this.subtitle,
    this.at,
    this.done = false,
  });

  factory SalesmanOrderTimelineStep.fromJson(Map<String, dynamic> j) {
    final title = _toStr(_first(j, ['title', 'label', 'stage', 'status'])).trim();
    final sub = _toStr(_first(j, ['subtitle', 'description', 'note', 'remarks'])).trim();
    final at = _toStr(_first(j, ['at', 'time', 'date', 'created_at', 'timestamp'])).trim();
    return SalesmanOrderTimelineStep(
      title: title.isNotEmpty ? title : 'Update',
      subtitle: sub.isEmpty ? null : sub,
      at: at.isEmpty ? null : at,
      done: _toBool(_first(j, ['done', 'completed', 'is_done', 'active']), fallback: at.isNotEmpty),
    );
  }
}

/// Approved order entry returned by `GET v1/salesman/orders`
/// and `GET v1/salesman/orders/detail`.
class SalesmanApprovedOrder {
  final int orderId;
  final String orderNumber;
  final String? invoiceNumber;
  final String? poNumber;
  final int retailerId;
  final String retailerName;
  final String? retailerMobile;
  final String? city;
  final String? state;
  final String? pincode;
  final String? gst;
  final String? fullAddress;
  final String? billingAddress;
  final double total;
  final double paidAmount;
  final double dueAmount;
  final String? dueDate;
  final String? paymentDate;
  final String invoiceStatus;
  final String orderStatus;
  final String paymentStatus;
  final String? paymentMethod;
  final String dispatchStatus;
  final String packingStatus;
  final String? carrier;
  final String? trackingNumber;
  final String? warehouse;
  final String? eta;
  final String? dispatchedAt;
  final String? receivedAt;
  final String? notes;
  final bool invoiceAvailable;
  final String? invoiceViewUrl;
  final String? invoicePdfUrl;
  final int itemsCount;
  final List<SalesmanOrderItem> items;
  final List<SalesmanOrderTimelineStep> timeline;
  final String? createdAt;
  final String? formattedDate;
  final Map<String, dynamic> raw;

  const SalesmanApprovedOrder({
    required this.orderId,
    required this.orderNumber,
    this.invoiceNumber,
    this.poNumber,
    this.retailerId = 0,
    required this.retailerName,
    this.retailerMobile,
    this.city,
    this.state,
    this.pincode,
    this.gst,
    this.fullAddress,
    this.billingAddress,
    this.total = 0,
    this.paidAmount = 0,
    this.dueAmount = 0,
    this.dueDate,
    this.paymentDate,
    this.invoiceStatus = 'Approved',
    this.orderStatus = 'Approved',
    this.paymentStatus = 'Pending',
    this.paymentMethod,
    this.dispatchStatus = 'Pending',
    this.packingStatus = 'Pending',
    this.carrier,
    this.trackingNumber,
    this.warehouse,
    this.eta,
    this.dispatchedAt,
    this.receivedAt,
    this.notes,
    this.invoiceAvailable = false,
    this.invoiceViewUrl,
    this.invoicePdfUrl,
    this.itemsCount = 0,
    this.items = const [],
    this.timeline = const [],
    this.createdAt,
    this.formattedDate,
    this.raw = const {},
  });

  factory SalesmanApprovedOrder.fromBookedOrder(SalesmanBookedOrder o) =>
      SalesmanApprovedOrder(
        orderId: o.orderId,
        orderNumber: o.orderNumber,
        retailerName: o.retailerName,
        city: o.city,
        total: o.total,
        invoiceStatus: (o.status ?? '').isNotEmpty ? o.status! : 'Approved',
        orderStatus: (o.status ?? '').isNotEmpty ? o.status! : 'Approved',
        paymentStatus:
            (o.paymentStatus ?? '').isNotEmpty ? o.paymentStatus! : 'Pending',
        createdAt: o.createdAt,
        formattedDate: o.createdAt,
      );

  bool get isPaid => paymentStatus.toLowerCase() == 'paid';

  bool get isPartialPaid {
    final s = paymentStatus.toLowerCase();
    return s.contains('partial');
  }

  bool get isDispatched {
    final s = dispatchStatus.toLowerCase();
    return s == 'dispatched' || s == 'received' || s == 'delivered';
  }

  String get displayTitle =>
      (invoiceNumber != null && invoiceNumber!.isNotEmpty)
          ? invoiceNumber!
          : orderNumber;

  String get displayDate {
    final f = (formattedDate ?? '').trim();
    if (f.isNotEmpty) return f;
    return (createdAt ?? '').trim();
  }

  factory SalesmanApprovedOrder.fromJson(Map<String, dynamic> rawJson) {
    final topOrder = _asMap(rawJson['order']);
    final j = topOrder.isNotEmpty
        ? <String, dynamic>{...rawJson, ...topOrder}
        : rawJson;
    final retailerMap = _asMap(j['retailer']);
    final shippingMap = _asMap(_first(j, ['shipping_details', 'shipping']));
    final billingMap = _asMap(_first(j, ['billing_details', 'billing']));
    final paymentMap = _asMap(_first(j, ['payment_details', 'payment']));
    final dispatchMap = _asMap(_first(j, ['logistics_details', 'dispatch']));
    final invoiceMap = _asMap(_first(j, ['invoice_details', 'invoice']));
    final poMap = _asMap(j['purchase_order']);
    final pricingMap = _asMap(j['pricing']);
    final orderDetailsMap = _asMap(j['order_details']);
    final nestedOrder = _asMap(orderDetailsMap['order']);

    final id = _toInt(
      _first(j, ['order_id', 'id']) ?? nestedOrder['id'],
    );
    final poNumber = _toStr(
      _first(j, ['po_number']) ?? poMap['po_number'],
    ).trim();
    final invNo = _toStr(
      _first(j, ['invoice_number']) ??
          _first(invoiceMap, ['invoice_number', 'number']),
    ).trim();
    final orderNo = _toStr(
      _first(j, ['order_number', 'display_number']) ??
          nestedOrder['order_number'],
    ).trim();

    final resolvedOrderNo = orderNo.isNotEmpty
        ? orderNo
        : (invNo.isNotEmpty
            ? invNo
            : (poNumber.isNotEmpty
                ? poNumber
                : (id > 0 ? 'ORD-$id' : 'Order')));

    final retailerName = _toStr(
      _first(j, [
            'retailer_name',
            'shop_name',
            'shipping_name',
            'customer_name',
            'customer',
          ]) ??
          _first(retailerMap, ['shop_name', 'name', 'retailer_name']) ??
          shippingMap['name'],
    ).trim();

    final mobile = _toStr(
      _first(j, ['retailer_mobile', 'shipping_contact', 'bill_contactnumber', 'mobile']) ??
          _first(retailerMap, ['mobile', 'contact_number', 'phone']) ??
          shippingMap['contact'],
    ).trim();

    final city = _toStr(
      _first(j, ['city', 'shipping_city', 'area_locality']) ??
          retailerMap['city'] ??
          shippingMap['city'],
    ).trim();
    final state = _toStr(
      _first(j, ['state', 'shipping_state']) ??
          retailerMap['state'] ??
          shippingMap['state'],
    ).trim();
    final address = _toStr(
      _first(j, ['shipping_address', 'full_address', 'address']) ??
          retailerMap['address'] ??
          shippingMap['address'],
    ).trim();
    final pincode = _toStr(
      _first(j, ['shipping_pincode', 'pincode']) ??
          retailerMap['pincode'] ??
          shippingMap['pincode'],
    ).trim();
    final gst = _toStr(
      _first(j, ['bill_gst', 'gst']) ??
          retailerMap['gst'] ??
          billingMap['gst'],
    ).trim();
    final billingParts = [
      _toStr(_first(j, ['bill_address']) ?? billingMap['address']).trim(),
      _toStr(_first(j, ['bill_city']) ?? billingMap['city']).trim(),
      _toStr(_first(j, ['bill_state']) ?? billingMap['state']).trim(),
      _toStr(_first(j, ['bill_pincode']) ?? billingMap['pincode']).trim(),
    ].where((s) => s.isNotEmpty).toList();
    final billingAddress = billingParts.join(', ');

    final total = _firstAmount(j, [
          'total',
          'total_amount',
          'order_amount',
          'grand_total',
          'amount',
        ]) ??
        _firstAmount(pricingMap, ['order_total', 'total']) ??
        _firstAmount(nestedOrder, ['total']) ??
        0;

    final payStatus = _toStr(
      _first(j, ['payment_status', 'payment_status_label', 'payment_badge']) ??
          _first(paymentMap, ['status', 'badge']) ??
          invoiceMap['payment_status'],
    ).trim();
    final payMethod = _toStr(
      _first(j, ['payment_method']) ??
          paymentMap['method'] ??
          invoiceMap['payment_method'],
    ).trim();
    final dueDate = _toStr(
      _first(j, ['due_date']) ?? paymentMap['due_date'] ?? invoiceMap['due_date'],
    ).trim();
    final paymentDate = _toStr(
      _first(j, ['payment_date']) ?? paymentMap['payment_date'],
    ).trim();

    var paidAmount = _firstAmount(j, ['paid_amount']) ??
        _firstAmount(paymentMap, ['paid_amount']) ??
        _firstAmount(invoiceMap, ['paid_amount']) ??
        0;
    var dueAmount = _firstAmount(j, ['due_amount', 'pending_amount']) ??
        _firstAmount(paymentMap, ['due_amount']) ??
        _firstAmount(invoiceMap, ['due_amount']) ??
        0;
    if (payStatus.toLowerCase() == 'paid' && paidAmount <= 0 && total > 0) {
      paidAmount = total;
      dueAmount = 0;
    } else if (payStatus.toLowerCase() != 'paid' &&
        dueAmount <= 0 &&
        total > paidAmount) {
      dueAmount = total - paidAmount;
    }

    final invStatus = _toStr(
      _first(j, ['invoice_status', 'status']) ??
          invoiceMap['invoice_status'] ??
          nestedOrder['invoice_status'],
    ).trim();
    final ordStatus = _toStr(
      _first(j, ['order_status', 'status', 'invoice_status', 'payment_status_label']) ??
          nestedOrder['order_status'],
    ).trim();

    final dispStatus = _toStr(
      _first(j, ['dispatch_status']) ?? dispatchMap['dispatch_status'] ?? dispatchMap['status'],
    ).trim();
    final packStatus = _toStr(
      _first(j, ['packing_status']) ?? dispatchMap['packing_status'],
    ).trim();
    final carrier = _toStr(
      _first(j, ['carrier']) ?? dispatchMap['carrier'],
    ).trim();
    final tracking = _toStr(
      _first(j, ['tracking_number', 'tracking_no']) ??
          _first(dispatchMap, ['tracking_number', 'tracking_no']),
    ).trim();
    final warehouse = _toStr(
      _first(j, ['warehouse']) ?? dispatchMap['warehouse'],
    ).trim();
    final eta = _toStr(_first(j, ['eta']) ?? dispatchMap['eta']).trim();
    final dispatchedAt = _toStr(
      _first(j, ['dispatched_at']) ?? dispatchMap['dispatched_at'],
    ).trim();
    final receivedAt = _toStr(
      _first(j, ['received_at']) ?? dispatchMap['received_at'],
    ).trim();
    final notes = _toStr(
      _first(j, ['order_notes', 'notes', 'remarks']) ??
          poMap['remarks'] ??
          nestedOrder['notes'],
    ).trim();

    final viewUrl = _toStr(
      _first(j, ['invoice_view_url', 'view_url']) ??
          _first(invoiceMap, ['view_url', 'invoice_view_url']),
    ).trim();
    final pdfUrl = _toStr(
      _first(j, ['invoice_pdf_url', 'invoice_pdf', 'pdf_url']) ??
          _first(invoiceMap, ['pdf_url', 'invoice_pdf_url']),
    ).trim();

    final rawItems = _first(j, ['items', 'order_items']) ??
        orderDetailsMap['items'];
    final items = rawItems is List
        ? _toList(rawItems, SalesmanOrderItem.fromJson)
        : const <SalesmanOrderItem>[];
    final rawTimeline = _first(j, ['timeline', 'tracking_timeline']) ??
        orderDetailsMap['timeline'];
    final timeline = rawTimeline is List
        ? _toList(rawTimeline, SalesmanOrderTimelineStep.fromJson)
        : const <SalesmanOrderTimelineStep>[];
    final count = _toInt(
      _first(j, ['items_count', 'item_count']) ?? pricingMap['item_count'],
    );

    final createdAt = _toStr(_first(j, ['created_at', 'order_date'])).trim();
    final formattedDate =
        _toStr(_first(j, ['formatted_date', 'display_date'])).trim();

    return SalesmanApprovedOrder(
      orderId: id,
      orderNumber: resolvedOrderNo,
      invoiceNumber: invNo.isEmpty ? null : invNo,
      poNumber: poNumber.isEmpty ? null : poNumber,
      retailerId: _toInt(
        _first(j, ['retailer_id', 'user_id']) ?? retailerMap['id'],
      ),
      retailerName: retailerName.isNotEmpty ? retailerName : 'Retailer',
      retailerMobile: mobile.isEmpty ? null : mobile,
      city: city.isEmpty ? null : city,
      state: state.isEmpty ? null : state,
      pincode: pincode.isEmpty ? null : pincode,
      gst: gst.isEmpty ? null : gst,
      fullAddress: address.isEmpty ? null : address,
      billingAddress: billingAddress.isEmpty ? null : billingAddress,
      total: total,
      paidAmount: paidAmount,
      dueAmount: dueAmount,
      dueDate: dueDate.isEmpty ? null : dueDate,
      paymentDate: paymentDate.isEmpty ? null : paymentDate,
      invoiceStatus: invStatus.isEmpty ? 'Approved' : invStatus,
      orderStatus: ordStatus.isEmpty ? 'Approved' : ordStatus,
      paymentStatus: payStatus.isEmpty ? 'Pending' : payStatus,
      paymentMethod: payMethod.isEmpty ? null : payMethod,
      dispatchStatus: dispStatus.isEmpty ? 'Pending' : dispStatus,
      packingStatus: packStatus.isEmpty ? 'Pending' : packStatus,
      carrier: carrier.isEmpty ? null : carrier,
      trackingNumber: tracking.isEmpty ? null : tracking,
      warehouse: warehouse.isEmpty ? null : warehouse,
      eta: eta.isEmpty ? null : eta,
      dispatchedAt: dispatchedAt.isEmpty ? null : dispatchedAt,
      receivedAt: receivedAt.isEmpty ? null : receivedAt,
      notes: notes.isEmpty ? null : notes,
      invoiceAvailable: _toBool(
            _first(j, ['invoice_available']) ?? invoiceMap['available'],
          ) ||
          viewUrl.isNotEmpty ||
          pdfUrl.isNotEmpty,
      invoiceViewUrl: viewUrl.isEmpty ? null : viewUrl,
      invoicePdfUrl: pdfUrl.isEmpty ? null : pdfUrl,
      itemsCount: count > 0 ? count : items.length,
      items: items,
      timeline: timeline,
      createdAt: createdAt.isEmpty ? null : createdAt,
      formattedDate: formattedDate.isEmpty ? null : formattedDate,
      raw: Map<String, dynamic>.from(j),
    );
  }

  /// Normalizes either retailer-style or distributor-style JSON into the shape
  /// expected by `OrderDetailData.fromJson` / `OrderDetailsScreen`.
  Map<String, dynamic> toOrderDetailJson() {
    if (raw.containsKey('shipping_details') ||
        raw.containsKey('payment_details') ||
        raw.containsKey('logistics_details')) {
      return raw;
    }
    return <String, dynamic>{
      ...raw,
      'id': orderId,
      'order_id': orderId,
      'order_number': orderNumber,
      if (invoiceNumber != null) 'invoice_number': invoiceNumber,
      if (poNumber != null) 'po_number': poNumber,
      'shipping_name': retailerName,
      'total': total,
      'invoice_status': invoiceStatus,
      'order_status': orderStatus,
      'payment_status': paymentStatus,
      'payment_badge': isPaid ? 'Paid' : (isPartialPaid ? 'Partial' : paymentStatus),
      if (paymentMethod != null) 'payment_method': paymentMethod,
      if (invoiceViewUrl != null) 'invoice_view_url': invoiceViewUrl,
      if (invoicePdfUrl != null) 'invoice_pdf_url': invoicePdfUrl,
      if (createdAt != null) 'created_at': createdAt,
      if (formattedDate != null) 'formatted_date': formattedDate,
      'shipping_details': {
        'name': retailerName,
        if (fullAddress != null) 'address': fullAddress,
        if (city != null) 'city': city,
        if (state != null) 'state': state,
        if (retailerMobile != null) 'contact': retailerMobile,
      },
      'payment_details': {
        if (paymentMethod != null) 'method': paymentMethod,
        'status': paymentStatus,
        'badge': isPaid ? 'Paid' : (isPartialPaid ? 'Partial' : paymentStatus),
        'paid_amount': paidAmount,
        'due_amount': dueAmount,
      },
      'logistics_details': {
        'packing_status': packingStatus,
        'dispatch_status': dispatchStatus,
        if (warehouse != null) 'warehouse': warehouse,
        if (carrier != null) 'carrier': carrier,
        if (trackingNumber != null) 'tracking_number': trackingNumber,
        if (eta != null) 'eta': eta,
        if (dispatchedAt != null) 'dispatched_at': dispatchedAt,
        if (receivedAt != null) 'received_at': receivedAt,
      },
      if (items.isNotEmpty)
        'items': items.map((e) => e.toDetailJson()).toList(),
    };
  }
}

/// Summary metrics for `GET v1/salesman/orders`.
class SalesmanOrdersSummary {
  final int totalOrders;
  final double totalAmount;
  final int paidOrders;
  final int pendingPaymentOrders;
  final double totalDue;

  const SalesmanOrdersSummary({
    this.totalOrders = 0,
    this.totalAmount = 0,
    this.paidOrders = 0,
    this.pendingPaymentOrders = 0,
    this.totalDue = 0,
  });

  factory SalesmanOrdersSummary.fromJson(
    Map<String, dynamic> j, {
    List<SalesmanApprovedOrder> orders = const [],
  }) {
    final totalOrders = _toInt(
      _first(j, ['total_orders', 'total_items', 'total', 'count']),
    );
    final totalAmount = _firstAmount(j, [
      'total_amount',
      'total_sales',
      'total_value',
      'amount',
    ]);
    final paidOrders = _toInt(_first(j, ['paid_orders', 'paid_count']));
    final pendingOrders = _toInt(
      _first(j, [
        'pending_payment_orders',
        'pending_orders',
        'unpaid_orders',
        'unpaid_count',
      ]),
    );
    final totalDue = _firstAmount(j, _kDuePayKeys);

    final sumAmount = orders.fold<double>(0, (s, o) => s + o.total);
    final sumDue = orders.fold<double>(0, (s, o) => s + o.dueAmount);
    final paidCount = orders.where((o) => o.isPaid).length;
    final unpaidCount = orders.where((o) => !o.isPaid).length;

    return SalesmanOrdersSummary(
      totalOrders: totalOrders > 0 ? totalOrders : orders.length,
      totalAmount:
          (totalAmount != null && totalAmount > 0) ? totalAmount : sumAmount,
      paidOrders: paidOrders > 0 ? paidOrders : paidCount,
      pendingPaymentOrders: pendingOrders > 0 ? pendingOrders : unpaidCount,
      totalDue: (totalDue != null && totalDue > 0) ? totalDue : sumDue,
    );
  }
}

/// Paginated response for `GET v1/salesman/orders` (Approved Orders List).
class SalesmanOrdersPage {
  final int salesmanId;
  final String salesmanName;
  final SalesmanOrdersSummary summary;
  final List<SalesmanApprovedOrder> orders;
  final int page;
  final int limit;
  final int total;
  final int totalPages;
  final bool hasMore;

  const SalesmanOrdersPage({
    this.salesmanId = 0,
    this.salesmanName = '',
    this.summary = const SalesmanOrdersSummary(),
    this.orders = const [],
    this.page = 1,
    this.limit = 20,
    this.total = 0,
    this.totalPages = 1,
    this.hasMore = false,
  });

  factory SalesmanOrdersPage.fromResponse(Map<String, dynamic> res) {
    final rawData = res['data'];
    if (rawData is List) {
      final list = _toList(rawData, SalesmanApprovedOrder.fromJson);
      return SalesmanOrdersPage(
        summary: SalesmanOrdersSummary.fromJson(const {}, orders: list),
        orders: list,
        total: list.length,
      );
    }

    final map = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : Map<String, dynamic>.from(res);

    final rawOrders = _first(map, [
      'orders',
      'approved_orders',
      'booked_orders',
      'items',
      'list',
      'rows',
    ]);
    final orders = rawOrders is List
        ? _toList(rawOrders, SalesmanApprovedOrder.fromJson)
        : const <SalesmanApprovedOrder>[];

    final pagination = _asMap(_first(map, ['pagination', 'meta']));
    final summarySource = <String, dynamic>{
      ...map,
      ..._asMap(map['counts']),
      ..._asMap(map['stats']),
      ..._asMap(map['summary']),
      ...pagination,
    };
    final summary = SalesmanOrdersSummary.fromJson(
      summarySource,
      orders: orders,
    );

    final page = _toInt(
      _first(pagination, ['page', 'current_page']) ?? map['page'],
    );
    final limit = _toInt(
      _first(pagination, ['limit', 'per_page']) ?? map['limit'],
    );
    final total = _toInt(
      _first(pagination, ['total', 'total_items']) ??
          _first(map, ['total', 'total_orders']) ??
          summary.totalOrders,
    );
    final resolvedPage = page > 0 ? page : 1;
    final resolvedLimit =
        limit > 0 ? limit : (orders.isNotEmpty ? orders.length : 20);
    final rawTotalPages = _toInt(
      _first(pagination, ['total_pages', 'last_page']),
    );
    final totalPages = rawTotalPages > 0
        ? rawTotalPages
        : (resolvedLimit > 0
            ? ((total + resolvedLimit - 1) ~/ resolvedLimit).clamp(1, 999999)
            : 1);
    final rawHasMore = _first(pagination, ['has_more', 'has_next', 'has_next_page']) ??
        map['has_more'];
    final hasMore = rawHasMore != null
        ? _toBool(rawHasMore)
        : (resolvedPage < totalPages && orders.isNotEmpty);

    final salesmanMap = _asMap(map['salesman']);
    return SalesmanOrdersPage(
      salesmanId: _toInt(_first(map, ['salesman_id']) ?? salesmanMap['id']),
      salesmanName:
          _toStr(_first(map, ['salesman_name']) ?? salesmanMap['name']).trim(),
      summary: summary,
      orders: orders,
      page: resolvedPage,
      limit: resolvedLimit,
      total: total > 0 ? total : orders.length,
      totalPages: totalPages,
      hasMore: hasMore,
    );
  }
}

/// Payment / collection history entry inside `GET v1/salesman/collections/detail`.
class SalesmanCollectionPaymentRecord {
  final int id;
  final double amount;
  final String paymentMode;
  final String paymentDate;
  final String referenceNumber;
  final String collectedBy;
  final String status;
  final String notes;
  final String invoiceNumber;
  final String orderNumber;

  const SalesmanCollectionPaymentRecord({
    this.id = 0,
    this.amount = 0,
    this.paymentMode = '',
    this.paymentDate = '',
    this.referenceNumber = '',
    this.collectedBy = '',
    this.status = '',
    this.notes = '',
    this.invoiceNumber = '',
    this.orderNumber = '',
  });

  factory SalesmanCollectionPaymentRecord.fromJson(Map<String, dynamic> j) {
    final orderId = _toInt(_first(j, ['order_id']));
    final orderNo = _toStr(_first(j, ['order_number', 'order_no'])).trim();
    return SalesmanCollectionPaymentRecord(
      id: _toInt(
        _first(j, ['id', 'payment_id', 'ledger_id', 'collection_id', 'order_id']),
      ),
      amount: _firstAmount(j, [
            'amount_paid',
            'collected_amount',
            'paid_amount',
            'amount',
            'received_amount',
          ]) ??
          0,
      paymentMode: _toStr(
        _first(j, ['payment_mode', 'mode', 'payment_method', 'method']),
      ).trim(),
      paymentDate: _toStr(
        _first(j, ['payment_date', 'collected_at', 'created_at', 'date']),
      ).trim(),
      referenceNumber: _toStr(
        _first(j, [
          'reference_no',
          'reference_number',
          'reference',
          'transaction_id',
          'utr',
        ]),
      ).trim(),
      collectedBy: _toStr(
        _first(j, [
          'collected_by',
          'reconciled_by',
          'payment_done_by',
          'salesman_name',
          'user_name',
        ]),
      ).trim(),
      status: _toStr(_first(j, ['status', 'payment_status'])).trim(),
      notes: _toStr(_first(j, ['notes', 'remarks', 'description'])).trim(),
      invoiceNumber: _toStr(_first(j, ['invoice_number', 'invoice_no'])).trim(),
      orderNumber: orderNo.isNotEmpty
          ? orderNo
          : (orderId > 0 ? 'ORD-$orderId' : ''),
    );
  }
}

/// Collection / pending due row from `GET v1/salesman/collections`
/// and full detail response from `GET v1/salesman/collections/detail?order_id=<id>`.
class SalesmanCollectionItem {
  final int orderId;
  final int invoiceId;
  final String invoiceNumber;
  final String orderNumber;
  final String? poNumber;
  final int retailerId;
  final String retailerName;
  final String shopName;
  final String? ownerName;
  final String? retailerCode;
  final String? retailerMobile;
  final String? city;
  final String? state;
  final String? pincode;
  final String? fullAddress;
  final String? billingAddress;
  final String? gst;
  final double totalAmount;
  final double paidAmount;
  final double dueAmount;
  final String? invoiceDate;
  final String? orderDate;
  final String? dueDate;
  final String? paymentDate;
  final String paymentStatus;
  final String statusLabel;
  final String? paymentMethod;
  final String? orderStatus;
  final String? invoiceStatus;
  final bool isOverdue;
  final int overdueDays;
  final String? invoiceViewUrl;
  final String? invoicePdfUrl;
  final int itemsCount;
  final List<SalesmanOrderItem> items;
  final List<SalesmanCollectionPaymentRecord> payments;
  final List<SalesmanOrderTimelineStep> timeline;
  final String? notes;

  const SalesmanCollectionItem({
    this.orderId = 0,
    this.invoiceId = 0,
    this.invoiceNumber = '',
    this.orderNumber = '',
    this.poNumber,
    this.retailerId = 0,
    this.retailerName = '',
    this.shopName = '',
    this.ownerName,
    this.retailerCode,
    this.retailerMobile,
    this.city,
    this.state,
    this.pincode,
    this.fullAddress,
    this.billingAddress,
    this.gst,
    this.totalAmount = 0,
    this.paidAmount = 0,
    this.dueAmount = 0,
    this.invoiceDate,
    this.orderDate,
    this.dueDate,
    this.paymentDate,
    this.paymentStatus = 'Pending',
    this.statusLabel = '',
    this.paymentMethod,
    this.orderStatus,
    this.invoiceStatus,
    this.isOverdue = false,
    this.overdueDays = 0,
    this.invoiceViewUrl,
    this.invoicePdfUrl,
    this.itemsCount = 0,
    this.items = const [],
    this.payments = const [],
    this.timeline = const [],
    this.notes,
  });

  int get detailOrderId => orderId > 0 ? orderId : invoiceId;

  String get displayRetailer {
    if (shopName.isNotEmpty) return shopName;
    if (retailerName.isNotEmpty) return retailerName;
    if ((ownerName ?? '').isNotEmpty) return ownerName!;
    return retailerId > 0 ? 'Retailer #$retailerId' : 'Retailer';
  }

  String get displayTitle {
    if (invoiceNumber.isNotEmpty) return invoiceNumber;
    if (orderNumber.isNotEmpty) return orderNumber;
    if (orderId > 0) return 'ORD-$orderId';
    if (invoiceId > 0) return 'INV-$invoiceId';
    return 'Collection';
  }

  String get displayDate {
    final inv = (invoiceDate ?? '').trim();
    if (inv.isNotEmpty) return inv;
    return (orderDate ?? '').trim();
  }

  bool get isPaid =>
      paymentStatus.toLowerCase() == 'paid' ||
      (totalAmount > 0 && dueAmount <= 0.01 && paidAmount > 0);

  bool get isPartial => !isPaid && paidAmount > 0 && dueAmount > 0.01;

  String get resolvedStatusLabel {
    if (statusLabel.isNotEmpty) return statusLabel;
    if (isOverdue) return 'Overdue';
    if (isPaid) return 'Paid';
    if (isPartial) return 'Partial';
    return paymentStatus.isNotEmpty ? paymentStatus : 'Pending';
  }

  factory SalesmanCollectionItem.fromPendingPayment(SalesmanPendingPayment p) =>
      SalesmanCollectionItem(
        orderId: p.orderId ?? 0,
        invoiceId: p.invoiceId,
        invoiceNumber: p.invoiceNumber,
        retailerName: p.retailerName,
        city: p.city,
        totalAmount: p.dueAmount,
        dueAmount: p.dueAmount,
        dueDate: p.dueDate,
        paymentStatus: p.statusLabel,
        statusLabel: p.statusLabel,
        isOverdue: p.isOverdue,
      );

  factory SalesmanCollectionItem.fromApprovedOrder(SalesmanApprovedOrder o) =>
      SalesmanCollectionItem(
        orderId: o.orderId,
        invoiceNumber: o.invoiceNumber ?? '',
        orderNumber: o.orderNumber,
        poNumber: o.poNumber,
        retailerId: o.retailerId,
        retailerName: o.retailerName,
        retailerMobile: o.retailerMobile,
        city: o.city,
        state: o.state,
        pincode: o.pincode,
        fullAddress: o.fullAddress,
        billingAddress: o.billingAddress,
        gst: o.gst,
        totalAmount: o.total,
        paidAmount: o.paidAmount,
        dueAmount: o.dueAmount,
        orderDate: o.displayDate.isEmpty ? null : o.displayDate,
        dueDate: o.dueDate,
        paymentDate: o.paymentDate,
        paymentStatus: o.paymentStatus,
        paymentMethod: o.paymentMethod,
        orderStatus: o.orderStatus,
        invoiceStatus: o.invoiceStatus,
        invoiceViewUrl: o.invoiceViewUrl,
        invoicePdfUrl: o.invoicePdfUrl,
        itemsCount: o.itemsCount,
        items: o.items,
        timeline: o.timeline,
        notes: o.notes,
      );

  factory SalesmanCollectionItem.fromJson(Map<String, dynamic> rawJson) {
    final nestedCollection = _asMap(_first(rawJson, ['collection', 'detail']));
    final nestedOrder = _asMap(rawJson['order']);
    final orderDetailsMap = _asMap(rawJson['order_details']);
    final nestedOrderInDetails = _asMap(orderDetailsMap['order']);
    final j = <String, dynamic>{
      ...rawJson,
      ...nestedCollection,
      ...nestedOrder,
      ...nestedOrderInDetails,
    };

    final retailerMap = _asMap(j['retailer']);
    final customerMap = _asMap(j['customer']);
    final shippingMap = _asMap(_first(j, ['shipping_details', 'shipping']));
    final billingMap = _asMap(_first(j, ['billing_details', 'billing']));
    final paymentMap = _asMap(_first(j, ['payment_details', 'payment']));
    final invoiceMap = _asMap(_first(j, ['invoice_details', 'invoice']));
    final pricingMap = _asMap(j['pricing']);
    final poMap = _asMap(j['purchase_order']);

    final visitId = _toInt(_first(j, ['visit_id']));
    final orderId = _toInt(_first(j, ['order_id']) ?? nestedOrder['id'] ?? (j.containsKey('order_number') ? j['id'] : null));
    final invoiceId = _toInt(
      _first(j, ['invoice_id', 'inv_id']) ??
          invoiceMap['id'] ??
          (orderId <= 0 ? j['id'] : null),
    );
    final resolvedOrderId = orderId > 0 ? orderId : _toInt(j['id']);

    final invNo = _toStr(
      _first(j, ['invoice_number', 'inv_no']) ??
          _first(invoiceMap, ['invoice_number', 'number']),
    ).trim();
    final rawOrderNo = _toStr(
      _first(j, ['order_number', 'display_number']) ??
          nestedOrder['order_number'],
    ).trim();
    final orderNo = rawOrderNo.isNotEmpty
        ? rawOrderNo
        : (invNo.isEmpty && orderId <= 0 && invoiceId <= 0 && visitId > 0
            ? 'Visit #$visitId'
            : '');
    final poNo = _toStr(
      _first(j, ['po_number']) ?? poMap['po_number'],
    ).trim();

    final shopName = _toStr(
      _first(j, ['shop_name']) ??
          _first(retailerMap, ['shop_name']) ??
          customerMap['shop_name'],
    ).trim();
    final retailerName = _toStr(
      _first(j, [
            'retailer_name',
            'shipping_name',
            'customer_name',
            'customer',
            'name',
          ]) ??
          _first(retailerMap, ['name', 'retailer_name']) ??
          _first(customerMap, ['name']) ??
          shippingMap['name'],
    ).trim();
    final ownerName = _toStr(
      _first(j, ['owner_name', 'contact_person', 'license_vendor_name']) ??
          retailerMap['owner_name'],
    ).trim();
    final retailerCode = _toStr(
      _first(j, ['retailer_code', 'code']) ?? retailerMap['retailer_code'],
    ).trim();
    final mobile = _toStr(
      _first(j, [
            'retailer_mobile',
            'mobile',
            'contact_number',
            'phone',
            'shipping_contact',
            'bill_contactnumber',
          ]) ??
          _first(retailerMap, ['mobile', 'contact_number', 'phone']) ??
          shippingMap['contact'],
    ).trim();
    final city = _toStr(
      _first(j, ['retailer_city', 'city', 'shipping_city', 'area_locality']) ??
          retailerMap['city'] ??
          shippingMap['city'],
    ).trim();
    final state = _toStr(
      _first(j, ['retailer_state', 'state', 'shipping_state']) ??
          retailerMap['state'] ??
          shippingMap['state'],
    ).trim();
    final pincode = _toStr(
      _first(j, ['pincode', 'shipping_pincode']) ??
          retailerMap['pincode'] ??
          shippingMap['pincode'],
    ).trim();
    final address = _toStr(
      _first(j, ['full_address', 'address', 'shipping_address']) ??
          retailerMap['address'] ??
          shippingMap['address'],
    ).trim();
    final billingParts = [
      _toStr(_first(j, ['bill_address']) ?? billingMap['address']).trim(),
      _toStr(_first(j, ['bill_city']) ?? billingMap['city']).trim(),
      _toStr(_first(j, ['bill_state']) ?? billingMap['state']).trim(),
      _toStr(_first(j, ['bill_pincode']) ?? billingMap['pincode']).trim(),
    ].where((s) => s.isNotEmpty).toList();
    final billingAddress = billingParts.join(', ');
    final gst = _toStr(
      _first(j, ['bill_gst', 'gst']) ??
          retailerMap['gst'] ??
          billingMap['gst'],
    ).trim();

    final total = _firstAmount(j, [
          'invoice_total',
          'order_total',
          'total_amount',
          'grand_total',
          'subtotal',
          'total',
          'amount',
        ]) ??
        _firstAmount(pricingMap, ['order_total', 'total']) ??
        _firstAmount(invoiceMap, ['total', 'subtotal', 'total_amount']) ??
        0;
    final isVisitCollection = visitId > 0 &&
        j['due_amount'] == null &&
        j['total_amount'] == null &&
        j['invoice_total'] == null;
    var paid = _firstAmount(j, [
          'paid_amount',
          'collected_amount',
          'received_amount',
          'paid',
          if (isVisitCollection) 'amount',
        ]) ??
        _firstAmount(paymentMap, ['paid_amount', 'collected_amount']) ??
        _firstAmount(invoiceMap, ['paid_amount']) ??
        0;
    var due = isVisitCollection
        ? 0.0
        : (_firstAmount(j, _kDuePayKeys) ??
            _firstAmount(paymentMap, ['due_amount', 'pending_amount']) ??
            _firstAmount(invoiceMap, ['due_amount']) ??
            0);

    final rawPayStatus = _toStr(
      _first(j, ['payment_status', 'status']) ??
          _first(paymentMap, ['status', 'payment_status']) ??
          invoiceMap['payment_status'],
    ).trim();
    final payStatus = rawPayStatus.isNotEmpty
        ? rawPayStatus
        : (isVisitCollection ? 'Collected' : '');

    if (payStatus.toLowerCase() == 'paid' || isVisitCollection) {
      if (paid <= 0 && total > 0) paid = total;
      due = 0;
    } else if (due <= 0 &&
        total > paid &&
        payStatus.toLowerCase() != 'cancelled') {
      due = total - paid;
    }

    final rawDueDate = _toStr(
      _first(j, ['due_display', 'due_date']) ??
          paymentMap['due_date'] ??
          invoiceMap['due_date'],
    ).trim();
    final dueDate = rawDueDate == '0000-00-00' ? '' : rawDueDate;
    final invoiceDate = _toStr(
      _first(j, ['invoice_date', 'formatted_date', 'created_at', 'order_date', 'date']) ??
          invoiceMap['invoice_date'],
    ).trim();
    final orderDate = _toStr(
      _first(j, ['order_date', 'formatted_date', 'created_at', 'date']),
    ).trim();
    final paymentDate = _toStr(
      _first(j, ['payment_date', 'last_payment_date', 'date']) ??
          paymentMap['payment_date'],
    ).trim();

    final rawLabel = _toStr(
      _first(j, ['status_label', 'badge']) ?? paymentMap['badge'],
    ).trim();
    final parsedDueDate = _toDate(dueDate);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final overdueByDate =
        parsedDueDate != null && parsedDueDate.isBefore(today) && due > 0.01;
    final isOverdue = _toBool(j['is_overdue']) ||
        rawLabel.toLowerCase() == 'overdue' ||
        (payStatus.toLowerCase() != 'paid' && overdueByDate);

    var overdueDays = _toInt(_first(j, ['overdue_days', 'days_overdue']));
    if (overdueDays <= 0 && overdueByDate) {
      overdueDays = today.difference(parsedDueDate).inDays;
    }

    final payMethod = _toStr(
      _first(j, ['payment_method', 'payment_mode', 'method']) ??
          paymentMap['method'] ??
          invoiceMap['payment_method'],
    ).trim();
    final ordStatus = _toStr(
      _first(j, ['order_status']) ?? nestedOrder['order_status'],
    ).trim();
    final invStatus = _toStr(
      _first(j, ['invoice_status']) ?? invoiceMap['invoice_status'],
    ).trim();

    final viewUrl = _toStr(
      _first(j, ['invoice_view_url', 'view_url']) ??
          _first(invoiceMap, ['view_url', 'invoice_view_url']),
    ).trim();
    final pdfUrl = _toStr(
      _first(j, ['invoice_pdf_url', 'invoice_pdf', 'pdf_url']) ??
          _first(invoiceMap, ['pdf_url', 'invoice_pdf_url']),
    ).trim();

    final rawItems = _first(j, ['items', 'order_items', 'products']) ??
        orderDetailsMap['items'];
    final items = rawItems is List
        ? _toList(rawItems, SalesmanOrderItem.fromJson)
        : const <SalesmanOrderItem>[];

    final rawPayments = _first(j, [
      'payments',
      'payment_history',
      'collections',
      'collection_history',
      'ledger',
      'transactions',
    ]);
    final payments = rawPayments is List
        ? _toList(rawPayments, SalesmanCollectionPaymentRecord.fromJson)
        : const <SalesmanCollectionPaymentRecord>[];

    final rawTimeline = _first(j, ['timeline', 'tracking_timeline']) ??
        orderDetailsMap['timeline'];
    final timeline = rawTimeline is List
        ? _toList(rawTimeline, SalesmanOrderTimelineStep.fromJson)
        : const <SalesmanOrderTimelineStep>[];

    final count = _toInt(
      _first(j, ['items_count', 'item_count']) ?? pricingMap['item_count'],
    );
    final notes = _toStr(
      _first(j, ['notes', 'order_notes', 'remarks']) ?? poMap['remarks'],
    ).trim();

    return SalesmanCollectionItem(
      orderId: resolvedOrderId,
      invoiceId: invoiceId,
      invoiceNumber: invNo,
      orderNumber: orderNo,
      poNumber: poNo.isEmpty ? null : poNo,
      retailerId: _toInt(
        _first(j, ['retailer_id', 'user_id']) ??
            retailerMap['id'] ??
            customerMap['id'],
      ),
      retailerName: retailerName,
      shopName: shopName,
      ownerName: ownerName.isEmpty ? null : ownerName,
      retailerCode: retailerCode.isEmpty ? null : retailerCode,
      retailerMobile: mobile.isEmpty ? null : mobile,
      city: city.isEmpty ? null : city,
      state: state.isEmpty ? null : state,
      pincode: pincode.isEmpty ? null : pincode,
      fullAddress: address.isEmpty ? null : address,
      billingAddress: billingAddress.isEmpty ? null : billingAddress,
      gst: gst.isEmpty ? null : gst,
      totalAmount: total,
      paidAmount: paid,
      dueAmount: due,
      invoiceDate: invoiceDate.isEmpty ? null : invoiceDate,
      orderDate: orderDate.isEmpty ? null : orderDate,
      dueDate: dueDate.isEmpty ? null : dueDate,
      paymentDate: paymentDate.isEmpty ? null : paymentDate,
      paymentStatus: payStatus.isEmpty ? 'Pending' : payStatus,
      statusLabel: rawLabel,
      paymentMethod: payMethod.isEmpty ? null : payMethod,
      orderStatus: ordStatus.isEmpty ? null : ordStatus,
      invoiceStatus: invStatus.isEmpty ? null : invStatus,
      isOverdue: isOverdue,
      overdueDays: overdueDays,
      invoiceViewUrl: viewUrl.isEmpty ? null : viewUrl,
      invoicePdfUrl: pdfUrl.isEmpty ? null : pdfUrl,
      itemsCount: count > 0 ? count : items.length,
      items: items,
      payments: payments,
      timeline: timeline,
      notes: notes.isEmpty ? null : notes,
    );
  }
}

/// Summary metrics for `GET v1/salesman/collections`.
class SalesmanCollectionsSummary {
  final int totalCount;
  final double totalDue;
  final double totalAmount;
  final double paidAmount;
  final int overdueCount;
  final double overdueAmount;
  final int pendingCount;

  const SalesmanCollectionsSummary({
    this.totalCount = 0,
    this.totalDue = 0,
    this.totalAmount = 0,
    this.paidAmount = 0,
    this.overdueCount = 0,
    this.overdueAmount = 0,
    this.pendingCount = 0,
  });

  factory SalesmanCollectionsSummary.fromJson(
    Map<String, dynamic> j, {
    List<SalesmanCollectionItem> items = const [],
  }) {
    final totalCount = _toInt(_first(j, [
      'total_pending_count',
      'pending_payments_count',
      'pending_invoice_count',
      'total_collections',
      'collections_count',
      'total_count',
      'total_orders',
      'total_invoices',
      'total',
      'count',
    ]));
    final totalDue = _firstAmount(j, _kDuePayKeys);
    final totalAmount = _firstAmount(j, [
      'total_value',
      'gross_total',
      'invoice_total',
      'order_total',
      'total_sales',
    ]);
    final paidAmount = _firstAmount(j, [
      'paid_total',
      'total_paid',
      'collected_amount',
      'collected_total',
      'total_collected',
      'paid_amount',
    ]);
    final overdueCount = _toInt(_first(j, [
      'overdue_count',
      'overdue_invoice_count',
      'overdue_orders',
    ]));
    final overdueAmount = _firstAmount(j, [
      'overdue_amount',
      'overdue_total',
      'total_overdue',
    ]);
    final pendingCount = _toInt(_first(j, [
      'pending_count',
      'pending_orders',
      'unpaid_count',
    ]));

    final sumDue = items.fold<double>(0, (s, e) => s + e.dueAmount);
    final sumTotal = items.fold<double>(0, (s, e) => s + e.totalAmount);
    final sumPaid = items.fold<double>(0, (s, e) => s + e.paidAmount);
    final computedOverdueCount = items.where((e) => e.isOverdue).length;
    final computedOverdueAmt = items
        .where((e) => e.isOverdue)
        .fold<double>(0, (s, e) => s + e.dueAmount);
    final computedPendingCount = items.where((e) => !e.isPaid).length;

    return SalesmanCollectionsSummary(
      totalCount: totalCount > 0 ? totalCount : items.length,
      totalDue: (totalDue != null && totalDue > 0) ? totalDue : sumDue,
      totalAmount:
          (totalAmount != null && totalAmount > 0) ? totalAmount : sumTotal,
      paidAmount: (paidAmount != null && paidAmount > 0) ? paidAmount : sumPaid,
      overdueCount: overdueCount > 0 ? overdueCount : computedOverdueCount,
      overdueAmount: (overdueAmount != null && overdueAmount > 0)
          ? overdueAmount
          : computedOverdueAmt,
      pendingCount: pendingCount > 0 ? pendingCount : computedPendingCount,
    );
  }
}

/// Paginated response for `GET v1/salesman/collections`.
class SalesmanCollectionsPage {
  final int salesmanId;
  final String salesmanName;
  final SalesmanCollectionsSummary summary;
  final List<SalesmanCollectionItem> items;
  final int page;
  final int limit;
  final int total;
  final int totalPages;
  final bool hasMore;

  const SalesmanCollectionsPage({
    this.salesmanId = 0,
    this.salesmanName = '',
    this.summary = const SalesmanCollectionsSummary(),
    this.items = const [],
    this.page = 1,
    this.limit = 20,
    this.total = 0,
    this.totalPages = 1,
    this.hasMore = false,
  });

  factory SalesmanCollectionsPage.fromResponse(Map<String, dynamic> res) {
    final rawData = res['data'];
    if (rawData is List) {
      final list = _toList(rawData, SalesmanCollectionItem.fromJson);
      return SalesmanCollectionsPage(
        summary: SalesmanCollectionsSummary.fromJson(const {}, items: list),
        items: list,
        total: list.length,
      );
    }

    final map = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : Map<String, dynamic>.from(res);

    final rawItems = _first(map, [
      'collections',
      'pending_payments',
      'dues',
      'pending_dues',
      'invoices',
      'orders',
      'payments',
      'items',
      'records',
      'list',
      'rows',
    ]);
    final items = rawItems is List
        ? _toList(rawItems, SalesmanCollectionItem.fromJson)
        : const <SalesmanCollectionItem>[];

    final pagination = _asMap(_first(map, ['pagination', 'meta']));
    final summarySource = <String, dynamic>{
      ...map,
      ..._asMap(map['counts']),
      ..._asMap(map['stats']),
      ..._asMap(map['summary']),
      ..._asMap(map['totals']),
      ...pagination,
    };
    final summary = SalesmanCollectionsSummary.fromJson(
      summarySource,
      items: items,
    );

    final page = _toInt(
      _first(pagination, ['page', 'current_page']) ?? map['page'],
    );
    final limit = _toInt(
      _first(pagination, ['limit', 'per_page']) ?? map['limit'],
    );
    final total = _toInt(
      _first(pagination, ['total', 'total_items', 'total_records']) ??
          _first(map, ['total', 'total_count']) ??
          summary.totalCount,
    );
    final resolvedPage = page > 0 ? page : 1;
    final resolvedLimit =
        limit > 0 ? limit : (items.isNotEmpty ? items.length : 20);
    final rawTotalPages = _toInt(
      _first(pagination, ['total_pages', 'last_page']),
    );
    final totalPages = rawTotalPages > 0
        ? rawTotalPages
        : (resolvedLimit > 0
            ? ((total + resolvedLimit - 1) ~/ resolvedLimit).clamp(1, 999999)
            : 1);
    final rawHasMore =
        _first(pagination, ['has_more', 'has_next', 'has_next_page']) ??
            map['has_more'];
    final hasMore = rawHasMore != null
        ? _toBool(rawHasMore)
        : (resolvedPage < totalPages && items.isNotEmpty);

    final salesmanMap = _asMap(map['salesman']);
    return SalesmanCollectionsPage(
      salesmanId: _toInt(_first(map, ['salesman_id']) ?? salesmanMap['id']),
      salesmanName:
          _toStr(_first(map, ['salesman_name']) ?? salesmanMap['name']).trim(),
      summary: summary,
      items: items,
      page: resolvedPage,
      limit: resolvedLimit,
      total: total > 0 ? total : items.length,
      totalPages: totalPages,
      hasMore: hasMore,
    );
  }
}

/// Line item returned by `GET / POST v1/salesman/cart`.
class SalesmanCartItem {
  final int cartId;
  final int retailerId;
  final int productId;
  final String productName;
  final String brand;
  final int categoryId;
  final String? photoUrl;
  final int unitsPerCase;
  final String packingType;
  final String unitSize;
  final int quantity;
  final double unitPrice;
  final double mrpCase;
  final double lineTotal;
  final int stock;
  final String availabilityStatus;
  final bool stockValid;

  const SalesmanCartItem({
    this.cartId = 0,
    this.retailerId = 0,
    required this.productId,
    required this.productName,
    this.brand = '',
    this.categoryId = 0,
    this.photoUrl,
    this.unitsPerCase = 1,
    this.packingType = '',
    this.unitSize = '',
    this.quantity = 0,
    this.unitPrice = 0,
    this.mrpCase = 0,
    this.lineTotal = 0,
    this.stock = 0,
    this.availabilityStatus = 'Available',
    this.stockValid = true,
  });

  factory SalesmanCartItem.fromJson(Map<String, dynamic> j) {
    final unitPrice = _firstAmount(j, [
          'unit_price',
          'billing_case',
          'price',
          'product_price',
        ]) ??
        0;
    final mrp = _firstAmount(j, ['mrp_case', 'mrp']) ?? unitPrice;
    final qty = _toInt(_first(j, ['quantity', 'product_quantity', 'qty']));
    final photo = _toStr(_first(j, ['photo_url', 'image_url', 'image'])).trim();
    final stock = _toInt(_first(j, ['available_stock', 'stock']));
    final avail = _toStr(j['availability_status']).trim();
    return SalesmanCartItem(
      cartId: _toInt(_first(j, ['cart_id', 'cart_item_id', 'id'])),
      retailerId: _toInt(j['retailer_id']),
      productId: _toInt(_first(j, ['product_id', 'id'])),
      productName: _toStr(_first(j, ['product_name', 'name', 'title'])).trim(),
      brand: _toStr(j['brand']).trim(),
      categoryId: _toInt(j['category_id']),
      photoUrl: photo.isEmpty ? null : photo,
      unitsPerCase: _toInt(_first(j, ['units_per_case', 'units'])),
      packingType: _toStr(j['packing_type']).trim(),
      unitSize: _toStr(j['unit_size']).trim(),
      quantity: qty,
      unitPrice: unitPrice,
      mrpCase: mrp > 0 ? mrp : unitPrice,
      lineTotal: _firstAmount(j, ['line_total', 'item_final', 'item_gross']) ??
          (unitPrice * qty),
      stock: stock,
      availabilityStatus: avail.isEmpty ? 'Available' : avail,
      stockValid: j['stock_valid'] == null
          ? true
          : _toBool(j['stock_valid'], fallback: true),
    );
  }

  SalesmanOrderProduct toOrderProduct() {
    final availLower = availabilityStatus.toLowerCase();
    final isAvail = availLower.isEmpty || availLower == 'available';
    final effectiveMrp = mrpCase > 0 ? mrpCase : unitPrice;
    final discountPct = effectiveMrp > unitPrice && effectiveMrp > 0
        ? (((effectiveMrp - unitPrice) / effectiveMrp) * 100).round()
        : 0;
    return SalesmanOrderProduct(
      id: productId,
      name: productName,
      brand: brand,
      categoryId: categoryId,
      unitSize: unitSize,
      units: unitsPerCase,
      packingType: packingType,
      photoUrl: photoUrl,
      price: unitPrice,
      mrp: effectiveMrp,
      discountPct: discountPct,
      availableStock: stock,
      isAvailable: isAvail && (stockValid || stock > 0),
      isLowStock: stock > 0 && stock <= 5,
    );
  }
}

/// Response model for `GET / POST v1/salesman/cart`.
class SalesmanCart {
  final int salesmanId;
  final String salesmanName;
  final int retailerId;
  final int itemsCount;
  final int totalCases;
  final double subtotal;
  final double totalMrp;
  final double estimatedMargin;
  final bool hasStockIssue;
  final List<SalesmanCartItem> items;

  const SalesmanCart({
    this.salesmanId = 0,
    this.salesmanName = '',
    this.retailerId = 0,
    this.itemsCount = 0,
    this.totalCases = 0,
    this.subtotal = 0,
    this.totalMrp = 0,
    this.estimatedMargin = 0,
    this.hasStockIssue = false,
    this.items = const [],
  });

  factory SalesmanCart.fromResponse(Map<String, dynamic> res) {
    final rawData = res['data'];
    final dataMap = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : Map<String, dynamic>.from(res);
    final cartMap = dataMap['cart'] is Map
        ? Map<String, dynamic>.from(dataMap['cart'] as Map)
        : dataMap;
    final summary = _asMap(cartMap['summary']);

    final items = _toList(cartMap['items'], SalesmanCartItem.fromJson)
        .where((e) => e.productId > 0 && e.quantity > 0)
        .toList();
    final totalCases = _toInt(
      _first(cartMap, ['total_cases', 'total_units']) ??
          summary['total_cases'],
    );
    final subtotal = _firstAmount(cartMap, ['subtotal']) ??
        _firstAmount(summary, ['net_payable', 'gross_total']) ??
        items.fold<double>(0, (sum, e) => sum + e.lineTotal);
    final totalMrp = _firstAmount(cartMap, ['total_mrp']) ??
        _firstAmount(summary, ['total_mrp']) ??
        items.fold<double>(0, (sum, e) => sum + e.mrpCase * e.quantity);

    return SalesmanCart(
      salesmanId: _toInt(cartMap['salesman_id']),
      salesmanName: _toStr(cartMap['salesman_name']).trim(),
      retailerId: _toInt(cartMap['retailer_id']),
      itemsCount: _toInt(cartMap['items_count']) > 0
          ? _toInt(cartMap['items_count'])
          : items.length,
      totalCases: totalCases > 0
          ? totalCases
          : items.fold<int>(0, (sum, e) => sum + e.quantity),
      subtotal: subtotal,
      totalMrp: totalMrp,
      estimatedMargin: _firstAmount(cartMap, ['estimated_margin']) ??
          (totalMrp - subtotal).clamp(0, double.infinity),
      hasStockIssue: _toBool(cartMap['has_stock_issue']),
      items: items,
    );
  }
}

/// Visit history entry rendered in Retailer Business Overview.
class SalesmanRetailerVisitRecord {
  final int id;
  final int retailerId;
  final String shopName;
  final String purpose;
  final String shopType;
  final String paymentMode;
  final double collectionAmount;
  final String invoiceNumber;
  final String remarks;
  final String visitedAt;
  final String salesmanName;

  const SalesmanRetailerVisitRecord({
    this.id = 0,
    this.retailerId = 0,
    this.shopName = '',
    this.purpose = '',
    this.shopType = '',
    this.paymentMode = '',
    this.collectionAmount = 0,
    this.invoiceNumber = '',
    this.remarks = '',
    this.visitedAt = '',
    this.salesmanName = '',
  });

  String get purposeLabel {
    switch (purpose.trim().toLowerCase()) {
      case 'order':
        return 'Order booking';
      case 'payment':
      case 'collection':
        return 'Payment collection';
      case 'relation':
      case 'relationship':
        return 'Relationship visit';
      default:
        return purpose.trim().isNotEmpty ? purpose.trim() : 'Visit';
    }
  }

  factory SalesmanRetailerVisitRecord.fromDsrVisit(DsrVisitEntry e) {
    final dt = e.visitedAt;
    final ymd =
        '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    return SalesmanRetailerVisitRecord(
      retailerId: e.retailerId ?? 0,
      shopName: e.shopName,
      purpose: e.purpose,
      shopType: e.shopType,
      paymentMode: e.paymentMode,
      collectionAmount: e.collectionAmount,
      invoiceNumber: e.invoiceNumber,
      remarks: e.remarks,
      visitedAt: ymd,
    );
  }

  factory SalesmanRetailerVisitRecord.fromJson(Map<String, dynamic> j) {
    return SalesmanRetailerVisitRecord(
      id: _toInt(_first(j, ['id', 'visit_id'])),
      retailerId: _toInt(_first(j, ['retailer_id'])),
      shopName: _toStr(_first(j, ['shop_name', 'retailer_name'])).trim(),
      purpose: _toStr(_first(j, ['purpose', 'visit_purpose', 'type'])).trim(),
      shopType: _toStr(_first(j, ['shop_type'])).trim(),
      paymentMode: _toStr(_first(j, ['payment_mode', 'collection_type', 'mode'])).trim(),
      collectionAmount:
          _firstAmount(j, ['collection_amount', 'amount', 'collected']) ?? 0,
      invoiceNumber: _toStr(_first(j, ['invoice_number', 'invoice_no'])).trim(),
      remarks: _toStr(_first(j, ['remarks', 'notes', 'comment', 'comments'])).trim(),
      visitedAt: _toStr(
        _first(j, ['visited_at', 'visit_date', 'created_at', 'date']),
      ).trim(),
      salesmanName: _toStr(_first(j, ['salesman_name', 'visited_by'])).trim(),
    );
  }
}

/// Retailer Business Overview payload shown inside DSR -> Retailer Overview tab.
class SalesmanRetailerOverviewData {
  final List<SalesmanPortfolioItem> mappedRetailers;
  final SalesmanPortfolioItem? selectedRetailer;
  final List<SalesmanApprovedOrder> orders;
  final List<InvoiceListItem> invoices;
  final List<SalesmanCollectionItem> pendingPayments;
  final List<SalesmanCollectionPaymentRecord> paymentHistory;
  final List<SalesmanCollectionItem> myCollections;
  final List<SalesmanRetailerVisitRecord> visitHistory;
  final double creditLimit;
  final double currentBalance;
  final double overdueAmount;
  final double availableCredit;
  final int totalOrders;
  final double totalOrderValue;
  final int totalInvoices;
  final double totalPaid;
  final double pendingAmount;
  final int pendingPaymentsCount;
  final int creditDurationDays;
  final double? creditUtilisationPct;
  final int? periodOrdersCount;
  final double? periodSalesAmount;
  final double? periodPaidAmount;
  final double? periodOutstandingAmount;
  final String overviewScope;
  final int maxPageCount;
  final Map<String, int> sectionPageCounts;
  final Map<String, int> sectionMatchedCounts;

  const SalesmanRetailerOverviewData({
    this.mappedRetailers = const [],
    this.selectedRetailer,
    this.orders = const [],
    this.invoices = const [],
    this.pendingPayments = const [],
    this.paymentHistory = const [],
    this.myCollections = const [],
    this.visitHistory = const [],
    this.creditLimit = 0,
    this.currentBalance = 0,
    this.overdueAmount = 0,
    this.availableCredit = 0,
    this.totalOrders = 0,
    this.totalOrderValue = 0,
    this.totalInvoices = 0,
    this.totalPaid = 0,
    this.pendingAmount = 0,
    this.pendingPaymentsCount = 0,
    this.creditDurationDays = 0,
    this.creditUtilisationPct,
    this.periodOrdersCount,
    this.periodSalesAmount,
    this.periodPaidAmount,
    this.periodOutstandingAmount,
    this.overviewScope = '',
    this.maxPageCount = 1,
    this.sectionPageCounts = const {},
    this.sectionMatchedCounts = const {},
  });

  double get resolvedCreditUtilisationPct {
    if (creditUtilisationPct != null) {
      return creditUtilisationPct!.clamp(0, 100).toDouble();
    }
    if (creditLimit <= 0) return 0;
    return ((currentBalance / creditLimit) * 100).clamp(0, 100).toDouble();
  }

  int get resolvedCreditDurationDays =>
      creditDurationDays > 0
          ? creditDurationDays
          : (selectedRetailer?.creditDuration.toInt() ?? 0);

  int get resolvedPendingPaymentsCount =>
      pendingPaymentsCount > 0 ? pendingPaymentsCount : pendingPayments.length;

  int get resolvedPeriodOrdersCount => periodOrdersCount ?? totalOrders;

  double get resolvedPeriodSalesAmount =>
      periodSalesAmount ?? totalOrderValue;

  double get resolvedPeriodPaidAmount => periodPaidAmount ?? totalPaid;

  double get resolvedPeriodOutstandingAmount =>
      periodOutstandingAmount ?? currentBalance;

  factory SalesmanRetailerOverviewData.fromResponse(Map<String, dynamic> res) {
    final rawData = res['data'];
    final map = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : Map<String, dynamic>.from(res);
    final detailMap = _asMap(map['detail']);
    final sectionsMap = _asMap(map['sections']);
    final sectionCountsMap = _asMap(map['section_counts']);
    final paginationMap = _asMap(map['pagination']);
    final overviewScope = _toStr(map['overview_scope']).trim();
    final selectedRetailerId = _toInt(map['selected_retailer_id']);

    final searchMaps = <Map<String, dynamic>>[
      map,
      if (detailMap.isNotEmpty) detailMap,
      for (final k in const [
        'overview',
        'retailer_overview',
        'records',
        'lists',
        'sections',
        'transactions',
        'history',
        'details',
        'data',
      ])
        if (map[k] is Map) Map<String, dynamic>.from(map[k] as Map),
    ];

    final rawRetailers = _firstInMaps(searchMaps, [
      'mapped_retailers',
      'retailers',
      'active_retailers',
      'outlets',
      'addresses',
      'portfolio',
      'retailer_list',
    ]);
    final mapped = _toList(rawRetailers, SalesmanPortfolioItem.fromJson);

    final selectedRaw = _firstInMaps([map], [
      'selected_retailer',
      'retailer',
      'retailer_info',
      'account',
      'active_retailer',
    ]);
    final detailRetailerMap = _asMap(detailMap['retailer']);
    final selectedMap = <String, dynamic>{
      ..._asMap(detailRetailerMap['vendor_assessment']),
      ..._asMap(detailRetailerMap['profile']),
      if (detailRetailerMap.isNotEmpty) ...detailRetailerMap,
      if (selectedRaw is Map) ...Map<String, dynamic>.from(selectedRaw),
    };
    final detailDistributor = _asMap(detailRetailerMap['distributor']);
    if (detailDistributor.isNotEmpty &&
        _toStr(selectedMap['distributor_name']).trim().isEmpty) {
      selectedMap['distributor_name'] =
          _toStr(detailDistributor['name']).trim();
    }

    SalesmanPortfolioItem? matchedMapped;
    if (selectedRetailerId > 0) {
      for (final r in mapped) {
        if (r.retailerId == selectedRetailerId || r.accountId == selectedRetailerId) {
          matchedMapped = r;
          break;
        }
      }
    }

    SalesmanPortfolioItem? selected;
    if (selectedMap.isNotEmpty) {
      final parsedSelected = SalesmanPortfolioItem.fromJson(selectedMap);
      selected = matchedMapped == null
          ? parsedSelected
          : SalesmanPortfolioItem(
              retailerId: parsedSelected.retailerId > 0
                  ? parsedSelected.retailerId
                  : matchedMapped.retailerId,
              formId: parsedSelected.formId > 0
                  ? parsedSelected.formId
                  : matchedMapped.formId,
              userId: parsedSelected.userId > 0
                  ? parsedSelected.userId
                  : matchedMapped.userId,
              accountId: parsedSelected.accountId > 0
                  ? parsedSelected.accountId
                  : matchedMapped.accountId,
              distributorName: parsedSelected.distributorName.isNotEmpty
                  ? parsedSelected.distributorName
                  : matchedMapped.distributorName,
              shopName: parsedSelected.shopName.isNotEmpty
                  ? parsedSelected.shopName
                  : matchedMapped.shopName,
              ownerName: parsedSelected.ownerName.isNotEmpty
                  ? parsedSelected.ownerName
                  : matchedMapped.ownerName,
              licenseName: parsedSelected.licenseName.isNotEmpty
                  ? parsedSelected.licenseName
                  : matchedMapped.licenseName,
              licenseNumber: parsedSelected.licenseNumber.isNotEmpty
                  ? parsedSelected.licenseNumber
                  : matchedMapped.licenseNumber,
              retailerCode: parsedSelected.retailerCode.isNotEmpty
                  ? parsedSelected.retailerCode
                  : matchedMapped.retailerCode,
              mobile: parsedSelected.mobile.isNotEmpty
                  ? parsedSelected.mobile
                  : matchedMapped.mobile,
              email: parsedSelected.email.isNotEmpty
                  ? parsedSelected.email
                  : matchedMapped.email,
              fullAddress: parsedSelected.fullAddress.isNotEmpty
                  ? parsedSelected.fullAddress
                  : matchedMapped.fullAddress,
              city: parsedSelected.city.isNotEmpty
                  ? parsedSelected.city
                  : matchedMapped.city,
              state: parsedSelected.state.isNotEmpty
                  ? parsedSelected.state
                  : matchedMapped.state,
              category: parsedSelected.category.isNotEmpty
                  ? parsedSelected.category
                  : matchedMapped.category,
              status: parsedSelected.status.isNotEmpty
                  ? parsedSelected.status
                  : matchedMapped.status,
              creditLimit: parsedSelected.creditLimit > 0
                  ? parsedSelected.creditLimit
                  : matchedMapped.creditLimit,
              creditDuration: parsedSelected.creditDuration > 0
                  ? parsedSelected.creditDuration
                  : matchedMapped.creditDuration,
              currentBalance: parsedSelected.currentBalance > 0
                  ? parsedSelected.currentBalance
                  : matchedMapped.currentBalance,
              overdueAmount: parsedSelected.overdueAmount > 0
                  ? parsedSelected.overdueAmount
                  : matchedMapped.overdueAmount,
              monthlyPurchase: parsedSelected.monthlyPurchase > 0
                  ? parsedSelected.monthlyPurchase
                  : matchedMapped.monthlyPurchase,
              lifetimeOrderValue: parsedSelected.lifetimeOrderValue > 0
                  ? parsedSelected.lifetimeOrderValue
                  : matchedMapped.lifetimeOrderValue,
              totalOrders: parsedSelected.totalOrders > 0
                  ? parsedSelected.totalOrders
                  : matchedMapped.totalOrders,
            );
    } else if (matchedMapped != null) {
      selected = matchedMapped;
    } else if (overviewScope != 'mapped_retailer_selector' &&
        mapped.isNotEmpty) {
      selected = mapped.first;
    }

    final sectionPageCounts = <String, int>{};
    final sectionMatchedCounts = <String, int>{};
    for (final key in const [
      'orders',
      'invoices',
      'pending',
      'payments',
      'collections',
      'visits',
    ]) {
      final sec = _asMap(sectionsMap[key]);
      final cnt = _asMap(sectionCountsMap[key]);
      final pc = _toInt(_first(sec, ['page_count']) ?? cnt['page_count']);
      final mr = _toInt(_first(sec, ['matched_rows']) ?? cnt['matched_rows']);
      if (pc > 0) sectionPageCounts[key] = pc;
      if (mr >= 0 && (sec.isNotEmpty || cnt.isNotEmpty)) {
        sectionMatchedCounts[key] = mr;
      }
    }
    final maxPageCount = _toInt(paginationMap['max_page_count']);

    final hasSections = sectionsMap.isNotEmpty;
    dynamic sectionRows(String sectionKey, List<String> fallbackKeys) {
      if (hasSections && sectionsMap.containsKey(sectionKey)) {
        final sec = _asMap(sectionsMap[sectionKey]);
        if (sec.containsKey('rows')) return sec['rows'];
        if (sectionsMap[sectionKey] is List) return sectionsMap[sectionKey];
      }
      return _firstInMaps(searchMaps, fallbackKeys);
    }

    var orders = _toList(
      sectionRows('orders', [
        'orders',
        'recent_orders',
        'approved_orders',
        'orders_list',
        'order_list',
        'retailer_orders',
        'order_history',
        'booked_orders',
        'sales_orders',
      ]),
      SalesmanApprovedOrder.fromJson,
    );
    var invoices = _toList(
      sectionRows('invoices', [
        'invoices',
        'recent_invoices',
        'invoices_list',
        'invoice_list',
        'retailer_invoices',
        'invoice_history',
        'bills',
      ]),
      InvoiceListItem.fromJson,
    );
    var pendingPayments = _toList(
      sectionRows('pending', [
        'pending_payments',
        'pending_overdue_payments',
        'pending_or_overdue_payments',
        'pending_and_overdue_payments',
        'overdue_payments',
        'pending_overdue',
        'dues',
        'pending_dues',
        'outstanding_payments',
        'pending_invoices',
        'unpaid_invoices',
        'pending_collections',
        'overdue_dues',
      ]),
      SalesmanCollectionItem.fromJson,
    );
    var paymentHistory = _toList(
      sectionRows('payments', [
        'payment_history',
        'payments_history',
        'payments',
        'recent_payments',
        'payment_records',
        'paid_payments',
        'retailer_payments',
        'payment_transactions',
      ]),
      SalesmanCollectionPaymentRecord.fromJson,
    );
    var myCollections = _toList(
      sectionRows('collections', [
        'my_collections',
        'salesman_collections',
        'collections',
        'collections_list',
        'collection_history',
        'collected_payments',
      ]),
      SalesmanCollectionItem.fromJson,
    );
    final visitHistory = _toList(
      sectionRows('visits', [
        'visit_history',
        'visits_history',
        'visits',
        'daily_visits',
        'retailer_visits',
        'visit_logs',
        'dsr_visits',
      ]),
      SalesmanRetailerVisitRecord.fromJson,
    );

    if (!hasSections) {
      if (orders.isEmpty && invoices.isNotEmpty) {
        orders = invoices
            .map(
              (inv) => SalesmanApprovedOrder(
                orderId: inv.id,
                orderNumber: inv.invoiceNumber.isNotEmpty
                    ? inv.invoiceNumber
                    : 'INV-${inv.id}',
                invoiceNumber:
                    inv.invoiceNumber.isNotEmpty ? inv.invoiceNumber : null,
                retailerId: inv.retailerId,
                retailerName: inv.customerName,
                total: inv.subtotal,
                paidAmount:
                    inv.paymentStatus.toLowerCase() == 'paid' ? inv.subtotal : 0,
                dueAmount:
                    inv.paymentStatus.toLowerCase() == 'paid' ? 0 : inv.subtotal,
                paymentStatus: inv.paymentStatus.isNotEmpty
                    ? inv.paymentStatus
                    : 'Pending',
                paymentMethod: inv.paymentMethod,
                invoiceAvailable: inv.id > 0 || inv.invoiceNumber.isNotEmpty,
                invoicePdfUrl: inv.pdfUrl,
                createdAt: inv.createdAt,
              ),
            )
            .toList();
      }

      if (invoices.isEmpty && (orders.isNotEmpty || pendingPayments.isNotEmpty || myCollections.isNotEmpty)) {
        final seenInvKeys = <String>{};
        final derivedInvoices = <InvoiceListItem>[];
        for (final o in orders) {
          final invNo = (o.invoiceNumber ?? '').trim();
          if (invNo.isEmpty) continue;
          if (!seenInvKeys.add(invNo)) continue;
          derivedInvoices.add(
            InvoiceListItem(
              id: o.orderId,
              retailerId: o.retailerId,
              invoiceNumber: invNo,
              customerName: o.retailerName,
              subtotal: o.total,
              paymentStatus: o.paymentStatus,
              paymentMethod: o.paymentMethod,
              createdAt: o.formattedDate ?? o.createdAt,
              pdfUrl: o.invoicePdfUrl,
            ),
          );
        }
        for (final c in [...pendingPayments, ...myCollections]) {
          final invNo = c.invoiceNumber.trim();
          final key = invNo.isNotEmpty
              ? invNo
              : (c.invoiceId > 0 ? 'id:${c.invoiceId}' : '');
          if (key.isEmpty || !seenInvKeys.add(key)) continue;
          derivedInvoices.add(
            InvoiceListItem(
              id: c.invoiceId > 0 ? c.invoiceId : c.orderId,
              retailerId: c.retailerId,
              invoiceNumber: invNo.isNotEmpty ? invNo : 'INV-${c.invoiceId}',
              customerName: c.displayRetailer,
              subtotal: c.totalAmount > 0 ? c.totalAmount : c.dueAmount,
              paymentStatus: c.resolvedStatusLabel,
              paymentMethod: c.paymentMethod,
              createdAt: c.displayDate,
              pdfUrl: c.invoicePdfUrl,
            ),
          );
        }
        invoices = derivedInvoices;
      }

      if (pendingPayments.isEmpty) {
        if (myCollections.isNotEmpty) {
          pendingPayments = myCollections
              .where((c) => !c.isPaid && c.dueAmount > 0)
              .toList();
        }
        if (pendingPayments.isEmpty && invoices.isNotEmpty) {
          pendingPayments = invoices
              .where((inv) {
                final st = inv.paymentStatus.trim().toLowerCase();
                return st != 'paid' && st != 'cancelled' && inv.subtotal > 0;
              })
              .map((inv) {
                final st = inv.paymentStatus.trim();
                final isOverdue = st.toLowerCase().contains('overdue');
                return SalesmanCollectionItem(
                  orderId: inv.id,
                  invoiceId: inv.id,
                  invoiceNumber: inv.invoiceNumber,
                  retailerId: inv.retailerId,
                  retailerName: inv.customerName,
                  shopName: inv.customerName,
                  totalAmount: inv.subtotal,
                  dueAmount: inv.subtotal,
                  invoiceDate: inv.createdAt,
                  paymentStatus: st.isNotEmpty ? st : 'Pending',
                  statusLabel: st,
                  paymentMethod: inv.paymentMethod,
                  isOverdue: isOverdue,
                  invoicePdfUrl: inv.pdfUrl,
                );
              })
              .toList();
        }
        if (pendingPayments.isEmpty && orders.isNotEmpty) {
          pendingPayments = orders
              .where((o) => !o.isPaid && o.dueAmount > 0)
              .map(SalesmanCollectionItem.fromApprovedOrder)
              .toList();
        }
      }

      if (paymentHistory.isEmpty) {
        final derivedPayments = <SalesmanCollectionPaymentRecord>[];
        for (final c in [...myCollections, ...pendingPayments]) {
          if (c.payments.isNotEmpty) {
            for (final p in c.payments) {
              derivedPayments.add(
                SalesmanCollectionPaymentRecord(
                  id: p.id,
                  amount: p.amount,
                  paymentMode: p.paymentMode,
                  paymentDate: p.paymentDate,
                  referenceNumber: p.referenceNumber,
                  collectedBy: p.collectedBy,
                  status: p.status.isNotEmpty ? p.status : 'Paid',
                  notes: p.notes,
                  invoiceNumber: p.invoiceNumber.isNotEmpty
                      ? p.invoiceNumber
                      : c.invoiceNumber,
                  orderNumber:
                      p.orderNumber.isNotEmpty ? p.orderNumber : c.orderNumber,
                ),
              );
            }
          } else if (c.paidAmount > 0 || c.isPaid) {
            derivedPayments.add(
              SalesmanCollectionPaymentRecord(
                id: c.invoiceId > 0 ? c.invoiceId : c.orderId,
                amount: c.paidAmount > 0 ? c.paidAmount : c.totalAmount,
                paymentMode: c.paymentMethod ?? '',
                paymentDate: (c.paymentDate ?? c.displayDate).trim(),
                status: c.resolvedStatusLabel,
                invoiceNumber: c.invoiceNumber,
                orderNumber: c.orderNumber,
              ),
            );
          }
        }
        if (derivedPayments.isEmpty && orders.isNotEmpty) {
          for (final o in orders) {
            if (o.paidAmount > 0 || o.isPaid) {
              derivedPayments.add(
                SalesmanCollectionPaymentRecord(
                  id: o.orderId,
                  amount: o.paidAmount > 0 ? o.paidAmount : o.total,
                  paymentMode: o.paymentMethod ?? '',
                  paymentDate: (o.paymentDate ?? o.displayDate).trim(),
                  status: o.paymentStatus,
                  invoiceNumber: o.invoiceNumber ?? '',
                  orderNumber: o.orderNumber,
                ),
              );
            }
          }
        }
        paymentHistory = derivedPayments;
      }

      if (myCollections.isEmpty && paymentHistory.isNotEmpty) {
        myCollections = paymentHistory
            .map(
              (p) => SalesmanCollectionItem(
                orderId: p.id,
                invoiceId: p.id,
                invoiceNumber: p.invoiceNumber,
                orderNumber: p.orderNumber,
                retailerId: selected?.retailerId ?? 0,
                retailerName: selected?.displayName ?? '',
                shopName: selected?.shopName ?? '',
                totalAmount: p.amount,
                paidAmount: p.amount,
                dueAmount: 0,
                paymentDate: p.paymentDate,
                paymentStatus: p.status.isNotEmpty ? p.status : 'Paid',
                paymentMethod: p.paymentMode,
              ),
            )
            .toList();
      }
    }

    final creditMap = <String, dynamic>{
      ...map,
      ..._asMap(map['account_totals']),
      ..._asMap(map['all_time']),
      ..._asMap(map['credit_position']),
      ..._asMap(detailMap['credit']),
      ..._asMap(detailMap['summary']),
      ..._asMap(map['credit']),
      ..._asMap(map['account']),
      ..._asMap(map['summary']),
    };

    final creditLimit = _firstAmount(creditMap, ['credit_limit', 'limit']) ??
        (selected?.creditLimit ?? 0);
    final currentBalance = _firstAmount(
          creditMap,
          [
            'current_balance',
            'balance_due',
            'total_outstanding',
            'used_or_outstanding',
            'outstanding',
            'total_due',
          ],
        ) ??
        (selected?.currentBalance ?? 0);
    final overdueAmount =
        _firstAmount(creditMap, ['overdue_amount', 'overdue']) ??
            (selected?.overdueAmount ?? 0);
    final availableCredit =
        _firstAmount(creditMap, ['available_credit', 'credit_available']) ??
            (creditLimit > currentBalance ? creditLimit - currentBalance : 0.0);

    final totalOrders = _toInt(
      _first(creditMap, ['total_orders', 'orders_count']),
    );
    final totalOrderValue = _firstAmount(
          creditMap,
          ['total_order_value', 'orders_value', 'total_sales', 'lifetime_order_value'],
        ) ??
        orders.fold<double>(0, (s, o) => s + o.total);
    final totalInvoices = _toInt(
      _first(creditMap, ['total_invoices', 'invoices_count', 'invoice_count']),
    );
    final totalPaid = _firstAmount(
          creditMap,
          ['total_paid', 'paid_amount', 'collected_to_date', 'total_collected'],
        ) ??
        (paymentHistory.isNotEmpty
            ? paymentHistory.fold<double>(0, (s, p) => s + p.amount)
            : (totalOrderValue > currentBalance
                ? totalOrderValue - currentBalance
                : 0.0));
    final pendingAmount = _firstAmount(creditMap, _kDuePayKeys) ??
        pendingPayments.fold<double>(0, (s, p) => s + p.dueAmount);
    final pendingCount = _toInt(
      _first(creditMap, [
        'pending_payments_count',
        'pending_count',
        'pending_payment_count',
      ]),
    );
    final creditDuration = _toInt(
      _first(creditMap, ['credit_duration', 'credit_days', 'credit_duration_days']),
    );
    final utilisation = _tryDouble(
      _first(creditMap, [
        'credit_utilisation',
        'utilisation',
        'utilization',
        'utilization_percent',
      ]),
    );

    final rawPeriodMap = _asMap(map['period']);
    final periodMap = <String, dynamic>{
      ..._asMap(map['period_totals']),
      ..._asMap(map['period_summary']),
      ..._asMap(map['filtered_totals']),
      ...rawPeriodMap,
      ..._asMap(rawPeriodMap['orders']),
    };
    final periodOrders = periodMap.isNotEmpty
        ? _toInt(_first(periodMap, [
            'orders_in_period',
            'total_orders',
            'orders_count',
            'count',
          ]))
        : null;
    final periodSales = periodMap.isNotEmpty
        ? _firstAmount(periodMap, ['sales', 'total_sales', 'orders_value', 'amount'])
        : null;
    final periodPaid = periodMap.isNotEmpty
        ? _firstAmount(periodMap, ['paid', 'total_paid', 'paid_amount'])
        : null;
    final periodOutstanding = periodMap.isNotEmpty
        ? _firstAmount(periodMap, [
            'outstanding',
            'current_balance',
            'due_amount',
            'due',
          ])
        : null;

    return SalesmanRetailerOverviewData(
      mappedRetailers: mapped,
      selectedRetailer: selected,
      orders: orders,
      invoices: invoices,
      pendingPayments: pendingPayments,
      paymentHistory: paymentHistory,
      myCollections: myCollections,
      visitHistory: visitHistory,
      creditLimit: creditLimit,
      currentBalance: currentBalance,
      overdueAmount: overdueAmount,
      availableCredit: availableCredit,
      totalOrders: totalOrders > 0 ? totalOrders : orders.length,
      totalOrderValue: totalOrderValue,
      totalInvoices: totalInvoices > 0 ? totalInvoices : invoices.length,
      totalPaid: totalPaid,
      pendingAmount: pendingAmount,
      pendingPaymentsCount:
          pendingCount > 0 ? pendingCount : pendingPayments.length,
      creditDurationDays:
          creditDuration > 0 ? creditDuration : (selected?.creditDuration.toInt() ?? 0),
      creditUtilisationPct: utilisation,
      periodOrdersCount: periodOrders,
      periodSalesAmount: periodSales,
      periodPaidAmount: periodPaid,
      periodOutstandingAmount: periodOutstanding,
      overviewScope: overviewScope,
      maxPageCount: maxPageCount > 0 ? maxPageCount : 1,
      sectionPageCounts: sectionPageCounts,
      sectionMatchedCounts: sectionMatchedCounts,
    );
  }
}