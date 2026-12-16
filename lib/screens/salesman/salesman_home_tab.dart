import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../widgets/app_widgets.dart';
import '../coming_soon_screen.dart';
import '../dispatch_screen.dart';
import '../distributor/distributor_widgets.dart' show StatusPill, kAmber;
import '../invoices_screen.dart';
import '../schemes_screen.dart';
import '../support_tickets_screen.dart';
import 'salesman_assign_task_screen.dart';
import 'salesman_collections_screen.dart';
import 'salesman_models.dart';
import 'salesman_orders_screen.dart';
import 'salesman_place_order_screen.dart';
import 'salesman_portfolio_screen.dart';
import 'salesman_retailer_info_screen.dart';
import 'salesman_service.dart';

/// Salesman Home Tab powered by `GET v1/salesman/dashboard`:
///   1. Today's Tasks sliding strip (`daily_tasks`)
///   2. Quick Actions (`quick_actions` with default 5-tile fallback)
///   3. Today's Overview (`today_overview`)
///   4. Latest Booked Orders (`latest_booked_orders`)
///   5. Pending Payments (`pending_payments_preview`)
class SalesmanHomeTab extends StatefulWidget {
  final Session session;
  final VoidCallback onOpenDsr;
  final VoidCallback? onOpenSchemes;
  final ValueChanged<SalesmanDashboard>? onDashboardLoaded;
  final SalesmanDashboard? initialDashboard;

  const SalesmanHomeTab({
    super.key,
    required this.session,
    required this.onOpenDsr,
    this.onOpenSchemes,
    this.onDashboardLoaded,
    this.initialDashboard,
  });

  @override
  State<SalesmanHomeTab> createState() => SalesmanHomeTabState();
}

class SalesmanHomeTabState extends State<SalesmanHomeTab> {
  SalesmanDashboard? _dashboard;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _dashboard = widget.initialDashboard;
    if (widget.initialDashboard != null) {
      _loading = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onDashboardLoaded?.call(widget.initialDashboard!);
      });
    } else {
      _load();
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = _dashboard == null;
        _error = null;
      });
    }
    try {
      var d = await SalesmanService.getDashboard();
      try {
        final sid = widget.session.user.id > 0 ? widget.session.user.id : null;
        final assigned = await SalesmanService.getAssignedTasks(salesmanId: sid);
        if (assigned.isNotEmpty) {
          final seenIds = d.dailyTasks.map((t) => t.id).toSet();
          final merged = [
            ...d.dailyTasks,
            for (final t in assigned)
              if (t.id == 0 || !seenIds.contains(t.id)) t,
          ];
          d = SalesmanDashboard(
            assignedOutletsCount: d.assignedOutletsCount,
            todayOverview: d.todayOverview,
            dailyTasks: merged,
            dailyTasksTotal:
                d.dailyTasksTotal > merged.length ? d.dailyTasksTotal : merged.length,
            latestBookedOrders: d.latestBookedOrders,
            pendingPaymentsPreview: d.pendingPaymentsPreview,
            pendingPaymentsTotal: d.pendingPaymentsTotal,
            pendingPaymentsCount: d.pendingPaymentsCount,
            notifications: d.notifications,
            quickActions: d.quickActions,
          );
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _dashboard = d;
        _loading = false;
        _error = null;
      });
      widget.onDashboardLoaded?.call(d);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_dashboard == null) _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_dashboard == null) _error = 'Could not load dashboard.';
      });
    }
  }

  void refreshSilent() => _load(silent: true);

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  void _openApprovedOrders() =>
      _push(SalesmanOrdersScreen(session: widget.session));

  void _openCollections() =>
      _push(SalesmanCollectionsScreen(session: widget.session));

  Future<void> _openAssignTask() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => SalesmanAssignTaskScreen(session: widget.session),
      ),
    );
    if (created == true && mounted) {
      refreshSilent();
    }
  }

  Future<void> _openPlaceOrder() async {
    final placed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => SalesmanPlaceOrderScreen(session: widget.session),
      ),
    );
    if (placed == true && mounted) {
      refreshSilent();
    }
  }

  static String _today() {
    const m = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final n = DateTime.now();
    return '${n.day.toString().padLeft(2, '0')} ${m[n.month - 1]} ${n.year}';
  }

  static String _displayDate(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return _today();
    if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(s)) return formatDate(s);
    return s;
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    final d = _dashboard ?? const SalesmanDashboard();

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(pad, 12, pad, 24 + kBottomNavSpace),
        children: [
          if (_error != null && _dashboard == null) ...[
            _errorBanner(_error!),
            SizedBox(height: context.fit(12)),
          ],
          _todaysTasksHeader(d.dailyTasks, d.dailyTasksTotal),
          SizedBox(height: context.fit(10)),
          _TodayTasksStrip(
            tasks: d.dailyTasks,
            loading: _loading && _dashboard == null,
            onOpenDsr: widget.onOpenDsr,
          ),
          SizedBox(height: context.fit(18)),
          _quickActionsGrid(d.quickActions),
          SizedBox(height: context.fit(18)),
          _todayOverview(
            d.todayOverview,
            fallbackDuePay: d.pendingPaymentsTotal,
          ),
          SizedBox(height: context.fit(18)),
          _latestBookedOrders(d.latestBookedOrders),
          SizedBox(height: context.fit(18)),
          _pendingPaymentsPreview(
            d.pendingPaymentsPreview,
            d.pendingPaymentsTotal,
            d.pendingPaymentsCount,
          ),
        ],
      ),
    );
  }

  Widget _todaysTasksHeader(List<DsrAssignedTask> tasks, int total) {
    final count = total > 0 ? total : tasks.length;
    return Row(
      children: [
        const Expanded(child: _SectionTitle("Today's Tasks")),
        if (count > 0) ...[
          StatusPill(label: '$count', color: AppColors.blue),
          const SizedBox(width: 4),
        ],
        _HeaderLink(label: '+ Assign', onTap: _openAssignTask),
        const SizedBox(width: 4),
        _HeaderLink(label: 'Open DSR', onTap: widget.onOpenDsr),
      ],
    );
  }

  Widget _errorBanner(String message) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.dangerBg.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.dangerText.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            const Icon(Icons.cloud_off_rounded,
                size: 18, color: AppColors.dangerText),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: context.fit(12.5),
                  fontWeight: FontWeight.w600,
                  color: AppColors.dangerText,
                ),
              ),
            ),
            TextButton(
              onPressed: _load,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.dangerText,
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      );

  // ───────────── Quick Action Cards ─────────────

  List<_SalesmanAction> _defaultActions() => [
        _SalesmanAction(
          title: 'Place Orders',
          subtitle: 'Book Retailer Order',
          icon: Icons.add_shopping_cart_rounded,
          color: const Color(0xFF2F6BFF),
          onTap: _openPlaceOrder,
        ),
        _SalesmanAction(
          title: 'View Orders',
          subtitle: 'Track & Review',
          icon: Icons.receipt_long_outlined,
          color: const Color(0xFF06B6D4),
          onTap: _openApprovedOrders,
        ),
        _SalesmanAction(
          title: 'Portfolio',
          subtitle: 'Retailers & Outlets',
          icon: Icons.storefront_outlined,
          color: const Color(0xFF7C3AED),
          onTap: () => _push(SalesmanPortfolioScreen(session: widget.session)),
        ),
        _SalesmanAction(
          title: 'Collections',
          subtitle: 'Pending Dues & Pay',
          icon: Icons.credit_card_outlined,
          color: const Color(0xFFEF4444),
          onTap: _openCollections,
        ),
        _SalesmanAction(
          title: 'DSR & Visits',
          subtitle: 'Daily Visit Report',
          icon: Icons.assignment_turned_in_outlined,
          color: const Color(0xFFF59E0B),
          onTap: widget.onOpenDsr,
        ),
        _invoicesAction(),
        _SalesmanAction(
          title: 'Salesman Details',
          subtitle: 'Retailer Info',
          icon: Icons.badge_outlined,
          color: const Color(0xFF0D9488),
          onTap: () =>
              _push(SalesmanRetailerInfoScreen(session: widget.session)),
        ),
      ];

  _SalesmanAction _invoicesAction({
    String title = 'Invoices',
    String subtitle = 'View Invoices',
    int badgeCount = 0,
  }) =>
      _SalesmanAction(
        title: title,
        subtitle: subtitle,
        icon: Icons.description_outlined,
        color: const Color(0xFF2F6BFF),
        badgeCount: badgeCount,
        onTap: () => _push(
          const InvoicesScreen(
            fetchInvoices: SalesmanService.getInvoices,
          ),
        ),
      );

  static bool _isDailyTaskAction(SalesmanQuickAction a) {
    final k = a.key.toLowerCase().replaceAll('-', '_').trim();
    final t = a.title.toLowerCase().trim();
    return k == 'daily_tasks' ||
        k == 'daily_task' ||
        t == 'daily tasks' ||
        t == 'daily task';
  }

  static bool _isInvoiceKey(String key) {
    final k = key.toLowerCase().replaceAll('-', '_').trim();
    return k == 'invoices' || k == 'invoice';
  }

  static bool _isExcludedQuickAction(SalesmanQuickAction a) {
    final k = a.key.toLowerCase().replaceAll('-', '_').trim();
    final t = a.title.toLowerCase().trim();
    return k == 'voice_order' ||
        k == 'voice_orders' ||
        k == 'voice' ||
        k == 'notifications' ||
        k == 'notification' ||
        t == 'voice order' ||
        t == 'notifications';
  }

  _SalesmanAction _mapApiAction(SalesmanQuickAction a) {
    if (_isDailyTaskAction(a)) {
      return _invoicesAction(badgeCount: a.badgeCount);
    }
    final k = a.key.toLowerCase().replaceAll('-', '_').trim();
    return switch (k) {
      'place_order' || 'place_orders' || 'book_order' || 'new_order' =>
        _SalesmanAction(
          title: a.title,
          subtitle: a.subtitle.isNotEmpty ? a.subtitle : 'Book Retailer Order',
          icon: Icons.add_shopping_cart_rounded,
          color: const Color(0xFF2F6BFF),
          badgeCount: a.badgeCount,
          onTap: _openPlaceOrder,
        ),
      'view_orders' || 'orders' || 'booked_orders' || 'approved_orders' =>
        _SalesmanAction(
          title: a.title,
          subtitle: a.subtitle.isNotEmpty ? a.subtitle : 'Track & Review',
          icon: Icons.receipt_long_outlined,
          color: const Color(0xFF06B6D4),
          badgeCount: a.badgeCount,
          onTap: _openApprovedOrders,
        ),
      'portfolio' || 'retailers' || 'outlets' || 'assigned_outlets' =>
        _SalesmanAction(
          title: a.title,
          subtitle: a.subtitle.isNotEmpty ? a.subtitle : 'Retailers & Outlets',
          icon: Icons.storefront_outlined,
          color: const Color(0xFF7C3AED),
          badgeCount: a.badgeCount,
          onTap: () => _push(SalesmanPortfolioScreen(session: widget.session)),
        ),
      'collections' ||
      'payments' ||
      'pending_payments' ||
      'due_payments' =>
        _SalesmanAction(
          title: a.title,
          subtitle: a.subtitle.isNotEmpty ? a.subtitle : 'Pending Dues & Pay',
          icon: Icons.credit_card_outlined,
          color: const Color(0xFFEF4444),
          badgeCount: a.badgeCount,
          onTap: _openCollections,
        ),
      'dsr' ||
      'dsr_visits' ||
      'dsr_and_visits' ||
      'daily_visit' ||
      'visits' ||
      'retailer_form' ||
      'onboarding' =>
        _SalesmanAction(
          title: a.title,
          subtitle: a.subtitle.isNotEmpty ? a.subtitle : 'Daily Visit Report',
          icon: Icons.assignment_turned_in_outlined,
          color: const Color(0xFFF59E0B),
          badgeCount: a.badgeCount,
          onTap: widget.onOpenDsr,
        ),
      'schemes' || 'offers' => _SalesmanAction(
          title: a.title,
          subtitle: a.subtitle.isNotEmpty ? a.subtitle : 'Active Schemes',
          icon: Icons.local_offer_outlined,
          color: const Color(0xFF10B981),
          badgeCount: a.badgeCount,
          onTap: widget.onOpenSchemes ??
              () => _push(const SchemesScreen(embedded: false)),
        ),
      'dispatch' || 'dispatch_history' => _SalesmanAction(
          title: a.title,
          subtitle: a.subtitle.isNotEmpty ? a.subtitle : 'Dispatched Orders',
          icon: Icons.local_shipping_outlined,
          color: const Color(0xFF0D9488),
          badgeCount: a.badgeCount,
          onTap: () => _push(
            const DispatchScreen(
              fetchDispatch: SalesmanService.getDispatchHistory,
              allowMarkReceived: false,
            ),
          ),
        ),
      'invoices' || 'invoice' => _invoicesAction(
          title: a.title.isNotEmpty ? a.title : 'Invoices',
          subtitle: a.subtitle.isNotEmpty ? a.subtitle : 'View Invoices',
          badgeCount: a.badgeCount,
        ),
      'retailer_info' ||
      'salesman_details' ||
      'salesman_info' ||
      'retailer_details' =>
        _SalesmanAction(
          title: a.title.isNotEmpty ? a.title : 'Salesman Details',
          subtitle: a.subtitle.isNotEmpty ? a.subtitle : 'Retailer Info',
          icon: Icons.badge_outlined,
          color: const Color(0xFF0D9488),
          badgeCount: a.badgeCount,
          onTap: () =>
              _push(SalesmanRetailerInfoScreen(session: widget.session)),
        ),
      'support' || 'support_tickets' || 'tickets' => _SalesmanAction(
          title: a.title,
          subtitle: a.subtitle.isNotEmpty ? a.subtitle : 'Help & Tickets',
          icon: Icons.headset_mic_outlined,
          color: const Color(0xFF4F46E5),
          badgeCount: a.badgeCount,
          onTap: () => _push(
            const SupportTicketsScreen(
              fetchTickets: SalesmanService.getSupportTickets,
              submitTicket: SalesmanService.submitSupportTicket,
              rateTicket: SalesmanService.rateSupportTicket,
            ),
          ),
        ),
      _ => _SalesmanAction(
          title: a.title,
          subtitle: a.subtitle,
          icon: Icons.apps_rounded,
          color: AppColors.blue,
          badgeCount: a.badgeCount,
          onTap: () => _push(ComingSoonScreen(title: a.title)),
        ),
    };
  }

  Widget _quickActionsGrid(List<SalesmanQuickAction> apiActions) {
    final hasExplicitInvoice = apiActions.any((a) => _isInvoiceKey(a.key));
    final filtered = apiActions
        .where(
          (a) =>
              !_isExcludedQuickAction(a) &&
              !(hasExplicitInvoice && _isDailyTaskAction(a)),
        )
        .toList();
    final actions = filtered.isNotEmpty
        ? filtered.map(_mapApiAction).toList()
        : _defaultActions();

    return ResponsiveGrid(
      minTile: 150,
      minColumns: 2,
      maxColumns: 2,
      children: [
        for (final a in actions)
          _Card(
            onTap: a.onTap,
            padding: EdgeInsets.symmetric(
              horizontal: 8,
              vertical: context.fit(18),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: Column(
                    children: [
                      Container(
                        padding: EdgeInsets.all(context.fit(11)),
                        decoration: BoxDecoration(
                          color: a.color.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(a.icon,
                            color: a.color, size: context.fit(26)),
                      ),
                      SizedBox(height: context.fit(12)),
                      Text(
                        a.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: context.fit(17),
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                      if (a.subtitle.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          a.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: context.fit(13),
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (a.badgeCount > 0)
                  Positioned(
                    top: -6,
                    right: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: a.color,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        a.badgeCount > 99 ? '99+' : '${a.badgeCount}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  // ───────────── Today's Overview ─────────────

  Widget _todayOverview(
    SalesmanTodayOverview overview, {
    double fallbackDuePay = 0,
  }) {
    final duePay =
        overview.duePayAmount > 0 ? overview.duePayAmount : fallbackDuePay;
    Widget stat(String value, String label, Color color) => Expanded(
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: context.fit(24),
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: context.fit(13),
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        );

    final divider = SizedBox(
      height: context.fit(48),
      child: const VerticalDivider(width: 1, color: AppColors.border),
    );

    return _Card(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.monitor_heart_outlined,
                  size: context.fit(22), color: AppColors.blue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "Today's Overview",
                  style: TextStyle(
                    fontSize: context.fit(17),
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.calendar_today_outlined,
                        size: 12, color: AppColors.muted),
                    const SizedBox(width: 5),
                    Text(
                      _displayDate(overview.date),
                      style: TextStyle(
                        fontSize: context.fit(12),
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: AppColors.border),
          ),
          Row(
            children: [
              stat('${overview.ordersCount}', 'ORDERS', AppColors.blue),
              divider,
              stat(
                formatInr(overview.salesAmount, decimals: false),
                'SALES',
                AppColors.green,
              ),
              divider,
              stat(
                formatInr(duePay, decimals: false),
                'DUE PAY',
                const Color(0xFFFF5A5F),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ───────────── Latest Booked Orders ─────────────

  Widget _latestBookedOrders(List<SalesmanBookedOrder> orders) {
    final preview = orders.take(5).toList();
    return _Card(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.assignment_outlined,
                  size: context.fit(20), color: AppColors.blue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Latest Booked Orders',
                  style: TextStyle(
                    fontSize: context.fit(17),
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
              _HeaderLink(
                label: 'View All',
                onTap: _openApprovedOrders,
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: AppColors.border),
          ),
          if (preview.isEmpty)
            _emptyRow(Icons.receipt_long_outlined, 'No booked orders yet.')
          else
            for (var i = 0; i < preview.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: AppColors.border),
              _bookedOrderRow(preview[i]),
            ],
        ],
      ),
    );
  }

  Widget _bookedOrderRow(SalesmanBookedOrder o) {
    final badge = o.status ?? o.paymentStatus;
    final badgeColor = switch ((badge ?? '').toLowerCase()) {
      'approved' || 'paid' || 'delivered' || 'completed' =>
        AppColors.successText,
      'rejected' || 'cancelled' => AppColors.dangerText,
      _ => kAmber,
    };
    final subParts = [
      o.orderNumber,
      if (o.city != null) o.city!,
      if (o.createdAt != null) _displayDate(o.createdAt),
    ];

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => _push(
        SalesmanOrderDetailScreen(
          order: SalesmanApprovedOrder.fromBookedOrder(o),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    o.retailerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.fit(15.5),
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.fit(13),
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatInr(o.total, decimals: false),
                  style: TextStyle(
                    fontSize: context.fit(15.5),
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                if (badge != null && badge.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  StatusPill(label: badge, color: badgeColor),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ───────────── Pending Payments Preview ─────────────

  Widget _pendingPaymentsPreview(
    List<SalesmanPendingPayment> items,
    double totalDue,
    int count,
  ) {
    final preview = items.take(5).toList();
    return _Card(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.account_balance_wallet_outlined,
                  size: context.fit(20), color: const Color(0xFFFF5A5F)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Pending Payments',
                  style: TextStyle(
                    fontSize: context.fit(17),
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
              if (totalDue > 0 || count > 0) ...[
                StatusPill(
                  label: totalDue > 0
                      ? formatInr(totalDue, decimals: false)
                      : '$count due',
                  color: AppColors.dangerText,
                ),
                const SizedBox(width: 4),
              ],
              _HeaderLink(
                label: 'View All',
                onTap: _openCollections,
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: AppColors.border),
          ),
          if (preview.isEmpty)
            _emptyRow(Icons.payments_outlined, 'No pending payments.')
          else
            for (var i = 0; i < preview.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: AppColors.border),
              _pendingPaymentRow(preview[i]),
            ],
        ],
      ),
    );
  }

  Widget _pendingPaymentRow(SalesmanPendingPayment p) {
    final color = p.isOverdue ? AppColors.dangerText : kAmber;
    final subParts = [
      p.invoiceNumber,
      if (p.dueDate != null) 'Due ${_displayDate(p.dueDate)}',
      if (p.city != null) p.city!,
    ];

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        if ((p.orderId ?? 0) > 0 || p.invoiceId > 0) {
          _push(
            SalesmanCollectionDetailScreen(
              item: SalesmanCollectionItem.fromPendingPayment(p),
            ),
          );
        } else {
          _openCollections();
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.retailerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.fit(15.5),
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.fit(13),
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatInr(p.dueAmount, decimals: false),
                  style: TextStyle(
                    fontSize: context.fit(15.5),
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(height: 4),
                StatusPill(label: p.statusLabel, color: color),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyRow(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: AppColors.muted),
            const SizedBox(width: 8),
            Text(
              text,
              style: TextStyle(
                fontSize: context.fit(14),
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      );
}

class _HeaderLink extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _HeaderLink({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: AppColors.blue,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: context.fit(14),
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}

class _SalesmanAction {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final int badgeCount;
  final VoidCallback onTap;

  const _SalesmanAction({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    this.badgeCount = 0,
    required this.onTap,
  });
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(
          fontSize: context.fit(20),
          fontWeight: FontWeight.w700,
          color: AppColors.text,
        ),
      );
}

class _Card extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  const _Card({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(16));
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Sliding "Today's Tasks" strip modeled after the Active Schemes carousel.
class _TodayTasksStrip extends StatefulWidget {
  final List<DsrAssignedTask> tasks;
  final bool loading;
  final VoidCallback onOpenDsr;

  const _TodayTasksStrip({
    required this.tasks,
    required this.loading,
    required this.onOpenDsr,
  });

  @override
  State<_TodayTasksStrip> createState() => _TodayTasksStripState();
}

class _TodayTasksStripState extends State<_TodayTasksStrip> {
  final PageController _controller = PageController();
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant _TodayTasksStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tasks.length != widget.tasks.length) {
      _page = 0;
      if (_controller.hasClients) {
        _controller.jumpToPage(0);
      }
      _syncTimer();
    }
  }

  void _syncTimer() {
    _timer?.cancel();
    _timer = null;
    if (widget.tasks.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: 3), (_) {
        if (!mounted || !_controller.hasClients) return;
        _page = (_page + 1) % widget.tasks.length;
        _controller.animateToPage(
          _page,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeInOut,
        );
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tasks.isEmpty) {
      return _TodayTaskStripTile(
        title: widget.loading ? "Loading today's tasks..." : 'No tasks for today',
        subtitle: widget.loading
            ? 'Fetching your daily visit schedule'
            : 'Tap to open Daily Sales & Visit Route',
        icon: Icons.task_alt_rounded,
        iconBg: AppColors.successBg,
        iconFg: AppColors.successText,
        onTap: widget.onOpenDsr,
      );
    }

    return Column(
      children: [
        SizedBox(
          height: context.fitText(110),
          child: PageView.builder(
            controller: _controller,
            itemCount: widget.tasks.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, i) {
              final t = widget.tasks[i];
              final isDone = t.status.toLowerCase() == 'completed';
              final isHigh = t.priority.toLowerCase() == 'high';
              final sub = t.shopName.isNotEmpty
                  ? t.shopName
                  : (t.address.isNotEmpty
                      ? t.address
                      : (t.notes.isNotEmpty
                          ? t.notes
                          : 'Tap to view task details'));
              final statusLabel = t.status
                  .split('_')
                  .map((w) =>
                      w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
                  .join(' ');
              final metaParts = [
                statusLabel,
                if (t.priority.isNotEmpty)
                  '${t.priority[0].toUpperCase()}${t.priority.substring(1)} priority',
              ];

              return _TodayTaskStripTile(
                title: t.title,
                subtitle: sub,
                metaText: metaParts.join(' · '),
                metaColor: isDone
                    ? AppColors.successText
                    : (isHigh ? AppColors.dangerText : kAmber),
                icon: isDone
                    ? Icons.check_circle_outline_rounded
                    : Icons.assignment_turned_in_outlined,
                iconBg: isDone
                    ? AppColors.successBg
                    : (isHigh
                        ? AppColors.dangerBg.withValues(alpha: 0.6)
                        : AppColors.successBg),
                iconFg: isDone
                    ? AppColors.successText
                    : (isHigh ? AppColors.dangerText : AppColors.successText),
                onTap: widget.onOpenDsr,
              );
            },
          ),
        ),
        if (widget.tasks.length > 1) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              widget.tasks.length,
              (i) => AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == _page ? AppColors.blue : AppColors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TodayTaskStripTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? metaText;
  final Color? metaColor;
  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final VoidCallback onTap;

  const _TodayTaskStripTile({
    required this.title,
    required this.subtitle,
    this.metaText,
    this.metaColor,
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconFg, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: context.fit(16),
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: context.fit(14),
                        color: AppColors.muted,
                      ),
                    ),
                    if (metaText != null && metaText!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        metaText!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: context.fit(13),
                          fontWeight: FontWeight.w600,
                          color: metaColor ?? AppColors.successText,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
