import '../../core/api_client.dart';
import '../../core/retailer_service.dart';
import '../distributor/core/distributor_models.dart';
import '../distributor/manage/manage_models.dart';
import '../distributor/manage/retailer_form_models.dart';
import '../salesman/salesman_models.dart';
import '../salesman/salesman_service.dart';
import 'salesman_leader_models.dart';

/// API client for the Salesman Leader (`sales_team_leader`) dashboard.
///
/// Uses `v1/team-leader/*` routes first (and `v1/leader/*` where applicable)
/// and falls back cleanly to legacy `v1/sales-team-leader/*`, `v1/salesman/*`,
/// or `v1/distributor/*` endpoints.
class SalesmanLeaderService {
  SalesmanLeaderService._();

  static final ApiClient _api = ApiClient.instance;

  static const String notificationsRoute = 'v1/salesman/notifications';
  static const String dashboardRoute = 'v1/team-leader/dashboard';
  static const String assignTasksRoute = 'v1/team-leader/assign-tasks';
  static const String updateTaskStatusRoute = 'v1/team-leader/tasks/status';
  static const String taskHistoryRoute = 'v1/team-leader/task-history';
  static const String manageSalesmenRoute = 'v1/team-leader/manage-salesmen';
  static const String salesmanPageRoute = 'v1/team-leader/salesman-page';
  static const String salesmanDetailsRoute = 'v1/team-leader/salesman-details';
  static const String reviewFormsRoute = 'v1/team-leader/review-forms';
  static const String vendorReviewRoute = 'v1/team-leader/vendor-review';

  static Map<String, dynamic> _dataMap(Map<String, dynamic> res) {
    final data = res['data'];
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return res;
  }

  static Future<Map<String, dynamic>> _getFirst(
    List<String> routes, {
    Map<String, dynamic>? query,
    bool continueOnServerError = false,
  }) async {
    ApiException? lastErr;
    for (final route in routes) {
      try {
        return await _api.get(route, query: query);
      } on ApiException catch (e) {
        lastErr = e;
        if (e.statusCode == 404 ||
            e.statusCode == 501 ||
            e.statusCode == 403 ||
            (continueOnServerError && SalesmanService.isFallbackServerError(e))) {
          continue;
        }
        rethrow;
      }
    }
    throw lastErr ?? ApiException('Service unavailable.');
  }

  static Future<Map<String, dynamic>> _postFirst(
    List<String> routes, {
    Map<String, dynamic>? body,
  }) async {
    ApiException? lastErr;
    for (final route in routes) {
      try {
        return await _api.post(route, body: body);
      } on ApiException catch (e) {
        lastErr = e;
        if (e.statusCode == 404 || e.statusCode == 501 || e.statusCode == 403) {
          continue;
        }
        rethrow;
      }
    }
    throw lastErr ?? ApiException('Service unavailable.');
  }

  static LeaderDashboardData _parseDashboardResponse(Map<String, dynamic> res) {
    final map = _dataMap(res);
    final nested = map['dashboard'];
    if (nested is Map) {
      return LeaderDashboardData.fromJson(Map<String, dynamic>.from(nested));
    }
    return LeaderDashboardData.fromJson(map);
  }

  static bool _isPendingReviewForm(RetailerForm f) {
    final s = (f.tlStatus.isNotEmpty ? f.tlStatus : f.finalStatus)
        .toLowerCase()
        .trim();
    return s != 'reviewed' && s != 'approved' && s != 'rejected';
  }

  /// GET v1/team-leader/dashboard (fallbacks: v1/leader/dashboard,
  /// v1/sales-team-leader/dashboard, v1/salesman/dashboard), and when
  /// dashboard endpoints fail with 404/500/501, builds a fallback summary
  /// from the working team-leader endpoints.
  static Future<LeaderDashboardData> getDashboard({
    Future<Map<String, dynamic>> Function()? fetchDashboard,
    Future<SalesmanPage> Function()? fetchSalesmen,
    Future<RetailerFormPage> Function()? fetchReviewForms,
    Future<LeaderTaskPage> Function()? fetchTasks,
    Future<int> Function()? fetchUnreadNotifications,
  }) async {
    ApiException? lastErr;
    if (fetchDashboard != null) {
      try {
        return _parseDashboardResponse(await fetchDashboard());
      } on ApiException catch (e) {
        if (!SalesmanService.isFallbackServerError(e)) rethrow;
        lastErr = e;
      }
    } else {
      for (final route in const [
        dashboardRoute,
        'v1/leader/dashboard',
        'v1/sales-team-leader/dashboard',
        'v1/salesman/dashboard',
      ]) {
        try {
          return _parseDashboardResponse(await _api.get(route));
        } on ApiException catch (e) {
          lastErr = e;
          if (SalesmanService.isFallbackServerError(e)) continue;
          rethrow;
        }
      }
    }

    final fallback = await _buildDashboardFallback(
      fetchSalesmen: fetchSalesmen,
      fetchReviewForms: fetchReviewForms,
      fetchTasks: fetchTasks,
      fetchUnreadNotifications: fetchUnreadNotifications,
    );
    if (fallback != null) return fallback;
    throw lastErr ?? ApiException('Service unavailable.');
  }

  static Future<LeaderDashboardData?> _buildDashboardFallback({
    Future<SalesmanPage> Function()? fetchSalesmen,
    Future<RetailerFormPage> Function()? fetchReviewForms,
    Future<LeaderTaskPage> Function()? fetchTasks,
    Future<int> Function()? fetchUnreadNotifications,
  }) async {
    var anySucceeded = false;
    SalesmanPage? salesmenPage;
    RetailerFormPage? formsPage;
    LeaderTaskPage? tasksPage;
    var unreadNotifications = 0;

    await Future.wait([
      () async {
        try {
          salesmenPage =
              await (fetchSalesmen ?? () => getSalesmen(page: 1, limit: 100))();
          anySucceeded = true;
        } catch (_) {}
      }(),
      () async {
        try {
          formsPage = await (fetchReviewForms ??
              () => getReviewForms(page: 1, limit: 50))();
          anySucceeded = true;
        } catch (_) {}
      }(),
      () async {
        try {
          tasksPage =
              await (fetchTasks ?? () => getTasks(page: 1, limit: 20))();
          anySucceeded = true;
        } catch (_) {}
      }(),
      () async {
        try {
          if (fetchUnreadNotifications != null) {
            unreadNotifications = await fetchUnreadNotifications();
          } else {
            final res = await _api.get(
              notificationsRoute,
              query: const {'page': 1, 'limit': 20},
            );
            unreadNotifications =
                RetailerService.parseNotifications(res).unreadCount;
          }
          anySucceeded = true;
        } catch (_) {}
      }(),
    ]);

    if (!anySucceeded) return null;

    final items = salesmenPage?.items ?? const <SalesmanItem>[];
    var visitsCount = 0;
    var collectionAmount = 0.0;
    for (final s in items) {
      visitsCount += s.todayVisits;
      collectionAmount += s.todayCollections;
    }
    final activeSalesmenCount =
        salesmenPage?.active ?? items.where((e) => e.isActive).length;
    final pendingFormsCount = formsPage?.pendingCount ??
        (formsPage?.forms.where(_isPendingReviewForm).length ?? 0);
    final totalTasksCount = tasksPage == null
        ? 0
        : (tasksPage!.total > 0 ? tasksPage!.total : tasksPage!.tasks.length);

    return LeaderDashboardData(
      todayOverview: LeaderTodayOverview(
        visitsCount: visitsCount,
        ordersCount: 0,
        collectionAmount: collectionAmount,
      ),
      pendingFormsCount: pendingFormsCount,
      unreadNotifications: unreadNotifications,
      activeSalesmenCount: activeSalesmenCount,
      totalTasksCount: totalTasksCount,
    );
  }

  /// Live tracking salesmen list (`GET v1/leader/salesmen`).
  static Future<SalesmanListResult> getLiveSalesmen() async {
    final res = await _getFirst(
      const [
        'v1/leader/salesmen',
        'v1/sales-team-leader/salesmen',
        'v1/distributor/salesmen',
      ],
      continueOnServerError: true,
    );
    return SalesmanListResult.fromJson(_dataMap(res));
  }

  /// Paginated salesmen list for the Salesman Leader "Salesmen" screen
  /// (`GET v1/team-leader/manage-salesmen`, with fallbacks).
  static Future<SalesmanPage> getSalesmen({
    int page = 1,
    int limit = 20,
    String search = '',
    String status = '',
  }) async {
    final query = <String, dynamic>{
      'page': page,
      'limit': limit,
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (status.trim().isNotEmpty && status.trim().toLowerCase() != 'all')
        'status': status.trim().toLowerCase(),
    };
    final res = await _getFirst(
      const [
        manageSalesmenRoute,
        salesmanPageRoute,
        'v1/leader/salesmen',
        'v1/sales-team-leader/salesmen',
        'v1/distributor/salesmen',
      ],
      query: query,
      continueOnServerError: true,
    );
    if (res['data'] is List) {
      return SalesmanPage.fromJson({'salesmen': res['data']});
    }
    return SalesmanPage.fromJson(_dataMap(res));
  }

  /// Salesman details (`GET v1/team-leader/salesman-details&salesman_id=<id>&date_from=<yyyy-MM-dd>&date_to=<yyyy-MM-dd>`).
  static Future<LeaderSalesmanDetail> getSalesmanDetails(
    int salesmanId, {
    String? dateFrom,
    String? dateTo,
  }) async {
    final query = <String, dynamic>{
      'salesman_id': salesmanId,
      if (dateFrom != null && dateFrom.trim().isNotEmpty)
        'date_from': dateFrom.trim(),
      if (dateTo != null && dateTo.trim().isNotEmpty)
        'date_to': dateTo.trim(),
    };
    final res = await _getFirst(
      const [
        salesmanDetailsRoute,
        salesmanPageRoute,
        'v1/leader/salesman',
        'v1/leader/salesmen',
        'v1/sales-team-leader/salesmen',
        'v1/distributor/salesmen',
      ],
      query: query,
      continueOnServerError: true,
    );
    return LeaderSalesmanDetail.fromJson(_dataMap(res));
  }

  /// Create or update salesman (`POST v1/team-leader/manage-salesmen`).
  static Future<String> saveSalesman({
    int? salesmanId,
    required String name,
    required String mobile,
    String email = '',
    String password = '',
    String address = '',
    String city = '',
    String state = '',
    String postName = '',
    String beatRouteCode = '',
    String routeDays = '',
    String status = 'active',
  }) async {
    final isUpdate = salesmanId != null && salesmanId > 0;
    final body = <String, dynamic>{
      'action': isUpdate ? 'update' : 'create',
      if (isUpdate) ...{
        'salesman_id': salesmanId,
        'id': salesmanId,
      },
      'name': name.trim(),
      if (mobile.trim().isNotEmpty) 'mobile': mobile.trim(),
      'email': email.trim(),
      if (password.isNotEmpty) 'password': password,
      'address': address.trim(),
      'city': city.trim(),
      'state': state.trim(),
      if (postName.trim().isNotEmpty) 'post_name': postName.trim(),
      if (beatRouteCode.trim().isNotEmpty)
        'beat_route_code': beatRouteCode.trim(),
      if (routeDays.trim().isNotEmpty) 'route_days': routeDays.trim(),
      'status': status.trim().toLowerCase(),
    };
    final res = await _postFirst(
      [
        manageSalesmenRoute,
        'v1/leader/salesman',
        if (isUpdate) 'v1/distributor/salesmen',
      ],
      body: body,
    );
    final msg = (res['message'] as String?)?.trim() ?? '';
    return msg.isNotEmpty
        ? msg
        : (isUpdate
            ? 'Salesman updated successfully.'
            : 'Salesman created successfully.');
  }

  /// Retailers/addresses available for assigning visit tasks.
  static Future<List<SalesmanAddress>> getRetailers({
    int page = 1,
    int limit = 50,
    int? salesmanId,
  }) async {
    final res = await _getFirst(
      const [
        'v1/team-leader/retailers',
        'v1/sales-team-leader/retailers',
        'v1/salesman/addresses',
        assignTasksRoute,
      ],
      query: {
        'page': page,
        'limit': limit,
        if (salesmanId != null && salesmanId > 0) 'salesman_id': salesmanId,
      },
      continueOnServerError: true,
    );
    final list = SalesmanAddressPage.fromJson(_dataMap(res)).addresses;
    if (list.isNotEmpty) return list;
    final overview = await getAssignTasksOverview(salesmanId: salesmanId);
    return SalesmanAddressPage.fromJson(overview).addresses;
  }

  /// Assigned tasks history (`GET v1/team-leader/task-history`).
  static Future<LeaderTaskPage> getTasks({
    int page = 1,
    int limit = 20,
    String search = '',
    String status = '',
    String priority = '',
    int? salesmanId,
  }) async {
    final query = <String, dynamic>{
      'page': page,
      'limit': limit,
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (status.trim().isNotEmpty && status.trim().toLowerCase() != 'all')
        'status': status.trim().toLowerCase(),
      if (priority.trim().isNotEmpty && priority.trim().toLowerCase() != 'all')
        'priority': priority.trim().toLowerCase(),
      if (salesmanId != null && salesmanId > 0) 'salesman_id': salesmanId,
    };
    final res = await _getFirst(
      const [
        taskHistoryRoute,
        'v1/sales-team-leader/tasks',
        'v1/salesman/tasks',
      ],
      query: query,
      continueOnServerError: true,
    );
    final rawData = res['data'];
    if (rawData is List) {
      return LeaderTaskPage.fromJson({'tasks': rawData});
    }
    return LeaderTaskPage.fromJson(_dataMap(res));
  }

  /// Fetches any initial options/tasks returned by `GET v1/team-leader/assign-tasks`.
  static Future<Map<String, dynamic>> getAssignTasksOverview({
    int? salesmanId,
    String? weekSelection,
  }) async {
    try {
      final res = await _api.get(
        assignTasksRoute,
        query: {
          if (salesmanId != null && salesmanId > 0) 'salesman_id': salesmanId,
          if (weekSelection != null && weekSelection.trim().isNotEmpty)
            'week_selection': weekSelection.trim(),
        },
      );
      return _dataMap(res);
    } catch (_) {
      return const {};
    }
  }

  /// Assign a weekly beat route with multiple shops per day
  /// (`POST v1/team-leader/assign-tasks`).
  static Future<String> assignWeeklyRoute({
    required int salesmanId,
    required String weekSelection,
    required List<WeeklyBeatDayInput> days,
    Map<int, String> shopNames = const {},
  }) async {
    final body = buildWeeklyRoutePayload(
      salesmanId: salesmanId,
      weekSelection: weekSelection,
      days: days,
      shopNames: shopNames,
    );
    final res = await _api.post(assignTasksRoute, body: body);
    final msg = (res['message'] as String?)?.trim() ?? '';
    return msg.isNotEmpty ? msg : 'Weekly route assigned successfully.';
  }

  /// Assign a single visit task (`POST v1/team-leader/assign-tasks`).
  static Future<String> assignTask({
    required int salesmanId,
    int? retailerId,
    required String title,
    required String priority,
    required String dueDate,
    String notes = '',
  }) async {
    final cleanDate = dueDate.trim();
    final parsedDate = DateTime.tryParse(cleanDate) ?? DateTime.now();
    final weekSelection = formatIsoWeekSelection(cleanDate);
    if (retailerId != null && retailerId > 0) {
      return assignWeeklyRoute(
        salesmanId: salesmanId,
        weekSelection: weekSelection,
        days: [
          WeeklyBeatDayInput(
            dayNumber: parsedDate.weekday,
            dayName: WeeklyBeatDayInput.weekDays[parsedDate.weekday - 1].$2,
            retailerIds: [retailerId],
            priority: priority,
            notes: notes.trim().isNotEmpty ? notes.trim() : title.trim(),
          ),
        ],
        shopNames: {retailerId: title.trim()},
      );
    }
    final cleanTitle = title.trim();
    final cleanPriority = priority.trim().toLowerCase();
    final cleanNotes = notes.trim();
    final baseBody = <String, dynamic>{
      'salesman_id': salesmanId,
      'week_selection': weekSelection,
      'title': cleanTitle,
      'task_title': cleanTitle,
      'priority': cleanPriority,
      'due_date': cleanDate,
      'task_date': cleanDate,
      'visit_date': cleanDate,
      if (cleanNotes.isNotEmpty) ...{
        'notes': cleanNotes,
        'description': cleanNotes,
      },
    };
    Map<String, dynamic> res;
    try {
      res = await _api.post(
        assignTasksRoute,
        body: {'action': 'assign_weekly_route', ...baseBody},
      );
    } on ApiException catch (e) {
      if (e.statusCode != 404 && e.statusCode != 501 && e.statusCode != 403) {
        rethrow;
      }
      res = await _postFirst(
        const [
          'v1/sales-team-leader/tasks',
          'v1/salesman/tasks',
        ],
        body: {'action': 'create', ...baseBody},
      );
    }
    final msg = (res['message'] as String?)?.trim() ?? '';
    return msg.isNotEmpty ? msg : 'Task assigned successfully.';
  }

  /// Update task status (`POST v1/team-leader/tasks/status`: `pending | in_progress | completed`).
  static Future<String> updateTaskStatus({
    required int taskId,
    required String status,
  }) async {
    final cleanStatus = status.trim().toLowerCase();
    Map<String, dynamic> res;
    try {
      res = await _postFirst(
        const [
          updateTaskStatusRoute,
          assignTasksRoute,
        ],
        body: {
          'action': 'update_task_status',
          'task_id': taskId,
          'status': cleanStatus,
        },
      );
    } on ApiException catch (e) {
      if (e.statusCode != 404 && e.statusCode != 501 && e.statusCode != 403) {
        rethrow;
      }
      res = await _postFirst(
        const [
          'v1/sales-team-leader/tasks',
          'v1/salesman/tasks',
        ],
        body: {
          'action': 'update_status',
          'task_id': taskId,
          'status': cleanStatus,
        },
      );
    }
    final msg = (res['message'] as String?)?.trim() ?? '';
    return msg.isNotEmpty ? msg : 'Task status updated.';
  }

  /// Vendor / retailer onboarding forms for Team Leader review (`GET v1/team-leader/review-forms`).
  static Future<RetailerFormPage> getReviewForms({
    int page = 1,
    int limit = 15,
    String search = '',
    String status = '',
  }) async {
    final query = <String, dynamic>{
      'page': page,
      'limit': limit,
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (status.trim().isNotEmpty && status.trim().toLowerCase() != 'all')
        'status': status.trim().toLowerCase(),
    };
    final res = await _getFirst(
      const [
        reviewFormsRoute,
        vendorReviewRoute,
        'v1/leader/review-forms',
        'v1/sales-team-leader/retailer-forms',
        'v1/distributor/retailer-form-history',
      ],
      query: query,
      continueOnServerError: true,
    );
    final rawData = res['data'];
    if (rawData is List) {
      return RetailerFormPage.fromJson({'forms': rawData});
    }
    return RetailerFormPage.fromJson(_dataMap(res));
  }

  /// Submit Team Leader vendor review decision (`POST v1/team-leader/vendor-review` / `v1/team-leader/review-forms`).
  static Future<String> submitFormReview({
    required int formId,
    required String status,
    String category = '',
    double? creditLimit,
    int? creditDays,
    String comments = '',
  }) async {
    final res = await _postFirst(
      const [
        reviewFormsRoute,
        vendorReviewRoute,
        'v1/leader/review-forms',
        'v1/sales-team-leader/retailer-forms',
        'v1/distributor/retailer-form-history',
      ],
      body: {
        'action': 'review',
        'form_id': formId,
        'vendor_id': formId,
        'tl_review_status': status,
        'status': status,
        if (category.trim().isNotEmpty) 'tl_category': category.trim(),
        if (creditLimit != null && creditLimit > 0)
          'tl_credit_limit': creditLimit,
        if (creditDays != null && creditDays > 0) 'tl_credit_days': creditDays,
        if (comments.trim().isNotEmpty) 'tl_comments': comments.trim(),
      },
    );
    final msg = (res['message'] as String?)?.trim() ?? '';
    return msg.isNotEmpty ? msg : 'Review submitted.';
  }
}
