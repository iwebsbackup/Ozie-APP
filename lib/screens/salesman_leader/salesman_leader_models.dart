import '../../core/config.dart';
import '../distributor/manage/manage_models.dart';

int _toInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? ''}'.trim()) ?? 0;
}

double _toDouble(dynamic v) {
  if (v is double) return v;
  if (v is num) return v.toDouble();
  final s = '${v ?? ''}'.replaceAll(',', '').replaceAll('₹', '').trim();
  return double.tryParse(s) ?? 0;
}

String _toStr(dynamic v) => v == null ? '' : '$v'.trim();

dynamic _first(Map<String, dynamic> j, List<String> keys) {
  for (final k in keys) {
    if (j.containsKey(k) && j[k] != null && '${j[k]}'.trim().isNotEmpty) {
      return j[k];
    }
  }
  return null;
}

Map<String, dynamic> _asMap(dynamic v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return Map<String, dynamic>.from(v);
  return const {};
}

DateTime? _toDate(dynamic v) {
  final s = _toStr(v);
  if (s.isEmpty) return null;
  return DateTime.tryParse(s) ?? DateTime.tryParse(s.split(' ').first);
}

class LeaderTodayOverview {
  final int visitsCount;
  final int ordersCount;
  final double collectionAmount;
  final String date;

  const LeaderTodayOverview({
    this.visitsCount = 0,
    this.ordersCount = 0,
    this.collectionAmount = 0,
    this.date = '',
  });

  factory LeaderTodayOverview.fromJson(Map<String, dynamic> j) {
    return LeaderTodayOverview(
      visitsCount: _toInt(_first(j, [
        'visits',
        'visits_count',
        'today_visits',
        'total_visits',
      ])),
      ordersCount: _toInt(_first(j, [
        'orders',
        'orders_count',
        'today_orders',
        'total_orders',
      ])),
      collectionAmount: _toDouble(_first(j, [
        'collection',
        'collections',
        'collection_amount',
        'today_collection',
        'today_collections',
        'total_collection',
        'total_collections',
        'sales',
        'sales_amount',
      ])),
      date: _toStr(_first(j, ['date', 'today_date'])),
    );
  }
}

class LeaderTask {
  final int id;
  final int salesmanId;
  final String salesmanName;
  final int retailerId;
  final String shopName;
  final String title;
  final String priority; // high | medium | low
  final String status; // pending | in_progress | completed
  final DateTime? dueDate;
  final String notes;
  final String createdAt;
  final Map<String, dynamic> raw;

  const LeaderTask({
    required this.id,
    this.salesmanId = 0,
    this.salesmanName = '',
    this.retailerId = 0,
    this.shopName = '',
    required this.title,
    this.priority = 'medium',
    this.status = 'pending',
    this.dueDate,
    this.notes = '',
    this.createdAt = '',
    this.raw = const {},
  });

  LeaderTask copyWith({String? status}) => LeaderTask(
        id: id,
        salesmanId: salesmanId,
        salesmanName: salesmanName,
        retailerId: retailerId,
        shopName: shopName,
        title: title,
        priority: priority,
        status: status ?? this.status,
        dueDate: dueDate,
        notes: notes,
        createdAt: createdAt,
        raw: raw,
      );

  factory LeaderTask.fromJson(Map<String, dynamic> j) {
    final title = _toStr(_first(j, [
      'title',
      'task_title',
      'subject',
      'task_name',
      'purpose',
      'name',
    ]));
    final shop = _toStr(_first(j, [
      'shop_name',
      'retailer_name',
      'outlet_name',
      'customer_name',
    ]));
    final rawStatus = _toStr(_first(j, ['status', 'task_status'])).toLowerCase();
    final status = rawStatus.replaceAll('-', '_').replaceAll(' ', '_');
    final priority =
        _toStr(_first(j, ['priority', 'task_priority'])).toLowerCase();

    return LeaderTask(
      id: _toInt(_first(j, ['id', 'task_id'])),
      salesmanId: _toInt(_first(j, ['salesman_id', 'assigned_to'])),
      salesmanName: _toStr(_first(j, [
        'salesman_name',
        'assigned_to_name',
        'assignee_name',
      ])),
      retailerId: _toInt(_first(j, ['retailer_id', 'vendor_id'])),
      shopName: shop,
      title: title.isNotEmpty
          ? title
          : (shop.isNotEmpty ? 'Visit $shop' : 'Assigned Task'),
      priority: priority.isEmpty ? 'medium' : priority,
      status: status.isEmpty ? 'pending' : status,
      dueDate: _toDate(_first(j, [
        'due_date',
        'task_date',
        'scheduled_date',
        'visit_date',
        'created_at',
      ])),
      notes: _toStr(_first(j, ['notes', 'description', 'remarks'])),
      createdAt: _toStr(_first(j, ['created_at', 'assigned_at'])),
      raw: Map<String, dynamic>.from(j),
    );
  }
}

class LeaderTaskPage {
  final List<LeaderTask> tasks;
  final int page;
  final int totalPages;
  final int total;

  const LeaderTaskPage({
    this.tasks = const [],
    this.page = 1,
    this.totalPages = 1,
    this.total = 0,
  });

  factory LeaderTaskPage.fromJson(Map<String, dynamic> j) {
    final rawList = _first(j, [
          'tasks',
          'task_history',
          'history',
          'items',
          'list',
          'rows',
          'records',
        ]) ??
        (j['data'] is List ? j['data'] : const []);
    final items = rawList is List
        ? rawList
            .whereType<Map>()
            .map((e) => LeaderTask.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <LeaderTask>[];
    final pag = _asMap(j['pagination']);
    final total = _toInt(
        _first(pag, ['total', 'total_items']) ?? _first(j, ['total']) ?? items.length);
    final page = _toInt(_first(pag, ['current_page', 'page']) ?? _first(j, ['page']) ?? 1);
    final totalPages =
        _toInt(_first(pag, ['total_pages', 'last_page']) ?? _first(j, ['total_pages']) ?? 1);
    return LeaderTaskPage(
      tasks: items,
      page: page < 1 ? 1 : page,
      totalPages: totalPages < 1 ? 1 : totalPages,
      total: total,
    );
  }
}

class LeaderDashboardData {
  final LeaderTodayOverview todayOverview;
  final int pendingFormsCount;
  final int unreadNotifications;
  final int activeSalesmenCount;
  final int totalTasksCount;

  const LeaderDashboardData({
    this.todayOverview = const LeaderTodayOverview(),
    this.pendingFormsCount = 0,
    this.unreadNotifications = 0,
    this.activeSalesmenCount = 0,
    this.totalTasksCount = 0,
  });

  LeaderDashboardData copyWith({
    LeaderTodayOverview? todayOverview,
    int? pendingFormsCount,
    int? unreadNotifications,
    int? activeSalesmenCount,
    int? totalTasksCount,
  }) =>
      LeaderDashboardData(
        todayOverview: todayOverview ?? this.todayOverview,
        pendingFormsCount: pendingFormsCount ?? this.pendingFormsCount,
        unreadNotifications: unreadNotifications ?? this.unreadNotifications,
        activeSalesmenCount: activeSalesmenCount ?? this.activeSalesmenCount,
        totalTasksCount: totalTasksCount ?? this.totalTasksCount,
      );

  factory LeaderDashboardData.fromJson(Map<String, dynamic> j) {
    final overviewMap = _asMap(_first(j, [
      'today_overview',
      'today',
      'overview',
      'summary',
      'stats',
    ]));
    final countsMap = _asMap(j['counts']);
    final notifRaw = _first(j, ['notifications', 'notification_counts']);
    final notifMap = _asMap(notifRaw);

    final pendingForms = _toInt(
      _first(j, [
            'pending_forms_count',
            'pending_review_forms',
            'review_forms_pending',
            'pending_retailer_forms',
            'review_forms_count',
            'pending_forms',
          ]) ??
          _first(countsMap, [
            'pending_forms',
            'pending_review_forms',
            'review_forms',
          ]) ??
          _first(overviewMap, ['pending_forms', 'pending_review_forms']),
    );

    final unread = _toInt(
      _first(notifMap, ['unread_count', 'unread']) ??
          _first(j, ['unread_notifications', 'notifications_count']) ??
          (notifRaw is num ? notifRaw : null),
    );

    return LeaderDashboardData(
      todayOverview: LeaderTodayOverview.fromJson(
        overviewMap.isNotEmpty ? overviewMap : j,
      ),
      pendingFormsCount: pendingForms,
      unreadNotifications: unread,
      activeSalesmenCount: _toInt(
        _first(j, ['active_salesmen', 'salesmen_count', 'total_salesmen']) ??
            _first(countsMap, ['active_salesmen', 'salesmen', 'total_salesmen']),
      ),
      totalTasksCount: _toInt(
        _first(j, ['tasks_count', 'total_tasks']) ??
            _first(countsMap, ['tasks', 'pending_tasks']),
      ),
    );
  }
}

String _resolveSalesmanPhotoUrl(dynamic photoUrlRaw, dynamic photoRaw) {
  final direct = _toStr(photoUrlRaw);
  if (direct.isNotEmpty) return direct;
  final raw = _toStr(photoRaw);
  if (raw.isEmpty) return '';
  final lower = raw.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://')) return raw;
  if (lower.startsWith('www.')) return 'https://$raw';
  final base = Uri.tryParse(AppConfig.baseUrl);
  if (base == null || !base.hasAuthority) return raw;
  final rel = raw.startsWith('/') ? raw.substring(1) : raw;
  final path = rel.contains('/') ? rel : 'uploads/$rel';
  return '${base.scheme}://${base.authority}/$path';
}

List<Map<String, dynamic>> _asMapList(dynamic v) {
  if (v is List) {
    return v
        .map((e) => e is Map
            ? Map<String, dynamic>.from(e)
            : <String, dynamic>{'value': e})
        .toList();
  }
  if (v is Map && v.isNotEmpty) {
    return [Map<String, dynamic>.from(v)];
  }
  return const [];
}

class LeaderInfo {
  final int id;
  final int userId;
  final String name;
  final String photo;
  final String photoUrl;
  final String region;

  const LeaderInfo({
    this.id = 0,
    this.userId = 0,
    this.name = '',
    this.photo = '',
    this.photoUrl = '',
    this.region = '',
  });

  bool get isEmpty => id == 0 && userId == 0 && name.isEmpty && region.isEmpty;

  factory LeaderInfo.fromJson(Map<String, dynamic> j) => LeaderInfo(
        id: _toInt(j['id']),
        userId: _toInt(j['user_id']),
        name: _toStr(j['name']),
        photo: _toStr(j['photo']),
        photoUrl: _resolveSalesmanPhotoUrl(j['photo_url'], j['photo']),
        region: _toStr(j['region']),
      );
}

class SalesmanReportProfile {
  final int id;
  final int teamLeaderId;
  final String beatRouteCode;
  final String routeDays;
  final int userId;
  final String salesmanid;
  final String name;
  final String address;
  final String photo;
  final String photoUrl;
  final String state;
  final String city;
  final String pan;
  final String gst;
  final String cc;
  final String dl;
  final String postName;
  final String username;
  final String email;
  final String mobile;
  final String dob;
  final String status;
  final String details;
  final String empStatus;
  final String notice;
  final String dateReg;

  const SalesmanReportProfile({
    this.id = 0,
    this.teamLeaderId = 0,
    this.beatRouteCode = '',
    this.routeDays = '',
    this.userId = 0,
    this.salesmanid = '',
    this.name = '',
    this.address = '',
    this.photo = '',
    this.photoUrl = '',
    this.state = '',
    this.city = '',
    this.pan = '',
    this.gst = '',
    this.cc = '',
    this.dl = '',
    this.postName = '',
    this.username = '',
    this.email = '',
    this.mobile = '',
    this.dob = '',
    this.status = '',
    this.details = '',
    this.empStatus = '',
    this.notice = '',
    this.dateReg = '',
  });

  factory SalesmanReportProfile.fromJson(Map<String, dynamic> j) {
    final photo = _toStr(j['photo']);
    return SalesmanReportProfile(
      id: _toInt(j['id'] ?? j['salesman_id']),
      teamLeaderId: _toInt(j['team_leader_id']),
      beatRouteCode: _toStr(_first(j, ['beat_route_code', 'beat_route'])),
      routeDays: _toStr(j['route_days']),
      userId: _toInt(j['user_id']),
      salesmanid: _toStr(_first(j, ['salesmanid', 'salesman_code', 'code'])),
      name: _toStr(_first(j, ['name', 'salesman_name', 'full_name'])),
      address: _toStr(j['address']),
      photo: photo,
      photoUrl: _resolveSalesmanPhotoUrl(j['photo_url'], photo),
      state: _toStr(j['state']),
      city: _toStr(j['city']),
      pan: _toStr(j['pan']),
      gst: _toStr(j['gst']),
      cc: _toStr(j['cc']),
      dl: _toStr(j['dl']),
      postName: _toStr(_first(j, ['post_name', 'designation'])),
      username: _toStr(j['username']),
      email: _toStr(j['email']),
      mobile: _toStr(_first(j, ['mobile', 'phone', 'contact_number'])),
      dob: _toStr(j['dob']),
      status: _toStr(j['status']),
      details: _toStr(j['details']),
      empStatus: _toStr(j['emp_status']),
      notice: _toStr(j['notice']),
      dateReg: _toStr(_first(j, ['date_reg', 'created_at', 'joined_at'])),
    );
  }
}

class SalesmanReportPeriod {
  final String from;
  final String to;

  const SalesmanReportPeriod({this.from = '', this.to = ''});

  bool get isEmpty => from.isEmpty && to.isEmpty;

  factory SalesmanReportPeriod.fromJson(Map<String, dynamic> j) =>
      SalesmanReportPeriod(
        from: _toStr(_first(j, ['from', 'date_from'])),
        to: _toStr(_first(j, ['to', 'date_to'])),
      );
}

class SalesmanReportToday {
  final String date;
  final int visits;
  final double collection;

  const SalesmanReportToday({
    this.date = '',
    this.visits = 0,
    this.collection = 0,
  });

  factory SalesmanReportToday.fromJson(Map<String, dynamic> j) =>
      SalesmanReportToday(
        date: _toStr(j['date']),
        visits: _toInt(_first(j, ['visits', 'visits_count'])),
        collection: _toDouble(_first(j, ['collection', 'collections'])),
      );
}

class SalesmanReportRetailer {
  final int id;
  final int userId;
  final String name;
  final String shopName;
  final String mobile;
  final String status;
  final String category;
  final int distributorId;

  const SalesmanReportRetailer({
    this.id = 0,
    this.userId = 0,
    this.name = '',
    this.shopName = '',
    this.mobile = '',
    this.status = '',
    this.category = '',
    this.distributorId = 0,
  });

  factory SalesmanReportRetailer.fromJson(Map<String, dynamic> j) =>
      SalesmanReportRetailer(
        id: _toInt(j['id']),
        userId: _toInt(j['user_id']),
        name: _toStr(j['name']),
        shopName: _toStr(j['shop_name']),
        mobile: _toStr(j['mobile']),
        status: _toStr(j['status']),
        category: _toStr(j['category']),
        distributorId: _toInt(j['distributor_id']),
      );
}

class SalesmanReportRetailers {
  final int count;
  final List<SalesmanReportRetailer> items;

  const SalesmanReportRetailers({
    this.count = 0,
    this.items = const [],
  });

  factory SalesmanReportRetailers.fromJson(Map<String, dynamic> j) {
    final raw = j['items'];
    final items = raw is List
        ? raw
            .whereType<Map>()
            .map((e) =>
                SalesmanReportRetailer.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <SalesmanReportRetailer>[];
    return SalesmanReportRetailers(
      count: j.containsKey('count') ? _toInt(j['count']) : items.length,
      items: items,
    );
  }
}

class SalesmanReportDistributor {
  final int id;
  final int userId;
  final String name;
  final String status;

  const SalesmanReportDistributor({
    this.id = 0,
    this.userId = 0,
    this.name = '',
    this.status = '',
  });

  factory SalesmanReportDistributor.fromJson(Map<String, dynamic> j) =>
      SalesmanReportDistributor(
        id: _toInt(j['id']),
        userId: _toInt(j['user_id']),
        name: _toStr(j['name']),
        status: _toStr(j['status']),
      );
}

class SalesmanReportDistributors {
  final int count;
  final List<SalesmanReportDistributor> items;

  const SalesmanReportDistributors({
    this.count = 0,
    this.items = const [],
  });

  factory SalesmanReportDistributors.fromJson(Map<String, dynamic> j) {
    final raw = j['items'];
    final items = raw is List
        ? raw
            .whereType<Map>()
            .map((e) =>
                SalesmanReportDistributor.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <SalesmanReportDistributor>[];
    return SalesmanReportDistributors(
      count: j.containsKey('count') ? _toInt(j['count']) : items.length,
      items: items,
    );
  }
}

class SalesmanReportVisits {
  final List<Map<String, dynamic>> summary;
  final List<Map<String, dynamic>> items;

  const SalesmanReportVisits({
    this.summary = const [],
    this.items = const [],
  });

  factory SalesmanReportVisits.fromJson(Map<String, dynamic> j) =>
      SalesmanReportVisits(
        summary: _asMapList(j['summary']),
        items: _asMapList(j['items']),
      );
}

class SalesmanReportOrder {
  final int id;
  final int userId;
  final double total;
  final String invoiceStatus;
  final String paymentStatus;
  final String createdAt;

  const SalesmanReportOrder({
    this.id = 0,
    this.userId = 0,
    this.total = 0,
    this.invoiceStatus = '',
    this.paymentStatus = '',
    this.createdAt = '',
  });

  factory SalesmanReportOrder.fromJson(Map<String, dynamic> j) =>
      SalesmanReportOrder(
        id: _toInt(j['id']),
        userId: _toInt(j['user_id']),
        total: _toDouble(j['total']),
        invoiceStatus: _toStr(j['invoice_status']),
        paymentStatus: _toStr(j['payment_status']),
        createdAt: _toStr(j['created_at']),
      );
}

class SalesmanReportOrders {
  final int count;
  final double amount;
  final List<SalesmanReportOrder> items;

  const SalesmanReportOrders({
    this.count = 0,
    this.amount = 0,
    this.items = const [],
  });

  factory SalesmanReportOrders.fromJson(Map<String, dynamic> j) {
    final raw = j['items'];
    final items = raw is List
        ? raw
            .whereType<Map>()
            .map((e) =>
                SalesmanReportOrder.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <SalesmanReportOrder>[];
    return SalesmanReportOrders(
      count: j.containsKey('count') ? _toInt(j['count']) : items.length,
      amount: _toDouble(j['amount']),
      items: items,
    );
  }
}

class SalesmanReportRetailerForm {
  final int id;
  final String shopName;
  final String finalStatus;
  final String averageScore;
  final String createdAt;

  const SalesmanReportRetailerForm({
    this.id = 0,
    this.shopName = '',
    this.finalStatus = '',
    this.averageScore = '',
    this.createdAt = '',
  });

  factory SalesmanReportRetailerForm.fromJson(Map<String, dynamic> j) =>
      SalesmanReportRetailerForm(
        id: _toInt(j['id']),
        shopName: _toStr(j['shop_name']),
        finalStatus: _toStr(j['final_status']),
        averageScore: _toStr(j['average_score']),
        createdAt: _toStr(j['created_at']),
      );
}

class SalesmanReportRetailerForms {
  final int total;
  final int pending;
  final List<SalesmanReportRetailerForm> items;

  const SalesmanReportRetailerForms({
    this.total = 0,
    this.pending = 0,
    this.items = const [],
  });

  factory SalesmanReportRetailerForms.fromJson(Map<String, dynamic> j) {
    final raw = j['items'];
    final items = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => SalesmanReportRetailerForm.fromJson(
                Map<String, dynamic>.from(e)))
            .toList()
        : const <SalesmanReportRetailerForm>[];
    return SalesmanReportRetailerForms(
      total: j.containsKey('total') ? _toInt(j['total']) : items.length,
      pending: _toInt(j['pending']),
      items: items,
    );
  }
}

class SalesmanReportFilters {
  final int salesmanId;
  final int salesmanProfileId;
  final int salesmanUserId;
  final String dateFrom;
  final String dateTo;

  const SalesmanReportFilters({
    this.salesmanId = 0,
    this.salesmanProfileId = 0,
    this.salesmanUserId = 0,
    this.dateFrom = '',
    this.dateTo = '',
  });

  factory SalesmanReportFilters.fromJson(Map<String, dynamic> j) =>
      SalesmanReportFilters(
        salesmanId: _toInt(j['salesman_id']),
        salesmanProfileId: _toInt(j['salesman_profile_id']),
        salesmanUserId: _toInt(j['salesman_user_id']),
        dateFrom: _toStr(j['date_from']),
        dateTo: _toStr(j['date_to']),
      );
}

/// Detailed view / report of a salesman returned by `GET v1/team-leader/salesman-details`.
class LeaderSalesmanDetail {
  final SalesmanItem salesman;
  final LeaderInfo leader;
  final int salesmanId;
  final int salesmanProfileId;
  final int salesmanUserId;
  final SalesmanReportProfile profile;
  final SalesmanReportPeriod period;
  final SalesmanReportToday today;
  final SalesmanReportRetailers retailers;
  final SalesmanReportDistributors distributors;
  final SalesmanReportVisits visits;
  final SalesmanReportOrders orders;
  final SalesmanReportRetailerForms retailerForms;
  final SalesmanReportFilters filters;
  final String websiteSource;

  // Legacy / fallback summary fields
  final int totalVisits;
  final int totalOrders;
  final double totalCollections;
  final int pendingTasks;
  final int completedTasks;
  final String pincode;
  final String lastActive;
  final String createdAt;
  final List<LeaderTask> recentTasks;

  const LeaderSalesmanDetail({
    required this.salesman,
    this.leader = const LeaderInfo(),
    this.salesmanId = 0,
    this.salesmanProfileId = 0,
    this.salesmanUserId = 0,
    this.profile = const SalesmanReportProfile(),
    this.period = const SalesmanReportPeriod(),
    this.today = const SalesmanReportToday(),
    this.retailers = const SalesmanReportRetailers(),
    this.distributors = const SalesmanReportDistributors(),
    this.visits = const SalesmanReportVisits(),
    this.orders = const SalesmanReportOrders(),
    this.retailerForms = const SalesmanReportRetailerForms(),
    this.filters = const SalesmanReportFilters(),
    this.websiteSource = '',
    this.totalVisits = 0,
    this.totalOrders = 0,
    this.totalCollections = 0,
    this.pendingTasks = 0,
    this.completedTasks = 0,
    this.pincode = '',
    this.lastActive = '',
    this.createdAt = '',
    this.recentTasks = const [],
  });

  factory LeaderSalesmanDetail.fromJson(Map<String, dynamic> j) {
    final detailMap = _asMap(_first(j, ['detail', 'salesman_details', 'data']));
    final body = detailMap.isNotEmpty ? detailMap : j;

    final profileMap = _asMap(
      _first(body, ['profile', 'salesman', 'salesman_profile']) ??
          _first(j, ['profile', 'salesman', 'salesman_profile']),
    );
    final src = profileMap.isNotEmpty ? profileMap : body;

    final leader = LeaderInfo.fromJson(_asMap(j['leader']));
    final profile = SalesmanReportProfile.fromJson(src);
    final period = SalesmanReportPeriod.fromJson(
      _asMap(body['period'] ?? j['period']),
    );
    final today = SalesmanReportToday.fromJson(
      _asMap(body['today'] ?? j['today']),
    );
    final retailers = SalesmanReportRetailers.fromJson(
      _asMap(body['retailers'] ?? j['retailers']),
    );
    final distributors = SalesmanReportDistributors.fromJson(
      _asMap(body['distributors'] ?? j['distributors']),
    );
    final visits = SalesmanReportVisits.fromJson(
      _asMap(body['visits'] ?? j['visits']),
    );
    final orders = SalesmanReportOrders.fromJson(
      _asMap(body['orders'] ?? j['orders']),
    );
    final retailerForms = SalesmanReportRetailerForms.fromJson(
      _asMap(body['retailer_forms'] ?? j['retailer_forms']),
    );
    final filters = SalesmanReportFilters.fromJson(_asMap(j['filters']));

    final stats = _asMap(_first(j, ['stats', 'summary', 'overview', 'metrics']));
    final mergedStats = {...src, ...stats};
    final rawTasks = _first(j, ['recent_tasks', 'tasks', 'task_history']);
    final recentTasks = rawTasks is List
        ? rawTasks
            .whereType<Map>()
            .map((e) => LeaderTask.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <LeaderTask>[];

    final resolvedPhotoUrl = profile.photoUrl.isNotEmpty
        ? profile.photoUrl
        : _resolveSalesmanPhotoUrl(src['photo_url'], src['photo']);
    final baseSalesman = SalesmanItem.fromJson({
      ...src,
      if (resolvedPhotoUrl.isNotEmpty && _toStr(src['photo_url']).isEmpty)
        'photo_url': resolvedPhotoUrl,
      if (src['assigned_retailers'] == null &&
          src['total_retailers'] == null &&
          src['retailers_count'] == null &&
          retailers.count > 0)
        'assigned_retailers': retailers.count,
      if (src['today_visits'] == null &&
          src['visits_today'] == null &&
          today.visits > 0)
        'today_visits': today.visits,
      if (src['today_collections'] == null &&
          src['today_collection'] == null &&
          today.collection > 0)
        'today_collections': today.collection,
    });

    final sid = _toInt(j['salesman_id'] ?? filters.salesmanId);
    final spid = _toInt(j['salesman_profile_id'] ?? filters.salesmanProfileId);
    final suid = _toInt(j['salesman_user_id'] ?? filters.salesmanUserId);

    return LeaderSalesmanDetail(
      salesman: baseSalesman,
      leader: leader,
      salesmanId: sid > 0 ? sid : baseSalesman.id,
      salesmanProfileId: spid > 0 ? spid : profile.id,
      salesmanUserId: suid > 0 ? suid : profile.userId,
      profile: profile,
      period: period.isEmpty &&
              (filters.dateFrom.isNotEmpty || filters.dateTo.isNotEmpty)
          ? SalesmanReportPeriod(from: filters.dateFrom, to: filters.dateTo)
          : period,
      today: today,
      retailers: retailers,
      distributors: distributors,
      visits: visits,
      orders: orders,
      retailerForms: retailerForms,
      filters: filters,
      websiteSource: _toStr(j['website_source']),
      totalVisits: _toInt(
        _first(mergedStats, ['total_visits', 'visits_count']) ??
            (visits.items.isNotEmpty ? visits.items.length : null),
      ),
      totalOrders: _toInt(
        _first(mergedStats, ['total_orders', 'orders_count']) ??
            (orders.count > 0 ? orders.count : null),
      ),
      totalCollections: _toDouble(_first(mergedStats, [
        'total_collections',
        'total_collection',
        'collection_amount',
      ])),
      pendingTasks: _toInt(_first(mergedStats, ['pending_tasks', 'tasks_pending'])),
      completedTasks: _toInt(_first(mergedStats, ['completed_tasks', 'tasks_completed'])),
      pincode: _toStr(_first(src, ['pincode', 'pin_code'])),
      lastActive: _toStr(_first(mergedStats, ['last_active', 'last_location_at', 'last_seen'])),
      createdAt: _toStr(_first(src, ['created_at', 'date_reg', 'joined_at'])),
      recentTasks: recentTasks,
    );
  }
}
