import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import 'core/distributor_report_models.dart';
import 'distributor_widgets.dart';
import 'service/distributor_service.dart';

/// Distributor Reports. Data from GET v1/distributor/reports.
/// Charts are drawn with CustomPaint (no extra package).

const Color _cBlue = Color(0xFF4F46E5);
const Color _cGreen = Color(0xFF10B981);
const Color _cOrange = Color(0xFFF97316);
const Color _cRed = Color(0xFFEF4444);
const Color _cPurple = Color(0xFF8B5CF6);

/// (api value, label)
const List<(int, String)> _periods = [
  (0, 'All Time'),
  (1, 'Last 1 Month'),
  (3, 'Last 3 Months'),
  (6, 'Last 6 Months'),
  (12, 'Last 12 Months'),
];

const List<String> _tabs = [
  'Overview',
  'Retailer',
  'Products',
  'Campaign',
  'Salesforce',
];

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

String _short(double v) {
  if (v >= 10000000) return '${(v / 10000000).toStringAsFixed(1)}Cr';
  if (v >= 100000) return '${(v / 100000).toStringAsFixed(1)}L';
  if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}k';
  return v.toStringAsFixed(0);
}

String _qty(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

const List<String> _monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// '2026-11' -> 'Nov'.
String _monthShort(String key) {
  final p = key.split('-');
  if (p.length < 2) return key;
  final m = int.tryParse(p[1]) ?? 0;
  return (m >= 1 && m <= 12) ? _monthNames[m - 1] : key;
}

class DistributorReportsTab extends StatefulWidget {
  const DistributorReportsTab({super.key});

  @override
  State<DistributorReportsTab> createState() => _DistributorReportsTabState();
}

class _DistributorReportsTabState extends State<DistributorReportsTab> {
  DistributorReport? _data;
  bool _loading = true;
  String? _error;
  int _period = 3;
  int _tab = 0;
  bool _trendCounts = false; // Salesforce trend: false = Rs, true = counts

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final d = await DistributorService.getReports(period: _period);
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
        _error = 'Could not load reports.';
        _loading = false;
      });
    }
  }

  void _setPeriod(int p) {
    if (p == _period) return;
    setState(() => _period = p);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    final d = _data;

    Widget body;
    if (_loading && d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (d == null) {
      body = ErrorView(
          message: _error ?? 'Could not load reports.', onRetry: _load);
    } else {
      body = RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(pad, 4, pad, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            _topBar(),
            SizedBox(height: context.fit(14)),
            Stack(children: [
              _tabBody(d),
              if (_loading)
                const Positioned.fill(
                  child: ColoredBox(
                    color: Color(0x66FFFFFF),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
            ]),
          ],
        ),
      );
    }
    return body;
  }

  // ───────────── top bar: tabs + filter ─────────────

  Widget _topBar() => Row(children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (var i = 0; i < _tabs.length; i++) ...[
                _Chip(
                  label: _tabs[i],
                  selected: _tab == i,
                  onTap: () => setState(() => _tab = i),
                ),
                const SizedBox(width: 8),
              ],
            ]),
          ),
        ),
        const SizedBox(width: 4),
        _periodMenu(
          tooltip: 'Filter',
          child: Container(
            padding: EdgeInsets.all(context.fit(9)),
            decoration: BoxDecoration(
              color: AppColors.card,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border),
            ),
            child: Icon(Icons.filter_list_rounded,
                size: context.fit(22), color: AppColors.text),
          ),
        ),
      ]);

  /// Shared period menu: soft open/close animation, rounded card,
  /// selected item highlighted with a check.
  Widget _periodMenu({required Widget child, String? tooltip}) =>
      PopupMenuButton<int>(
        tooltip: tooltip ?? 'Select period',
        initialValue: _period,
        onSelected: _setPeriod,
        offset: const Offset(0, 8),
        elevation: 8,
        color: AppColors.card,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.black.withValues(alpha: 0.18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
        popUpAnimationStyle: AnimationStyle(
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
          duration: const Duration(milliseconds: 260),
          reverseDuration: const Duration(milliseconds: 160),
        ),
        itemBuilder: (_) => [
          for (final p in _periods)
            PopupMenuItem<int>(
              value: p.$1,
              height: 44,
              child: Row(children: [
                Expanded(
                  child: Text(p.$2,
                      style: TextStyle(
                          fontSize: context.fit(14),
                          fontWeight: p.$1 == _period
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: p.$1 == _period
                              ? AppColors.blue
                              : AppColors.text)),
                ),
                if (p.$1 == _period)
                  const Icon(Icons.check_rounded,
                      size: 18, color: AppColors.blue),
              ]),
            ),
        ],
        child: child,
      );

  Widget _periodDropdown() {
    final label = _periods.firstWhere((p) => p.$1 == _period).$2;
    return _periodMenu(
      tooltip: 'Select period',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(label,
                key: ValueKey(label),
                style: TextStyle(
                    fontSize: context.fit(13),
                    fontWeight: FontWeight.w600,
                    color: AppColors.text)),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
        ]),
      ),
    );
  }

  // ───────────── content ─────────────

  Widget _tabBody(DistributorReport d) {
    final gap = SizedBox(height: context.fit(16));
    final Widget body;
    switch (_tab) {
      case 0:
        body = _overview(d);
        break;
      case 1:
        body = Column(children: [
          _retailerTrend(d),
          gap,
          _retailerSales(d),
          gap,
          _retailerDue(d),
        ]);
        break;
      case 2:
        body = Column(children: [
          _productPerformance(d),
          gap,
          _products(d, 'Top 10 Products'),
        ]);
        break;
      case 3:
        body = _campaigns(d);
        break;
      default:
        body = _salesforce(d);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      body,
      if (d.warnings.isNotEmpty) ...[
        gap,
        for (final w in d.warnings)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline,
                  size: context.fit(14), color: AppColors.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(w,
                    style: TextStyle(
                        fontSize: context.fit(12), color: AppColors.muted)),
              ),
            ]),
          ),
      ],
    ]);
  }

  Widget _overview(DistributorReport d) {
    final r = d.topRetailersBySales.isEmpty ? null : d.topRetailersBySales.first;
    final o = d.topRetailersByOutstanding.isEmpty
        ? null
        : d.topRetailersByOutstanding.first;
    final p = d.fastestProducts.isEmpty ? null : d.fastestProducts.first;
    final c = d.topCampaigns.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ResponsiveGrid(
        minTile: 150,
        minColumns: 2,
        maxColumns: 4,
        children: [
          _TopCard(Icons.storefront_outlined, 'Top Retailer Sales',
              r?.name ?? '—', r == null ? 'No data' : _inr(r.totalSales), _cBlue),
          _TopCard(
              Icons.account_balance_wallet_outlined,
              'Top Outstanding',
              o?.name ?? '—',
              o == null ? 'No data' : _inr(o.outstandingAmount),
              _cRed),
          _TopCard(
              Icons.inventory_2_outlined,
              'Top Products',
              p?.name ?? '—',
              p == null ? 'No data' : '${_qty(p.totalQuantity)} units',
              _cGreen),
          _TopCard(Icons.campaign_outlined, 'Active Campaign', '$c',
              c == 1 ? '1 campaign' : '$c campaigns', _cOrange),
        ],
      ),
      SizedBox(height: context.fit(16)),
      _Card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('Monthly Sales Trend',
                  style: TextStyle(
                      fontSize: context.fit(17),
                      fontWeight: FontWeight.w700,
                      color: AppColors.text)),
            ),
            _periodDropdown(),
          ]),
          SizedBox(height: context.fit(14)),
          d.months.isEmpty
              ? const _Empty()
              : _LineChart(
                  labels: [for (final m in d.months) m.label.split(' ').first],
                  values: [for (final m in d.months) m.sales],
                  color: _cBlue,
                ),
        ]),
      ),
      SizedBox(height: context.fit(16)),
      _products(d, 'Fast Selling Products'),
    ]);
  }

  SizedBox _gap() => SizedBox(height: context.fit(16));

  // ───────────── Retailer tab ─────────────

  Widget _retailerTrend(DistributorReport d) => _Section(
        title: 'Sales vs Outstanding',
        legend: const [('Sales', _cBlue), ('Outstanding', _cRed)],
        child: d.months.isEmpty
            ? const _Empty()
            : _MultiLineChart(
                labels: [for (final m in d.months) m.label.split(' ').first],
                series: [
                  _Series('Sales', [for (final m in d.months) m.sales], _cBlue),
                  _Series('Outstanding',
                      [for (final m in d.months) m.outstanding], _cRed),
                ],
                format: _short,
              ),
      );

  Widget _retailerSales(DistributorReport d) => _Section(
        title: 'Top 10 Retailers by Sales',
        child: d.topRetailersBySales.isEmpty
            ? const _Empty()
            : _rankList([
                for (final r in d.topRetailersBySales.take(10))
                  _RankData(
                    r.name,
                    [
                      if (r.city != null) r.city!,
                      '${r.orderCount} orders',
                    ].join(' · '),
                    _inr(r.totalSales),
                    r.totalSales,
                  ),
              ], _cBlue),
      );

  Widget _retailerDue(DistributorReport d) => _Section(
        title: 'Top 10 Retailers by Outstanding',
        child: d.topRetailersByOutstanding.isEmpty
            ? const _Empty()
            : _rankList([
                for (final r in d.topRetailersByOutstanding.take(10))
                  _RankData(
                    r.name,
                    [
                      if (r.city != null) r.city!,
                      '${r.unpaidInvoices} unpaid',
                    ].join(' · '),
                    _inr(r.outstandingAmount),
                    r.outstandingAmount,
                  ),
              ], _cRed),
      );

  // ───────────── Products tab (+ Overview list) ─────────────

  Widget _productPerformance(DistributorReport d) {
    const title = 'Product Sales Performance';
    final rows = d.productMonthlySales;
    if (rows.isEmpty) return const _Section(title: title, child: _Empty());

    final totals = <int, double>{};
    final names = <int, String>{};
    for (final r in rows) {
      totals[r.productId] = (totals[r.productId] ?? 0) + r.revenue;
      names[r.productId] = r.name;
    }
    final top = (totals.keys.toList()
          ..sort((a, b) => totals[b]!.compareTo(totals[a]!)))
        .take(5)
        .toList();
    final months = {for (final r in rows) r.month}.toList()..sort();
    const palette = [_cBlue, _cGreen, _cOrange, _cRed, _cPurple];

    final series = <_Series>[
      for (var i = 0; i < top.length; i++)
        _Series(
          names[top[i]] ?? 'Product',
          [
            for (final m in months)
              rows
                  .where((r) => r.productId == top[i] && r.month == m)
                  .fold<double>(0, (sum, r) => sum + r.revenue),
          ],
          palette[i % palette.length],
        ),
    ];

    return _Section(
      title: title,
      subtitle: 'Top ${series.length} by revenue',
      legend: [for (final x in series) (x.name, x.color)],
      child: _MultiLineChart(
        labels: [for (final m in months) _monthShort(m)],
        series: series,
        format: _short,
      ),
    );
  }

  Widget _products(DistributorReport d, String title) => _Section(
        title: title,
        child: d.fastestProducts.isEmpty
            ? const _Empty()
            : _rankList([
                for (final p in d.fastestProducts.take(10))
                  _RankData(
                    p.name,
                    '${_qty(p.totalQuantity)} units · ${p.orderCount} orders',
                    _inr(p.totalRevenue),
                    p.totalQuantity,
                  ),
              ], _cGreen),
      );

  // ───────────── Campaign tab ─────────────

  Widget _campaigns(DistributorReport d) {
    final s = d.campaignSummary;
    final total = s.total > 0 ? s.total : d.topCampaigns.length;
    final byViews = d.topCampaigns.every((c) => c.revenue <= 0);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ResponsiveGrid(
        minTile: 96,
        minColumns: 3,
        maxColumns: 3,
        spacing: 10,
        children: [
          _StatCard(Icons.campaign_outlined, 'Campaign', '$total', _cOrange),
          _StatCard(Icons.visibility_outlined, 'Views',
              _short(s.views.toDouble()), _cBlue),
          _StatCard(Icons.currency_rupee_rounded, 'Revenue',
              '₹${_short(s.revenue)}', _cGreen),
        ],
      ),
      _gap(),
      _Section(
        title: 'Campaign Revenue by Brands',
        child: d.campaignRevenueByBrand.isEmpty
            ? const _Empty()
            : _rankList([
                for (final b in d.campaignRevenueByBrand.take(10))
                  _RankData(
                    b.brand,
                    b.campaigns == 1 ? '1 campaign' : '${b.campaigns} campaigns',
                    _inr(b.revenue),
                    b.revenue,
                  ),
              ], _cGreen),
      ),
      _gap(),
      _Section(
        title: 'Top 10 Active Campaigns',
        child: d.topCampaigns.isEmpty
            ? const _Empty()
            : _rankList([
                for (final c in d.topCampaigns.take(10))
                  _RankData(
                    c.displayName,
                    [
                      if (c.brand.isNotEmpty && c.brand != 'Unknown') c.brand,
                      '${_short(c.views.toDouble())} views',
                      if (c.type.isNotEmpty) c.type,
                    ].join(' · '),
                    _inr(c.revenue),
                    byViews ? c.views.toDouble() : c.revenue,
                  ),
              ], _cOrange),
      ),
    ]);
  }

  Widget _rankList(List<_RankData> items, Color color) {
    final max = items.fold<double>(0, (m, e) => e.weight > m ? e.weight : m);
    return Column(children: [
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) const Divider(height: 18, color: AppColors.border),
        _RankRow(i + 1, items[i], max <= 0 ? 0 : items[i].weight / max, color),
      ],
    ]);
  }

  // ───────────── Salesforce tab ─────────────

  Widget _salesforce(DistributorReport d) {
    final f = d.salesforce;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ResponsiveGrid(
        minTile: 150,
        minColumns: 2,
        maxColumns: 4,
        children: [
          _StatCard(Icons.pin_drop_outlined, 'Visits', '${f.totalVisits}',
              _cBlue),
          _StatCard(Icons.payments_outlined, 'Collections',
              '₹${_short(f.totalCollection)}', _cGreen),
          _StatCard(Icons.badge_outlined, 'Salesman', '${f.totalSalesmen}',
              _cOrange),
          _StatCard(Icons.receipt_long_outlined, 'Orders',
              '${f.totalSalesmanOrders}', _cPurple),
        ],
      ),
      _gap(),
      _salesTrend(d),
      _gap(),
      _Section(
        title: 'Top 10 Salesman',
        child: d.topSalesmen.isEmpty
            ? const _Empty()
            : _rankList([
                for (final s in d.topSalesmen.take(10))
                  _RankData(
                    s.name,
                    [
                      '${s.totalOrders} orders',
                      '${s.totalVisits} visits',
                      if (s.totalCollection > 0)
                        'Coll. ${_inr(s.totalCollection)}',
                    ].join(' · '),
                    _inr(s.totalRevenue),
                    s.totalRevenue,
                  ),
              ], _cOrange),
      ),
    ]);
  }

  Widget _salesTrend(DistributorReport d) {
    final m = d.monthlySalesmanPerformance;
    final List<_Series> series = _trendCounts
        ? [
            _Series('Orders', [for (final e in m) e.orders.toDouble()], _cBlue),
            _Series(
                'Visits', [for (final e in m) e.visits.toDouble()], _cOrange),
          ]
        : [
            _Series('Revenue', [for (final e in m) e.revenue], _cBlue),
            _Series('Collection', [for (final e in m) e.collection], _cGreen),
          ];

    return _Section(
      title: 'Performance Trends',
      legend: [for (final x in series) (x.name, x.color)],
      child: m.isEmpty
          ? const _Empty()
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                _Chip(
                  label: 'Revenue · Collection',
                  selected: !_trendCounts,
                  onTap: () => setState(() => _trendCounts = false),
                ),
                _Chip(
                  label: 'Orders · Visits',
                  selected: _trendCounts,
                  onTap: () => setState(() => _trendCounts = true),
                ),
              ]),
              SizedBox(height: context.fit(14)),
              _MultiLineChart(
                labels: [for (final e in m) e.label.split(' ').first],
                series: series,
                format: _short,
              ),
            ]),
    );
  }
}

// ───────────── small widgets ─────────────

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Chip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? AppColors.blue : AppColors.card,
        shape: StadiumBorder(
          side: BorderSide(
              color: selected ? AppColors.blue : AppColors.border),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
                horizontal: context.fit(18), vertical: context.fit(9)),
            child: Text(label,
                style: TextStyle(
                    fontSize: context.fit(14),
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.text)),
          ),
        ),
      );
}

class _Card extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const _Card({required this.child, this.padding = const EdgeInsets.all(14)});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: child,
      );
}

class _TopCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String title;
  final String value;
  final Color color;
  const _TopCard(this.icon, this.label, this.title, this.value, this.color);

  @override
  Widget build(BuildContext context) => _Card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: EdgeInsets.all(context.fit(10)),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: context.fit(24)),
          ),
          SizedBox(height: context.fit(10)),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: context.fit(13), color: AppColors.muted)),
          const SizedBox(height: 2),
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: context.fit(17),
                  fontWeight: FontWeight.w800,
                  color: AppColors.text)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                maxLines: 1,
                style: TextStyle(
                    fontSize: context.fit(14),
                    fontWeight: FontWeight.w600,
                    color: color)),
          ),
        ]),
      );
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  const _StatCard(this.icon, this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => _Card(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: EdgeInsets.all(context.fit(8)),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: context.fit(20)),
          ),
          SizedBox(height: context.fit(10)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                maxLines: 1,
                style: TextStyle(
                    fontSize: context.fit(20),
                    fontWeight: FontWeight.w800,
                    color: AppColors.text)),
          ),
          const SizedBox(height: 2),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: context.fit(12.5), color: AppColors.muted)),
        ]),
      );
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  const _MiniStat(this.label, this.value);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                maxLines: 1,
                style: TextStyle(
                    fontSize: context.fit(17),
                    fontWeight: FontWeight.w700,
                    color: AppColors.text)),
          ),
          const SizedBox(height: 2),
          Text(label,
              style: TextStyle(
                  fontSize: context.fit(12), color: AppColors.muted)),
        ]),
      );
}

class _Section extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<(String, Color)> legend;
  final Widget child;
  const _Section({
    required this.title,
    required this.child,
    this.subtitle,
    this.legend = const [],
  });

  @override
  Widget build(BuildContext context) => _Card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(title,
                  style: TextStyle(
                      fontSize: context.fit(17),
                      fontWeight: FontWeight.w700,
                      color: AppColors.text)),
            ),
            if (subtitle != null && subtitle!.isNotEmpty)
              Text(subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: context.fit(12), color: AppColors.muted)),
          ]),
          if (legend.isNotEmpty) ...[
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, c) => Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  for (final l in legend)
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: c.maxWidth),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                              color: l.$2,
                              borderRadius: BorderRadius.circular(3)),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(l.$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: context.fit(12),
                                  color: AppColors.muted)),
                        ),
                      ]),
                    ),
                ],
              ),
            ),
          ],
          SizedBox(height: context.fit(14)),
          child,
        ]),
      );
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: SizedBox(
          width: double.infinity,
          child: Text('No data for this period.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: context.fit(14), color: AppColors.muted)),
        ),
      );
}

class _RankData {
  final String title;
  final String subtitle;
  final String value;
  final double weight; // bar length (relative)
  const _RankData(this.title, this.subtitle, this.value, this.weight);
}

class _RankRow extends StatelessWidget {
  final int rank;
  final _RankData d;
  final double fraction; // 0..1
  final Color color;
  const _RankRow(this.rank, this.d, this.fraction, this.color);

  @override
  Widget build(BuildContext context) => Column(children: [
        Row(children: [
          Container(
            width: context.fit(28),
            height: context.fit(28),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Text('$rank',
                style: TextStyle(
                    fontSize: context.fit(13),
                    fontWeight: FontWeight.w700,
                    color: color)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: context.fit(15),
                          fontWeight: FontWeight.w700,
                          color: AppColors.text)),
                  if (d.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(d.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: context.fit(12),
                            color: AppColors.muted)),
                  ],
                ]),
          ),
          const SizedBox(width: 8),
          Text(d.value,
              style: TextStyle(
                  fontSize: context.fit(15),
                  fontWeight: FontWeight.w700,
                  color: AppColors.text)),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: fraction.clamp(0.0, 1.0),
            minHeight: 5,
            backgroundColor: color.withValues(alpha: 0.1),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ]);
}

// ───────────── line chart ─────────────

class _LineChart extends StatelessWidget {
  final List<String> labels;
  final List<double> values;
  final Color color;
  const _LineChart({
    required this.labels,
    required this.values,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    const slot = 52.0;
    return LayoutBuilder(builder: (context, c) {
      // Fit when few months, scroll sideways when many.
      final w = labels.length * slot > c.maxWidth
          ? labels.length * slot
          : c.maxWidth;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        reverse: true, // newest month visible first
        child: SizedBox(
          width: w,
          height: context.fit(200, max: 240),
          child: CustomPaint(painter: _LinePainter(labels, values, color)),
        ),
      );
    });
  }
}

class _LinePainter extends CustomPainter {
  final List<String> labels;
  final List<double> values;
  final Color color;
  _LinePainter(this.labels, this.values, this.color);

  void _text(Canvas canvas, String t, Offset center, double size, Color c) {
    final tp = TextPainter(
      text: TextSpan(
          text: t,
          style:
              TextStyle(fontSize: size, color: c, fontWeight: FontWeight.w500)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy));
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (labels.isEmpty) return;
    const top = 22.0, bottom = 22.0;
    final chartH = size.height - top - bottom;
    var maxV = 0.0;
    for (final v in values) {
      if (v > maxV) maxV = v;
    }
    if (maxV <= 0) maxV = 1;

    final base = size.height - bottom;
    canvas.drawLine(
      Offset(0, base),
      Offset(size.width, base),
      Paint()
        ..color = AppColors.border
        ..strokeWidth = 1,
    );

    final n = labels.length;
    final slotW = size.width / n;
    final pts = <Offset>[
      for (var i = 0; i < n; i++)
        Offset(
          i * slotW + slotW / 2,
          base - ((i < values.length ? values[i] : 0.0) / maxV * chartH),
        ),
    ];

    if (pts.length > 1) {
      final line = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final p in pts.skip(1)) {
        line.lineTo(p.dx, p.dy);
      }
      final area = Path.from(line)
        ..lineTo(pts.last.dx, base)
        ..lineTo(pts.first.dx, base)
        ..close();
      canvas.drawPath(area, Paint()..color = color.withValues(alpha: 0.12));
      canvas.drawPath(
        line,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }

    final showValues = slotW >= 40;
    for (var i = 0; i < n; i++) {
      canvas.drawCircle(pts[i], 4, Paint()..color = color);
      canvas.drawCircle(pts[i], 2, Paint()..color = Colors.white);
      if (showValues && i < values.length && values[i] > 0) {
        _text(canvas, _short(values[i]), Offset(pts[i].dx, pts[i].dy - 18), 9,
            AppColors.muted);
      }
      _text(canvas, labels[i], Offset(i * slotW + slotW / 2, base + 5), 10.5,
          AppColors.muted);
    }
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) =>
      old.labels != labels || old.values != values || old.color != color;
}

// ───────────── multi-series line chart ─────────────

class _Series {
  final String name;
  final List<double> values;
  final Color color;
  const _Series(this.name, this.values, this.color);
}

const double _chartTop = 22;
const double _chartBottom = 24;

void _drawText(Canvas canvas, String t, Offset o, double size, Color c,
    {bool rightAlign = false, bool centerX = false, bool centerY = false}) {
  final tp = TextPainter(
    text: TextSpan(
        text: t,
        style: TextStyle(fontSize: size, color: c, fontWeight: FontWeight.w500)),
    textDirection: TextDirection.ltr,
  )..layout();
  var dx = o.dx;
  if (rightAlign) dx -= tp.width;
  if (centerX) dx -= tp.width / 2;
  final dy = centerY ? o.dy - tp.height / 2 : o.dy;
  tp.paint(canvas, Offset(dx, dy));
}

/// Several lines on one shared scale. Fixed y-axis on the left, plot scrolls
/// sideways when there are many months.
class _MultiLineChart extends StatelessWidget {
  final List<String> labels;
  final List<_Series> series;
  final String Function(double) format;
  const _MultiLineChart({
    required this.labels,
    required this.series,
    required this.format,
  });

  @override
  Widget build(BuildContext context) {
    const slot = 56.0;
    const axisW = 40.0;
    var maxV = 0.0;
    for (final s in series) {
      for (final v in s.values) {
        if (v > maxV) maxV = v;
      }
    }
    if (maxV <= 0) maxV = 1;
    final h = context.fit(210, max: 250);

    return LayoutBuilder(builder: (context, c) {
      final avail = c.maxWidth - axisW;
      final w = labels.length * slot > avail ? labels.length * slot : avail;
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: axisW,
          height: h,
          child: CustomPaint(painter: _AxisPainter(maxV, format)),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true, // newest month visible first
            child: SizedBox(
              width: w,
              height: h,
              child: CustomPaint(
                  painter: _MultiLinePainter(labels, series, maxV)),
            ),
          ),
        ),
      ]);
    });
  }
}

class _AxisPainter extends CustomPainter {
  final double maxV;
  final String Function(double) format;
  _AxisPainter(this.maxV, this.format);

  @override
  void paint(Canvas canvas, Size size) {
    final chartH = size.height - _chartTop - _chartBottom;
    final base = size.height - _chartBottom;
    for (final f in const [0.0, 0.5, 1.0]) {
      _drawText(canvas, format(maxV * f), Offset(size.width - 6, base - chartH * f),
          10, AppColors.muted,
          rightAlign: true, centerY: true);
    }
  }

  @override
  bool shouldRepaint(covariant _AxisPainter old) => old.maxV != maxV;
}

class _MultiLinePainter extends CustomPainter {
  final List<String> labels;
  final List<_Series> series;
  final double maxV;
  _MultiLinePainter(this.labels, this.series, this.maxV);

  @override
  void paint(Canvas canvas, Size size) {
    final n = labels.length;
    if (n == 0) return;
    final chartH = size.height - _chartTop - _chartBottom;
    final base = size.height - _chartBottom;

    final grid = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    for (final f in const [0.0, 0.5, 1.0]) {
      final y = base - chartH * f;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final slotW = size.width / n;
    for (final s in series) {
      final pts = <Offset>[
        for (var i = 0; i < n; i++)
          Offset(
            i * slotW + slotW / 2,
            base - ((i < s.values.length ? s.values[i] : 0.0) / maxV * chartH),
          ),
      ];
      if (pts.length > 1) {
        final line = Path()..moveTo(pts.first.dx, pts.first.dy);
        for (final p in pts.skip(1)) {
          line.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(
          line,
          Paint()
            ..color = s.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round,
        );
      }
      for (final p in pts) {
        canvas.drawCircle(p, 4, Paint()..color = s.color);
        canvas.drawCircle(p, 2, Paint()..color = Colors.white);
      }
    }

    for (var i = 0; i < n; i++) {
      _drawText(canvas, labels[i], Offset(i * slotW + slotW / 2, base + 6), 10.5,
          AppColors.muted,
          centerX: true);
    }
  }

  @override
  bool shouldRepaint(covariant _MultiLinePainter old) =>
      old.labels != labels || old.series != series || old.maxV != maxV;
} 