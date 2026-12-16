import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/models.dart' hide DashboardOrder, DashboardPendingPayment;
import '../../widgets/app_widgets.dart';
import 'core/distributor_dashboard_models.dart';
import 'service/distributor_cart_service.dart';
import 'service/distributor_catalog_service.dart';
import 'service/distributor_service.dart';
import 'distributor_broadcast_screen.dart';
import 'distributor_catalog_screen.dart';
import 'distributor_orders_screen.dart';
import 'distributor_widgets.dart';
import 'manage/distributor_pending_payments_screen.dart';
import 'manage/payments_screen.dart';
import 'order_detail_screen.dart';
import 'salesman_tracking_screen.dart';

/// Distributor Home. Data from GET v1/distributor/dashboard.
class DistributorHomeTab extends StatefulWidget {
  final Session session;

  /// Switch shell to Dispatch tab with filter: all | approved | dispatched.
  final void Function(String tab)? onOpenDispatch;

  /// Switch shell tab by index (used by screens pushed from Home, e.g. Catalog).
  final ValueChanged<int>? onSelectTab;
  const DistributorHomeTab(
      {super.key,
      required this.session,
      this.onOpenDispatch,
      this.onSelectTab});

  @override
  State<DistributorHomeTab> createState() => _DistributorHomeTabState();
}

class _DistributorHomeTabState extends State<DistributorHomeTab> {
  DistributorDashboard? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    DistributorCatalogService.prefetchOrderCatalog();
    DistributorCartService.instance.refresh().catchError((_) {});
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final d = await DistributorService.getDashboard();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load dashboard.';
        _loading = false;
      });
    }
  }

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  /// One entry point for the Orders quick action and "Latest Approved Orders"
  /// View all: the Orders screen (not the Dispatch tab).
  void _openApprovedOrders() =>
      _push(DistributorOrdersScreen(onSelectTab: widget.onSelectTab));

  Future<void> _openPendingPayments() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const DistributorPendingPaymentsScreen(),
      ),
    );
    if (mounted) _load(silent: true);
  }

  void _onAction(DashboardAction a) {
    switch (a.key) {
      case 'catalog':
        // kCatalogEnabled (distributor_catalog_screen.dart) = false -> coming soon.
        if (kCatalogEnabled) {
          _push(DistributorCatalogScreen(onSelectTab: widget.onSelectTab));
        } else {
          _comingSoon(a.title);
        }
        break;
      case 'place_order':
        _push(DistributorCatalogScreen(
            orderMode: true, onSelectTab: widget.onSelectTab));
        break;
      case 'orders':
      case 'approved_orders':
        _openApprovedOrders();
        break;
      case 'live_track':
        _push(const SalesmanTrackingScreen());
        break;
      case 'payments':
        _push(const PaymentsScreen());
        break;
      case 'whatsapp':
      case 'broadcast':
        _push(const DistributorBroadcastScreen());
        break;
      default:
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('${a.title} is coming soon.')));
    }
  }

  void _comingSoon(String what) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$what is coming soon.')));

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_data == null) {
      return ErrorView(
          message: _error ?? 'Could not load dashboard.', onRetry: _load);
    }
    final d = _data!;
    final pad = context.pagePad;

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(pad, 12, pad, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          _SectionTitle('Quick Actions'),
          SizedBox(height: context.fit(12)),
          _quickActions(d.quickActions),
          SizedBox(height: context.fit(18)),
          _todayOverview(d.summary),
          SizedBox(height: context.fit(24)),
          _SectionHeader(
            'Latest Approved Orders',
            onViewAll: _openApprovedOrders,
          ),
          SizedBox(height: context.fit(12)),
          if (d.latestOrders.isEmpty)
            const _EmptyCard('No approved orders yet.')
          else
            _groupCard([for (final o in d.latestOrders) _orderRow(o)]),
          SizedBox(height: context.fit(24)),
          _SectionHeader(
            'Pending Payments',
            onViewAll: _openPendingPayments,
          ),
          SizedBox(height: context.fit(12)),
          if (d.pendingPayments.isEmpty)
            const _EmptyCard('No pending payments.')
          else
            _groupCard([for (final p in d.pendingPayments) _paymentRow(p)]),
        ],
      ),
    );
  }

  // ───────────── quick actions ─────────────

  static IconData _actionIcon(String key) => switch (key) {
        'catalog' => Icons.inventory_2_outlined,
        'orders' => Icons.receipt_long_outlined,
        'payments' => Icons.payments_outlined,
        'place_order' => Icons.shopping_cart_outlined,
        'whatsapp' || 'broadcast' => Icons.campaign_outlined,
        'live_track' => Icons.location_on_outlined,
        _ => Icons.apps_rounded,
      };

  static Color _actionColor(String key) => switch (key) {
        'catalog' => const Color(0xFF2F6BFF),
        'orders' => const Color(0xFF12B5E5),
        'payments' => const Color(0xFFFF9A3D),
        'place_order' => const Color(0xFF7C4DFF),
        'whatsapp' || 'broadcast' => const Color(0xFF0099FF),
        'live_track' => const Color(0xFFFF5A5F),
        _ => AppColors.blue,
      };

  static String? _actionAsset(String key) => switch (key) {
        'whatsapp' || 'broadcast' => 'assets/icons/broadcast.png',
        _ => null,
      };

  static String _actionTitle(DashboardAction a) =>
      a.key == 'whatsapp' ? 'Broadcast' : a.title;

  Widget _quickActions(List<DashboardAction> actions) {
    if (actions.isEmpty) return const SizedBox.shrink();
    return ResponsiveGrid(
      minTile: 150,
      minColumns: 2, // always pairs on phones
      maxColumns: 4,
      children: [
        for (final a in actions)
          _Card(
            onTap: () => _onAction(a),
            padding: EdgeInsets.symmetric(
                horizontal: 8, vertical: context.fit(18)),
            child: Column(children: [
              _IconBox(
                _actionIcon(a.key),
                _actionColor(a.key),
                asset: _actionAsset(a.key),
              ),
              SizedBox(height: context.fit(12)),
              Text(_actionTitle(a),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: context.fit(17),
                      fontWeight: FontWeight.w700,
                      color: AppColors.text)),
              const SizedBox(height: 3),
              Text(a.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: context.fit(13), color: AppColors.muted)),
            ]),
          ),
      ],
    );
  }

  // ───────────── today's overview ─────────────

  static String _today() {
    const m = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final n = DateTime.now();
    return '${n.day.toString().padLeft(2, '0')} ${m[n.month - 1]} ${n.year}';
  }

  Widget _todayOverview(DashboardSummary s) {
    Widget stat(String value, String label, Color color) => Expanded(
          child: Column(children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  maxLines: 1,
                  style: TextStyle(
                      fontSize: context.fit(26),
                      fontWeight: FontWeight.w800,
                      color: color)),
            ),
            const SizedBox(height: 4),
            Text(label,
                style: TextStyle(
                    fontSize: context.fit(14),
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                    color: AppColors.muted)),
          ]),
        );
    final divider = SizedBox(
        height: context.fit(48),
        child: const VerticalDivider(width: 1, color: AppColors.border));

    return _Card(
      padding: EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(children: [
        Row(children: [
          Icon(Icons.monitor_heart_outlined,
              size: context.fit(22), color: AppColors.blue),
          const SizedBox(width: 8),
          Expanded(
            child: Text("Today's Overview",
                style: TextStyle(
                    fontSize: context.fit(17),
                    fontWeight: FontWeight.w700,
                    color: AppColors.text)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.calendar_today_outlined,
                  size: 12, color: AppColors.muted),
              const SizedBox(width: 5),
              Text(_today(),
                  style: TextStyle(
                      fontSize: context.fit(12), color: AppColors.muted)),
            ]),
          ),
        ]),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Divider(height: 1, color: AppColors.border),
        ),
        Row(children: [
          stat('${s.todayOrders}', 'ORDERS', AppColors.blue),
          divider,
          stat('${s.dispatchCount}', 'DISPATCH', AppColors.green),
          divider,
          stat(_inr(s.pendingPaymentsAmount), 'PENDING',
              AppColors.dangerText),
        ]),
      ]),
    );
  }

  // ───────────── lists ─────────────

  /// One bordered container; rows are split by thin dividers.
  Widget _groupCard(List<Widget> rows) => _Card(
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: AppColors.border),
              rows[i],
            ],
          ]),
        ),
      );

  Widget _orderRow(DashboardOrder o) => InkWell(
        onTap: () => _push(OrderDetailScreen(id: o.orderId, isPo: false)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(o.retailerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: context.fit(16),
                          fontWeight: FontWeight.w700,
                          color: AppColors.text)),
                  const SizedBox(height: 3),
                  Text(
                    [
                      o.orderNumber,
                      if (o.city != null) o.city!,
                      if (o.createdAt != null) _day(o.createdAt),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: context.fit(14), color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(_inr(o.total),
                  style: TextStyle(
                      fontSize: context.fit(16),
                      fontWeight: FontWeight.w700,
                      color: AppColors.text)),
              if (o.paymentStatus != null) ...[
                const SizedBox(height: 4),
                StatusPill(label: o.paymentStatus!, color: kAmber),
              ],
            ]),
          ]),
        ),
      );

  Widget _paymentRow(DashboardPendingPayment p) {
    final color = p.isOverdue ? AppColors.dangerText : kAmber;
    return InkWell(
      onTap: _openPendingPayments,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.retailerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: context.fit(16),
                          fontWeight: FontWeight.w700,
                          color: AppColors.text)),
                  const SizedBox(height: 3),
                  Text(
                    [
                      p.invoiceNumber,
                      if (p.dueDate != null) 'Due ${_day(p.dueDate)}',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: context.fit(14), color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(_inr(p.dueAmount),
                  style: TextStyle(
                      fontSize: context.fit(16), fontWeight: FontWeight.w700, color: color)),
              const SizedBox(height: 4),
              StatusPill(label: p.statusLabel, color: color),
            ]),
        ]),
      ),
    );
  }
}

// ───────────── helpers ─────────────

/// 1234567 -> ₹12,34,567 (Indian grouping).
String _inr(double v) {
  final neg = v < 0;
  var s = v.round().abs().toString();
  if (s.length > 3) {
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    s = '${parts.join(',')},$last3';
  }
  return '${neg ? '-' : ''}₹$s';
}

/// "2026-11-27 10:15:00" -> "2026-11-27".
String _day(String? s) {
  if (s == null) return '';
  return s.length >= 10 ? s.substring(0, 10) : s;
}

class _IconBox extends StatelessWidget {
  final IconData icon;
  final Color color;

  /// Optional PNG app icon. Fills the whole box (same size as other icons'
  /// box), no tint, no extra padding.
  final String? asset;
  const _IconBox(this.icon, this.color, {this.asset});

  @override
  Widget build(BuildContext context) {
    final box = context.fit(48); // 26 icon + 2 x 11 padding
    if (asset != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.asset(asset!, width: box, height: box, fit: BoxFit.cover),
      );
    }
    return Container(
      padding: EdgeInsets.all(context.fit(11)),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: context.fit(26)),
    );
  }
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

class _SectionHeader extends StatelessWidget {
  final String text;
  final VoidCallback onViewAll;
  const _SectionHeader(this.text, {required this.onViewAll});

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: _SectionTitle(text)),
        TextButton(
          onPressed: onViewAll,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.blue,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            minimumSize: const Size(0, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('View all',
                style: TextStyle(
                    fontSize: context.fit(14), fontWeight: FontWeight.w600)),
            const SizedBox(width: 2),
            Icon(Icons.chevron_right_rounded, size: context.fit(18)),
          ]),
        ),
      ]);
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Text(text,
      style: TextStyle(
          fontSize: context.fit(20),
          fontWeight: FontWeight.w700,
          color: AppColors.text));
}

class _EmptyCard extends StatelessWidget {
  final String text;
  const _EmptyCard(this.text);

  @override
  Widget build(BuildContext context) => _Card(
        child: SizedBox(
          width: double.infinity,
          child: Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: context.fit(15), color: AppColors.muted)),
        ),
      );
}