import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import '../../core/api_client.dart';
import '../../core/dispatch_models.dart';
import '../../core/invoice_models.dart';
import '../../core/models.dart';
import '../../core/retailer_service.dart';
import '../../core/support_models.dart';
import 'salesman_models.dart';

class SalesmanService {
  SalesmanService._();

  static const String dashboardRoute = 'v1/salesman/dashboard';
  static const String portfolioRoute = 'v1/salesman/portfolio';
  static const String retailerInfoRoute = 'v1/salesman/retailer-info';
  static const String retailerOverviewRoute = 'v1/salesman/retailer-overview';
  static const String notificationsRoute = 'v1/salesman/notifications';
  static const String ordersRoute = 'v1/salesman/orders';
  static const String orderDetailRoute = 'v1/salesman/orders/detail';
  static const String collectionsRoute = 'v1/salesman/collections';
  static const String collectionDetailRoute = 'v1/salesman/collections/detail';
  static const String placeOrderRoute = 'v1/salesman/orders/place-order';
  static const String cartRoute = 'v1/salesman/cart';
  static const String dispatchHistoryRoute = 'v1/salesman/dispatch-history';
  static const String supportTicketsRoute = 'v1/salesman/support-tickets';
  static const String invoicesRoute = 'v1/salesman/invoices';
  static const String productsRoute = 'v1/retailer/products';
  static const String assignTasksRoute = 'v1/team-leader/assign-tasks';
  static const String updateTaskStatusRoute = 'v1/team-leader/tasks/status';
  static const String taskHistoryRoute = 'v1/team-leader/task-history';
  static final ApiClient _api = ApiClient.instance;

  static Map<String, dynamic> _dataMap(Map<String, dynamic> res) {
    final data = res['data'];
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return res;
  }

  /// True for server/route failures (`403`, `404`, `5xx`, or `"Server error"`)
  /// where the client should fall back to an alternate route or empty state.
  static bool isFallbackServerError(ApiException e) {
    final code = e.statusCode;
    return code == 403 ||
        code == 404 ||
        code == 500 ||
        code == 501 ||
        code == 502 ||
        code == 503 ||
        e.message == 'Unexpected server response.' ||
        e.message.toLowerCase().contains('server error');
  }

  /// GET v1/salesman/dashboard
  /// Loads today_overview, daily_tasks, latest_booked_orders,
  /// pending_payments_preview, notifications (counts), and quick_actions.
  ///
  /// When the primary dashboard route fails with a server/route error (e.g. 500,
  /// 404, 501), assembles a fallback [SalesmanDashboard] from the working
  /// salesman endpoints (`task-history`, `orders`, `collections`, `addresses`).
  static Future<SalesmanDashboard> getDashboard({
    int limit = 5,
    int? salesmanId,
    Future<Map<String, dynamic>> Function()? fetchDashboard,
    Future<List<DsrAssignedTask>> Function()? fetchTasks,
    Future<SalesmanOrdersPage> Function()? fetchOrders,
    Future<SalesmanCollectionsPage> Function()? fetchCollections,
    Future<SalesmanAddressPage> Function()? fetchAddresses,
  }) async {
    try {
      final res = await (fetchDashboard ??
          () => _getFirst(
                const [dashboardRoute, 'v1/dashboard/salesman'],
                query: {'limit': limit},
              ))();
      final data = res['data'];
      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        final nested = map['dashboard'];
        if (nested is Map &&
            !map.containsKey('today_overview') &&
            !map.containsKey('today') &&
            !map.containsKey('overview') &&
            !map.containsKey('summary')) {
          return SalesmanDashboard.fromJson(Map<String, dynamic>.from(nested));
        }
        return SalesmanDashboard.fromJson(map);
      }
      if (res.containsKey('today_overview') ||
          res.containsKey('today') ||
          res.containsKey('overview') ||
          res.containsKey('summary') ||
          res.containsKey('quick_actions') ||
          res.containsKey('daily_tasks') ||
          res.containsKey('pending_payments_preview') ||
          res.containsKey('pending_payments')) {
        return SalesmanDashboard.fromJson(res);
      }
      throw ApiException('Unexpected server response.');
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;

      final fallback = await _buildDashboardFallback(
        limit: limit,
        salesmanId: salesmanId,
        fetchTasks: fetchTasks,
        fetchOrders: fetchOrders,
        fetchCollections: fetchCollections,
        fetchAddresses: fetchAddresses,
      );
      if (fallback != null) return fallback;
      return const SalesmanDashboard();
    }
  }

  static Future<SalesmanDashboard?> _buildDashboardFallback({
    required int limit,
    int? salesmanId,
    Future<List<DsrAssignedTask>> Function()? fetchTasks,
    Future<SalesmanOrdersPage> Function()? fetchOrders,
    Future<SalesmanCollectionsPage> Function()? fetchCollections,
    Future<SalesmanAddressPage> Function()? fetchAddresses,
  }) async {
    var anySucceeded = false;
    List<DsrAssignedTask> tasks = const [];
    SalesmanOrdersPage? ordersPage;
    SalesmanCollectionsPage? collectionsPage;
    SalesmanAddressPage? addressPage;

    await Future.wait([
      () async {
        try {
          tasks = await (fetchTasks ??
              () => getAssignedTasks(salesmanId: salesmanId))();
          anySucceeded = true;
        } catch (_) {}
      }(),
      () async {
        try {
          ordersPage = await (fetchOrders ??
              () => getApprovedOrders(page: 1, limit: limit))();
          anySucceeded = true;
        } catch (_) {}
      }(),
      () async {
        try {
          collectionsPage = await (fetchCollections ??
              () => getCollections(page: 1, limit: limit))();
          anySucceeded = true;
        } catch (_) {}
      }(),
      () async {
        try {
          addressPage = await (fetchAddresses ??
              () => getAddresses(page: 1, limit: 1))();
          anySucceeded = true;
        } catch (_) {}
      }(),
    ]);

    if (!anySucceeded) return null;

    final now = DateTime.now();
    final todayPrefix =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    final orders = ordersPage?.orders ?? const <SalesmanApprovedOrder>[];
    final todayOrders = orders.where((o) {
      final raw = (o.createdAt ?? o.formattedDate ?? '').trim();
      return raw.startsWith(todayPrefix);
    }).toList();
    final todaySales = todayOrders.fold<double>(0, (s, o) => s + o.total);

    final bookedOrders = orders
        .take(limit)
        .map(
          (o) => SalesmanBookedOrder(
            orderId: o.orderId,
            orderNumber: o.orderNumber,
            retailerName: o.retailerName,
            city: o.city,
            total: o.total,
            status: o.orderStatus,
            paymentStatus: o.paymentStatus,
            createdAt: o.formattedDate ?? o.createdAt,
          ),
        )
        .toList();

    final colItems = collectionsPage?.items ?? const <SalesmanCollectionItem>[];
    final pendingPreview = colItems
        .where((c) => !c.isPaid)
        .take(limit)
        .map(
          (c) => SalesmanPendingPayment(
            invoiceId: c.invoiceId,
            invoiceNumber: c.invoiceNumber.isNotEmpty
                ? c.invoiceNumber
                : c.orderNumber,
            orderId: c.orderId > 0 ? c.orderId : null,
            retailerName:
                c.shopName.isNotEmpty ? c.shopName : c.retailerName,
            city: c.city,
            dueAmount: c.dueAmount,
            dueDate: c.dueDate,
            isOverdue: c.isOverdue,
            statusLabel:
                c.statusLabel.isNotEmpty ? c.statusLabel : c.paymentStatus,
          ),
        )
        .toList();

    final colSummary = collectionsPage?.summary;
    final duePay = colSummary?.totalDue ?? 0;
    final pendingCount = colSummary != null && colSummary.pendingCount > 0
        ? colSummary.pendingCount
        : pendingPreview.length;

    return SalesmanDashboard(
      assignedOutletsCount: addressPage?.total,
      todayOverview: SalesmanTodayOverview(
        ordersCount: todayOrders.length,
        salesAmount: todaySales,
        duePayAmount: duePay,
        date: todayPrefix,
      ),
      dailyTasks: tasks,
      dailyTasksTotal: tasks.length,
      latestBookedOrders: bookedOrders,
      pendingPaymentsPreview: pendingPreview,
      pendingPaymentsTotal: duePay,
      pendingPaymentsCount: pendingCount,
    );
  }

  static SalesmanPortfolioPage _filterPortfolioPage(
    SalesmanPortfolioPage pageData, {
    required String search,
    required String status,
    required String category,
  }) {
    final q = search.trim().toLowerCase();
    final st = status.trim().toLowerCase();
    final cat = category.trim().toUpperCase();
    if (q.isEmpty && (st.isEmpty || st == 'all') && (cat.isEmpty || cat == 'ALL')) {
      return pageData;
    }
    final filtered = pageData.items.where((item) {
      if (q.isNotEmpty) {
        final hay = [
          item.shopName,
          item.ownerName,
          item.licenseName,
          item.mobile,
          item.city,
          item.state,
          item.fullAddress,
          item.retailerCode,
        ].join(' ').toLowerCase();
        if (!hay.contains(q)) return false;
      }
      if (st.isNotEmpty && st != 'all') {
        final active = item.isActive;
        if (st == 'active' && !active) return false;
        if (st == 'inactive' && active) return false;
        if (st != 'active' &&
            st != 'inactive' &&
            item.status.toLowerCase() != st &&
            item.finalStatus.toLowerCase() != st &&
            item.tlReviewStatus.toLowerCase() != st) {
          return false;
        }
      }
      if (cat.isNotEmpty && cat != 'ALL' && item.category.toUpperCase() != cat) {
        return false;
      }
      return true;
    }).toList();

    return SalesmanPortfolioPage(
      salesmanId: pageData.salesmanId,
      salesmanName: pageData.salesmanName,
      summary: SalesmanPortfolioSummary.fromJson(const {}, items: filtered),
      items: filtered,
      page: pageData.page,
      limit: pageData.limit,
      total: filtered.length,
      totalPages: 1,
      hasMore: false,
    );
  }

  /// GET v1/salesman/portfolio (fallbacks: v1/salesman/retailer-info, v1/salesman/addresses).
  static Future<SalesmanPortfolioPage> getPortfolio({
    int page = 1,
    int limit = 20,
    String search = '',
    String status = '',
    String category = '',
    Future<Map<String, dynamic>> Function()? fetchPortfolio,
    Future<Map<String, dynamic>> Function()? fetchAddresses,
  }) async {
    final query = <String, dynamic>{
      'page': page,
      'limit': limit,
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (status.trim().isNotEmpty && status.trim().toLowerCase() != 'all')
        'status': status.trim(),
      if (category.trim().isNotEmpty &&
          category.trim().toUpperCase() != 'ALL')
        'category': category.trim(),
    };
    try {
      final res = fetchPortfolio != null
          ? await fetchPortfolio()
          : await _getFirst(
              const [portfolioRoute, retailerInfoRoute],
              query: query,
              continueOnServerError: true,
            );
      if (res['data'] != null ||
          res.containsKey('portfolio') ||
          res.containsKey('retailers') ||
          res.containsKey('outlets') ||
          res.containsKey('addresses')) {
        return SalesmanPortfolioPage.fromResponse(res);
      }
      throw ApiException('Unexpected server response.');
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
      try {
        final addrRes = fetchAddresses != null
            ? await fetchAddresses()
            : await _api.get(
                'v1/salesman/addresses',
                query: {'page': page, 'limit': limit},
              );
        return _filterPortfolioPage(
          SalesmanPortfolioPage.fromResponse(addrRes),
          search: search,
          status: status,
          category: category,
        );
      } on ApiException catch (addrErr) {
        if (!isFallbackServerError(addrErr)) rethrow;
        return const SalesmanPortfolioPage();
      }
    }
  }

  /// GET v1/salesman/retailer-info (fallbacks: v1/salesman/portfolio, v1/salesman/addresses).
  static Future<SalesmanRetailerInfoPage> getRetailerInfo({
    int page = 1,
    int limit = 20,
    String search = '',
    String status = '',
    String category = '',
    int? retailerId,
    int? formId,
  }) async {
    final query = <String, dynamic>{
      'page': page,
      'limit': limit,
      if (retailerId != null && retailerId > 0) ...{
        'retailer_id': retailerId,
        'retailer_details_id': retailerId,
      },
      if (formId != null && formId > 0) 'form_id': formId,
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (status.trim().isNotEmpty && status.trim().toLowerCase() != 'all')
        'status': status.trim(),
      if (category.trim().isNotEmpty &&
          category.trim().toUpperCase() != 'ALL')
        'category': category.trim(),
    };
    try {
      final res = await _getFirst(
        const [
          retailerInfoRoute,
          portfolioRoute,
          'v1/salesman/addresses',
        ],
        query: query,
        continueOnServerError: true,
      );
      if (res['data'] != null ||
          res.containsKey('retailer_info') ||
          res.containsKey('retailers_info') ||
          res.containsKey('retailer') ||
          res.containsKey('portfolio') ||
          res.containsKey('retailers') ||
          res.containsKey('outlets') ||
          res.containsKey('addresses') ||
          res.containsKey('salesman')) {
        return SalesmanRetailerInfoPage.fromResponse(res);
      }
      throw ApiException('Unexpected server response.');
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
      return const SalesmanRetailerInfoPage();
    }
  }

  /// Fetches single retailer details from `GET v1/salesman/retailer-info`.
  static Future<SalesmanPortfolioItem?> getRetailerInfoDetail({
    required int retailerId,
    int formId = 0,
  }) async {
    if (retailerId <= 0 && formId <= 0) return null;
    final page = await getRetailerInfo(
      page: 1,
      limit: 1,
      retailerId: retailerId > 0 ? retailerId : null,
      formId: formId > 0 ? formId : null,
    );
    for (final item in page.items) {
      if ((retailerId > 0 && item.retailerId == retailerId) ||
          (formId > 0 && item.formId == formId)) {
        return item;
      }
    }
    return page.items.isNotEmpty ? page.items.first : null;
  }

  static bool _matchesRetailerIds(int candidateId, SalesmanPortfolioItem target) {
    if (candidateId <= 0) return false;
    return candidateId == target.retailerId ||
        (target.userId > 0 && candidateId == target.userId) ||
        (target.accountId > 0 && candidateId == target.accountId) ||
        (target.formId > 0 && candidateId == target.formId);
  }

  static String _normalizeName(String s) => s
      .trim()
      .toLowerCase()
      .replaceAll('&', ' and ')
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static bool _matchesRetailerName(String candidate, SalesmanPortfolioItem target) {
    final c = _normalizeName(candidate);
    if (c.isEmpty) return false;
    final names = [
      target.shopName,
      target.ownerName,
      target.displayLicenseName,
      target.displayName,
    ].map(_normalizeName).where((e) => e.isNotEmpty);
    return names.any((n) => c == n || c.contains(n) || n.contains(c));
  }

  static bool _matchesCollectionRetailer(
    SalesmanCollectionItem c,
    SalesmanPortfolioItem target,
  ) {
    if (_matchesRetailerIds(c.retailerId, target)) return true;
    return _matchesRetailerName(c.shopName, target) ||
        _matchesRetailerName(c.retailerName, target) ||
        _matchesRetailerName(c.ownerName ?? '', target);
  }

  static DateTime? _parseFilterDate(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return null;
    final datePart = s.split(RegExp(r'[T\s]')).first.trim();
    final iso = DateTime.tryParse(datePart);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);
    final dmy = RegExp(r'^(\d{1,2})[-/](\d{1,2})[-/](\d{4})$').firstMatch(datePart);
    if (dmy != null) {
      final d = int.tryParse(dmy.group(1)!);
      final m = int.tryParse(dmy.group(2)!);
      final y = int.tryParse(dmy.group(3)!);
      if (d != null && m != null && y != null) {
        return DateTime(y, m, d);
      }
    }
    return null;
  }

  static bool _matchesFilters({
    required double amount,
    required String itemStatus,
    required String? rawDate,
    required String status,
    required String startDate,
    required String endDate,
    double? minAmount,
    double? maxAmount,
  }) {
    final st = status.trim().toLowerCase();
    if (st.isNotEmpty && st != 'all') {
      if (!itemStatus.trim().toLowerCase().contains(st)) return false;
    }
    if (minAmount != null && amount < minAmount) return false;
    if (maxAmount != null && amount > maxAmount) return false;

    final startDt = _parseFilterDate(startDate);
    final endDt = _parseFilterDate(endDate);
    if (startDt != null || endDt != null) {
      final itemDt = _parseFilterDate(rawDate);
      if (itemDt != null) {
        if (startDt != null && itemDt.isBefore(startDt)) return false;
        if (endDt != null && itemDt.isAfter(endDt)) return false;
      }
    }
    return true;
  }

  static String _retailerInfoPreset(
    String dateRange,
    String startDate,
    String endDate,
  ) {
    final slug = dateRange.trim().toLowerCase().replaceAll(' ', '_');
    if ((startDate.trim().isNotEmpty || endDate.trim().isNotEmpty) &&
        (slug.isEmpty || slug == 'all' || slug == 'all_dates')) {
      return 'custom';
    }
    switch (slug) {
      case 'today':
        return 'today';
      case 'last7':
      case 'last_7_days':
        return 'last7';
      case 'last30':
      case 'last_30_days':
        return 'last30';
      case 'this_month':
        return 'this_month';
      case 'last_month':
        return 'last_month';
      case 'custom':
      case 'custom_range':
        return 'custom';
      case 'all':
      case 'all_dates':
      default:
        return 'all';
    }
  }

  static String _retailerInfoRecordType(String show) {
    switch (show.trim().toLowerCase().replaceAll(' ', '_')) {
      case 'overview_only':
      case 'summary':
        return 'summary';
      case 'orders':
        return 'orders';
      case 'invoices':
        return 'invoices';
      case 'pending_/_overdue_payments':
      case 'pending_overdue_payments':
      case 'pending':
        return 'pending';
      case 'payment_history':
      case 'payments':
        return 'payments';
      case 'my_collections':
      case 'collections':
        return 'collections';
      case 'visit_history':
      case 'visits':
        return 'visits';
      case 'all':
      case 'all_records':
      default:
        return 'all';
    }
  }

  static SalesmanRetailerOverviewData _mergeOverviewPages(
    SalesmanRetailerOverviewData first,
    List<({int page, SalesmanRetailerOverviewData data})> extraPages,
  ) {
    if (extraPages.isEmpty) return first;
    final orders = <SalesmanApprovedOrder>[...first.orders];
    final invoices = <InvoiceListItem>[...first.invoices];
    final pending = <SalesmanCollectionItem>[...first.pendingPayments];
    final payments = <SalesmanCollectionPaymentRecord>[...first.paymentHistory];
    final collections = <SalesmanCollectionItem>[...first.myCollections];
    final visits = <SalesmanRetailerVisitRecord>[...first.visitHistory];

    bool shouldAppend(String key, int page) {
      final pc = first.sectionPageCounts[key] ?? 1;
      return page <= pc;
    }

    for (final entry in extraPages) {
      final p = entry.page;
      final d = entry.data;
      if (shouldAppend('orders', p)) orders.addAll(d.orders);
      if (shouldAppend('invoices', p)) invoices.addAll(d.invoices);
      if (shouldAppend('pending', p)) pending.addAll(d.pendingPayments);
      if (shouldAppend('payments', p)) payments.addAll(d.paymentHistory);
      if (shouldAppend('collections', p)) collections.addAll(d.myCollections);
      if (shouldAppend('visits', p)) visits.addAll(d.visitHistory);
    }

    return SalesmanRetailerOverviewData(
      mappedRetailers: first.mappedRetailers,
      selectedRetailer: first.selectedRetailer,
      orders: orders,
      invoices: invoices,
      pendingPayments: pending,
      paymentHistory: payments,
      myCollections: collections,
      visitHistory: visits,
      creditLimit: first.creditLimit,
      currentBalance: first.currentBalance,
      overdueAmount: first.overdueAmount,
      availableCredit: first.availableCredit,
      totalOrders: first.totalOrders,
      totalOrderValue: first.totalOrderValue,
      totalInvoices: first.totalInvoices,
      totalPaid: first.totalPaid,
      pendingAmount: first.pendingAmount,
      pendingPaymentsCount: first.pendingPaymentsCount,
      creditDurationDays: first.creditDurationDays,
      creditUtilisationPct: first.creditUtilisationPct,
      periodOrdersCount: first.periodOrdersCount,
      periodSalesAmount: first.periodSalesAmount,
      periodPaidAmount: first.periodPaidAmount,
      periodOutstandingAmount: first.periodOutstandingAmount,
      overviewScope: first.overviewScope,
      maxPageCount: first.maxPageCount,
      sectionPageCounts: first.sectionPageCounts,
      sectionMatchedCounts: first.sectionMatchedCounts,
    );
  }

  /// Fetches Retailer Business Overview data from `GET v1/salesman/retailer-info`
  /// (with `retailer_details_id`, `record_type`, `preset`, `record_limit`,
  /// `record_page`) and falls back cleanly to `retailer-overview` or
  /// `orders` / `invoices` / `collections`.
  static Future<SalesmanRetailerOverviewData> getRetailerOverview({
    int? retailerId,
    bool selectFirstIfNull = true,
    String startDate = '',
    String endDate = '',
    String dateRange = '',
    String status = '',
    String show = 'all_records',
    double? minAmount,
    double? maxAmount,
    List<DsrVisitEntry> sessionVisits = const [],
    Future<Map<String, dynamic>> Function()? fetchOverview,
    Future<List<SalesmanPortfolioItem>> Function()? fetchRetailers,
    Future<SalesmanOrdersPage> Function()? fetchOrders,
    Future<InvoicesPage> Function()? fetchInvoices,
    Future<SalesmanCollectionsPage> Function()? fetchCollections,
  }) async {
    final cleanDateRange = dateRange.trim();
    final isAllDates = cleanDateRange.isEmpty ||
        cleanDateRange.toLowerCase() == 'all_dates' ||
        cleanDateRange.toLowerCase() == 'all';
    final preset = _retailerInfoPreset(cleanDateRange, startDate, endDate);
    final recordType = _retailerInfoRecordType(show);

    Map<String, dynamic> buildRetailerInfoQuery({
      int? targetRetailerId,
      int recordPage = 1,
    }) =>
        <String, dynamic>{
          if (targetRetailerId != null && targetRetailerId > 0)
            'retailer_details_id': targetRetailerId,
          'record_type': recordType,
          'preset': preset,
          if (startDate.trim().isNotEmpty) 'date_from': startDate.trim(),
          if (endDate.trim().isNotEmpty) 'date_to': endDate.trim(),
          if (status.trim().isNotEmpty &&
              status.trim().toLowerCase() != 'all')
            'status': status.trim().toLowerCase(),
          'min_amount': ?minAmount,
          'max_amount': ?maxAmount,
          'record_limit': 100,
          'record_page': recordPage,
        };

    final legacyQuery = <String, dynamic>{
      if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      if (!isAllDates) 'date_range': cleanDateRange,
      if (show.trim().isNotEmpty) 'show': show.trim(),
      if (startDate.trim().isNotEmpty) ...{
        'start_date': startDate.trim(),
        'date_from': startDate.trim(),
      },
      if (endDate.trim().isNotEmpty) ...{
        'end_date': endDate.trim(),
        'date_to': endDate.trim(),
      },
      if (status.trim().isNotEmpty && status.trim().toLowerCase() != 'all')
        'status': status.trim().toLowerCase(),
      'min_amount': ?minAmount,
      'max_amount': ?maxAmount,
    };

    SalesmanRetailerOverviewData? primaryOverview;
    var fromRetailerInfoEndpoint = false;
    try {
      if (fetchOverview != null) {
        final res = await fetchOverview();
        if (res['data'] != null ||
            res.containsKey('mapped_retailers') ||
            res.containsKey('retailers') ||
            res.containsKey('retailer')) {
          primaryOverview = SalesmanRetailerOverviewData.fromResponse(res);
        } else {
          throw ApiException('Unexpected server response.');
        }
      } else {
        try {
          var res = await _api.get(
            retailerInfoRoute,
            query: buildRetailerInfoQuery(targetRetailerId: retailerId),
          );
          if (res['data'] != null ||
              res.containsKey('mapped_retailers') ||
              res.containsKey('retailers') ||
              res.containsKey('retailer')) {
            fromRetailerInfoEndpoint = true;
            var parsed = SalesmanRetailerOverviewData.fromResponse(res);
            if (retailerId == null &&
                selectFirstIfNull &&
                parsed.selectedRetailer == null &&
                parsed.mappedRetailers.isNotEmpty) {
              final firstId = parsed.mappedRetailers.first.retailerId;
              if (firstId > 0) {
                res = await _api.get(
                  retailerInfoRoute,
                  query: buildRetailerInfoQuery(targetRetailerId: firstId),
                );
                parsed = SalesmanRetailerOverviewData.fromResponse(res);
              }
            }
            if (parsed.selectedRetailer != null && parsed.maxPageCount > 1) {
              final targetId = parsed.selectedRetailer!.retailerId > 0
                  ? parsed.selectedRetailer!.retailerId
                  : retailerId;
              final lastPage = parsed.maxPageCount > 10 ? 10 : parsed.maxPageCount;
              final extraPages =
                  await Future.wait<({int page, SalesmanRetailerOverviewData data})>([
                for (var p = 2; p <= lastPage; p++)
                  _api
                      .get(
                        retailerInfoRoute,
                        query: buildRetailerInfoQuery(
                          targetRetailerId: targetId,
                          recordPage: p,
                        ),
                      )
                      .then((pageRes) => (
                            page: p,
                            data: SalesmanRetailerOverviewData.fromResponse(pageRes),
                          )),
              ]);
              parsed = _mergeOverviewPages(parsed, extraPages);
            }
            primaryOverview = parsed;
          }
        } on ApiException catch (e) {
          if (!isFallbackServerError(e)) rethrow;
        }

        if (primaryOverview == null) {
          final res = await _api.get(retailerOverviewRoute, query: legacyQuery);
          if (res['data'] != null ||
              res.containsKey('mapped_retailers') ||
              res.containsKey('retailers') ||
              res.containsKey('retailer')) {
            primaryOverview = SalesmanRetailerOverviewData.fromResponse(res);
          } else {
            throw ApiException('Unexpected server response.');
          }
        }
      }
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
    }

    final allowFallbackHydration = fetchOverview == null ||
        fetchOrders != null ||
        fetchInvoices != null ||
        fetchCollections != null;

    if (primaryOverview != null) {
      if (fromRetailerInfoEndpoint) {
        return _mergeSessionVisits(
          primaryOverview,
          sessionVisits: sessionVisits,
          startDate: startDate,
          endDate: endDate,
          status: status,
          minAmount: minAmount,
          maxAmount: maxAmount,
        );
      }
      final hasRecords = primaryOverview.orders.isNotEmpty &&
          primaryOverview.invoices.isNotEmpty &&
          (primaryOverview.pendingPayments.isNotEmpty ||
              primaryOverview.currentBalance <= 0);
      if (hasRecords ||
          !allowFallbackHydration ||
          primaryOverview.selectedRetailer == null) {
        return _mergeSessionVisits(
          primaryOverview,
          sessionVisits: sessionVisits,
          startDate: startDate,
          endDate: endDate,
          status: status,
          minAmount: minAmount,
          maxAmount: maxAmount,
        );
      }

      final hydrated = await _buildOverviewFromRetailerRecords(
        mappedRetailers: primaryOverview.mappedRetailers,
        selected: primaryOverview.selectedRetailer!,
        fetchRetailerDetail: false,
        startDate: startDate,
        endDate: endDate,
        status: status,
        minAmount: minAmount,
        maxAmount: maxAmount,
        sessionVisits: sessionVisits,
        fetchOrders: fetchOrders,
        fetchInvoices: fetchInvoices,
        fetchCollections: fetchCollections,
      );

      final mergedOrders = primaryOverview.orders.isNotEmpty
          ? primaryOverview.orders
          : hydrated.orders;
      final mergedInvoices = primaryOverview.invoices.isNotEmpty
          ? primaryOverview.invoices
          : hydrated.invoices;
      final mergedPending = primaryOverview.pendingPayments.isNotEmpty
          ? primaryOverview.pendingPayments
          : hydrated.pendingPayments;
      final mergedPayments = primaryOverview.paymentHistory.isNotEmpty
          ? primaryOverview.paymentHistory
          : hydrated.paymentHistory;
      final mergedCollections = primaryOverview.myCollections.isNotEmpty
          ? primaryOverview.myCollections
          : hydrated.myCollections;
      final mergedVisits = primaryOverview.visitHistory.isNotEmpty
          ? primaryOverview.visitHistory
          : hydrated.visitHistory;

      return SalesmanRetailerOverviewData(
        mappedRetailers: primaryOverview.mappedRetailers,
        selectedRetailer: primaryOverview.selectedRetailer,
        orders: mergedOrders,
        invoices: mergedInvoices,
        pendingPayments: mergedPending,
        paymentHistory: mergedPayments,
        myCollections: mergedCollections,
        visitHistory: mergedVisits,
        creditLimit: primaryOverview.creditLimit > 0
            ? primaryOverview.creditLimit
            : hydrated.creditLimit,
        currentBalance: primaryOverview.currentBalance > 0
            ? primaryOverview.currentBalance
            : hydrated.currentBalance,
        overdueAmount: primaryOverview.overdueAmount > 0
            ? primaryOverview.overdueAmount
            : hydrated.overdueAmount,
        availableCredit: primaryOverview.availableCredit > 0
            ? primaryOverview.availableCredit
            : hydrated.availableCredit,
        totalOrders: primaryOverview.totalOrders > 0
            ? primaryOverview.totalOrders
            : hydrated.totalOrders,
        totalOrderValue: primaryOverview.totalOrderValue > 0
            ? primaryOverview.totalOrderValue
            : hydrated.totalOrderValue,
        totalInvoices: primaryOverview.totalInvoices > 0
            ? primaryOverview.totalInvoices
            : hydrated.totalInvoices,
        totalPaid: primaryOverview.totalPaid > 0
            ? primaryOverview.totalPaid
            : hydrated.totalPaid,
        pendingAmount: primaryOverview.pendingAmount > 0
            ? primaryOverview.pendingAmount
            : hydrated.pendingAmount,
        pendingPaymentsCount: primaryOverview.pendingPaymentsCount > 0
            ? primaryOverview.pendingPaymentsCount
            : hydrated.pendingPaymentsCount,
        creditDurationDays: primaryOverview.creditDurationDays > 0
            ? primaryOverview.creditDurationDays
            : hydrated.creditDurationDays,
        creditUtilisationPct:
            primaryOverview.creditUtilisationPct ?? hydrated.creditUtilisationPct,
        periodOrdersCount:
            primaryOverview.periodOrdersCount ?? hydrated.periodOrdersCount,
        periodSalesAmount:
            primaryOverview.periodSalesAmount ?? hydrated.periodSalesAmount,
        periodPaidAmount:
            primaryOverview.periodPaidAmount ?? hydrated.periodPaidAmount,
        periodOutstandingAmount: primaryOverview.periodOutstandingAmount ??
            hydrated.periodOutstandingAmount,
      );
    }

    var allRetailers = <SalesmanPortfolioItem>[];
    if (fetchRetailers != null) {
      allRetailers = await fetchRetailers();
    } else {
      final infoPage = await getRetailerInfo(page: 1, limit: 100);
      allRetailers = infoPage.items;
      if (allRetailers.isEmpty) {
        final addrs = await getAllAddresses();
        allRetailers = addrs
            .map(
              (a) => SalesmanPortfolioItem(
                retailerId: a.retailerId,
                shopName: a.shopName,
                ownerName: a.ownerName,
                mobile: a.contactNumber,
                fullAddress: a.fullAddress,
                areaLocality: a.areaLocality,
                city: a.city,
                state: a.state,
                pincode: a.pincode,
                latitude: a.latitude,
                longitude: a.longitude,
                outletType: a.outletType,
                finalStatus: a.finalStatus,
                tlReviewStatus: a.tlReviewStatus,
              ),
            )
            .toList();
      }
    }

    final activeOnly = allRetailers.where((r) {
      final s = r.effectiveStatus.trim().toLowerCase();
      return s != 'inactive' && s != 'rejected' && s != 'blocked';
    }).toList();
    final mappedRetailers = activeOnly.isNotEmpty ? activeOnly : allRetailers;

    SalesmanPortfolioItem? selected;
    if (retailerId != null && retailerId > 0) {
      for (final r in mappedRetailers) {
        if (_matchesRetailerIds(retailerId, r)) {
          selected = r;
          break;
        }
      }
    } else if (selectFirstIfNull && mappedRetailers.isNotEmpty) {
      selected = mappedRetailers.first;
    }

    if (selected == null) {
      return SalesmanRetailerOverviewData(mappedRetailers: mappedRetailers);
    }

    return _buildOverviewFromRetailerRecords(
      mappedRetailers: mappedRetailers,
      selected: selected,
      fetchRetailerDetail: fetchRetailers == null,
      startDate: startDate,
      endDate: endDate,
      status: status,
      minAmount: minAmount,
      maxAmount: maxAmount,
      sessionVisits: sessionVisits,
      fetchOrders: fetchOrders,
      fetchInvoices: fetchInvoices,
      fetchCollections: fetchCollections,
    );
  }

  static SalesmanRetailerOverviewData _mergeSessionVisits(
    SalesmanRetailerOverviewData overview, {
    required List<DsrVisitEntry> sessionVisits,
    required String startDate,
    required String endDate,
    required String status,
    double? minAmount,
    double? maxAmount,
  }) {
    final target = overview.selectedRetailer;
    if (target == null || sessionVisits.isEmpty || overview.visitHistory.isNotEmpty) {
      return overview;
    }
    final cleanStart = startDate.trim();
    final cleanEnd = endDate.trim();
    final cleanStatus = status.trim();
    final visits = sessionVisits
        .where((v) =>
            _matchesRetailerIds(v.retailerId ?? 0, target) ||
            _matchesRetailerName(v.shopName, target))
        .map(SalesmanRetailerVisitRecord.fromDsrVisit)
        .where((v) => _matchesFilters(
              amount: v.collectionAmount,
              itemStatus: v.purpose,
              rawDate: v.visitedAt,
              status: cleanStatus,
              startDate: cleanStart,
              endDate: cleanEnd,
              minAmount: minAmount,
              maxAmount: maxAmount,
            ))
        .toList();
    if (visits.isEmpty) return overview;
    return SalesmanRetailerOverviewData(
      mappedRetailers: overview.mappedRetailers,
      selectedRetailer: overview.selectedRetailer,
      orders: overview.orders,
      invoices: overview.invoices,
      pendingPayments: overview.pendingPayments,
      paymentHistory: overview.paymentHistory,
      myCollections: overview.myCollections,
      visitHistory: visits,
      creditLimit: overview.creditLimit,
      currentBalance: overview.currentBalance,
      overdueAmount: overview.overdueAmount,
      availableCredit: overview.availableCredit,
      totalOrders: overview.totalOrders,
      totalOrderValue: overview.totalOrderValue,
      totalInvoices: overview.totalInvoices,
      totalPaid: overview.totalPaid,
      pendingAmount: overview.pendingAmount,
      pendingPaymentsCount: overview.pendingPaymentsCount,
      creditDurationDays: overview.creditDurationDays,
      creditUtilisationPct: overview.creditUtilisationPct,
      periodOrdersCount: overview.periodOrdersCount,
      periodSalesAmount: overview.periodSalesAmount,
      periodPaidAmount: overview.periodPaidAmount,
      periodOutstandingAmount: overview.periodOutstandingAmount,
      overviewScope: overview.overviewScope,
      maxPageCount: overview.maxPageCount,
      sectionPageCounts: overview.sectionPageCounts,
      sectionMatchedCounts: overview.sectionMatchedCounts,
    );
  }

  static Future<SalesmanRetailerOverviewData> _buildOverviewFromRetailerRecords({
    required List<SalesmanPortfolioItem> mappedRetailers,
    required SalesmanPortfolioItem selected,
    required bool fetchRetailerDetail,
    required String startDate,
    required String endDate,
    required String status,
    double? minAmount,
    double? maxAmount,
    required List<DsrVisitEntry> sessionVisits,
    Future<SalesmanOrdersPage> Function()? fetchOrders,
    Future<InvoicesPage> Function()? fetchInvoices,
    Future<SalesmanCollectionsPage> Function()? fetchCollections,
  }) async {
    SalesmanPortfolioItem detailed = selected;
    SalesmanOrdersPage? ordersPage;
    InvoicesPage? invoicesPage;
    SalesmanCollectionsPage? collectionsPage;
    final queryRetailerId = selected.retailerId > 0
        ? selected.retailerId
        : (selected.accountId > 0 ? selected.accountId : null);

    await Future.wait([
      if (fetchRetailerDetail && selected.retailerId > 0)
        () async {
          try {
            final d = await getRetailerInfoDetail(
              retailerId: selected.retailerId,
              formId: selected.formId,
            );
            if (d != null) detailed = d;
          } catch (_) {}
        }(),
      () async {
        try {
          ordersPage = await (fetchOrders ??
              () => getApprovedOrders(
                    page: 1,
                    limit: 100,
                    retailerId: queryRetailerId,
                  ))();
        } catch (_) {}
      }(),
      () async {
        try {
          invoicesPage = await (fetchInvoices ??
              () => getInvoices(
                    page: 1,
                    limit: 100,
                    retailerId: queryRetailerId,
                  ))();
        } catch (_) {}
      }(),
      () async {
        try {
          collectionsPage = await (fetchCollections ??
              () => getCollections(
                    page: 1,
                    limit: 100,
                    retailerId: queryRetailerId,
                  ))();
        } catch (_) {}
      }(),
    ]);

    List<SalesmanApprovedOrder> matchOrders(SalesmanOrdersPage? page) =>
        (page?.orders ?? const <SalesmanApprovedOrder>[])
            .where((o) =>
                _matchesRetailerIds(o.retailerId, detailed) ||
                _matchesRetailerName(o.retailerName, detailed))
            .toList();

    List<InvoiceListItem> matchInvoices(InvoicesPage? page) =>
        (page?.invoices ?? const <InvoiceListItem>[])
            .where((inv) =>
                _matchesRetailerIds(inv.retailerId, detailed) ||
                _matchesRetailerName(inv.customerName, detailed))
            .toList();

    List<SalesmanCollectionItem> matchCollections(SalesmanCollectionsPage? page) =>
        (page?.items ?? const <SalesmanCollectionItem>[])
            .where((c) => _matchesCollectionRetailer(c, detailed))
            .toList();

    var allRetailerOrders = matchOrders(ordersPage);
    var allRetailerInvoices = matchInvoices(invoicesPage);
    var allRetailerCollections = matchCollections(collectionsPage);

    // If the unfiltered page 1 didn't contain this retailer's records, retry with
    // `search` (retailer name) when live endpoints are active.
    final searchName = detailed.displayName.trim();
    if (searchName.isNotEmpty) {
      await Future.wait([
        if (fetchOrders == null &&
            allRetailerOrders.isEmpty &&
            (ordersPage?.orders.isNotEmpty ?? false))
          () async {
            try {
              final searched = await getApprovedOrders(
                page: 1,
                limit: 100,
                search: searchName,
                retailerId: queryRetailerId,
              );
              allRetailerOrders = matchOrders(searched);
            } catch (_) {}
          }(),
        if (fetchInvoices == null &&
            allRetailerInvoices.isEmpty &&
            (invoicesPage?.invoices.isNotEmpty ?? false))
          () async {
            try {
              final searched = await getInvoices(
                page: 1,
                limit: 100,
                search: searchName,
                retailerId: queryRetailerId,
              );
              allRetailerInvoices = matchInvoices(searched);
            } catch (_) {}
          }(),
        if (fetchCollections == null &&
            allRetailerCollections.isEmpty &&
            (collectionsPage?.items.isNotEmpty ?? false))
          () async {
            try {
              final searched = await getCollections(
                page: 1,
                limit: 100,
                search: searchName,
                retailerId: queryRetailerId,
              );
              allRetailerCollections = matchCollections(searched);
            } catch (_) {}
          }(),
      ]);
    }

    // Cross-derive missing records from whichever endpoints returned data.
    if (allRetailerOrders.isEmpty && allRetailerInvoices.isNotEmpty) {
      allRetailerOrders = _ordersFromInvoices(
        InvoicesPage(invoices: allRetailerInvoices),
      ).orders;
    } else if (allRetailerOrders.isEmpty && allRetailerCollections.isNotEmpty) {
      allRetailerOrders = allRetailerCollections
          .map(
            (c) => SalesmanApprovedOrder(
              orderId: c.orderId > 0 ? c.orderId : c.invoiceId,
              orderNumber: c.orderNumber.isNotEmpty
                  ? c.orderNumber
                  : (c.invoiceNumber.isNotEmpty
                      ? c.invoiceNumber
                      : c.displayTitle),
              invoiceNumber:
                  c.invoiceNumber.isNotEmpty ? c.invoiceNumber : null,
              retailerId: c.retailerId,
              retailerName: c.displayRetailer,
              total: c.totalAmount > 0 ? c.totalAmount : c.dueAmount,
              paidAmount: c.paidAmount,
              dueAmount: c.dueAmount,
              dueDate: c.dueDate,
              paymentDate: c.paymentDate,
              orderStatus: c.orderStatus ?? 'Approved',
              paymentStatus: c.resolvedStatusLabel,
              paymentMethod: c.paymentMethod,
              invoiceAvailable: c.invoiceId > 0 || c.invoiceNumber.isNotEmpty,
              invoicePdfUrl: c.invoicePdfUrl,
              createdAt: c.orderDate ?? c.invoiceDate,
            ),
          )
          .toList();
    }

    if (allRetailerInvoices.isEmpty &&
        (allRetailerOrders.isNotEmpty || allRetailerCollections.isNotEmpty)) {
      final seenInvKeys = <String>{};
      final derived = <InvoiceListItem>[];
      for (final o in allRetailerOrders) {
        final invNo = (o.invoiceNumber ?? '').trim();
        if (invNo.isEmpty || !seenInvKeys.add(invNo)) continue;
        derived.add(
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
      for (final c in allRetailerCollections) {
        final invNo = c.invoiceNumber.trim();
        final key = invNo.isNotEmpty
            ? invNo
            : (c.invoiceId > 0 ? 'id:${c.invoiceId}' : '');
        if (key.isEmpty || !seenInvKeys.add(key)) continue;
        derived.add(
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
      allRetailerInvoices = derived;
    }

    if (allRetailerCollections.isEmpty && allRetailerOrders.isNotEmpty) {
      allRetailerCollections = allRetailerOrders
          .map(SalesmanCollectionItem.fromApprovedOrder)
          .toList();
    } else if (allRetailerCollections.isEmpty && allRetailerInvoices.isNotEmpty) {
      allRetailerCollections = _collectionsFromInvoices(
        InvoicesPage(invoices: allRetailerInvoices),
      ).items;
    }

    final cleanStart = startDate.trim();
    final cleanEnd = endDate.trim();
    final cleanStatus = status.trim();
    final hasFilter = cleanStart.isNotEmpty ||
        cleanEnd.isNotEmpty ||
        (cleanStatus.isNotEmpty && cleanStatus.toLowerCase() != 'all') ||
        minAmount != null ||
        maxAmount != null;

    final orders = allRetailerOrders
        .where((o) => _matchesFilters(
              amount: o.total,
              itemStatus: '${o.orderStatus} ${o.paymentStatus}',
              rawDate: o.createdAt ?? o.formattedDate,
              status: cleanStatus,
              startDate: cleanStart,
              endDate: cleanEnd,
              minAmount: minAmount,
              maxAmount: maxAmount,
            ))
        .toList();

    final invoices = allRetailerInvoices
        .where((inv) => _matchesFilters(
              amount: inv.subtotal,
              itemStatus: inv.paymentStatus,
              rawDate: inv.createdAt,
              status: cleanStatus,
              startDate: cleanStart,
              endDate: cleanEnd,
              minAmount: minAmount,
              maxAmount: maxAmount,
            ))
        .toList();

    final allPending = allRetailerCollections.where((c) => !c.isPaid).toList();
    final pendingPayments = allPending
        .where((c) => _matchesFilters(
              amount: c.dueAmount,
              itemStatus: c.resolvedStatusLabel,
              rawDate: c.displayDate,
              status: cleanStatus,
              startDate: cleanStart,
              endDate: cleanEnd,
              minAmount: minAmount,
              maxAmount: maxAmount,
            ))
        .toList();

    final allPaymentRecords = <SalesmanCollectionPaymentRecord>[];
    for (final c in allRetailerCollections) {
      if (c.payments.isNotEmpty) {
        for (final p in c.payments) {
          allPaymentRecords.add(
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
        allPaymentRecords.add(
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

    final paymentHistory = allPaymentRecords
        .where((p) => _matchesFilters(
              amount: p.amount,
              itemStatus: p.status,
              rawDate: p.paymentDate,
              status: cleanStatus,
              startDate: cleanStart,
              endDate: cleanEnd,
              minAmount: minAmount,
              maxAmount: maxAmount,
            ))
        .toList();

    final myCollections = allRetailerCollections
        .where((c) => c.paidAmount > 0 || c.isPaid || c.isPartial)
        .where((c) => _matchesFilters(
              amount: c.paidAmount > 0 ? c.paidAmount : c.totalAmount,
              itemStatus: c.resolvedStatusLabel,
              rawDate: c.paymentDate ?? c.displayDate,
              status: cleanStatus,
              startDate: cleanStart,
              endDate: cleanEnd,
              minAmount: minAmount,
              maxAmount: maxAmount,
            ))
        .toList();

    final visitHistory = sessionVisits
        .where((v) =>
            _matchesRetailerIds(v.retailerId ?? 0, detailed) ||
            _matchesRetailerName(v.shopName, detailed))
        .map(SalesmanRetailerVisitRecord.fromDsrVisit)
        .where((v) => _matchesFilters(
              amount: v.collectionAmount,
              itemStatus: v.purpose,
              rawDate: v.visitedAt,
              status: cleanStatus,
              startDate: cleanStart,
              endDate: cleanEnd,
              minAmount: minAmount,
              maxAmount: maxAmount,
            ))
        .toList();

    final allTimePendingDue =
        allPending.fold<double>(0, (s, p) => s + p.dueAmount);
    final allTimeOverdueDue = allPending
        .where((p) => p.isOverdue)
        .fold<double>(0, (s, p) => s + p.dueAmount);
    final currentBal =
        detailed.currentBalance > 0 ? detailed.currentBalance : allTimePendingDue;
    final overdueAmt =
        detailed.overdueAmount > 0 ? detailed.overdueAmount : allTimeOverdueDue;
    final availCredit = detailed.creditLimit > currentBal
        ? detailed.creditLimit - currentBal
        : 0.0;
    final allTimeSales = allRetailerOrders.isNotEmpty
        ? allRetailerOrders.fold<double>(0, (s, o) => s + o.total)
        : detailed.lifetimeOrderValue;
    final allTimeOrdersCount = allRetailerOrders.length > detailed.totalOrders
        ? allRetailerOrders.length
        : detailed.totalOrders;
    final allTimePaid = allPaymentRecords.isNotEmpty
        ? allPaymentRecords.fold<double>(0, (s, p) => s + p.amount)
        : (allRetailerOrders.any((o) => o.paidAmount > 0)
            ? allRetailerOrders.fold<double>(0, (s, o) => s + o.paidAmount)
            : (allTimeSales > currentBal ? allTimeSales - currentBal : 0.0));

    final periodOrdersCount = hasFilter ? orders.length : allTimeOrdersCount;
    final periodSalesAmount = hasFilter
        ? orders.fold<double>(0, (s, o) => s + o.total)
        : allTimeSales;
    final periodPaidAmount = hasFilter
        ? (paymentHistory.isNotEmpty
            ? paymentHistory.fold<double>(0, (s, p) => s + p.amount)
            : orders.fold<double>(0, (s, o) => s + o.paidAmount))
        : allTimePaid;
    final periodOutstandingAmount = hasFilter
        ? pendingPayments.fold<double>(0, (s, p) => s + p.dueAmount)
        : currentBal;

    return SalesmanRetailerOverviewData(
      mappedRetailers: mappedRetailers,
      selectedRetailer: detailed,
      orders: orders,
      invoices: invoices,
      pendingPayments: pendingPayments,
      paymentHistory: paymentHistory,
      myCollections: myCollections,
      visitHistory: visitHistory,
      creditLimit: detailed.creditLimit,
      currentBalance: currentBal,
      overdueAmount: overdueAmt,
      availableCredit: availCredit,
      totalOrders: allTimeOrdersCount,
      totalOrderValue: allTimeSales,
      totalInvoices: allRetailerInvoices.length,
      totalPaid: allTimePaid,
      pendingAmount: allTimePendingDue > 0 ? allTimePendingDue : detailed.dueAmount,
      pendingPaymentsCount: allPending.length,
      creditDurationDays: detailed.creditDuration.toInt(),
      periodOrdersCount: periodOrdersCount,
      periodSalesAmount: periodSalesAmount,
      periodPaidAmount: periodPaidAmount,
      periodOutstandingAmount: periodOutstandingAmount,
    );
  }

  /// POST v1/salesman/portfolio (`action=remove`)
  static Future<String> removePortfolioItem({
    required int retailerId,
    int formId = 0,
  }) async {
    final id = formId > 0 ? formId : retailerId;
    final res = await _api.post(
      portfolioRoute,
      body: {
        'action': 'remove',
        if (retailerId > 0) 'retailer_id': retailerId,
        if (formId > 0) 'form_id': formId,
        if (id > 0) 'id': id,
      },
    );
    final msg = (res['message'] as String?)?.trim() ?? '';
    return msg.isNotEmpty ? msg : 'Removed from portfolio.';
  }

  /// GET v1/salesman/addresses  (Bearer token added by ApiClient)
  static Future<SalesmanAddressPage> getAddresses({
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final res = await _api.get(
        'v1/salesman/addresses',
        query: {'page': page, 'limit': limit},
      );
      final data = res['data'];
      if (data is Map) {
        return SalesmanAddressPage.fromJson(Map<String, dynamic>.from(data));
      }
      throw ApiException('Unexpected server response.');
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
      return SalesmanAddressPage(
        salesmanId: 0,
        salesmanName: '',
        total: 0,
        page: page,
        limit: limit,
        addresses: const [],
      );
    }
  }

  /// Fetches EVERY assigned address (loops pages of 100 until done).
  static Future<List<SalesmanAddress>> getAllAddresses() async {
    final all = <SalesmanAddress>[];
    var page = 1;
    while (true) {
      final p = await getAddresses(page: page, limit: 100);
      all.addAll(p.addresses);
      if (!p.hasMore || p.addresses.isEmpty || page >= 50) break;
      page++;
    }
    return all;
  }

  /// POST v1/salesman/retailer-forms. The API assigns salesman/distributor IDs
  /// from the authenticated account; local image paths are uploaded as files.
  static Future<void> submitRetailerForm(Map<String, dynamic> form) async {
    final fields = <String, dynamic>{
      for (final entry in form.entries)
        if (!{
          'salesman_id',
          'salesman_name',
          'license_photo_path',
          'shop_photo_paths',
        }.contains(entry.key))
          entry.key: entry.value is List
              ? jsonEncode(entry.value)
              : entry.value,
    };

    try {
      final licensePhotoPath = form['license_photo_path'];
      if (licensePhotoPath is String && licensePhotoPath.isNotEmpty) {
        fields['license_photo'] = await MultipartFile.fromFile(
          licensePhotoPath,
          filename: licensePhotoPath.split(RegExp(r'[/\\]')).last,
        );
      }

      final shopPhotoPaths = form['shop_photo_paths'];
      if (shopPhotoPaths is List) {
        for (var i = 0; i < shopPhotoPaths.length && i < 5; i++) {
          final path = shopPhotoPaths[i];
          if (path is String && path.isNotEmpty) {
            fields['shop_photo_$i'] = await MultipartFile.fromFile(
              path,
              filename: path.split(RegExp(r'[/\\]')).last,
            );
          }
        }
      }
    } on FileSystemException {
      throw ApiException(
        'A selected retailer photo could not be read. Please choose it again.',
      );
    }

    await _api.post(
      'v1/salesman/retailer-forms',
      formData: FormData.fromMap(fields),
      receiveTimeout: const Duration(minutes: 2),
    );
  }

  /// GET v1/salesman/notifications
  static Future<NotificationsPage> getNotifications({
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final res = await _api.get(
        notificationsRoute,
        query: {'page': page, 'limit': limit},
      );
      return RetailerService.parseNotifications(res);
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
      return const NotificationsPage();
    }
  }

  /// POST v1/salesman/notifications -> mark_read
  static Future<void> markNotificationRead(int id) async {
    try {
      await _api.post(
        notificationsRoute,
        body: {
          'action': 'mark_read',
          'notification_ids': [id],
        },
      );
    } catch (_) {}
  }

  /// POST v1/salesman/notifications -> mark_all_read
  static Future<void> markAllNotificationsRead() async {
    await _api.post(notificationsRoute, body: {'action': 'mark_all_read'});
  }

  /// Loads retailers, products, categories, and payment methods for Place Orders.
  /// Calls `GET v1/salesman/orders/place-order` (with `retailer_id`, `page`,
  /// and `limit` when a retailer is selected); falls back to
  /// `v1/salesman/addresses` and `v1/retailer/products` if omitted.
  static Future<SalesmanPlaceOrderFormData> getPlaceOrderFormData({
    int? retailerId,
    int page = 1,
    int limit = 25,
  }) async {
    var retailers = <SalesmanAddress>[];
    final products = <SalesmanOrderProduct>[];
    final seenProductIds = <int>{};
    var categories = <ProductCategory>[];
    var brands = <String>[];
    var paymentMethods = const ['Credit', 'Cash on Delivery', 'Cash', 'Online'];
    var hasCatalogList = false;

    bool hasMorePages(Map<String, dynamic> map, int currentPage, int pageCount) {
      final pg = map['pagination'] is Map
          ? Map<String, dynamic>.from(map['pagination'] as Map)
          : (map['meta'] is Map
              ? Map<String, dynamic>.from(map['meta'] as Map)
              : map);
      final rawHasNext =
          pg['has_next_page'] ?? pg['has_next'] ?? pg['has_more'];
      if (rawHasNext is bool) return rawHasNext;
      if (rawHasNext is num) return rawHasNext != 0;
      if (rawHasNext is String) {
        final s = rawHasNext.trim().toLowerCase();
        if (s == 'true' || s == '1') return true;
        if (s == 'false' || s == '0') return false;
      }
      final totalPages = int.tryParse('${pg['total_pages'] ?? ''}') ?? 0;
      if (totalPages > 0) return currentPage < totalPages;
      return pageCount >= limit;
    }

    try {
      var currentPage = page < 1 ? 1 : page;
      final hasRetailer = retailerId != null && retailerId > 0;
      while (currentPage <= 20) {
        final res = await _api.get(
          placeOrderRoute,
          query: hasRetailer
              ? {
                  'retailer_id': retailerId,
                  'page': currentPage,
                  'limit': limit,
                }
              : null,
        );
        final rawData = res['data'];
        final map = rawData is Map
            ? Map<String, dynamic>.from(rawData)
            : res;

        if (retailers.isEmpty) {
          final rawRetailers =
              map['retailers'] ?? map['addresses'] ?? map['outlets'];
          if (rawRetailers is List) {
            retailers = rawRetailers
                .whereType<Map>()
                .map((e) =>
                    SalesmanAddress.fromJson(Map<String, dynamic>.from(e)))
                .where((r) => r.retailerId > 0)
                .toList();
          }
        }

        final pageProducts = <SalesmanOrderProduct>[];
        final rawProducts = map['products'] ?? map['items'] ?? map['catalog'];
        if (rawProducts is List) {
          hasCatalogList = true;
          for (final e in rawProducts.whereType<Map>()) {
            final p =
                SalesmanOrderProduct.fromJson(Map<String, dynamic>.from(e));
            if (p.id > 0 && p.name.isNotEmpty) {
              pageProducts.add(p);
              if (seenProductIds.add(p.id)) {
                products.add(p);
              }
            }
          }
        }

        if (categories.isEmpty) {
          final rawCats = map['categories'];
          if (rawCats is List) {
            categories = rawCats
                .whereType<Map>()
                .map(
                    (e) => ProductCategory.fromJson(Map<String, dynamic>.from(e)))
                .where((c) => c.id > 0 && c.name.isNotEmpty)
                .toList();
          }
        }

        if (brands.isEmpty) {
          final rawBrands = map['brands'];
          if (rawBrands is List) {
            brands = rawBrands
                .map((e) => '$e'.trim())
                .where((e) => e.isNotEmpty)
                .toList();
          }
        }

        final rawMethods = map['payment_methods'];
        if (rawMethods is List) {
          final parsed = rawMethods
              .map((e) => '$e'.trim())
              .where((e) => e.isNotEmpty)
              .toList();
          if (parsed.isNotEmpty) paymentMethods = parsed;
        }

        if (!hasRetailer ||
            pageProducts.isEmpty ||
            !hasMorePages(map, currentPage, pageProducts.length)) {
          break;
        }
        currentPage++;
      }
    } on ApiException {
      // Endpoint may only accept POST or may not expose preview data; fall back below.
    }

    // If place-order explicitly returned a product list for a selected retailer
    // (even an empty list when no brands/products are mapped), do not override
    // it with the unfiltered fallback catalog.
    final shouldFallbackCatalog =
        products.isEmpty && !(hasCatalogList && retailerId != null && retailerId > 0);

    if (retailers.isEmpty && shouldFallbackCatalog) {
      final results = await Future.wait<dynamic>([
        getAllAddresses(),
        getOrderCatalog(retailerId: retailerId),
      ]);
      retailers = results[0] as List<SalesmanAddress>;
      final catData = results[1] as ({
        List<SalesmanOrderProduct> products,
        List<ProductCategory> categories,
        List<String> brands,
      });
      products.addAll(catData.products);
      if (categories.isEmpty) categories = catData.categories;
      if (brands.isEmpty) brands = catData.brands;
    } else if (retailers.isEmpty) {
      retailers = await getAllAddresses();
    } else if (shouldFallbackCatalog) {
      final catData = await getOrderCatalog(retailerId: retailerId);
      products.addAll(catData.products);
      if (categories.isEmpty) categories = catData.categories;
      if (brands.isEmpty) brands = catData.brands;
    }

    return SalesmanPlaceOrderFormData(
      retailers: retailers,
      products: products,
      categories: categories,
      brands: brands,
      paymentMethods: paymentMethods,
    );
  }

  /// GET v1/salesman/cart(?retailer_id=...)
  static Future<SalesmanCart> getCart({int? retailerId}) async {
    final res = await _api.get(
      cartRoute,
      query: {
        if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      },
    );
    return SalesmanCart.fromResponse(res);
  }

  /// POST v1/salesman/cart (`action=add`)
  static Future<SalesmanCart> addToCart({
    required int productId,
    int quantity = 1,
    int? retailerId,
  }) async {
    final res = await _api.post(
      cartRoute,
      body: {
        'action': 'add',
        'product_id': productId,
        'quantity': quantity,
        if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      },
    );
    return SalesmanCart.fromResponse(res);
  }

  /// POST v1/salesman/cart (`action=update`)
  static Future<SalesmanCart> updateCartItem({
    required int productId,
    required int quantity,
    int? retailerId,
    int? cartId,
  }) async {
    final res = await _api.post(
      cartRoute,
      body: {
        'action': 'update',
        'product_id': productId,
        'quantity': quantity,
        if (cartId != null && cartId > 0) 'cart_id': cartId,
        if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      },
    );
    return SalesmanCart.fromResponse(res);
  }

  /// POST v1/salesman/cart (`action=remove`)
  static Future<SalesmanCart> removeFromCart({
    int? productId,
    int? cartId,
    int? retailerId,
  }) async {
    final res = await _api.post(
      cartRoute,
      body: {
        'action': 'remove',
        if (productId != null && productId > 0) 'product_id': productId,
        if (cartId != null && cartId > 0) 'cart_id': cartId,
        if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      },
    );
    return SalesmanCart.fromResponse(res);
  }

  /// POST v1/salesman/cart (`action=clear`)
  static Future<SalesmanCart> clearCart({int? retailerId}) async {
    final res = await _api.post(
      cartRoute,
      body: {
        'action': 'clear',
        if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      },
    );
    return SalesmanCart.fromResponse(res);
  }

  /// POST v1/salesman/cart (`action=set_retailer`)
  static Future<SalesmanCart> setCartRetailer(int retailerId) async {
    final res = await _api.post(
      cartRoute,
      body: {
        'action': 'set_retailer',
        'retailer_id': retailerId,
      },
    );
    return SalesmanCart.fromResponse(res);
  }

  /// Loads orderable products, categories, and brands via `GET v1/retailer/products`.
  static Future<
      ({
        List<SalesmanOrderProduct> products,
        List<ProductCategory> categories,
        List<String> brands,
      })> getOrderCatalog({
    int? retailerId,
    String search = '',
    int limit = 100,
  }) async {
    final all = <SalesmanOrderProduct>[];
    var categories = <ProductCategory>[];
    var brands = <String>[];
    var page = 1;
    while (page <= 5) {
      final res = await _api.get(
        productsRoute,
        query: {
          'page': page,
          'limit': limit,
          if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
          if (search.trim().isNotEmpty) 'search': search.trim(),
        },
      );
      final data = res['data'];
      if (data is! Map) break;
      final catalog = ProductsCatalog.fromJson(Map<String, dynamic>.from(data));
      if (categories.isEmpty && catalog.categories.isNotEmpty) {
        categories = catalog.categories;
      }
      if (brands.isEmpty && catalog.brands.isNotEmpty) {
        brands = catalog.brands;
      }
      all.addAll(catalog.products.map(SalesmanOrderProduct.fromProductItem));
      if (!catalog.pagination.hasNextPage || catalog.products.isEmpty) break;
      page++;
    }
    return (products: all, categories: categories, brands: brands);
  }

  /// Loads orderable products via `GET v1/retailer/products` (salesman-allowed).
  static Future<List<SalesmanOrderProduct>> getOrderProducts({
    int? retailerId,
    String search = '',
    int limit = 100,
  }) async {
    final res = await getOrderCatalog(
      retailerId: retailerId,
      search: search,
      limit: limit,
    );
    return res.products;
  }

  /// POST v1/salesman/orders/place-order
  static Future<SalesmanPlaceOrderResult> placeOrder({
    required int retailerId,
    required List<SalesmanOrderLine> items,
    String paymentMethod = 'Credit',
    String orderNotes = '',
    String billAddress = '',
    String billCity = '',
    String billState = '',
    String billPincode = '',
    String billContact = '',
    String shippingName = '',
    String shippingAddress = '',
    String shippingCity = '',
    String shippingState = '',
    String shippingPincode = '',
    String shippingContact = '',
  }) async {
    final body = <String, dynamic>{
      'retailer_id': retailerId,
      'items': items.map((e) => e.toOrderJson()).toList(),
      'payment_method': paymentMethod,
      if (orderNotes.trim().isNotEmpty) ...{
        'order_notes': orderNotes.trim(),
        'notes': orderNotes.trim(),
      },
      if (billAddress.trim().isNotEmpty) 'bill_address': billAddress.trim(),
      if (billCity.trim().isNotEmpty) 'bill_city': billCity.trim(),
      if (billState.trim().isNotEmpty) 'bill_state': billState.trim(),
      if (billPincode.trim().isNotEmpty) 'bill_pincode': billPincode.trim(),
      if (billContact.trim().isNotEmpty)
        'bill_contactnumber': billContact.trim(),
      if (shippingName.trim().isNotEmpty) 'shipping_name': shippingName.trim(),
      if (shippingAddress.trim().isNotEmpty)
        'shipping_address': shippingAddress.trim(),
      if (shippingCity.trim().isNotEmpty) 'shipping_city': shippingCity.trim(),
      if (shippingState.trim().isNotEmpty)
        'shipping_state': shippingState.trim(),
      if (shippingPincode.trim().isNotEmpty)
        'shipping_pincode': shippingPincode.trim(),
      if (shippingContact.trim().isNotEmpty)
        'shipping_contact': shippingContact.trim(),
    };

    final res = await _api.post(placeOrderRoute, body: body);
    return SalesmanPlaceOrderResult.fromResponse(res);
  }

  static SalesmanOrdersPage _ordersFromInvoices(InvoicesPage invPage) {
    final orders = invPage.invoices
        .map(
          (inv) => SalesmanApprovedOrder(
            orderId: inv.id,
            orderNumber: inv.invoiceNumber.isNotEmpty
                ? inv.invoiceNumber
                : 'INV-${inv.id}',
            invoiceNumber: inv.invoiceNumber,
            retailerId: inv.retailerId,
            retailerName: inv.customerName,
            total: inv.subtotal,
            paidAmount:
                inv.paymentStatus.toLowerCase() == 'paid' ? inv.subtotal : 0,
            dueAmount:
                inv.paymentStatus.toLowerCase() == 'paid' ? 0 : inv.subtotal,
            paymentStatus:
                inv.paymentStatus.isNotEmpty ? inv.paymentStatus : 'Pending',
            paymentMethod: inv.paymentMethod,
            invoiceAvailable: inv.id > 0,
            invoicePdfUrl: inv.pdfUrl,
            createdAt: inv.createdAt,
          ),
        )
        .toList();
    return SalesmanOrdersPage(
      summary: SalesmanOrdersSummary.fromJson(const {}, orders: orders),
      orders: orders,
      page: invPage.page,
      limit: orders.isNotEmpty ? orders.length : 20,
      total: invPage.totalItems > 0 ? invPage.totalItems : orders.length,
      totalPages: invPage.totalPages,
      hasMore: invPage.page < invPage.totalPages,
    );
  }

  static SalesmanOrdersPage _ordersFromDispatch(DispatchPage dp) {
    final orders = dp.items
        .map(
          (d) => SalesmanApprovedOrder(
            orderId: d.orderId,
            orderNumber:
                d.invoiceNumber.isNotEmpty ? d.invoiceNumber : 'ORD-${d.orderId}',
            invoiceNumber: d.invoiceNumber,
            retailerName: d.customerName,
            city: d.city,
            total: d.totalAmount,
            paidAmount:
                d.paymentStatus.toLowerCase() == 'paid' ? d.totalAmount : 0,
            dueAmount:
                d.paymentStatus.toLowerCase() == 'paid' ? 0 : d.totalAmount,
            paymentStatus:
                d.paymentStatus.isNotEmpty ? d.paymentStatus : 'Pending',
            orderStatus: d.dispatchStatus,
            dispatchStatus: d.dispatchStatus,
            formattedDate: d.dispatchDate,
            invoiceAvailable: d.invoicePdfUrl != null,
            invoicePdfUrl: d.invoicePdfUrl,
          ),
        )
        .toList();
    return SalesmanOrdersPage(
      summary: SalesmanOrdersSummary.fromJson(const {}, orders: orders),
      orders: orders,
      page: dp.page,
      limit: orders.isNotEmpty ? orders.length : 20,
      total: dp.totalItems > 0 ? dp.totalItems : orders.length,
      totalPages: dp.totalPages,
      hasMore: dp.hasNext,
    );
  }

  /// GET v1/salesman/orders (Approved Orders – List API)
  /// Falls back to `v1/salesman/invoices` / `v1/salesman/dispatch-history`
  /// (or an empty page) when `v1/salesman/orders` returns a server/route error.
  static Future<SalesmanOrdersPage> getApprovedOrders({
    int page = 1,
    int limit = 20,
    String search = '',
    String startDate = '',
    String endDate = '',
    int? retailerId,
    Future<Map<String, dynamic>> Function()? fetchOrders,
    Future<InvoicesPage> Function()? fetchInvoices,
    Future<DispatchPage> Function()? fetchDispatch,
  }) async {
    try {
      final res = fetchOrders != null
          ? await fetchOrders()
          : await _api.get(
              ordersRoute,
              query: {
                'page': page,
                'limit': limit,
                if (retailerId != null && retailerId > 0)
                  'retailer_id': retailerId,
                if (search.trim().isNotEmpty) 'search': search.trim(),
                if (startDate.trim().isNotEmpty) 'start_date': startDate.trim(),
                if (endDate.trim().isNotEmpty) 'end_date': endDate.trim(),
              },
            );
      if (res['data'] != null ||
          res.containsKey('orders') ||
          res.containsKey('approved_orders') ||
          res.containsKey('booked_orders')) {
        return SalesmanOrdersPage.fromResponse(res);
      }
      throw ApiException('Unexpected server response.');
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;

      try {
        final invRaw = fetchInvoices != null
            ? await fetchInvoices()
            : InvoicesPage.fromJson(_dataMap(await _api.get(
                invoicesRoute,
                query: {
                  'page': page,
                  'limit': limit,
                  if (search.trim().isNotEmpty) 'search': search.trim(),
                },
              )));
        return _ordersFromInvoices(invRaw);
      } on ApiException catch (invErr) {
        if (!isFallbackServerError(invErr)) rethrow;
      }

      try {
        final dpRaw = fetchDispatch != null
            ? await fetchDispatch()
            : DispatchPage.fromJson(_dataMap(await _api.get(
                dispatchHistoryRoute,
                query: {
                  'tab': 'orders',
                  'page': page,
                  'limit': limit,
                  if (search.trim().isNotEmpty) 'search': search.trim(),
                },
              )));
        return _ordersFromDispatch(dpRaw);
      } on ApiException catch (dpErr) {
        if (!isFallbackServerError(dpErr)) rethrow;
      }

      return const SalesmanOrdersPage();
    }
  }

  /// `GET v1/salesman/orders/detail?order_id=<id>`
  /// Loads full details (items, addresses, payment, dispatch, invoice) for one order.
  static Future<SalesmanApprovedOrder?> getOrderDetail(int orderId) async {
    if (orderId <= 0) return null;
    final res = await _api.get(orderDetailRoute, query: {'order_id': orderId});
    final rawData = res['data'];
    final map = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : Map<String, dynamic>.from(res);

    final nestedOrder = map['order'];
    if (nestedOrder is Map) {
      final merged = <String, dynamic>{
        ...map,
        ...Map<String, dynamic>.from(nestedOrder),
      };
      return SalesmanApprovedOrder.fromJson(merged);
    }

    final nestedDetails = map['order_details'];
    if (nestedDetails is Map) {
      final detailsMap = Map<String, dynamic>.from(nestedDetails);
      final merged = <String, dynamic>{
        ...map,
        ...detailsMap,
        if (detailsMap['order'] is Map)
          ...Map<String, dynamic>.from(detailsMap['order'] as Map),
      };
      return SalesmanApprovedOrder.fromJson(merged);
    }

    if (map.containsKey('order_id') ||
        map.containsKey('id') ||
        map.containsKey('order_number') ||
        map.containsKey('invoice_number')) {
      return SalesmanApprovedOrder.fromJson(map);
    }

    final parsed = SalesmanOrdersPage.fromResponse(res);
    for (final o in parsed.orders) {
      if (o.orderId == orderId) return o;
    }
    return parsed.orders.isNotEmpty ? parsed.orders.first : null;
  }

  static SalesmanCollectionsPage _collectionsFromInvoices(InvoicesPage invPage) {
    final items = invPage.invoices.map((inv) {
      final paid = inv.paymentStatus.toLowerCase() == 'paid';
      return SalesmanCollectionItem(
        orderId: inv.id,
        invoiceId: inv.id,
        invoiceNumber: inv.invoiceNumber,
        retailerId: inv.retailerId,
        shopName: inv.customerName,
        retailerName: inv.customerName,
        totalAmount: inv.subtotal,
        paidAmount: paid ? inv.subtotal : 0,
        dueAmount: paid ? 0 : inv.subtotal,
        invoiceDate: inv.createdAt,
        paymentStatus:
            inv.paymentStatus.isNotEmpty ? inv.paymentStatus : 'Pending',
        paymentMethod: inv.paymentMethod,
        invoicePdfUrl: inv.pdfUrl,
      );
    }).toList();
    return SalesmanCollectionsPage(
      summary: SalesmanCollectionsSummary.fromJson(const {}, items: items),
      items: items,
      page: invPage.page,
      limit: items.isNotEmpty ? items.length : 20,
      total: invPage.totalItems > 0 ? invPage.totalItems : items.length,
      totalPages: invPage.totalPages,
      hasMore: invPage.page < invPage.totalPages,
    );
  }

  /// GET v1/salesman/collections
  /// Loads salesman collections / pending dues list with fallback to invoices/orders
  /// or an empty page when server routes return 404/500/501.
  static Future<SalesmanCollectionsPage> getCollections({
    int page = 1,
    int limit = 20,
    String search = '',
    String status = '',
    String startDate = '',
    String endDate = '',
    int? retailerId,
    Future<Map<String, dynamic>> Function()? fetchCollections,
    Future<InvoicesPage> Function()? fetchInvoices,
    Future<SalesmanOrdersPage> Function()? fetchOrders,
  }) async {
    try {
      final res = fetchCollections != null
          ? await fetchCollections()
          : await _api.get(
              collectionsRoute,
              query: {
                'page': page,
                'limit': limit,
                if (retailerId != null && retailerId > 0)
                  'retailer_id': retailerId,
                if (search.trim().isNotEmpty) 'search': search.trim(),
                if (status.trim().isNotEmpty &&
                    status.trim().toLowerCase() != 'all')
                  'status': status.trim(),
                if (startDate.trim().isNotEmpty) 'start_date': startDate.trim(),
                if (endDate.trim().isNotEmpty) 'end_date': endDate.trim(),
              },
            );
      if (res['data'] != null ||
          res.containsKey('collections') ||
          res.containsKey('pending_payments') ||
          res.containsKey('invoices') ||
          res.containsKey('orders')) {
        return SalesmanCollectionsPage.fromResponse(res);
      }
      throw ApiException('Unexpected server response.');
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;

      try {
        final invRaw = fetchInvoices != null
            ? await fetchInvoices()
            : InvoicesPage.fromJson(_dataMap(await _api.get(
                invoicesRoute,
                query: {
                  'page': page,
                  'limit': limit,
                  if (search.trim().isNotEmpty) 'search': search.trim(),
                  if (status.trim().isNotEmpty &&
                      status.trim().toLowerCase() != 'all')
                    'status': status.trim(),
                },
              )));
        return _collectionsFromInvoices(invRaw);
      } on ApiException catch (invErr) {
        if (!isFallbackServerError(invErr)) rethrow;
      }

      if (fetchOrders != null) {
        try {
          final ordPage = await fetchOrders();
          final items = ordPage.orders
              .map(SalesmanCollectionItem.fromApprovedOrder)
              .toList();
          return SalesmanCollectionsPage(
            summary: SalesmanCollectionsSummary.fromJson(const {}, items: items),
            items: items,
            page: ordPage.page,
            limit: ordPage.limit,
            total: items.length,
            totalPages: 1,
            hasMore: false,
          );
        } on ApiException catch (ordErr) {
          if (!isFallbackServerError(ordErr)) rethrow;
        }
      }

      return const SalesmanCollectionsPage();
    }
  }

  /// `GET v1/salesman/collections/detail?order_id=<id>`
  /// Loads collection & payment details for one order (with graceful fallback to
  /// `v1/salesman/orders/detail` if the collection detail route returns 404).
  static Future<SalesmanCollectionItem?> getCollectionDetail({
    required int orderId,
    int invoiceId = 0,
  }) async {
    if (orderId <= 0 && invoiceId <= 0) return null;
    try {
      final res = await _api.get(
        collectionDetailRoute,
        query: {
          if (orderId > 0) 'order_id': orderId,
          if (orderId <= 0 && invoiceId > 0) 'invoice_id': invoiceId,
        },
      );
      final rawData = res['data'];
      if (rawData is List && rawData.isNotEmpty && rawData.first is Map) {
        return SalesmanCollectionItem.fromJson(
          Map<String, dynamic>.from(rawData.first as Map),
        );
      }
      final map = rawData is Map
          ? Map<String, dynamic>.from(rawData)
          : Map<String, dynamic>.from(res);

      if (map.containsKey('collection') ||
          map.containsKey('detail') ||
          map.containsKey('order') ||
          map.containsKey('order_details') ||
          map.containsKey('order_id') ||
          map.containsKey('invoice_id') ||
          map.containsKey('id') ||
          map.containsKey('invoice_number') ||
          map.containsKey('order_number')) {
        return SalesmanCollectionItem.fromJson(map);
      }

      final parsed = SalesmanCollectionsPage.fromResponse(res);
      for (final item in parsed.items) {
        if ((orderId > 0 && item.orderId == orderId) ||
            (invoiceId > 0 && item.invoiceId == invoiceId)) {
          return item;
        }
      }
      return parsed.items.isNotEmpty ? parsed.items.first : null;
    } on ApiException catch (e) {
      if (isFallbackServerError(e) && orderId > 0) {
        try {
          final fallback = await getOrderDetail(orderId);
          return fallback != null
              ? SalesmanCollectionItem.fromApprovedOrder(fallback)
              : null;
        } on ApiException catch (fallbackErr) {
          if (isFallbackServerError(fallbackErr)) return null;
          rethrow;
        }
      }
      rethrow;
    }
  }

  /// GET v1/salesman/dispatch-history. [tab]: orders | schemes.
  static Future<DispatchPage> getDispatchHistory({
    String tab = 'orders',
    String search = '',
    int page = 1,
    int limit = 15,
  }) async {
    final query = <String, dynamic>{'tab': tab, 'page': page, 'limit': limit};
    if (search.trim().isNotEmpty) query['search'] = search.trim();
    try {
      final res = await _api.get(dispatchHistoryRoute, query: query);
      return DispatchPage.fromJson(_dataMap(res));
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
      return DispatchPage(tab: tab);
    }
  }

  /// GET v1/salesman/invoices. [status]: all | paid | pending | ...
  /// [date]: all | today | week | month.
  static Future<InvoicesPage> getInvoices({
    String search = '',
    String status = 'all',
    String date = 'all',
    int? retailerId,
    int page = 1,
    int limit = 15,
  }) async {
    final query = <String, dynamic>{'page': page, 'limit': limit};
    if (retailerId != null && retailerId > 0) query['retailer_id'] = retailerId;
    if (search.trim().isNotEmpty) query['search'] = search.trim();
    if (status.isNotEmpty && status != 'all') query['status'] = status;
    if (date.isNotEmpty && date != 'all') query['date'] = date;
    try {
      final res = await _api.get(invoicesRoute, query: query);
      return InvoicesPage.fromJson(_dataMap(res));
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
      return const InvoicesPage();
    }
  }

  /// GET v1/salesman/support-tickets (salesman ticket history, newest first).
  static Future<SupportTicketsResult> getSupportTickets() async {
    try {
      final res = await _api.get(supportTicketsRoute);
      return SupportTicketsResult.fromJson(_dataMap(res));
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
      return const SupportTicketsResult();
    }
  }

  /// POST v1/salesman/support-tickets action=submit_ticket.
  static Future<SupportSubmitResult> submitSupportTicket({
    required String ticketType,
    required String subject,
    required String description,
    String orderId = '',
    String? attachmentBase64,
  }) async {
    final body = <String, dynamic>{
      'action': 'submit_ticket',
      'ticket_type': ticketType,
      'subject': subject,
      'description': description,
    };
    if (orderId.isNotEmpty) body['order_id'] = orderId;
    if (attachmentBase64 != null && attachmentBase64.isNotEmpty) {
      body['attachment_base64'] = attachmentBase64;
    }
    final res = await _api.post(supportTicketsRoute, body: body);
    return SupportSubmitResult.fromJson(_dataMap(res));
  }

  /// POST v1/salesman/support-tickets action=rate_ticket.
  /// [rating]: satisfied | unsatisfied.
  static Future<void> rateSupportTicket({
    required int ticketId,
    required String rating,
  }) async {
    await _api.post(supportTicketsRoute, body: {
      'action': 'rate_ticket',
      'ticket_id': ticketId,
      'rating': rating,
    });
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
            (continueOnServerError && isFallbackServerError(e))) {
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

  /// GET v1/team-leader/assign-tasks (fallbacks: task-history, salesman/tasks).
  static Future<List<DsrAssignedTask>> getAssignedTasks({
    int? salesmanId,
    int page = 1,
    int limit = 50,
  }) async {
    try {
      final res = await _getFirst(
        const [
          assignTasksRoute,
          taskHistoryRoute,
          'v1/sales-team-leader/tasks',
          'v1/salesman/tasks',
        ],
        query: {
          'page': page,
          'limit': limit,
          if (salesmanId != null && salesmanId > 0) 'salesman_id': salesmanId,
        },
        continueOnServerError: true,
      );
      final rawData = res['data'];
      final map = _dataMap(res);
      final rawList = rawData is List
          ? rawData
          : (map['tasks'] ??
              map['task_history'] ??
              map['history'] ??
              map['items'] ??
              map['list'] ??
              map['rows'] ??
              map['records'] ??
              const []);
      if (rawList is! List) return const [];
      return rawList
          .whereType<Map>()
          .map((e) => DsrAssignedTask.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } on ApiException catch (e) {
      if (!isFallbackServerError(e)) rethrow;
      return const [];
    }
  }

  /// Assign a weekly beat route with multiple shops per day
  /// (`POST v1/team-leader/assign-tasks`).
  static Future<String> assignWeeklyRoute({
    int? salesmanId,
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

  /// POST v1/team-leader/assign-tasks.
  static Future<String> assignTask({
    int? salesmanId,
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
      if (salesmanId != null && salesmanId > 0) 'salesman_id': salesmanId,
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

  /// POST v1/team-leader/tasks/status (`pending | in_progress | completed`).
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
}
