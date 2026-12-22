import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../distributor/distributor_widgets.dart' show ErrorView;
import 'manufacturer_models.dart';
import 'manufacturer_report_models.dart';
import 'manufacturer_service.dart';

const Color _cBlue = Color(0xFF1A6FD4);
const Color _cBlueBg = Color(0xFFEFF6FF);
const Color _cRed = Color(0xFFEA5858);
const Color _cRedBg = Color(0xFFFFF1EB);
const Color _cGreen = Color(0xFF10B981);
const Color _cGreenBg = Color(0xFFECFDF5);
const Color _cPurple = Color(0xFF8B5CF6);
const Color _cPurpleBg = Color(0xFFF3EFFE);
const Color _cOrange = Color(0xFFF59E0B);

const List<(int, String, String)> _periods = [
  (1, '1M', 'Last 1 Month'),
  (3, '3M', 'Last 3 Months'),
  (6, '6M', 'Last 6 Months'),
  (12, '12M', 'Last 12 Months'),
  (0, 'All', 'All Time'),
];

const List<(String, IconData)> _reportTabs = [
  ('Overview', Icons.grid_view_rounded),
  ('Retailers', Icons.storefront_outlined),
  ('Products', Icons.inventory_2_outlined),
  ('Campaigns', Icons.campaign_outlined),
  ('Salesforce', Icons.groups_outlined),
];

const List<String> _monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _shortCurrency(double value, {bool withSymbol = true}) {
  final prefix = withSymbol ? '₹' : '';
  final abs = value.abs();
  final sign = value < 0 ? '-' : '';
  if (abs >= 10000000) {
    return '$sign$prefix${(abs / 10000000).toStringAsFixed(1)}Cr';
  }
  if (abs >= 100000) {
    return '$sign$prefix${(abs / 100000).toStringAsFixed(1)}L';
  }
  if (abs >= 1000) {
    return '$sign$prefix${(abs / 1000).toStringAsFixed(abs >= 10000 ? 0 : 1)}K';
  }
  return '$sign$prefix${abs.toStringAsFixed(0)}';
}

String _qty(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toStringAsFixed(1);

String _formatMonthLabel(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(trimmed);
  if (match != null) {
    final year = match.group(1)!;
    final month = int.tryParse(match.group(2)!) ?? 0;
    if (month >= 1 && month <= 12) {
      return '${_monthNames[month - 1]} $year';
    }
  }
  return trimmed;
}

double _niceCeiling(double maxValue) {
  if (maxValue <= 0) return 100;
  final exp = (math.log(maxValue) / math.ln10).floor();
  final magnitude = math.pow(10, exp).toDouble();
  final fraction = maxValue / magnitude;
  final niceFraction = fraction <= 1
      ? 1.0
      : fraction <= 1.2
          ? 1.2
          : fraction <= 1.5
              ? 1.5
              : fraction <= 2
                  ? 2.0
                  : fraction <= 2.5
                      ? 2.5
                      : fraction <= 3
                          ? 3.0
                          : fraction <= 4
                              ? 4.0
                              : fraction <= 5
                                  ? 5.0
                                  : fraction <= 7
                                      ? 7.0
                                      : fraction <= 8
                                          ? 8.0
                                          : 10.0;
  return niceFraction * magnitude;
}

class ManufacturerReportsTab extends StatefulWidget {
  final ManufacturerDashboardData? dashboard;
  final VoidCallback onRefresh;
  final bool isActive;
  final ManufacturerReportData? initialReport;
  final Future<ManufacturerReportData> Function(int period)? reportLoader;

  const ManufacturerReportsTab({
    super.key,
    required this.dashboard,
    required this.onRefresh,
    this.isActive = true,
    this.initialReport,
    this.reportLoader,
  });

  @override
  State<ManufacturerReportsTab> createState() => _ManufacturerReportsTabState();
}

class _ManufacturerReportsTabState extends State<ManufacturerReportsTab> {
  ManufacturerReportData? _report;
  bool _loading = false;
  String? _error;
  int _period = 3;
  int _activeTab = 0;
  bool _salesforceCounts = false;

  @override
  void initState() {
    super.initState();
    _report = widget.initialReport;
    if (widget.isActive && _report == null) _load();
  }

  @override
  void didUpdateWidget(covariant ManufacturerReportsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive && _report == null) {
      _load();
    }
  }

  Future<void> _load({bool silent = false}) async {
    setState(() {
      _error = null;
      if (!silent) _loading = true;
    });
    try {
      final report = widget.reportLoader != null
          ? await widget.reportLoader!(_period)
          : await ManufacturerService.getReports(period: _period, limit: 10);
      if (!mounted) return;
      setState(() {
        _report = report;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load reports.';
        _loading = false;
      });
    }
  }

  Future<void> _refresh() async {
    await _load(silent: true);
    widget.onRefresh();
  }

  void _selectPeriod(int period) {
    if (period == _period) return;
    setState(() => _period = period);
    _load();
  }

  String get _periodLabel => _periods
      .firstWhere((p) => p.$1 == _period, orElse: () => _periods[1])
      .$3;

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final dashboard = widget.dashboard;
    if (_loading && report == null && dashboard == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (report == null && dashboard == null && _error != null) {
      return ErrorView(message: _error!, onRetry: _load);
    }

    final pad = context.pagePad;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          pad,
          8,
          pad,
          24 + kBottomNavSpace + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          _header(),
          const SizedBox(height: 12),
          _tabBar(),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _errorBanner(_error!),
          ],
          if (_loading && report != null) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(minHeight: 2),
          ],
          const SizedBox(height: 14),
          _activeTabBody(report, dashboard),
          if (report != null && report.warnings.isNotEmpty) ...[
            const SizedBox(height: 14),
            _warningsCard(report.warnings),
          ],
        ],
      ),
    );
  }

  // ───────────────── Header & Tabs ─────────────────

  Widget _header() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 560;
        final title = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.bar_chart_rounded,
              size: context.fit(20),
              color: _cBlue,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Business Reports',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: context.fit(18),
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                ),
              ),
            ),
          ],
        );

        final pills = _periodPillGroup();
        if (wide) {
          return Row(
            children: [
              Expanded(child: title),
              const SizedBox(width: 12),
              pills,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title,
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: pills,
            ),
          ],
        );
      },
    );
  }

  Widget _periodPillGroup() => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final p in _periods)
              GestureDetector(
                onTap: () => _selectPeriod(p.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _period == p.$1 ? _cBlueBg : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    p.$2,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight:
                          _period == p.$1 ? FontWeight.w700 : FontWeight.w500,
                      color: _period == p.$1 ? _cBlue : AppColors.muted,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _tabBar() => Container(
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < _reportTabs.length; i++)
                _TabItem(
                  label: _reportTabs[i].$1,
                  icon: _reportTabs[i].$2,
                  selected: _activeTab == i,
                  onTap: () => setState(() => _activeTab = i),
                ),
            ],
          ),
        ),
      );

  Widget _periodDropdown() => PopupMenuButton<int>(
        tooltip: 'Select report period',
        initialValue: _period,
        onSelected: _selectPeriod,
        offset: const Offset(0, 8),
        elevation: 6,
        color: AppColors.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.border),
        ),
        itemBuilder: (_) => [
          for (final p in _periods)
            PopupMenuItem<int>(
              value: p.$1,
              height: 40,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      p.$3,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            p.$1 == _period ? FontWeight.w700 : FontWeight.w500,
                        color: p.$1 == _period ? _cBlue : AppColors.text,
                      ),
                    ),
                  ),
                  if (p.$1 == _period)
                    const Icon(Icons.check_rounded, size: 16, color: _cBlue),
                ],
              ),
            ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _periodLabel,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: AppColors.muted,
              ),
            ],
          ),
        ),
      );

  // ───────────────── Tab Switching ─────────────────

  Widget _activeTabBody(
    ManufacturerReportData? report,
    ManufacturerDashboardData? dashboard,
  ) {
    switch (_activeTab) {
      case 1:
        return _retailersTab(report);
      case 2:
        return _productsTab(report);
      case 3:
        return _campaignsTab(report);
      case 4:
        return _salesforceTab(report);
      default:
        return _overviewTab(report, dashboard);
    }
  }

  // ───────────────── 1. Overview Tab ─────────────────

  Widget _overviewTab(
    ManufacturerReportData? report,
    ManufacturerDashboardData? dashboard,
  ) {
    final overview = dashboard?.businessOverview;
    final topRetailer = report != null && report.topRetailersBySales.isNotEmpty
        ? report.topRetailersBySales.first
        : null;
    final topOutstanding =
        report != null && report.topRetailersByOutstanding.isNotEmpty
            ? report.topRetailersByOutstanding.first
            : null;
    final topProduct = report != null && report.topProducts.isNotEmpty
        ? report.topProducts.first
        : null;

    final salesValue = topRetailer != null
        ? topRetailer.totalSales
        : (report?.hasMetric([
                  'total_sales',
                  'total_revenue',
                  'total_order_value',
                  'sales_value',
                ]) ==
                true
            ? report!.totalSales
            : overview?.totalOrderValue ?? 0);
    final salesTitle =
        topRetailer != null ? 'TOP RETAILER SALES' : 'TOTAL SALES';
    final salesSubtitle = topRetailer != null
        ? topRetailer.name
        : '${report?.totalOrders ?? overview?.totalOrders ?? 0} orders';

    final outstandingValue = topOutstanding != null
        ? topOutstanding.outstandingAmount
        : report?.outstandingAmount ?? 0;
    final outstandingTitle =
        topOutstanding != null ? 'TOP OUTSTANDING' : 'OUTSTANDING';
    final outstandingSubtitle = topOutstanding != null
        ? topOutstanding.name
        : '${report?.pendingInvoices ?? 0} pending invoices';

    final productValue = topProduct != null
        ? _qty(topProduct.quantity)
        : '${report?.unitsSold ?? overview?.manufacturerStockUnits ?? 0}';
    final productTitle = topProduct != null
        ? 'TOP PRODUCTS'
        : (report?.hasMetric([
                  'total_units_sold',
                  'units_sold',
                  'total_quantity',
                  'quantity_sold',
                ]) ==
                true
            ? 'UNITS SOLD'
            : 'STOCK UNITS');
    final productSubtitle = topProduct != null
        ? topProduct.name
        : (report?.topProducts.isNotEmpty == true
            ? report!.topProducts.first.name
            : 'Across catalog');

    final activeCampaigns = report?.activeCampaignCount ?? 0;
    final campaignSubtitle =
        activeCampaigns > 0 ? 'Currently running' : 'No active campaigns';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ResponsiveGrid(
          minTile: 150,
          minColumns: 2,
          maxColumns: 4,
          spacing: 12,
          children: [
            _KpiCard(
              icon: Icons.storefront_outlined,
              iconColor: _cBlue,
              iconBg: _cBlueBg,
              value: formatInr(salesValue, decimals: false),
              valueColor: AppColors.text,
              labelIcon: Icons.storefront_outlined,
              label: salesTitle,
              subtitle: salesSubtitle,
            ),
            _KpiCard(
              icon: Icons.account_balance_wallet_outlined,
              iconColor: const Color(0xFFD97706),
              iconBg: _cRedBg,
              value: formatInr(outstandingValue, decimals: false),
              valueColor: _cRed,
              labelIcon: Icons.receipt_long_outlined,
              label: outstandingTitle,
              subtitle: outstandingSubtitle,
            ),
            _KpiCard(
              icon: Icons.inventory_2_outlined,
              iconColor: _cGreen,
              iconBg: _cGreenBg,
              value: productValue,
              valueColor: AppColors.text,
              labelIcon: Icons.inventory_2_outlined,
              label: productTitle,
              subtitle: productSubtitle,
            ),
            _KpiCard(
              icon: Icons.campaign_outlined,
              iconColor: _cPurple,
              iconBg: _cPurpleBg,
              value: '$activeCampaigns',
              valueColor: AppColors.text,
              labelIcon: Icons.campaign_outlined,
              label: 'ACTIVE CAMPAIGNS',
              subtitle: campaignSubtitle,
            ),
          ],
        ),
        const SizedBox(height: 14),
        _monthlyTrendCard(report),
        const SizedBox(height: 14),
        _fastestProductsCard(report, title: 'Fastest Selling Products'),
        if (report != null && report.recentOrders.isNotEmpty) ...[
          const SizedBox(height: 14),
          _ordersSection(report),
        ],
        if ((report?.brands.isNotEmpty ?? false) ||
            (dashboard?.brands.isNotEmpty ?? false)) ...[
          const SizedBox(height: 14),
          _brandsSection(report, dashboard),
        ],
      ],
    );
  }

  Widget _monthlyTrendCard(ManufacturerReportData? report) {
    final months = report?.months ?? const [];
    return _SectionCard(
      icon: Icons.trending_up_rounded,
      iconColor: _cBlue,
      title: 'Monthly Sales Trend',
      trailing: _periodDropdown(),
      child: months.isEmpty
          ? const _EmptyBox('No monthly sales data for this period.')
          : _SmoothAreaChart(
              labels: [for (final m in months) _formatMonthLabel(m.label)],
              values: [for (final m in months) m.sales],
              subtitles: [
                for (final m in months)
                  m.orders > 0 ? '${m.orders} orders' : '',
              ],
              color: _cBlue,
            ),
    );
  }

  Widget _fastestProductsCard(
    ManufacturerReportData? report, {
    required String title,
    String? subtitle,
    bool showRevenue = false,
  }) {
    final products = report?.topProducts ?? const [];
    final maxQty = products.fold<double>(
      0,
      (maxValue, p) => p.quantity > maxValue ? p.quantity : maxValue,
    );

    return _SectionCard(
      icon: Icons.trending_up_rounded,
      iconColor: _cOrange,
      title: title,
      subtitle: subtitle,
      child: products.isEmpty
          ? const _EmptyBox('No product sales data for this period.')
          : Column(
              children: [
                for (var i = 0; i < products.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  _ProductBarRow(
                    product: products[i],
                    fraction: maxQty <= 0 ? 0 : products[i].quantity / maxQty,
                    barColor: i == 0 ? _cGreen : _cBlue,
                    showRevenue: showRevenue,
                  ),
                ],
              ],
            ),
    );
  }

  // ───────────────── 2. Retailers Tab ─────────────────

  Widget _retailersTab(ManufacturerReportData? report) {
    final salesList = report?.topRetailersBySales ?? const [];
    final outList = report?.topRetailersByOutstanding ?? const [];
    final months = report?.months ?? const [];
    final totalSales = report?.totalSales ?? 0;
    final retailersCount = (report?.retailersServed ?? 0) > 0
        ? report!.retailersServed
        : salesList.length;
    final outstanding = report?.outstandingAmount ?? 0;
    final pendingInvoices = report?.pendingInvoices ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ResponsiveGrid(
          minTile: 150,
          minColumns: 2,
          maxColumns: 4,
          spacing: 12,
          children: [
            _CompactStatCard(
              icon: Icons.currency_rupee_rounded,
              color: _cBlue,
              bg: _cBlueBg,
              label: 'Total Sales',
              value: _shortCurrency(totalSales),
            ),
            _CompactStatCard(
              icon: Icons.storefront_outlined,
              color: _cGreen,
              bg: _cGreenBg,
              label: 'Retailers Served',
              value: '$retailersCount',
            ),
            _CompactStatCard(
              icon: Icons.account_balance_wallet_outlined,
              color: _cRed,
              bg: _cRedBg,
              label: 'Outstanding',
              value: _shortCurrency(outstanding),
            ),
            _CompactStatCard(
              icon: Icons.receipt_long_outlined,
              color: _cOrange,
              bg: const Color(0xFFFFFBEB),
              label: 'Pending Invoices',
              value: '$pendingInvoices',
            ),
          ],
        ),
        const SizedBox(height: 14),
        _SectionCard(
          icon: Icons.show_chart_rounded,
          iconColor: _cBlue,
          title: 'Sales vs Outstanding',
          trailing: _periodDropdown(),
          legend: const [
            ('Sales', _cBlue),
            ('Outstanding', _cRed),
          ],
          child: months.isEmpty
              ? const _EmptyBox('No monthly trend data for this period.')
              : _SmoothMultiLineChart(
                  labels: [for (final m in months) _formatMonthLabel(m.label)],
                  series: [
                    _ChartSeries(
                      'Sales',
                      [for (final m in months) m.sales],
                      _cBlue,
                    ),
                    _ChartSeries(
                      'Outstanding',
                      [for (final m in months) m.outstanding],
                      _cRed,
                    ),
                  ],
                  formatValue: (v) => _shortCurrency(v),
                ),
        ),
        const SizedBox(height: 14),
        _SectionCard(
          icon: Icons.storefront_outlined,
          iconColor: _cBlue,
          title: 'Top 10 Retailers by Sales',
          child: salesList.isEmpty
              ? const _EmptyBox('No retailer sales data for this period.')
              : _RankedList(
                  color: _cBlue,
                  items: [
                    for (final r in salesList.take(10))
                      _RankedItem(
                        title: r.name.isEmpty ? 'Retailer' : r.name,
                        subtitle: [
                          if (r.city != null) r.city!,
                          '${r.orderCount} orders',
                          if (r.averageOrderValue > 0)
                            'Avg ${formatInr(r.averageOrderValue, decimals: false)}',
                        ].join(' · '),
                        value: formatInr(r.totalSales, decimals: false),
                        weight: r.totalSales,
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
        _SectionCard(
          icon: Icons.warning_amber_rounded,
          iconColor: _cRed,
          title: 'Top 10 Retailers by Outstanding',
          child: outList.isEmpty
              ? const _EmptyBox('No outstanding balances for this period.')
              : _RankedList(
                  color: _cRed,
                  items: [
                    for (final r in outList.take(10))
                      _RankedItem(
                        title: r.name.isEmpty ? 'Retailer' : r.name,
                        subtitle: [
                          if (r.city != null) r.city!,
                          '${r.unpaidInvoices} unpaid',
                        ].join(' · '),
                        value: formatInr(r.outstandingAmount, decimals: false),
                        weight: r.outstandingAmount,
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  // ───────────────── 3. Products Tab ─────────────────

  Widget _productsTab(ManufacturerReportData? report) {
    final products = report?.topProducts ?? const [];
    final monthly = report?.productMonthlySales ?? const [];
    final totalUnits = products.fold<double>(0, (s, p) => s + p.quantity);
    final totalRevenue = products.fold<double>(0, (s, p) => s + p.revenue);

    final totals = <int, double>{};
    final names = <int, String>{};
    for (final row in monthly) {
      totals[row.productId] = (totals[row.productId] ?? 0) + row.revenue;
      names[row.productId] = row.name;
    }
    final topIds = (totals.keys.toList()
          ..sort((a, b) => totals[b]!.compareTo(totals[a]!)))
        .take(5)
        .toList();
    final monthKeys = {for (final r in monthly) r.month}.toList()..sort();
    const palette = [_cBlue, _cGreen, _cOrange, _cRed, _cPurple];

    final series = <_ChartSeries>[
      for (var i = 0; i < topIds.length; i++)
        _ChartSeries(
          names[topIds[i]] ?? 'Product',
          [
            for (final m in monthKeys)
              monthly
                  .where((r) => r.productId == topIds[i] && r.month == m)
                  .fold<double>(0, (sum, r) => sum + r.revenue),
          ],
          palette[i % palette.length],
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ResponsiveGrid(
          minTile: 100,
          minColumns: 3,
          maxColumns: 3,
          spacing: 10,
          children: [
            _CompactStatCard(
              icon: Icons.inventory_2_outlined,
              color: _cGreen,
              bg: _cGreenBg,
              label: 'Top Products',
              value: '${products.length}',
            ),
            _CompactStatCard(
              icon: Icons.layers_outlined,
              color: _cBlue,
              bg: _cBlueBg,
              label: 'Units Sold',
              value: _qty(totalUnits),
            ),
            _CompactStatCard(
              icon: Icons.currency_rupee_rounded,
              color: _cPurple,
              bg: _cPurpleBg,
              label: 'Revenue',
              value: _shortCurrency(totalRevenue),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _SectionCard(
          icon: Icons.multiline_chart_rounded,
          iconColor: _cBlue,
          title: 'Product Sales Performance',
          subtitle: series.isNotEmpty
              ? 'Top ${series.length} products by revenue'
              : null,
          trailing: _periodDropdown(),
          legend: [for (final s in series) (s.name, s.color)],
          child: series.isEmpty
              ? const _EmptyBox('No product trend data for this period.')
              : _SmoothMultiLineChart(
                  labels: [for (final m in monthKeys) _formatMonthLabel(m)],
                  series: series,
                  formatValue: (v) => _shortCurrency(v),
                ),
        ),
        const SizedBox(height: 14),
        _fastestProductsCard(
          report,
          title: 'Top 10 Products',
          subtitle: 'Ranked by units sold',
          showRevenue: true,
        ),
      ],
    );
  }

  // ───────────────── 4. Campaigns Tab ─────────────────

  Widget _campaignsTab(ManufacturerReportData? report) {
    final summary = report?.campaignSummary ??
        const ManufacturerReportCampaignSummary();
    final campaigns = report?.topCampaigns ?? const [];
    final byBrand = report?.campaignRevenueByBrand ?? const [];
    final total = summary.total > 0 ? summary.total : campaigns.length;
    final byViews = campaigns.every((c) => c.revenue <= 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ResponsiveGrid(
          minTile: 100,
          minColumns: 3,
          maxColumns: 3,
          spacing: 10,
          children: [
            _CompactStatCard(
              icon: Icons.campaign_outlined,
              color: _cPurple,
              bg: _cPurpleBg,
              label: 'Campaigns',
              value: '$total',
            ),
            _CompactStatCard(
              icon: Icons.visibility_outlined,
              color: _cBlue,
              bg: _cBlueBg,
              label: 'Views',
              value: _shortCurrency(summary.views.toDouble(), withSymbol: false),
            ),
            _CompactStatCard(
              icon: Icons.currency_rupee_rounded,
              color: _cGreen,
              bg: _cGreenBg,
              label: 'Revenue',
              value: _shortCurrency(summary.revenue),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _SectionCard(
          icon: Icons.branding_watermark_outlined,
          iconColor: _cGreen,
          title: 'Campaign Revenue by Brand',
          child: byBrand.isEmpty
              ? const _EmptyBox('No brand campaign revenue for this period.')
              : _RankedList(
                  color: _cGreen,
                  items: [
                    for (final b in byBrand.take(10))
                      _RankedItem(
                        title: b.brand.isEmpty ? 'Unknown Brand' : b.brand,
                        subtitle: b.campaigns == 1
                            ? '1 campaign'
                            : '${b.campaigns} campaigns',
                        value: formatInr(b.revenue, decimals: false),
                        weight: b.revenue,
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
        _SectionCard(
          icon: Icons.campaign_outlined,
          iconColor: _cPurple,
          title: 'Top 10 Active Campaigns',
          child: campaigns.isEmpty
              ? const _EmptyBox('No active campaigns for this period.')
              : _RankedList(
                  color: _cPurple,
                  items: [
                    for (final c in campaigns.take(10))
                      _RankedItem(
                        title: c.displayName,
                        subtitle: [
                          if (c.brand.isNotEmpty && c.brand != 'Unknown')
                            c.brand,
                          '${_shortCurrency(c.views.toDouble(), withSymbol: false)} views',
                          if (c.type.isNotEmpty) c.type,
                          if (c.status.isNotEmpty) c.status,
                        ].join(' · '),
                        value: formatInr(
                          c.revenue > 0 ? c.revenue : c.totalCost,
                          decimals: false,
                        ),
                        weight: byViews
                            ? (c.views > 0 ? c.views.toDouble() : c.totalCost)
                            : c.revenue,
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  // ───────────────── 5. Salesforce Tab ─────────────────

  Widget _salesforceTab(ManufacturerReportData? report) {
    final sf = report?.salesforce ?? const ManufacturerReportSalesforce();
    final salesmen = report?.topSalesmen ?? const [];
    final monthly = report?.monthlySalesmanPerformance ?? const [];

    final series = _salesforceCounts
        ? [
            _ChartSeries(
              'Orders',
              [for (final e in monthly) e.orders.toDouble()],
              _cBlue,
            ),
            _ChartSeries(
              'Visits',
              [for (final e in monthly) e.visits.toDouble()],
              _cOrange,
            ),
          ]
        : [
            _ChartSeries(
              'Revenue',
              [for (final e in monthly) e.revenue],
              _cBlue,
            ),
            _ChartSeries(
              'Collection',
              [for (final e in monthly) e.collection],
              _cGreen,
            ),
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ResponsiveGrid(
          minTile: 150,
          minColumns: 2,
          maxColumns: 4,
          spacing: 12,
          children: [
            _CompactStatCard(
              icon: Icons.pin_drop_outlined,
              color: _cBlue,
              bg: _cBlueBg,
              label: 'Visits',
              value: '${sf.totalVisits}',
            ),
            _CompactStatCard(
              icon: Icons.payments_outlined,
              color: _cGreen,
              bg: _cGreenBg,
              label: 'Collections',
              value: _shortCurrency(sf.totalCollection),
            ),
            _CompactStatCard(
              icon: Icons.badge_outlined,
              color: _cOrange,
              bg: const Color(0xFFFFFBEB),
              label: 'Salesmen',
              value: '${sf.totalSalesmen}',
            ),
            _CompactStatCard(
              icon: Icons.receipt_long_outlined,
              color: _cPurple,
              bg: _cPurpleBg,
              label: 'Orders',
              value: '${sf.totalSalesmanOrders}',
            ),
          ],
        ),
        const SizedBox(height: 14),
        _SectionCard(
          icon: Icons.trending_up_rounded,
          iconColor: _cBlue,
          title: 'Performance Trends',
          trailing: _periodDropdown(),
          legend: [for (final s in series) (s.name, s.color)],
          child: monthly.isEmpty
              ? const _EmptyBox('No salesforce trend data for this period.')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _TogglePill(
                          label: 'Revenue · Collection',
                          selected: !_salesforceCounts,
                          onTap: () =>
                              setState(() => _salesforceCounts = false),
                        ),
                        _TogglePill(
                          label: 'Orders · Visits',
                          selected: _salesforceCounts,
                          onTap: () => setState(() => _salesforceCounts = true),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _SmoothMultiLineChart(
                      labels: [
                        for (final e in monthly) _formatMonthLabel(e.label),
                      ],
                      series: series,
                      formatValue: (v) => _shortCurrency(
                        v,
                        withSymbol: !_salesforceCounts,
                      ),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
        _SectionCard(
          icon: Icons.groups_outlined,
          iconColor: _cOrange,
          title: 'Top 10 Salesmen',
          child: salesmen.isEmpty
              ? const _EmptyBox('No salesman performance data for this period.')
              : _RankedList(
                  color: _cOrange,
                  items: [
                    for (final s in salesmen.take(10))
                      _RankedItem(
                        title: s.name.isEmpty ? 'Salesman' : s.name,
                        subtitle: [
                          '${s.totalOrders} orders',
                          '${s.totalVisits} visits',
                          if (s.totalCollection > 0)
                            'Coll. ${formatInr(s.totalCollection, decimals: false)}',
                        ].join(' · '),
                        value: formatInr(s.totalRevenue, decimals: false),
                        weight: s.totalRevenue > 0
                            ? s.totalRevenue
                            : s.totalOrders.toDouble(),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  // ───────────────── Secondary Sections ─────────────────

  Widget _ordersSection(ManufacturerReportData report) {
    final orders = report.recentOrders;
    return _SectionCard(
      icon: Icons.receipt_long_outlined,
      iconColor: _cBlue,
      title: 'Recent Orders',
      subtitle: 'Latest report records',
      child: Column(
        children: [
          for (var i = 0; i < orders.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.border),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          orders[i].number.isEmpty
                              ? 'Order'
                              : '#${orders[i].number}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [orders[i].party, orders[i].date]
                              .where((p) => p.isNotEmpty)
                              .join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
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
                        formatInr(orders[i].amount, decimals: false),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                      if (orders[i].status.isNotEmpty)
                        Text(
                          orders[i].status,
                          style: const TextStyle(fontSize: 11, color: _cBlue),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _brandsSection(
    ManufacturerReportData? report,
    ManufacturerDashboardData? dashboard,
  ) {
    final reportBrands = report?.brands ?? const [];
    final dashboardBrands = dashboard?.brands ?? const [];
    return _SectionCard(
      icon: Icons.layers_outlined,
      iconColor: _cGreen,
      title: 'Brand Performance',
      child: _RankedList(
        color: _cGreen,
        items: reportBrands.isNotEmpty
            ? [
                for (final b in reportBrands)
                  _RankedItem(
                    title: b.name,
                    subtitle: '${b.units.toStringAsFixed(0)} units'
                        '${b.orders > 0 ? ' · ${b.orders} orders' : ''}',
                    value: formatInr(b.sales, decimals: false),
                    weight: b.sales,
                  ),
              ]
            : [
                for (final b in dashboardBrands)
                  _RankedItem(
                    title: b.name,
                    subtitle: '${b.stockUnits} units',
                    value: formatInr(b.inventoryValue, decimals: false),
                    weight: b.inventoryValue,
                  ),
              ],
      ),
    );
  }

  Widget _warningsCard(List<String> warnings) => _SectionCard(
        icon: Icons.info_outline_rounded,
        iconColor: AppColors.muted,
        title: 'Report Notes',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final w in warnings)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '• $w',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
          ],
        ),
      );

  Widget _errorBanner(String message) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7ED),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFFED7AA)),
        ),
        child: Row(
          children: [
            const Icon(Icons.info_outline, size: 18, color: Color(0xFFB45309)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Live reports could not be loaded: $message',
                style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)),
              ),
            ),
            TextButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
}

// ───────────────── Reusable Cards & Rows ─────────────────

class _TabItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _TabItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? _cBlue : AppColors.muted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? _cBlue : Colors.transparent,
              width: 2.2,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? _cBlue : AppColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String value;
  final Color valueColor;
  final IconData labelIcon;
  final String label;
  final String subtitle;

  const _KpiCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.value,
    required this.valueColor,
    required this.labelIcon,
    required this.label,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: context.fit(20),
                  fontWeight: FontWeight.w800,
                  color: valueColor,
                ),
              ),
            ),
            const SizedBox(height: 5),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(labelIcon, size: 12, color: iconColor),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.muted,
                height: 1.25,
              ),
            ),
          ],
        ),
      );
}

class _CompactStatCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color bg;
  final String label;
  final String value;

  const _CompactStatCard({
    required this.icon,
    required this.color,
    required this.bg,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: context.fit(19),
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
          ],
        ),
      );
}

class _SectionCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final List<(String, Color)> legend;
  final Widget child;

  const _SectionCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.trailing,
    this.legend = const [],
    required this.child,
  });

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: iconColor),
                const SizedBox(width: 7),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing!,
                ],
              ],
            ),
            if (legend.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  for (final item in legend)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: item.$2,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          item.$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            child,
          ],
        ),
      );
}

class _ProductBarRow extends StatelessWidget {
  final ManufacturerReportProduct product;
  final double fraction;
  final Color barColor;
  final bool showRevenue;

  const _ProductBarRow({
    required this.product,
    required this.fraction,
    required this.barColor,
    this.showRevenue = false,
  });

  @override
  Widget build(BuildContext context) {
    final ordersText = product.orderCount == 1
        ? '1 order'
        : '${product.orderCount} orders';
    final subParts = [
      if (product.brand.isNotEmpty) product.brand,
      ordersText,
      if (showRevenue && product.revenue > 0)
        formatInr(product.revenue, decimals: false),
    ];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _cBlueBg,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  size: 17,
                  color: _cBlue,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name.isEmpty ? 'Product' : product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _qty(product.quantity),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                    ),
                  ),
                  const Text(
                    'units',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fraction.clamp(0.0, 1.0),
              minHeight: 5,
              backgroundColor: const Color(0xFFEDF2F7),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _RankedItem {
  final String title;
  final String subtitle;
  final String value;
  final double weight;

  const _RankedItem({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.weight,
  });
}

class _RankedList extends StatelessWidget {
  final List<_RankedItem> items;
  final Color color;

  const _RankedList({required this.items, required this.color});

  @override
  Widget build(BuildContext context) {
    final maxWeight = items.fold<double>(
      0,
      (maxValue, e) => e.weight > maxValue ? e.weight : maxValue,
    );
    return Column(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            items[i].title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                          if (items[i].subtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              items[i].subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      items[i].value,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: maxWeight <= 0
                        ? 0
                        : (items[i].weight / maxWeight).clamp(0.0, 1.0),
                    minHeight: 5,
                    backgroundColor: color.withValues(alpha: 0.1),
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _TogglePill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TogglePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? _cBlue : AppColors.bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? _cBlue : AppColors.border),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : AppColors.text,
            ),
          ),
        ),
      );
}

class _EmptyBox extends StatelessWidget {
  final String message;

  const _EmptyBox(this.message);

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
      );
}

// ───────────────── Smooth Charts (CustomPaint) ─────────────────

class _ChartSeries {
  final String name;
  final List<double> values;
  final Color color;

  const _ChartSeries(this.name, this.values, this.color);
}

void _paintText(
  Canvas canvas,
  String text,
  Offset pos,
  double fontSize,
  Color color, {
  bool rightAlign = false,
  bool centerX = false,
  bool centerY = false,
  FontWeight fontWeight = FontWeight.w500,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontSize: fontSize,
        color: color,
        fontWeight: fontWeight,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  var dx = pos.dx;
  if (rightAlign) dx -= tp.width;
  if (centerX) dx -= tp.width / 2;
  final dy = centerY ? pos.dy - tp.height / 2 : pos.dy;
  tp.paint(canvas, Offset(dx, dy));
}

Path _buildSmoothPath(List<Offset> points) {
  final path = Path();
  if (points.isEmpty) return path;
  path.moveTo(points.first.dx, points.first.dy);
  for (var i = 0; i < points.length - 1; i++) {
    final p0 = points[i];
    final p1 = points[i + 1];
    final midX = (p0.dx + p1.dx) / 2;
    path.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
  }
  return path;
}

class _SmoothAreaChart extends StatefulWidget {
  final List<String> labels;
  final List<double> values;
  final List<String> subtitles;
  final Color color;

  const _SmoothAreaChart({
    required this.labels,
    required this.values,
    this.subtitles = const [],
    required this.color,
  });

  @override
  State<_SmoothAreaChart> createState() => _SmoothAreaChartState();
}

class _SmoothAreaChartState extends State<_SmoothAreaChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant _SmoothAreaChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedIndex != null && _selectedIndex! >= widget.labels.length) {
      _selectedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.labels.isEmpty) return const SizedBox.shrink();
    var maxRaw = 0.0;
    for (final v in widget.values) {
      if (v > maxRaw) maxRaw = v;
    }
    final maxV = _niceCeiling(maxRaw);
    const axisW = 46.0;
    const minSlot = 78.0;
    final height = context.fit(220, max: 250);
    final selected = _selectedIndex;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (selected != null && selected < widget.labels.length)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _cBlueBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: widget.color.withValues(alpha: 0.25)),
              ),
              child: Text(
                '${widget.labels[selected]}: '
                '${formatInr(selected < widget.values.length ? widget.values[selected] : 0, decimals: false)}'
                '${selected < widget.subtitles.length && widget.subtitles[selected].isNotEmpty ? ' · ${widget.subtitles[selected]}' : ''}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: widget.color,
                ),
              ),
            ),
          ),
        LayoutBuilder(
          builder: (context, constraints) {
            final available = math.max(120.0, constraints.maxWidth - axisW);
            final plotW = widget.labels.length > 5
                ? math.max(available, widget.labels.length * minSlot)
                : available;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: axisW,
                  height: height,
                  child: CustomPaint(
                    painter: _YAxisPainter(
                      maxV: maxV,
                      ticks: 5,
                      format: (v) => _shortCurrency(v),
                    ),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (details) {
                        final idx = _hitIndex(
                          details.localPosition.dx,
                          plotW,
                          widget.labels.length,
                        );
                        setState(() {
                          _selectedIndex = _selectedIndex == idx ? null : idx;
                        });
                      },
                      child: SizedBox(
                        width: plotW,
                        height: height,
                        child: CustomPaint(
                          painter: _SmoothAreaPainter(
                            labels: widget.labels,
                            values: widget.values,
                            maxV: maxV,
                            color: widget.color,
                            selectedIndex: _selectedIndex,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  int _hitIndex(double dx, double width, int count) {
    if (count <= 1) return 0;
    const hPad = 24.0;
    final usable = math.max(1.0, width - hPad * 2);
    final step = usable / (count - 1);
    final raw = ((dx - hPad) / step).round();
    return raw.clamp(0, count - 1);
  }
}

class _YAxisPainter extends CustomPainter {
  final double maxV;
  final int ticks;
  final String Function(double) format;

  _YAxisPainter({
    required this.maxV,
    required this.ticks,
    required this.format,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const top = 14.0;
    const bottom = 26.0;
    final chartH = size.height - top - bottom;
    final base = size.height - bottom;
    final steps = ticks > 1 ? ticks - 1 : 1;
    for (var i = 0; i <= steps; i++) {
      final f = i / steps;
      final y = base - chartH * f;
      _paintText(
        canvas,
        format(maxV * f),
        Offset(size.width - 8, y),
        10,
        AppColors.muted,
        rightAlign: true,
        centerY: true,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _YAxisPainter old) =>
      old.maxV != maxV || old.ticks != ticks;
}

class _SmoothAreaPainter extends CustomPainter {
  final List<String> labels;
  final List<double> values;
  final double maxV;
  final Color color;
  final int? selectedIndex;

  _SmoothAreaPainter({
    required this.labels,
    required this.values,
    required this.maxV,
    required this.color,
    this.selectedIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final n = labels.length;
    if (n == 0) return;

    const top = 14.0;
    const bottom = 26.0;
    const hPad = 24.0;
    final chartH = size.height - top - bottom;
    final base = size.height - bottom;
    final usableW = math.max(1.0, size.width - hPad * 2);

    final gridPaint = Paint()
      ..color = const Color(0xFFEDF1F7)
      ..strokeWidth = 1;
    const steps = 4;
    for (var i = 0; i <= steps; i++) {
      final y = base - chartH * (i / steps);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    canvas.drawLine(
      Offset(0, top),
      Offset(0, base),
      Paint()
        ..color = AppColors.border
        ..strokeWidth = 1,
    );

    final points = <Offset>[
      for (var i = 0; i < n; i++)
        Offset(
          n == 1 ? size.width / 2 : hPad + usableW * (i / (n - 1)),
          base -
              ((i < values.length ? values[i] : 0.0) /
                  (maxV <= 0 ? 1 : maxV) *
                  chartH),
        ),
    ];

    if (selectedIndex != null && selectedIndex! < points.length) {
      final sx = points[selectedIndex!].dx;
      canvas.drawLine(
        Offset(sx, top),
        Offset(sx, base),
        Paint()
          ..color = color.withValues(alpha: 0.25)
          ..strokeWidth = 1.2,
      );
    }

    if (points.length > 1) {
      final line = _buildSmoothPath(points);
      final area = Path.from(line)
        ..lineTo(points.last.dx, base)
        ..lineTo(points.first.dx, base)
        ..close();
      final fillRect = Rect.fromLTWH(0, top, size.width, chartH);
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: 0.22),
              color.withValues(alpha: 0.03),
            ],
          ).createShader(fillRect),
      );
      canvas.drawPath(
        line,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    for (var i = 0; i < n; i++) {
      final isSelected = selectedIndex == i;
      final radius = isSelected ? 6.0 : 4.2;
      canvas.drawCircle(points[i], radius, Paint()..color = Colors.white);
      canvas.drawCircle(
        points[i],
        radius,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? 2.8 : 2.0,
      );
      _paintText(
        canvas,
        labels[i],
        Offset(points[i].dx, base + 8),
        10.5,
        isSelected ? color : AppColors.muted,
        centerX: true,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SmoothAreaPainter old) =>
      old.labels != labels ||
      old.values != values ||
      old.maxV != maxV ||
      old.color != color ||
      old.selectedIndex != selectedIndex;
}

class _SmoothMultiLineChart extends StatefulWidget {
  final List<String> labels;
  final List<_ChartSeries> series;
  final String Function(double) formatValue;

  const _SmoothMultiLineChart({
    required this.labels,
    required this.series,
    required this.formatValue,
  });

  @override
  State<_SmoothMultiLineChart> createState() => _SmoothMultiLineChartState();
}

class _SmoothMultiLineChartState extends State<_SmoothMultiLineChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant _SmoothMultiLineChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedIndex != null && _selectedIndex! >= widget.labels.length) {
      _selectedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.labels.isEmpty) return const SizedBox.shrink();
    var maxRaw = 0.0;
    for (final s in widget.series) {
      for (final v in s.values) {
        if (v > maxRaw) maxRaw = v;
      }
    }
    final maxV = _niceCeiling(maxRaw);
    const axisW = 46.0;
    const minSlot = 78.0;
    final height = context.fit(220, max: 250);
    final selected = _selectedIndex;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (selected != null && selected < widget.labels.length)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    widget.labels[selected],
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                    ),
                  ),
                  for (final s in widget.series)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: s.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${s.name}: ${widget.formatValue(selected < s.values.length ? s.values[selected] : 0)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: s.color,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        LayoutBuilder(
          builder: (context, constraints) {
            final available = math.max(120.0, constraints.maxWidth - axisW);
            final plotW = widget.labels.length > 5
                ? math.max(available, widget.labels.length * minSlot)
                : available;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: axisW,
                  height: height,
                  child: CustomPaint(
                    painter: _YAxisPainter(
                      maxV: maxV,
                      ticks: 5,
                      format: widget.formatValue,
                    ),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (details) {
                        final idx = _hitIndex(
                          details.localPosition.dx,
                          plotW,
                          widget.labels.length,
                        );
                        setState(() {
                          _selectedIndex = _selectedIndex == idx ? null : idx;
                        });
                      },
                      child: SizedBox(
                        width: plotW,
                        height: height,
                        child: CustomPaint(
                          painter: _SmoothMultiLinePainter(
                            labels: widget.labels,
                            series: widget.series,
                            maxV: maxV,
                            selectedIndex: _selectedIndex,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  int _hitIndex(double dx, double width, int count) {
    if (count <= 1) return 0;
    const hPad = 24.0;
    final usable = math.max(1.0, width - hPad * 2);
    final step = usable / (count - 1);
    final raw = ((dx - hPad) / step).round();
    return raw.clamp(0, count - 1);
  }
}

class _SmoothMultiLinePainter extends CustomPainter {
  final List<String> labels;
  final List<_ChartSeries> series;
  final double maxV;
  final int? selectedIndex;

  _SmoothMultiLinePainter({
    required this.labels,
    required this.series,
    required this.maxV,
    this.selectedIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final n = labels.length;
    if (n == 0) return;

    const top = 14.0;
    const bottom = 26.0;
    const hPad = 24.0;
    final chartH = size.height - top - bottom;
    final base = size.height - bottom;
    final usableW = math.max(1.0, size.width - hPad * 2);

    final gridPaint = Paint()
      ..color = const Color(0xFFEDF1F7)
      ..strokeWidth = 1;
    const steps = 4;
    for (var i = 0; i <= steps; i++) {
      final y = base - chartH * (i / steps);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    canvas.drawLine(
      Offset(0, top),
      Offset(0, base),
      Paint()
        ..color = AppColors.border
        ..strokeWidth = 1,
    );

    if (selectedIndex != null && selectedIndex! < n) {
      final sx =
          n == 1 ? size.width / 2 : hPad + usableW * (selectedIndex! / (n - 1));
      canvas.drawLine(
        Offset(sx, top),
        Offset(sx, base),
        Paint()
          ..color = _cBlue.withValues(alpha: 0.2)
          ..strokeWidth = 1.2,
      );
    }

    for (final s in series) {
      final points = <Offset>[
        for (var i = 0; i < n; i++)
          Offset(
            n == 1 ? size.width / 2 : hPad + usableW * (i / (n - 1)),
            base -
                ((i < s.values.length ? s.values[i] : 0.0) /
                    (maxV <= 0 ? 1 : maxV) *
                    chartH),
          ),
      ];
      if (points.length > 1) {
        final line = _buildSmoothPath(points);
        canvas.drawPath(
          line,
          Paint()
            ..color = s.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
      for (var i = 0; i < points.length; i++) {
        final isSelected = selectedIndex == i;
        final radius = isSelected ? 5.5 : 3.8;
        canvas.drawCircle(points[i], radius, Paint()..color = Colors.white);
        canvas.drawCircle(
          points[i],
          radius,
          Paint()
            ..color = s.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = isSelected ? 2.6 : 1.9,
        );
      }
    }

    for (var i = 0; i < n; i++) {
      final x = n == 1 ? size.width / 2 : hPad + usableW * (i / (n - 1));
      final isSelected = selectedIndex == i;
      _paintText(
        canvas,
        labels[i],
        Offset(x, base + 8),
        10.5,
        isSelected ? _cBlue : AppColors.muted,
        centerX: true,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SmoothMultiLinePainter old) =>
      old.labels != labels ||
      old.series != series ||
      old.maxV != maxV ||
      old.selectedIndex != selectedIndex;
}
