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

/// Detailed view of a salesman returned by `GET v1/team-leader/salesman-details`.
class LeaderSalesmanDetail {
  final SalesmanItem salesman;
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
    final nested = _asMap(
      _first(j, ['salesman', 'salesman_details', 'details', 'profile']),
    );
    final src = nested.isNotEmpty ? nested : j;
    final stats = _asMap(_first(j, ['stats', 'summary', 'overview', 'metrics']));
    final mergedStats = {...src, ...stats};
    final rawTasks = _first(j, ['recent_tasks', 'tasks', 'task_history']);
    final recentTasks = rawTasks is List
        ? rawTasks
            .whereType<Map>()
            .map((e) => LeaderTask.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <LeaderTask>[];

    return LeaderSalesmanDetail(
      salesman: SalesmanItem.fromJson(src),
      totalVisits: _toInt(_first(mergedStats, ['total_visits', 'visits_count'])),
      totalOrders: _toInt(_first(mergedStats, ['total_orders', 'orders_count'])),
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
