import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../widgets/app_widgets.dart';
import '../distributor/distributor_widgets.dart' show ErrorView;
import 'manufacturer_models.dart';
import 'manufacturer_screens.dart';
import 'manufacturer_service.dart';

/// Manufacturer Home Tab:
///   1. Quick Actions (at the very top)
///   2. Manufacturer Workspace Header Card
///   3. Business Overview (2x3 KPI grid)
///   4. Mapped Network (2x2 grid with View accounts)
///   5. Your Brands & Inventory (side-by-side brand cards)
///   6. Recent Distributor Orders
class ManufacturerHomeTab extends StatefulWidget {
  final Session session;
  final VoidCallback onOpenSchemes;
  final ValueChanged<ManufacturerDashboardData>? onDashboardLoaded;
  final ManufacturerDashboardData? initialDashboard;
  final Future<ManufacturerDashboardData> Function()? dashboardLoader;

  const ManufacturerHomeTab({
    super.key,
    required this.session,
    required this.onOpenSchemes,
    this.onDashboardLoaded,
    this.initialDashboard,
    this.dashboardLoader,
  });

  @override
  State<ManufacturerHomeTab> createState() => ManufacturerHomeTabState();
}

class ManufacturerHomeTabState extends State<ManufacturerHomeTab> {
  ManufacturerDashboardData? _data;
  bool _loading = true;
  String? _error;
  bool _showGreeting = true;
  Timer? _greetingTimer;

  @override
  void initState() {
    super.initState();
    _greetingTimer = Timer(const Duration(seconds: 7), () {
      if (mounted) setState(() => _showGreeting = false);
    });
    _data = widget.initialDashboard;
    if (widget.initialDashboard != null) {
      _loading = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onDashboardLoaded?.call(widget.initialDashboard!);
      });
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _greetingTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = _data == null;
        _error = null;
      });
    }
    try {
      final res = await (widget.dashboardLoader ??
          () => ManufacturerService.getDashboard(
                fallbackName: widget.session.user.displayName,
              ))();
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
        _error = null;
      });
      widget.onDashboardLoaded?.call(res);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_data == null) _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_data == null) _error = 'Could not load manufacturer workspace.';
      });
    }
  }

  void refreshSilent() => _load(silent: true);

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  static String _greetingPrefix() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  static String _formatCount(int n) {
    final s = n.toString();
    if (s.length <= 3) return s;
    final last3 = s.substring(s.length - 3);
    final rest = s.substring(0, s.length - 3);
    final buf = StringBuffer();
    for (var i = 0; i < rest.length; i++) {
      if (i > 0 && (rest.length - i).isEven) buf.write(',');
      buf.write(rest[i]);
    }
    return '$buf,$last3';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_data == null && _error != null) {
      return ErrorView(message: _error!, onRetry: _load);
    }

    final d = _data ??
        ManufacturerDashboardData(
          manufacturerName: widget.session.user.displayName,
        );
    final pad = context.pagePad;
    final workspaceName = d.manufacturerName.trim().isNotEmpty
        ? d.manufacturerName.trim()
        : widget.session.user.displayName;

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          pad,
          10,
          pad,
          24 + kBottomNavSpace + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            child: _showGreeting
                ? Column(
                    children: [
                      _workspaceHeaderCard(
                        workspaceName,
                        greeting: d.greeting.isNotEmpty
                            ? d.greeting
                            : _greetingPrefix(),
                      ),
                      const SizedBox(height: 16),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
          _quickActionsSection(d),
          const SizedBox(height: 16),
          _businessOverviewSection(d.businessOverview),
          const SizedBox(height: 16),
          _mappedNetworkSection(d.mappedNetwork, d.networkAccounts),
          const SizedBox(height: 16),
          _brandsInventorySection(d.brands),
          const SizedBox(height: 16),
          _recentOrdersCard(d.recentOrders),
        ],
      ),
    );
  }

  Widget _quickActionsSection(ManufacturerDashboardData d) {
    final actions = <_QuickActionItem>[
      _QuickActionItem(
        label: 'Distributor Orders',
        icon: Icons.description_outlined,
        color: AppColors.blue,
        bgColor: const Color(0xFFEFF6FF),
        onTap: () => _push(
          ManufacturerOrdersScreen(initialOrders: d.recentOrders),
        ),
      ),
      _QuickActionItem(
        label: 'Ready to Dispatch',
        icon: Icons.local_shipping_outlined,
        color: const Color(0xFFF97316),
        bgColor: const Color(0xFFFFF7ED),
        onTap: () => _push(const ManufacturerDispatchOrdersScreen()),
      ),
      _QuickActionItem(
        label: 'Inventory',
        icon: Icons.inventory_2_outlined,
        color: const Color(0xFF0D9488),
        bgColor: const Color(0xFFF0FDFA),
        onTap: () => _push(const ManufacturerInventoryScreen()),
      ),
      _QuickActionItem(
        label: 'Schemes',
        icon: Icons.card_giftcard_outlined,
        color: const Color(0xFF10B981),
        bgColor: const Color(0xFFECFDF5),
        onTap: widget.onOpenSchemes,
      ),
      _QuickActionItem(
        label: 'Returns',
        icon: Icons.assignment_return_outlined,
        color: const Color(0xFFEF4444),
        bgColor: const Color(0xFFFEF2F2),
        onTap: () => _push(
          const ManufacturerRecordsScreen(
            title: 'Returns',
            route: ManufacturerService.returnsRoute,
            emptyText: 'No manufacturer return requests found.',
          ),
        ),
      ),
      _QuickActionItem(
        label: 'Stock Transfers',
        icon: Icons.swap_horiz_rounded,
        color: const Color(0xFF7C3AED),
        bgColor: const Color(0xFFF5F3FF),
        onTap: () => _push(
          const ManufacturerRecordsScreen(
            title: 'Stock Transfers',
            route: ManufacturerService.stockTransfersRoute,
            emptyText: 'No stock transfers recorded.',
          ),
        ),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          icon: Icons.bolt_rounded,
          iconColor: const Color(0xFFF97316),
          title: 'Quick Actions',
          subtitle: 'Frequently used manufacturer tools',
        ),
        const SizedBox(height: 12),
        _twoColGrid(
          aspectRatio: 1.75,
          children: [
            for (final a in actions) _quickActionCard(a),
          ],
        ),
      ],
    );
  }

  Widget _quickActionCard(_QuickActionItem item) => Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: item.onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: item.bgColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(item.icon, size: 22, color: item.color),
                ),
                const SizedBox(height: 10),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _workspaceHeaderCard(String name, {required String greeting}) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.business_rounded, size: 14, color: AppColors.blue),
                  SizedBox(width: 6),
                  Text(
                    'MANUFACTURER WORKSPACE',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                      color: AppColors.blue,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '$greeting, $name',
              style: TextStyle(
                fontSize: context.fit(20),
                fontWeight: FontWeight.w800,
                height: 1.2,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Your inventory, distributor orders and dispatch position at a glance.',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.35,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F6FF),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFD6E6FF)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.hub_outlined,
                    size: 14,
                    color: AppColors.blue,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.blue,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _businessOverviewSection(ManufacturerBusinessOverview ov) {
    final cards = [
      _OverviewKpiCard(
        icon: Icons.receipt_long_outlined,
        iconColor: const Color(0xFF0D9488),
        iconBg: const Color(0xFFF0FDFA),
        title: 'Total Orders',
        value: _formatCount(ov.totalOrders),
        subtitle: '${formatInr(ov.totalOrderValue)} order value',
      ),
      _OverviewKpiCard(
        icon: Icons.shopping_cart_outlined,
        iconColor: AppColors.blue,
        iconBg: const Color(0xFFEFF6FF),
        title: "Today's Orders",
        value: _formatCount(ov.todaysOrders),
        subtitle: '${formatInr(ov.todaysOrderValue)} today',
      ),
      _OverviewKpiCard(
        icon: Icons.inventory_outlined,
        iconColor: const Color(0xFFF97316),
        iconBg: const Color(0xFFFFF7ED),
        title: 'Ready for Dispatch',
        value: _formatCount(ov.readyForDispatch),
        subtitle: 'Approved & paid orders',
      ),
      _OverviewKpiCard(
        icon: Icons.local_shipping_outlined,
        iconColor: const Color(0xFF10B981),
        iconBg: const Color(0xFFECFDF5),
        title: 'Dispatched Orders',
        value: _formatCount(ov.dispatchedOrders),
        subtitle: 'Status: Dispatched only',
      ),
      _OverviewKpiCard(
        icon: Icons.inventory_2_outlined,
        iconColor: const Color(0xFF7C3AED),
        iconBg: const Color(0xFFF5F3FF),
        title: 'Received Orders',
        value: _formatCount(ov.receivedOrders),
        subtitle: 'Status: Received only',
      ),
      _OverviewKpiCard(
        icon: Icons.warehouse_outlined,
        iconColor: const Color(0xFF0D9488),
        iconBg: const Color(0xFFF0FDFA),
        title: 'Manufacturer Stock',
        value: _formatCount(ov.manufacturerStockUnits),
        subtitle: '${formatInr(ov.manufacturerStockValue)} stock value',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          icon: Icons.show_chart_rounded,
          iconColor: AppColors.blue,
          title: 'Business Overview',
          subtitle: 'Orders, dispatch progress and manufacturer stock',
        ),
        const SizedBox(height: 12),
        _twoColGrid(
          aspectRatio: 1.32,
          children: [
            for (final c in cards) _kpiCard(c),
          ],
        ),
      ],
    );
  }

  Widget _kpiCard(_OverviewKpiCard item) => Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: item.iconBg,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(item.icon, size: 16, color: item.iconColor),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                item.value,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              item.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
          ],
        ),
      );

  Widget _mappedNetworkSection(
    ManufacturerMappedNetwork net,
    List<ManufacturerNetworkAccount> accounts,
  ) {
    final cards = [
      (
        title: 'Mapped Retailers',
        count: net.mappedRetailers,
        icon: Icons.storefront_outlined,
        color: const Color(0xFF7C3AED),
        bg: const Color(0xFFF5F3FF),
        role: 'Retailers',
      ),
      (
        title: 'Mapped Distributors',
        count: net.mappedDistributors,
        icon: Icons.domain_outlined,
        color: const Color(0xFF0D9488),
        bg: const Color(0xFFF0FDFA),
        role: 'Distributors',
      ),
      (
        title: 'Mapped Salesmen',
        count: net.mappedSalesmen,
        icon: Icons.person_outline_rounded,
        color: const Color(0xFFF97316),
        bg: const Color(0xFFFFF7ED),
        role: 'Salesmen',
      ),
      (
        title: 'Total Mapped Users',
        count: net.totalMappedUsers,
        icon: Icons.groups_outlined,
        color: AppColors.blue,
        bg: const Color(0xFFEFF6FF),
        role: 'All',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          icon: Icons.bar_chart_rounded,
          iconColor: AppColors.blue,
          title: 'Mapped Network',
          subtitle: 'Accounts connected to your manufacturer',
        ),
        const SizedBox(height: 12),
        _twoColGrid(
          aspectRatio: 1.18,
          children: [
            for (final c in cards)
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: c.bg,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Icon(c.icon, size: 16, color: c.color),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            c.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      _formatCount(c.count),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => _push(
                          ManufacturerNetworkAccountsScreen(
                            initialRole: c.role,
                            initialAccounts: accounts,
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'View accounts',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.blue,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  static Color? _parseHexColor(String hex) {
    final clean = hex.trim().replaceFirst('#', '');
    if (clean.length != 6) return null;
    final val = int.tryParse('FF$clean', radix: 16);
    return val != null ? Color(val) : null;
  }

  Widget _brandsInventorySection(List<ManufacturerBrandSummary> brands) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          icon: Icons.verified_user_outlined,
          iconColor: AppColors.blue,
          title: 'Your Brands & Inventory',
          subtitle: 'Only stock linked to this manufacturer',
        ),
        const SizedBox(height: 12),
        if (brands.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: const Text(
              'No brand inventory linked to this manufacturer yet.',
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          )
        else
          SizedBox(
            height: 112,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: brands.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, i) {
                final b = brands[i];
                final isMint = i.isOdd;
                final cardColor = _parseHexColor(b.colorHex) ??
                    (isMint
                        ? const Color(0xFFECFDF5)
                        : const Color(0xFFF8FAFC));
                return SizedBox(
                  width: 172,
                  child: Material(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _push(
                        ManufacturerInventoryScreen(initialBrand: b.name),
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isMint
                                ? const Color(0xFFA7F3D0)
                                : AppColors.border,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              b.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.muted,
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                formatInr(b.inventoryValue, decimals: false),
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.text,
                                ),
                              ),
                            ),
                            const Text(
                              'Total Inventory Value',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _recentOrdersCard(List<ManufacturerDistributorOrder> orders) =>
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.description_outlined,
                    size: 20,
                    color: AppColors.blue,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Recent Distributor Orders',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Latest orders containing products from your manufacturer inventory.',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            InkWell(
              onTap: () => _push(
                ManufacturerOrdersScreen(initialOrders: orders),
              ),
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  'View order register →',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.blue,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (orders.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No distributor orders recorded yet.',
                  style: TextStyle(fontSize: 13, color: AppColors.muted),
                ),
              )
            else
              for (var i = 0; i < orders.length && i < 5; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                ManufacturerOrderTile(
                  order: orders[i],
                  onTap: () => showManufacturerOrderDetailSheet(
                    context,
                    order: orders[i],
                  ),
                ),
              ],
          ],
        ),
      );

  Widget _sectionHeader({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
        ],
      );

  Widget _twoColGrid({
    required double aspectRatio,
    required List<Widget> children,
  }) =>
      GridView.count(
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: aspectRatio,
        children: children,
      );
}

class _QuickActionItem {
  final String label;
  final IconData icon;
  final Color color;
  final Color bgColor;
  final VoidCallback onTap;

  const _QuickActionItem({
    required this.label,
    required this.icon,
    required this.color,
    required this.bgColor,
    required this.onTap,
  });
}

class _OverviewKpiCard {
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String value;
  final String subtitle;

  const _OverviewKpiCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.value,
    required this.subtitle,
  });
}
