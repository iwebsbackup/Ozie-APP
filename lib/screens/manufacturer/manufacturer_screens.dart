import 'dart:async';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/profile_service.dart';
import '../../core/router.dart';
import '../../widgets/app_widgets.dart';
import '../change_password_screen.dart';
import '../distributor/distributor_profile_widgets.dart';
import '../distributor/distributor_widgets.dart' show ErrorView, StatusPill, kAmber;
import '../invoice_webview_screen.dart';
import '../notifications_screen.dart';
import '../orderbox_screen.dart';
import '../profile_screen.dart';
import 'manufacturer_models.dart';
import 'manufacturer_service.dart';

const Color _kMfgBlue = AppColors.blue;
const Color _kMfgTeal = Color(0xFF0D9488);
const Color _kMfgGreen = Color(0xFF10B981);
const Color _kMfgPurple = Color(0xFF7C3AED);
const Color _kMfgRed = Color(0xFFEF4444);

Color _statusBadgeColor(String status) {
  final s = status.trim().toLowerCase();
  if (s == 'paid' || s == 'received' || s == 'delivered' || s == 'available' || s == 'active') {
    return _kMfgGreen;
  }
  if (s == 'dispatched' || s == 'approved') {
    return _kMfgBlue;
  }
  if (s == 'pending' || s == 'ready' || s == 'upcoming' || s == 'partial') {
    return kAmber;
  }
  if (s == 'failed' || s == 'rejected' || s == 'unavailable' || s == 'cancelled') {
    return _kMfgRed;
  }
  return _kMfgPurple;
}

/// Opens the order invoice inside [InvoiceWebViewScreen].
void openManufacturerInvoice(
  BuildContext context,
  ManufacturerDistributorOrder order,
) {
  final url = order.invoiceUrl.trim();
  if (url.isEmpty) return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => InvoiceWebViewScreen(
        invoiceId: order.invoiceNumber.isNotEmpty
            ? order.invoiceNumber
            : '${order.orderId}',
        url: url,
      ),
    ),
  );
}

/// Opens a bottom sheet showing order metadata + line items fetched from
/// `v1/manufacturer/orders?order_id=...` or `v1/manufacturer/dispatch-orders`.
Future<void> showManufacturerOrderDetailSheet(
  BuildContext context, {
  required ManufacturerDistributorOrder order,
  String? dispatchTab,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _ManufacturerOrderDetailSheet(
      initialOrder: order,
      dispatchTab: dispatchTab,
    ),
  );
}

class _ManufacturerOrderDetailSheet extends StatefulWidget {
  final ManufacturerDistributorOrder initialOrder;
  final String? dispatchTab;

  const _ManufacturerOrderDetailSheet({
    required this.initialOrder,
    this.dispatchTab,
  });

  @override
  State<_ManufacturerOrderDetailSheet> createState() =>
      _ManufacturerOrderDetailSheetState();
}

class _ManufacturerOrderDetailSheetState
    extends State<_ManufacturerOrderDetailSheet> {
  ManufacturerOrderDetailData? _detail;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await ManufacturerService.getOrderDetail(
      widget.initialOrder.orderId,
      dispatchTab: widget.dispatchTab,
    );
    if (!mounted) return;
    setState(() {
      _detail = res;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final o = _detail?.order ?? widget.initialOrder;
    final items = _detail?.items ?? const <ManufacturerOrderLineItem>[];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          14,
          16,
          16 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    o.displayCode,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                    ),
                  ),
                ),
                if (o.invoiceUrl.isNotEmpty)
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      openManufacturerInvoice(context, o);
                    },
                    icon: const Icon(Icons.receipt_long_outlined, size: 17),
                    label: const Text('View Invoice'),
                  ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            if (o.distributorName.isNotEmpty)
              Text(
                o.city.isNotEmpty
                    ? '${o.distributorName} • ${o.city}'
                    : o.distributorName,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (o.orderStatus.isNotEmpty)
                  StatusPill(
                    label: o.orderStatus,
                    color: _statusBadgeColor(o.orderStatus),
                  ),
                if (o.paymentStatus.isNotEmpty)
                  StatusPill(
                    label: o.paymentStatus,
                    color: _statusBadgeColor(o.paymentStatus),
                  ),
                StatusPill(
                  label: formatInr(o.amount),
                  color: _kMfgBlue,
                ),
              ],
            ),
            const Divider(height: 22),
            const Text(
              'Order Items',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 8),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No line items returned for this order.',
                  style: TextStyle(fontSize: 13, color: AppColors.muted),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final it = items[i];
                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.bg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  it.productName,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.text,
                                  ),
                                ),
                                if (it.productCode.isNotEmpty)
                                  Text(
                                    it.productCode,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.muted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            'Qty ${it.quantity}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.text,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            formatInr(it.lineTotal),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MfgSummaryMetric {
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String label;
  final String value;

  const _MfgSummaryMetric({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.label,
    required this.value,
  });
}

Widget _buildMfgKpiGrid(List<_MfgSummaryMetric> items) => GridView.count(
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.38,
      children: [
        for (final m in items)
          Container(
            padding: const EdgeInsets.all(14),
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
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: m.iconBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(m.icon, size: 18, color: m.iconColor),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        m.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                          height: 1.25,
                          color: AppColors.muted,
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
                    m.value,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );

Widget _buildMfgFilterPills({
  required List<(String key, String label)> filters,
  required String selectedKey,
  required Map<String, int> counts,
  required ValueChanged<String> onSelect,
}) =>
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (key, label) in filters)
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => onSelect(key),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: key == selectedKey ? _kMfgBlue : AppColors.card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: key == selectedKey ? _kMfgBlue : AppColors.border,
                ),
              ),
              child: Text(
                counts.containsKey(key) ? '$label (${counts[key]})' : label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: key == selectedKey ? Colors.white : AppColors.text,
                ),
              ),
            ),
          ),
      ],
    );

Widget _solidUppercasePill(String text, Color bg, {Color fg = Colors.white}) =>
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
          color: fg,
        ),
      ),
    );

String _formatOrderDisplayDate(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return '-';
  if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(s)) return formatDate(s);
  return s;
}

/// Distributor Purchase Orders register backed by `GET v1/manufacturer/orders`.
class ManufacturerOrdersScreen extends StatefulWidget {
  final String initialFilter;
  final List<ManufacturerDistributorOrder> initialOrders;

  const ManufacturerOrdersScreen({
    super.key,
    this.initialFilter = 'all',
    this.initialOrders = const [],
  });

  @override
  State<ManufacturerOrdersScreen> createState() =>
      _ManufacturerOrdersScreenState();
}

class _ManufacturerOrdersScreenState extends State<ManufacturerOrdersScreen> {
  static const List<(String key, String label)> _filters = [
    ('all', 'All'),
    ('paid', 'Paid'),
    ('pending', 'Pending'),
  ];

  late String _status = const {'all', 'paid', 'pending'}
          .contains(widget.initialFilter.trim().toLowerCase())
      ? widget.initialFilter.trim().toLowerCase()
      : 'all';
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _hScroll = ScrollController();

  ManufacturerOrdersPage _pageData = const ManufacturerOrdersPage();
  List<ManufacturerDistributorOrder> _orders = [];
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialOrders.isNotEmpty) {
      _orders = widget.initialOrders;
    }
    _load();
  }

  @override
  void dispose() {
    _hScroll.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _page = 1;
    });
    try {
      final res = await ManufacturerService.getOrdersPage(
        status: _status,
        search: _searchCtrl.text,
        page: 1,
        fetchAll: true,
      );
      if (!mounted) return;
      setState(() {
        _pageData = res;
        _page = res.page;
        _orders = res.orders.isNotEmpty ||
                _searchCtrl.text.trim().isNotEmpty ||
                _status != 'all'
            ? res.orders
            : widget.initialOrders;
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
      setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    try {
      final next = _page + 1;
      final res = await ManufacturerService.getOrdersPage(
        status: _status,
        search: _searchCtrl.text,
        page: next,
      );
      if (!mounted) return;
      setState(() {
        _page = next;
        _pageData = res;
        _orders = [..._orders, ...res.orders];
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    final metrics = [
      _MfgSummaryMetric(
        icon: Icons.description_outlined,
        iconColor: _kMfgBlue,
        iconBg: const Color(0xFFEFF6FF),
        label: 'TOTAL INVOICES',
        value: '${_pageData.totalInvoices}',
      ),
      _MfgSummaryMetric(
        icon: Icons.inventory_2_outlined,
        iconColor: kAmber,
        iconBg: const Color(0xFFFEF3C7),
        label: 'TOTAL CASES',
        value: _pageData.totalCases.toStringAsFixed(0),
      ),
      _MfgSummaryMetric(
        icon: Icons.check_circle_outline_rounded,
        iconColor: _kMfgGreen,
        iconBg: const Color(0xFFECFDF5),
        label: 'PAID INVOICES',
        value: '${_pageData.paidInvoices}',
      ),
      _MfgSummaryMetric(
        icon: Icons.currency_rupee_rounded,
        iconColor: _kMfgTeal,
        iconBg: const Color(0xFFF0FDFA),
        label: 'REALIZED VALUE',
        value: formatInr(_pageData.realizedValue, decimals: false),
      ),
    ];

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Distributor Purchase Orders',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            pad,
            8,
            pad,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            _buildMfgKpiGrid(metrics),
              const SizedBox(height: 16),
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
                    const Row(
                      children: [
                        Icon(
                          Icons.receipt_long_outlined,
                          size: 20,
                          color: _kMfgBlue,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Received Orders & Invoices',
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Click "View Invoice" to open the detailed tax invoice window.',
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _searchCtrl,
                      onSubmitted: (_) => _load(),
                      decoration: inputDecoration(
                        hint: 'Search invoice #, distributor...',
                      ).copyWith(
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                          onPressed: _load,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildMfgFilterPills(
                      filters: _filters,
                      selectedKey: _status,
                      counts: _pageData.filterCounts,
                      onSelect: (k) {
                        setState(() => _status = k);
                        _load();
                      },
                    ),
                    const SizedBox(height: 14),
                    if (_loading && _orders.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 32),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_error != null && _orders.isEmpty)
                      ErrorView(message: _error!, onRetry: _load)
                    else if (_orders.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Text(
                            'No distributor invoices found for the selected filter.',
                            style: TextStyle(fontSize: 13.5, color: AppColors.muted),
                          ),
                        ),
                      )
                    else ...[
                      _ordersTable(context, _orders),
                      if (_pageData.hasMore) ...[
                        const SizedBox(height: 12),
                        Center(
                          child: OutlinedButton(
                            onPressed: _loadingMore ? null : _loadMore,
                            child: Text(
                              _loadingMore ? 'Loading...' : 'Load more orders',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
  }

  Widget _ordersTable(
    BuildContext context,
    List<ManufacturerDistributorOrder> rows,
  ) {
    return _horizontalTableScroll(
      context: context,
      controller: _hScroll,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 660),
        child: Table(
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          columnWidths: const {
            0: FixedColumnWidth(116),
            1: FixedColumnWidth(120),
            2: FixedColumnWidth(110),
            3: FixedColumnWidth(84),
            4: FixedColumnWidth(96),
            5: FixedColumnWidth(96),
            6: FixedColumnWidth(116),
          },
          border: const TableBorder(
            horizontalInside: BorderSide(color: AppColors.border, width: 0.8),
            top: BorderSide(color: AppColors.border, width: 0.8),
            bottom: BorderSide(color: AppColors.border, width: 0.8),
          ),
          children: [
              const TableRow(
                decoration: BoxDecoration(color: Color(0xFFF8FAFC)),
                children: [
                  _TableHead('Invoice Number'),
                  _TableHead('Distributor'),
                  _TableHead('Order Date'),
                  _TableHead('Total Cases'),
                  _TableHead('Amount'),
                  _TableHead('Status'),
                  _TableHead('Action'),
                ],
              ),
              for (final o in rows)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      child: InkWell(
                        onTap: () => showManufacturerOrderDetailSheet(
                          context,
                          order: o,
                        ),
                        child: Text(
                          o.invoiceNumber.isNotEmpty
                              ? o.invoiceNumber
                              : o.displayCode.replaceFirst('#', ''),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: _kMfgBlue,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            o.distributorName.isNotEmpty
                                ? o.distributorName
                                : '-',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                          if (o.city.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.location_on_outlined,
                                  size: 13,
                                  color: AppColors.muted,
                                ),
                                const SizedBox(width: 2),
                                Flexible(
                                  child: Text(
                                    o.city,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      child: Text(
                        _formatOrderDisplayDate(o.createdAt),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      child: Text(
                        '${o.totalCases.toStringAsFixed(0)} Cases',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      child: Text(
                        formatInr(o.amount),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 12,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _solidUppercasePill(
                          o.paymentStatus.isNotEmpty
                              ? o.paymentStatus
                              : 'Pending',
                          o.paymentStatus.toLowerCase() == 'paid'
                              ? _kMfgGreen
                              : const Color(0xFFF59E0B),
                          fg: o.paymentStatus.toLowerCase() == 'paid'
                              ? Colors.white
                              : AppColors.text,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 10,
                      ),
                      child: FilledButton(
                        onPressed: o.invoiceUrl.isNotEmpty
                            ? () => openManufacturerInvoice(context, o)
                            : () => showManufacturerOrderDetailSheet(
                                  context,
                                  order: o,
                                ),
                        style: FilledButton.styleFrom(
                          backgroundColor: _kMfgBlue,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.receipt_long_outlined,
                              size: 15,
                              color: Colors.white,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              o.invoiceUrl.isNotEmpty ? 'View\nInvoice' : 'Details',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                height: 1.1,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      );
  }
}

/// Wraps wide horizontal tables so the system bottom inset never shifts the
/// horizontal scrollbar upward onto the last table row, and reserves a clean
/// bottom gutter beneath the table border for the scrollbar thumb.
Widget _horizontalTableScroll({
  required BuildContext context,
  required ScrollController controller,
  required Widget child,
}) =>
    MediaQuery.removePadding(
      context: context,
      removeTop: true,
      removeBottom: true,
      child: Scrollbar(
        controller: controller,
        thumbVisibility: true,
        scrollbarOrientation: ScrollbarOrientation.bottom,
        child: SingleChildScrollView(
          controller: controller,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 14),
          child: child,
        ),
      ),
    );

class _TableHead extends StatelessWidget {
  final String label;
  const _TableHead(this.label);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
      );
}

/// Ready to Dispatch screen backed by `GET/POST v1/manufacturer/dispatch-orders`.
class ManufacturerDispatchOrdersScreen extends StatefulWidget {
  final String initialTab;

  const ManufacturerDispatchOrdersScreen({
    super.key,
    this.initialTab = 'distributor',
  });

  @override
  State<ManufacturerDispatchOrdersScreen> createState() =>
      _ManufacturerDispatchOrdersScreenState();
}

class _ManufacturerDispatchOrdersScreenState
    extends State<ManufacturerDispatchOrdersScreen> {
  static const List<(String key, String label)> _paymentFilters = [
    ('all', 'All'),
    ('paid', 'Paid'),
    ('pending', 'Pending'),
  ];

  late String _tab = widget.initialTab;
  String _paymentStatus = 'all';
  bool _didAutoSelectTab = false;
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _hScroll = ScrollController();

  ManufacturerDispatchPage _pageData = const ManufacturerDispatchPage();
  List<ManufacturerDistributorOrder> _orders = [];
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  int? _dispatchingId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _hScroll.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _page = 1;
    });
    try {
      var res = await ManufacturerService.getDispatchOrdersPage(
        tab: _tab,
        paymentStatus: _paymentStatus,
        search: _searchCtrl.text,
        page: 1,
        fetchAll: true,
      );
      if (!mounted) return;
      if (!_didAutoSelectTab &&
          widget.initialTab == 'distributor' &&
          _tab == 'distributor' &&
          res.orders.isEmpty &&
          _searchCtrl.text.trim().isEmpty &&
          _paymentStatus == 'all') {
        ManufacturerDispatchTabInfo? nonEmpty;
        for (final t in res.tabs) {
          if (t.key != _tab && t.count > 0) {
            nonEmpty = t;
            break;
          }
        }
        _didAutoSelectTab = true;
        if (nonEmpty != null) {
          _tab = nonEmpty.key;
          res = await ManufacturerService.getDispatchOrdersPage(
            tab: _tab,
            paymentStatus: _paymentStatus,
            search: _searchCtrl.text,
            page: 1,
            fetchAll: true,
          );
          if (!mounted) return;
        }
      } else {
        _didAutoSelectTab = true;
      }
      setState(() {
        _pageData = res;
        _page = res.page;
        _orders = res.orders;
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
        _error = 'Could not load dispatch queue.';
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    try {
      final next = _page + 1;
      final res = await ManufacturerService.getDispatchOrdersPage(
        tab: _tab,
        paymentStatus: _paymentStatus,
        search: _searchCtrl.text,
        page: next,
      );
      if (!mounted) return;
      setState(() {
        _page = next;
        _pageData = res;
        _orders = [..._orders, ...res.orders];
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _handleDispatch(ManufacturerDistributorOrder order) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Dispatch Order'),
        content: Text('Mark ${order.displayCode} as dispatched?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Dispatch'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;

    setState(() => _dispatchingId = order.orderId);
    try {
      final msg = await ManufacturerService.dispatchOrder(
        tab: _tab,
        orderId: order.orderId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg)));
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _dispatchingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    final tabs = _pageData.tabs.isNotEmpty
        ? _pageData.tabs
        : const [
            ManufacturerDispatchTabInfo(
              key: 'distributor',
              title: 'Distributor Orders',
            ),
            ManufacturerDispatchTabInfo(
              key: 'retailer',
              title: 'Retailer Orders',
            ),
            ManufacturerDispatchTabInfo(
              key: 'schemes',
              title: 'Paper Schemes',
            ),
          ];

    final metrics = [
      _MfgSummaryMetric(
        icon: Icons.local_shipping_outlined,
        iconColor: const Color(0xFFF97316),
        iconBg: const Color(0xFFFFF7ED),
        label: 'ORDERS TO DISPATCH',
        value: '${_pageData.openOrders}',
      ),
      _MfgSummaryMetric(
        icon: Icons.inventory_2_outlined,
        iconColor: kAmber,
        iconBg: const Color(0xFFFEF3C7),
        label: 'TOTAL CASES',
        value: _pageData.totalCases.toStringAsFixed(0),
      ),
      _MfgSummaryMetric(
        icon: Icons.currency_rupee_rounded,
        iconColor: _kMfgBlue,
        iconBg: const Color(0xFFEFF6FF),
        label: 'ORDER VALUE',
        value: formatInr(_pageData.orderValue, decimals: false),
      ),
      _MfgSummaryMetric(
        icon: Icons.check_circle_outline_rounded,
        iconColor: _kMfgGreen,
        iconBg: const Color(0xFFECFDF5),
        label: 'PAID ORDERS',
        value: '${_pageData.paidOrders}',
      ),
    ];

    final currentTabTitle = tabs
        .firstWhere(
          (t) => t.key == _tab,
          orElse: () => const ManufacturerDispatchTabInfo(
            key: 'distributor',
            title: 'Distributor Orders',
          ),
        )
        .title;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Dispatch Management',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            pad,
            8,
            pad,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < tabs.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('${tabs[i].title} (${tabs[i].count})'),
                      selected: tabs[i].key == _tab,
                      showCheckmark: false,
                      onSelected: (_) {
                        setState(() => _tab = tabs[i].key);
                        _load();
                      },
                        selectedColor: _kMfgBlue,
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: tabs[i].key == _tab
                              ? Colors.white
                              : AppColors.text,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _buildMfgKpiGrid(metrics),
              const SizedBox(height: 16),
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
                      children: [
                        const Icon(
                          Icons.local_shipping_outlined,
                          size: 20,
                          color: Color(0xFFF97316),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            currentTabTitle,
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Dispatch queue for the selected tab. Payment status is shown separately from dispatch status.',
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _searchCtrl,
                      onSubmitted: (_) => _load(),
                      decoration: inputDecoration(
                        hint: 'Search distributor, city, invoice...',
                      ).copyWith(
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                          onPressed: _load,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildMfgFilterPills(
                      filters: _paymentFilters,
                      selectedKey: _paymentStatus,
                      counts: const {},
                      onSelect: (k) {
                        setState(() => _paymentStatus = k);
                        _load();
                      },
                    ),
                    const SizedBox(height: 14),
                    if (_loading && _orders.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 32),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_error != null && _orders.isEmpty)
                      ErrorView(message: _error!, onRetry: _load)
                    else if (_orders.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Text(
                            'No open dispatch records found in this tab.',
                            style: TextStyle(fontSize: 13.5, color: AppColors.muted),
                          ),
                        ),
                      )
                    else ...[
                      _dispatchTable(context, _orders),
                      if (_pageData.hasMore) ...[
                        const SizedBox(height: 12),
                        Center(
                          child: OutlinedButton(
                            onPressed: _loadingMore ? null : _loadMore,
                            child: Text(
                              _loadingMore ? 'Loading...' : 'Load more records',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
  }

  Widget _dispatchTable(
    BuildContext context,
    List<ManufacturerDistributorOrder> rows,
  ) {
    return _horizontalTableScroll(
      context: context,
      controller: _hScroll,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 660),
        child: Table(
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          columnWidths: const {
            0: FixedColumnWidth(116),
            1: FixedColumnWidth(130),
            2: FixedColumnWidth(110),
            3: FixedColumnWidth(96),
            4: FixedColumnWidth(94),
            5: FixedColumnWidth(124),
          },
          border: const TableBorder(
            horizontalInside: BorderSide(color: AppColors.border, width: 0.8),
            top: BorderSide(color: AppColors.border, width: 0.8),
            bottom: BorderSide(color: AppColors.border, width: 0.8),
          ),
          children: [
              const TableRow(
                decoration: BoxDecoration(color: Color(0xFFF8FAFC)),
                children: [
                  _TableHead('Invoice / Order'),
                  _TableHead('Party'),
                  _TableHead('Order Date'),
                  _TableHead('Amount'),
                  _TableHead('Payment'),
                  _TableHead('Actions'),
                ],
              ),
              for (final o in rows)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      child: InkWell(
                        onTap: () => showManufacturerOrderDetailSheet(
                          context,
                          order: o,
                          dispatchTab: _tab,
                        ),
                        child: Text(
                          o.displayCode.replaceFirst('#', ''),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: _kMfgBlue,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            o.distributorName.isNotEmpty
                                ? o.distributorName
                                : '-',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                          if (o.city.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.location_on_outlined,
                                  size: 13,
                                  color: AppColors.muted,
                                ),
                                const SizedBox(width: 2),
                                Flexible(
                                  child: Text(
                                    o.city,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      child: Text(
                        _formatOrderDisplayDate(o.createdAt),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      child: Text(
                        formatInr(o.amount),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 12,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _solidUppercasePill(
                          o.paymentStatus.isNotEmpty
                              ? o.paymentStatus
                              : 'Pending',
                          o.paymentStatus.toLowerCase() == 'paid'
                              ? _kMfgGreen
                              : const Color(0xFFF59E0B),
                          fg: o.paymentStatus.toLowerCase() == 'paid'
                              ? Colors.white
                              : AppColors.text,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (o.canDispatch)
                            FilledButton.icon(
                              onPressed: _dispatchingId == o.orderId
                                  ? null
                                  : () => _handleDispatch(o),
                              icon: _dispatchingId == o.orderId
                                  ? const SizedBox(
                                      width: 12,
                                      height: 12,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.local_shipping_outlined,
                                      size: 14,
                                    ),
                              label: const Text('Dispatch'),
                              style: FilledButton.styleFrom(
                                backgroundColor: _kMfgBlue,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          if (o.invoiceUrl.isNotEmpty) ...[
                            if (o.canDispatch) const SizedBox(height: 6),
                            OutlinedButton(
                              onPressed: () => openManufacturerInvoice(context, o),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              child: const Text('Invoice'),
                            ),
                          ],
                          if (!o.canDispatch && o.invoiceUrl.isEmpty)
                            OutlinedButton(
                              onPressed: () => showManufacturerOrderDetailSheet(
                                context,
                                order: o,
                                dispatchTab: _tab,
                              ),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              child: const Text('Details'),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      );
  }
}

/// Shared distributor / dispatch order row tile used on Home.
class ManufacturerOrderTile extends StatelessWidget {
  final ManufacturerDistributorOrder order;
  final VoidCallback? onTap;

  const ManufacturerOrderTile({
    super.key,
    required this.order,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dateText = _formatOrderDisplayDate(order.createdAt);
    final party = order.city.isNotEmpty && order.distributorName.isNotEmpty
        ? '${order.distributorName} (${order.city})'
        : order.distributorName;

    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      order.displayCode,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatInr(order.amount),
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.calendar_today_outlined,
                        size: 13.5,
                        color: AppColors.muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        dateText,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                  if (order.orderStatus.isNotEmpty)
                    StatusPill(
                      label: order.orderStatus,
                      color: _statusBadgeColor(order.orderStatus),
                    ),
                  if (order.paymentStatus.isNotEmpty)
                    StatusPill(
                      label: order.paymentStatus,
                      color: _statusBadgeColor(order.paymentStatus),
                    ),
                  if (party.isNotEmpty)
                    Text(
                      '• $party',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

typedef ManufacturerInventoryLoader = Future<ManufacturerInventoryPage> Function({
  String inventoryType,
  int page,
  int limit,
  String search,
  String brand,
  int categoryId,
  String availabilityStatus,
  bool lowStockOnly,
});

/// Manufacturer Inventory backed by `GET/POST v1/manufacturer/inventory`.
class ManufacturerInventoryScreen extends StatefulWidget {
  final String initialBrand;
  final ManufacturerInventoryPage? initialPage;
  final ManufacturerInventoryLoader? inventoryLoader;

  const ManufacturerInventoryScreen({
    super.key,
    this.initialBrand = 'All',
    this.initialPage,
    this.inventoryLoader,
  });

  @override
  State<ManufacturerInventoryScreen> createState() =>
      _ManufacturerInventoryScreenState();
}

class _ManufacturerInventoryScreenState
    extends State<ManufacturerInventoryScreen> {
  static const List<String> _statusOptions = [
    'All',
    'Available',
    'Upcoming',
    'Unavailable',
    'Hidden',
  ];

  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scroll = ScrollController();

  String _inventoryType = 'manufacturer';
  List<ManufacturerInventoryItem> _items = [];
  List<String> _brands = [];
  List<ManufacturerInventoryCategory> _categories = [];
  ManufacturerInventoryPermissions _permissions =
      const ManufacturerInventoryPermissions();
  late String _selectedBrand =
      widget.initialBrand.trim().isEmpty ? 'All' : widget.initialBrand.trim();
  int _selectedCategoryId = 0;
  String _selectedStatus = 'All';
  bool _lowStockOnly = false;

  int _page = 1;
  int _lowStockCount = 0;
  List<ManufacturerInventoryItem> _lowStockItems = [];
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _transferBusy = false;
  int? _busyProductId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _searchCtrl.addListener(() {
      if (mounted) setState(() {});
    });
    if (widget.initialPage != null) {
      _applyPage(widget.initialPage!, reset: true);
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 220 &&
        !_loadingMore &&
        _hasMore) {
      _loadMore();
    }
  }

  int get _activeFilterCount =>
      (_selectedCategoryId > 0 ? 1 : 0) +
      (_selectedStatus != 'All' ? 1 : 0) +
      (_lowStockOnly ? 1 : 0);

  void _applyPage(ManufacturerInventoryPage res, {required bool reset}) {
    final pageItems = _lowStockOnly && res.items.isEmpty
        ? res.lowStockItems
        : res.items;
    if (reset) {
      _items = List<ManufacturerInventoryItem>.from(pageItems);
    } else {
      final seen = _items.map((e) => e.id).toSet();
      _items.addAll(pageItems.where((e) => seen.add(e.id)));
    }
    _brands = res.brands;
    if (res.categories.isNotEmpty) _categories = res.categories;
    _permissions = res.permissions;
    if (reset && res.lowStockCount > 0) {
      _lowStockCount = res.lowStockCount;
    } else if (reset && _lowStockOnly) {
      final filteredCount = res.total > 0
          ? res.total
          : (res.lowStockItems.isNotEmpty
              ? res.lowStockItems.length
              : res.items.where((item) => item.isLowStock).length);
      if (filteredCount > 0) _lowStockCount = filteredCount;
    } else if (reset && res.lowStockItems.isNotEmpty) {
      _lowStockCount = res.lowStockItems.length;
    }
    if (reset) {
      _lowStockItems = List<ManufacturerInventoryItem>.from(res.lowStockItems);
    } else if (res.lowStockItems.isNotEmpty) {
      final seenLow = _lowStockItems.map((e) => e.id).toSet();
      _lowStockItems.addAll(
        res.lowStockItems.where((e) => seenLow.add(e.id)),
      );
    }
    _page = res.page;
    _hasMore = res.hasMore;
  }

  Future<ManufacturerInventoryPage> _fetchPage(int page) {
    final loader = widget.inventoryLoader ?? ManufacturerService.getInventoryPage;
    return loader(
      inventoryType: _inventoryType,
      page: page,
      limit: 50,
      search: _searchCtrl.text,
      brand: _selectedBrand == 'All' ? '' : _selectedBrand,
      categoryId: _selectedCategoryId,
      availabilityStatus: _selectedStatus == 'All' ? '' : _selectedStatus,
      lowStockOnly: _lowStockOnly,
    );
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _page = 1;
    });
    try {
      final res = await _fetchPage(1);
      if (!mounted) return;
      setState(() {
        _applyPage(res, reset: true);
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
        _error = 'Could not load inventory.';
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    try {
      final next = _page + 1;
      final res = await _fetchPage(next);
      if (!mounted) return;
      setState(() {
        _applyPage(res, reset: false);
        _page = next;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _resetFilters() {
    _searchCtrl.clear();
    setState(() {
      _selectedBrand = 'All';
      _selectedCategoryId = 0;
      _selectedStatus = 'All';
      _lowStockOnly = false;
    });
    _load();
  }

  void _toggleLowStockFilter() {
    setState(() => _lowStockOnly = !_lowStockOnly);
    _load();
  }

  Future<void> _openAliasDialog(ManufacturerInventoryItem p) async {
    final ctrl = TextEditingController(
      text: p.metaRetailerId.isNotEmpty ? p.metaRetailerId : p.sku,
    );
    final savedAlias = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Product Alias / SKU Mapping'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              p.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: inputDecoration(
                hint: 'Enter alias / retailer SKU code',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _kMfgPurple),
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Save Alias'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (savedAlias == null || !mounted) return;

    setState(() => _busyProductId = p.id);
    try {
      final msg = await ManufacturerService.saveProductAlias(
        productId: p.id,
        alias: savedAlias,
        inventoryType: _inventoryType,
      );
      if (!mounted) return;
      showStatus(context, msg);
      await _load();
    } on ApiException catch (e) {
      if (mounted) showStatus(context, e.message, error: true);
    } catch (_) {
      if (mounted) showStatus(context, 'Could not update alias.', error: true);
    } finally {
      if (mounted) setState(() => _busyProductId = null);
    }
  }

  Future<void> _openFilterSheet() async {
    var brand = _selectedBrand;
    var catId = _selectedCategoryId;
    var status = _selectedStatus;

    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              14,
              16,
              16 + MediaQuery.paddingOf(ctx).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Filter Inventory',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Availability Status',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in _statusOptions)
                      ChoiceChip(
                        label: Text(s),
                        selected: status == s,
                        showCheckmark: false,
                        onSelected: (_) => setSheet(() => status = s),
                        selectedColor: _kMfgBlue,
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: status == s ? Colors.white : AppColors.text,
                        ),
                      ),
                  ],
                ),
                if (_brands.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Brand',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 140),
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final b in ['All', ..._brands])
                            ChoiceChip(
                              label: Text(b),
                              selected: brand == b,
                              showCheckmark: false,
                              onSelected: (_) => setSheet(() => brand = b),
                              selectedColor: _kMfgTeal,
                              labelStyle: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: brand == b ? Colors.white : AppColors.text,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (_categories.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Category',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 150),
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('All Categories'),
                            selected: catId == 0,
                            showCheckmark: false,
                            onSelected: (_) => setSheet(() => catId = 0),
                            selectedColor: _kMfgBlue,
                            labelStyle: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: catId == 0 ? Colors.white : AppColors.text,
                            ),
                          ),
                          for (final c in _categories)
                            ChoiceChip(
                              label: Text(c.name),
                              selected: catId == c.id,
                              showCheckmark: false,
                              onSelected: (_) => setSheet(() => catId = c.id),
                              selectedColor: _kMfgBlue,
                              labelStyle: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color:
                                    catId == c.id ? Colors.white : AppColors.text,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setSheet(() {
                          brand = 'All';
                          catId = 0;
                          status = 'All';
                        }),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        child: const Text('Reset'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(ctx).pop(true),
                        style: FilledButton.styleFrom(
                          backgroundColor: _kMfgBlue,
                          minimumSize: const Size(0, 44),
                        ),
                        child: const Text('Apply'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (applied != true || !mounted) return;
    setState(() {
      _selectedBrand = brand;
      _selectedCategoryId = catId;
      _selectedStatus = status;
    });
    _load();
  }

  Future<bool> _openProductForm({
    ManufacturerInventoryItem? existing,
    bool reloadOnSave = true,
  }) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ManufacturerProductFormSheet(
        existing: existing,
        inventoryType: _inventoryType,
        categories: _categories,
        brands: _brands,
        canAddCategory: _permissions.canAddCategory,
        onCategoryAdded: (cat) {
          if (!mounted) return;
          setState(() {
            if (_categories.every((c) => c.id != cat.id)) {
              _categories = [..._categories, cat]
                ..sort((a, b) => a.name.compareTo(b.name));
            }
          });
        },
      ),
    );
    if (reloadOnSave && saved == true && mounted) {
      await _load();
    }
    return saved == true;
  }

  Future<void> _openStockTransferForm() async {
    if (_inventoryType != 'manufacturer' || _transferBusy) return;
    setState(() => _transferBusy = true);
    try {
      final productsById = <int, ManufacturerInventoryItem>{};
      var page = 1;
      var hasMore = true;
      while (hasMore && page <= 5) {
        final inventory = await ManufacturerService.getInventoryPage(
          inventoryType: 'manufacturer',
          page: page,
          limit: 100,
        );
        for (final product in inventory.items) {
          if (product.id > 0 && product.stock > 0) {
            productsById[product.id] = product;
          }
        }
        hasMore = inventory.hasMore && inventory.items.isNotEmpty;
        page++;
      }
      final products = productsById.values.toList();
      if (products.isEmpty) {
        if (mounted) {
          showStatus(
            context,
            'No products with available stock to transfer.',
            error: true,
          );
        }
        return;
      }

      final distributors =
          await ManufacturerService.getNetworkAccounts(role: 'distributor');
      final availableDistributors =
          distributors.where((account) => account.id > 0).toList();
      if (!mounted) return;
      if (availableDistributors.isEmpty) {
        showStatus(context, 'No mapped distributors are available.',
            error: true);
        return;
      }

      final result = await Navigator.of(context).push<String>(
        MaterialPageRoute<String>(
          builder: (_) => ManufacturerStockTransferScreen(
            products: products,
            distributors: availableDistributors,
          ),
        ),
      );
      if (result != null && mounted) {
        showStatus(context, result);
        await _load();
      }
    } on ApiException catch (e) {
      if (mounted) showStatus(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        showStatus(context, 'Could not open stock transfer.', error: true);
      }
    } finally {
      if (mounted) setState(() => _transferBusy = false);
    }
  }

  Future<void> _openLowStockDialog() async {
    var list = _lowStockItems.isNotEmpty
        ? _lowStockItems
        : _items.where((p) => p.isLowStock).toList();
    if (list.isEmpty && _lowStockCount > 0) {
      try {
        final loader =
            widget.inventoryLoader ?? ManufacturerService.getInventoryPage;
        final page = await loader(
          inventoryType: _inventoryType,
          page: 1,
          limit: 50,
          lowStockOnly: true,
        );
        if (!mounted) return;
        list = page.lowStockItems.isNotEmpty
            ? page.lowStockItems
            : page.items.where((p) => p.isLowStock).toList();
        if (list.isNotEmpty) {
          setState(() => _lowStockItems = List.of(list));
        }
      } on ApiException catch (e) {
        if (mounted) showStatus(context, e.message, error: true);
        return;
      } catch (_) {
        if (mounted) {
          showStatus(context, 'Could not load low stock products.', error: true);
        }
        return;
      }
    }
    final selected = await showDialog<ManufacturerInventoryItem>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 440,
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.65,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFFEF2F2),
                  border: Border(
                    bottom: BorderSide(color: Color(0xFFFEE2E2)),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 20,
                      color: Color(0xFFE05252),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Low Stock Products',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFE05252),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20, vertical: 28),
                  child: Text(
                    'No low stock products.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AppColors.muted,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const Divider(
                      height: 1,
                      color: AppColors.border,
                    ),
                    itemBuilder: (_, i) {
                      final p = list[i];
                      final skuText = p.sku.isNotEmpty
                          ? p.sku
                          : p.id.toString().padLeft(4, '0');
                      return InkWell(
                        onTap: () => Navigator.of(ctx).pop(p),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.text,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 2,
                                      children: [
                                        Text(
                                          'SKU: $skuText',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                        Text(
                                          'Stock: ${p.stock} cases',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFFE05252),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: AppColors.muted,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || !mounted) return;
    final fullItem = _items.where((e) => e.id == selected.id).firstOrNull;
    await _openProductDetail(fullItem ?? selected);
  }

  Future<void> _openProductDetail(ManufacturerInventoryItem p) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ManufacturerProductDetailScreen(
          initialItem: p,
          inventoryType: _inventoryType,
          permissions: _permissions,
          onEdit: (current) => _openProductForm(
            existing: current,
            reloadOnSave: false,
          ),
        ),
      ),
    );
    if (changed == true && mounted) {
      await _load();
    }
  }

  Future<void> _toggleVisibility(ManufacturerInventoryItem p) async {
    final nextStatus = p.isHidden ? 'Available' : 'Hidden';
    setState(() => _busyProductId = p.id);
    try {
      final msg = await ManufacturerService.toggleInventoryStatus(
        productId: p.id,
        availabilityStatus: nextStatus,
        inventoryType: _inventoryType,
      );
      if (!mounted) return;
      showStatus(context, msg);
      await _load();
    } on ApiException catch (e) {
      if (mounted) showStatus(context, e.message, error: true);
    } catch (_) {
      if (mounted) showStatus(context, 'Could not update visibility.', error: true);
    } finally {
      if (mounted) setState(() => _busyProductId = null);
    }
  }

  Future<void> _confirmDelete(ManufacturerInventoryItem p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Delete Product'),
        content: Text(
          'Are you sure you want to delete "${p.name}" from your inventory?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _kMfgRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _busyProductId = p.id);
    try {
      final msg = await ManufacturerService.deleteInventoryProduct(
        p.id,
        inventoryType: _inventoryType,
      );
      if (!mounted) return;
      showStatus(context, msg);
      await _load();
    } on ApiException catch (e) {
      if (mounted) showStatus(context, e.message, error: true);
    } catch (_) {
      if (mounted) showStatus(context, 'Could not delete product.', error: true);
    } finally {
      if (mounted) setState(() => _busyProductId = null);
    }
  }

  void _switchInventoryType(String type) {
    if (_inventoryType == type) return;
    setState(() {
      _inventoryType = type;
      _selectedBrand = 'All';
      _selectedCategoryId = 0;
      _lowStockOnly = false;
      _items = [];
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final isDistributor = _inventoryType == 'distributor';
    final selectedCategoryName = _selectedCategoryId > 0
        ? _categories
            .where((c) => c.id == _selectedCategoryId)
            .map((c) => c.name)
            .firstOrNull
        : null;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Product Inventory',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.view_in_ar_outlined,
                          size: 26,
                          color: _kMfgBlue,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            isDistributor
                                ? 'Distributor Inventory'
                                : 'Manufacturer Inventory',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (!isDistributor) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: _transferBusy
                                  ? null
                                  : _openStockTransferForm,
                              icon: _transferBusy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.send_rounded,
                                      size: 18,
                                      color: Colors.white,
                                    ),
                              label: const Text('Stock Transfer'),
                              style: FilledButton.styleFrom(
                                foregroundColor: Colors.white,
                                backgroundColor: const Color(0xFFFF684A),
                                minimumSize: const Size(0, 46),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                          if (_permissions.canCreate) ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () => _openProductForm(),
                                icon: const Icon(Icons.add_rounded, size: 20),
                                label: const Text('Add Product'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: _kMfgBlue,
                                  minimumSize: const Size(0, 46),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: _toggleLowStockFilter,
                      onLongPress: _openLowStockDialog,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF9E7),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFFFDE68A),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.warning_amber_rounded,
                              size: 20,
                              color: Color(0xFFD97706),
                            ),
                            const SizedBox(width: 8),
                            const Flexible(
                              child: Text(
                                'Low Stock Alert',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: _kMfgRed,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '$_lowStockCount items',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              _lowStockOnly
                                  ? Icons.close_rounded
                                  : Icons.chevron_right_rounded,
                              size: 20,
                              color: const Color(0xFFD97706),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.apartment_rounded,
                                size: 15,
                                color: _kMfgPurple,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'BRAND PARTNER:',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.2,
                                  color: _kMfgPurple,
                                ),
                              ),
                              SizedBox(width: 8),
                            ],
                          ),
                          _brandPartnerPill(
                            label: 'All Partners',
                            selected: _selectedBrand == 'All',
                            onTap: () {
                              setState(() => _selectedBrand = 'All');
                              _load();
                            },
                          ),
                          for (final b in _brands)
                            _brandPartnerPill(
                              label: b,
                              selected: _selectedBrand == b,
                              onTap: () {
                                setState(() => _selectedBrand = b);
                                _load();
                              },
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _viewToggleButton(
                            icon: Icons.inventory_2_outlined,
                            label: 'Distributor',
                            selected: isDistributor,
                            onTap: () => _switchInventoryType('distributor'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _viewToggleButton(
                            icon: Icons.factory_outlined,
                            label: 'Manufacturer',
                            selected: !isDistributor,
                            onTap: () => _switchInventoryType('manufacturer'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            onSubmitted: (_) => _load(),
                            textInputAction: TextInputAction.search,
                            decoration: inputDecoration(
                              hint: 'Search products by name or SKU.',
                            ).copyWith(
                              fillColor: AppColors.card,
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                size: 20,
                                color: AppColors.muted,
                              ),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      tooltip: 'Clear',
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        _load();
                                      },
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Badge(
                          isLabelVisible: _activeFilterCount > 0,
                          label: Text('$_activeFilterCount'),
                          child: Material(
                            color: AppColors.card,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                color: _activeFilterCount > 0
                                    ? _kMfgBlue
                                    : AppColors.border,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: _openFilterSheet,
                              child: SizedBox(
                                width: 44,
                                height: 44,
                                child: Icon(
                                  Icons.tune_rounded,
                                  size: 20,
                                  color: _activeFilterCount > 0
                                      ? _kMfgBlue
                                      : AppColors.text,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (selectedCategoryName != null ||
                        _selectedStatus != 'All' ||
                        _lowStockOnly)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (_lowStockOnly)
                              InputChip(
                                label: const Text('Low Stock'),
                                onDeleted: () {
                                  setState(() => _lowStockOnly = false);
                                  _load();
                                },
                              ),
                            if (_selectedStatus != 'All')
                              InputChip(
                                label: Text('Status: $_selectedStatus'),
                                onDeleted: () {
                                  setState(() => _selectedStatus = 'All');
                                  _load();
                                },
                              ),
                            if (selectedCategoryName != null)
                              InputChip(
                                label: Text('Category: $selectedCategoryName'),
                                onDeleted: () {
                                  setState(() => _selectedCategoryId = 0);
                                  _load();
                                },
                              ),
                            TextButton(
                              onPressed: _resetFilters,
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              child: const Text('Reset'),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (_loading && _items.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null && _items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: ErrorView(message: _error!, onRetry: _load),
              )
            else if (_items.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 36,
                        color: AppColors.muted,
                      ),
                      SizedBox(height: 8),
                      Text(
                        'No products found.',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              if (_loading)
                const SliverToBoxAdapter(
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 2, 16, 24 + bottomPad),
                sliver: SliverList.separated(
                  itemCount: _items.length + (_loadingMore ? 1 : 0),
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    if (i >= _items.length) {
                      return const Padding(
                        padding: EdgeInsets.all(12),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    return _inventoryCard(_items[i]);
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _brandPartnerPill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) =>
      Center(
        child: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: selected ? _kMfgPurple : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppColors.text,
                ),
              ),
            ),
          ),
        ),
      );

  Widget _viewToggleButton({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) =>
      Material(
        color: selected ? _kMfgBlue : AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? _kMfgBlue : AppColors.border,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            height: 44,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: selected ? Colors.white : AppColors.text,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: selected ? Colors.white : AppColors.text,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _productThumb(ManufacturerInventoryItem p) {
    final fallback = Container(
      width: 112,
      height: 112,
      color: AppColors.card,
      child: const Icon(
        Icons.inventory_2_outlined,
        size: 40,
        color: AppColors.muted,
      ),
    );
    if (p.photoUrl.isEmpty) return fallback;
    return Image.network(
      p.photoUrl,
      width: 112,
      height: 112,
      fit: BoxFit.contain,
      cacheWidth: 320,
      filterQuality: FilterQuality.low,
      errorBuilder: (_, _, _) => fallback,
    );
  }

  Widget _inventoryCard(ManufacturerInventoryItem p) {
    final busy = _busyProductId == p.id;
    final statusColor = _statusBadgeColor(p.availabilityStatus);
    final skuText = p.sku.isNotEmpty
        ? p.sku
        : p.id.toString().padLeft(4, '0');
    final stockBarColor = p.stock <= 0
        ? _kMfgRed
        : (p.isLowStock ? const Color(0xFFF59E0B) : _kMfgGreen);
    final unitCountLabel = '${p.units > 0 ? p.units : 1} Unit';
    final packLabel = p.unitSize.isNotEmpty
        ? p.unitSize
        : (p.packingType.isNotEmpty ? p.packingType : '1 per case');

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _openProductDetail(p),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 116,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.topLeft,
                      child: Container(
                        margin: const EdgeInsets.all(6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          p.availabilityStatus.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Center(child: _productThumb(p)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 6,
                      ),
                      color: stockBarColor,
                      child: Text(
                        'Stock: ${p.stock} cases',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.qr_code_2_rounded,
                              size: 13,
                              color: AppColors.muted,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'SKU: $skuText',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (p.manufacturerName.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3E8FF),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.apartment_rounded,
                                size: 12,
                                color: _kMfgPurple,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  p.manufacturerName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: _kMfgPurple,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (p.brand.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.sell_outlined,
                                size: 12,
                                color: AppColors.muted,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                p.brand,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.layers_outlined,
                            size: 13,
                            color: AppColors.muted,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            unitCountLabel,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.local_offer_outlined,
                            size: 13,
                            color: AppColors.muted,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            packLabel,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        if (p.mrpCase > 0)
                          Row(
                            children: [
                              const Text(
                                'MRP Case:',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.muted,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    formatInr(p.mrpCase),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.muted,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        if (p.mrpCase > 0) const SizedBox(height: 3),
                        Row(
                          children: [
                            const Text(
                              'Billing Case:',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.text,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(
                                  formatInr(p.unitValue),
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: _kMfgBlue,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _cardActionTile(
                          icon: Icons.visibility_outlined,
                          label: 'View',
                          bg: const Color(0xFFEFF6FF),
                          fg: _kMfgBlue,
                          onTap: busy ? null : () => _openProductDetail(p),
                        ),
                      ),
                      if (_permissions.canToggleStatus) ...[
                        const SizedBox(width: 6),
                        Expanded(
                          child: _cardActionTile(
                            icon: p.isHidden
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            label: p.isHidden ? 'Hidden' : 'Visible',
                            bg: const Color(0xFFEFF6FF),
                            fg: _kMfgBlue,
                            busy: busy,
                            onTap: busy ? null : () => _toggleVisibility(p),
                          ),
                        ),
                      ],
                      if (_permissions.canUpdate) ...[
                        const SizedBox(width: 6),
                        Expanded(
                          child: _cardActionTile(
                            icon: Icons.edit_outlined,
                            label: 'Edit',
                            bg: const Color(0xFFECFDF5),
                            fg: const Color(0xFF059669),
                            onTap: busy
                                ? null
                                : () => _openProductForm(existing: p),
                          ),
                        ),
                      ],
                      if (_permissions.canDelete) ...[
                        const SizedBox(width: 6),
                        Expanded(
                          child: _cardActionTile(
                            icon: Icons.delete_outline_rounded,
                            label: 'Del',
                            bg: const Color(0xFFFEF2F2),
                            fg: _kMfgRed,
                            onTap: busy ? null : () => _confirmDelete(p),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: Material(
                      color: const Color(0xFFF5F3FF),
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: busy ? null : () => _openAliasDialog(p),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.share_outlined,
                                size: 15,
                                color: _kMfgPurple,
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Alias',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: _kMfgPurple,
                                ),
                              ),
                            ],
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
      ),
    );
  }

  Widget _cardActionTile({
    required IconData icon,
    required String label,
    required Color bg,
    required Color fg,
    VoidCallback? onTap,
    bool busy = false,
  }) =>
      Material(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (busy)
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: fg,
                    ),
                  )
                else
                  Icon(icon, size: 15, color: fg),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

typedef ManufacturerStockTransferSubmit = Future<String> Function({
  required int distributorId,
  required List<ManufacturerStockTransferLine> items,
});

class ManufacturerStockTransferScreen extends StatefulWidget {
  final List<ManufacturerInventoryItem> products;
  final List<ManufacturerNetworkAccount> distributors;
  final ManufacturerStockTransferSubmit? onSubmit;

  const ManufacturerStockTransferScreen({
    super.key,
    required this.products,
    required this.distributors,
    this.onSubmit,
  });

  @override
  State<ManufacturerStockTransferScreen> createState() =>
      _ManufacturerStockTransferScreenState();
}

class _ManufacturerStockTransferScreenState
    extends State<ManufacturerStockTransferScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Map<int, TextEditingController> _quantityControllers = {};
  final Map<int, int> _quantities = {};
  final Set<int> _selectedProductIds = {};
  int? _distributorId;
  bool _submitting = false;

  List<ManufacturerInventoryItem> get _selectedProducts => widget.products
      .where((product) => _selectedProductIds.contains(product.id))
      .toList();

  int _quantity(ManufacturerInventoryItem product) =>
      _quantities[product.id] ?? 1;

  double get _total => _selectedProducts.fold<double>(
        0,
        (sum, product) => sum + product.unitValue * _quantity(product),
      );

  TextEditingController _quantityController(ManufacturerInventoryItem product) =>
      _quantityControllers.putIfAbsent(
        product.id,
        () => TextEditingController(text: '${_quantity(product)}'),
      );

  @override
  void dispose() {
    _searchController.dispose();
    for (final controller in _quantityControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _toggleProduct(ManufacturerInventoryItem product, bool selected) {
    setState(() {
      if (selected) {
        _selectedProductIds.add(product.id);
        _quantities.putIfAbsent(product.id, () => 1);
      } else {
        _selectedProductIds.remove(product.id);
      }
    });
  }

  List<ManufacturerStockTransferLine> _transferItems() => [
        for (final product in _selectedProducts)
          ManufacturerStockTransferLine(
            productId: product.id,
            quantity: _quantity(product),
          ),
      ];

  Future<void> _continue() async {
    if (_distributorId == null) {
      showStatus(context, 'Select a target distributor.', error: true);
      return;
    }
    if (_selectedProducts.isEmpty) {
      showStatus(context, 'Select at least one product.', error: true);
      return;
    }
    final invalid = _selectedProducts.any(
      (product) => _quantity(product) <= 0 || _quantity(product) > product.stock,
    );
    if (invalid) {
      showStatus(
        context,
        'Each quantity must be between 1 and available stock.',
        error: true,
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Column(
          children: [
            CircleAvatar(
              backgroundColor: Color(0xFFFFF1E5),
              child: Icon(Icons.send_outlined, color: Color(0xFFF59E0B)),
            ),
            SizedBox(height: 10),
            Text('Confirm Transfer'),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 300),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _selectedProducts.length,
                  separatorBuilder: (_, _) => const Divider(height: 16),
                  itemBuilder: (_, index) {
                    final product = _selectedProducts[index];
                    final quantity = _quantity(product);
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            '${product.name} (x$quantity)',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatInr(product.unitValue * quantity),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const Divider(height: 20),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Grand Total:',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    formatInr(_total),
                    style: const TextStyle(
                      color: _kMfgBlue,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFF59E0B),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Proceed'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      final submit = widget.onSubmit ?? ManufacturerService.createStockTransfer;
      final message = await submit(
        distributorId: _distributorId!,
        items: _transferItems(),
      );
      if (mounted) Navigator.of(context).pop(message);
    } on ApiException catch (e) {
      if (mounted) showStatus(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        showStatus(context, 'Could not create stock transfer.', error: true);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final search = _searchController.text.trim().toLowerCase();
    final visibleProducts = widget.products.where((product) {
      return search.isEmpty ||
          product.name.toLowerCase().contains(search) ||
          product.sku.toLowerCase().contains(search);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Stock Transfer',
          style: TextStyle(
            color: AppColors.text,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Wrap(
            spacing: 6,
            children: [
              const Text('Dashboard', style: TextStyle(color: AppColors.muted)),
              const Text('/', style: TextStyle(color: AppColors.muted)),
              const Text('Inventory', style: TextStyle(color: AppColors.muted)),
              const Text('/', style: TextStyle(color: AppColors.muted)),
              const Text(
                'Stock Transfer',
                style: TextStyle(
                  color: AppColors.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.send_outlined, color: Color(0xFFF59E0B)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Request Stock Transfer',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'Select products. Pending replacement items from returns '
                    'will be automatically included.',
                    style: TextStyle(
                      color: _kMfgBlue,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'TARGET DISTRIBUTOR (REQUIRED FOR AUTO-REPLACEMENTS)',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                InputDecorator(
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: _distributorId,
                      isExpanded: true,
                      hint: const Text('-- Select Distributor --'),
                      items: [
                        for (final distributor in widget.distributors)
                          DropdownMenuItem(
                            value: distributor.id,
                            child: Text(
                              distributor.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => _distributorId = value),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: inputDecoration(
                    hint: 'Search products by name or SKU',
                  ).copyWith(
                    prefixIcon: const Icon(Icons.search_rounded),
                    fillColor: AppColors.card,
                  ),
                ),
                const SizedBox(height: 10),
                if (visibleProducts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: Text('No products found.')),
                  )
                else
                  for (final product in visibleProducts)
                    _productCard(product),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: AppColors.card,
            border: Border(top: BorderSide(color: AppColors.border)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 10,
                offset: Offset(0, -3),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Products: ${_selectedProducts.length}',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    'Total: ${formatInr(_total)}',
                    style: const TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _submitting ? null : _continue,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF59E0B),
                    minimumSize: const Size(0, 48),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Continue'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _productCard(ManufacturerInventoryItem product) {
    final selected = _selectedProductIds.contains(product.id);
    final quantity = _quantity(product);
    final quantityInvalid =
        selected && (quantity <= 0 || quantity > product.stock);
    final controller = _quantityController(product);

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected ? _kMfgBlue : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Checkbox(
                value: selected,
                onChanged: (value) =>
                    _toggleProduct(product, value ?? false),
                activeColor: _kMfgBlue,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  product.name,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 44),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (product.sku.isNotEmpty)
                  Text(
                    'SKU: ${product.sku}',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                    ),
                  ),
                Text(
                  '${product.stock} cases  ·  ${formatInr(product.unitValue)}',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Qty: ',
                      style: TextStyle(color: AppColors.muted),
                    ),
                    SizedBox(
                      width: 100,
                      child: TextField(
                        controller: controller,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                          border: const OutlineInputBorder(),
                          errorText: quantityInvalid ? 'Invalid' : null,
                        ),
                        onChanged: (value) {
                          final parsed = int.tryParse(value);
                          if (parsed != null) {
                            setState(() => _quantities[product.id] = parsed);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ManufacturerProductDetailScreen extends StatefulWidget {
  final ManufacturerInventoryItem initialItem;
  final String inventoryType;
  final ManufacturerInventoryPermissions permissions;
  final Future<bool> Function(ManufacturerInventoryItem current)? onEdit;

  const ManufacturerProductDetailScreen({
    super.key,
    required this.initialItem,
    required this.inventoryType,
    this.permissions = const ManufacturerInventoryPermissions(),
    this.onEdit,
  });

  @override
  State<ManufacturerProductDetailScreen> createState() =>
      _ManufacturerProductDetailScreenState();
}

class _ManufacturerProductDetailScreenState
    extends State<ManufacturerProductDetailScreen> {
  late ManufacturerInventoryItem _item = widget.initialItem;
  bool _refreshing = true;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    try {
      final fresh = await ManufacturerService.getInventoryProductDetail(
        widget.initialItem.id,
        inventoryType: widget.inventoryType,
      );
      if (!mounted) return;
      setState(() {
        if (fresh != null) _item = fresh;
        _refreshing = false;
      });
    } catch (_) {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _handleEdit() async {
    final editFn = widget.onEdit;
    if (editFn == null) return;
    final saved = await editFn(_item);
    if (saved && mounted) {
      _changed = true;
      setState(() => _refreshing = true);
      await _loadDetail();
    }
  }

  Widget _infoTile({
    required String label,
    required String value,
    Color? valueColor,
  }) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              value,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: valueColor ?? AppColors.text,
              ),
            ),
          ],
        ),
      );

  Widget _priceCell({
    required String label,
    required String value,
    Color? valueColor,
    Color? labelColor,
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
              color: labelColor ?? AppColors.muted,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: valueColor ?? AppColors.text,
              ),
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final p = _item;
    final skuText = p.sku.isNotEmpty
        ? p.sku
        : p.id.toString().padLeft(4, '0');
    final statusColor = _statusBadgeColor(p.availabilityStatus);
    final stockColor = (p.stock <= 0 || p.isLowStock)
        ? const Color(0xFFE05252)
        : const Color(0xFF10B981);
    final packingText = p.packingType.isNotEmpty
        ? '${p.units > 0 ? p.units : 1} per case (${p.packingType})'
        : '${p.units > 0 ? p.units : 1} per case';
    final billingBottleValue = p.billingBottle > 0
        ? p.billingBottle
        : (p.price > 0
            ? p.price
            : (p.units > 0 && p.billingCase > 0
                ? p.billingCase / p.units
                : p.billingCase));
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    final imageFallback = Container(
      height: 230,
      width: double.infinity,
      color: const Color(0xFFF8FAFC),
      child: const Center(
        child: Icon(
          Icons.inventory_2_outlined,
          size: 64,
          color: AppColors.muted,
        ),
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          backgroundColor: AppColors.card,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.of(context).pop(_changed),
          ),
          title: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.view_in_ar_outlined, size: 20, color: _kMfgBlue),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Product Details',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            Container(
              margin: const EdgeInsets.only(right: 14),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFE0F2FE),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFBAE6FD)),
              ),
              child: Text(
                'SKU: $skuText',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0284C7),
                ),
              ),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: _refreshing
                ? const LinearProgressIndicator(minHeight: 2)
                : const Divider(height: 1, color: AppColors.border),
          ),
        ),
        body: ListView(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 28 + bottomPad),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10, left: 2),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  const Text(
                    'Dashboard',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                  const Text(
                    '/',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(4),
                    onTap: () => Navigator.of(context).pop(_changed),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 2, vertical: 1),
                      child: Text(
                        'Inventory',
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                    ),
                  ),
                  const Text(
                    '/',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                  const Text(
                    'Product Details',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (p.manufacturerName.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F3FF),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFDDD6FE)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.factory_outlined,
                            size: 14,
                            color: _kMfgPurple,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              p.manufacturerId > 0
                                  ? 'Manufacturer: ${p.manufacturerName} (ID: ${p.manufacturerId})'
                                  : 'Manufacturer: ${p.manufacturerName}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _kMfgPurple,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Container(
                    height: 230,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: p.photoUrl.isEmpty
                              ? imageFallback
                              : Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Image.network(
                                    p.photoUrl,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) => imageFallback,
                                  ),
                                ),
                        ),
                        Positioned(
                          top: 10,
                          left: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: p.isHidden
                                  ? const Color(0xFF475569)
                                  : statusColor,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              p.availabilityStatus.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    p.name,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _infoTile(
                          label: 'BRAND PARTNER',
                          value: p.brand.isNotEmpty ? p.brand : '-',
                          valueColor: _kMfgPurple,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _infoTile(
                          label: 'CURRENT STOCK',
                          value: '${p.stock} cases',
                          valueColor: stockColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _infoTile(
                          label: 'PACK SIZE',
                          value: p.unitSize.isNotEmpty ? p.unitSize : '-',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _infoTile(
                          label: 'PACKING',
                          value: packingText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4F7FB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.local_offer_outlined,
                              size: 14,
                              color: _kMfgBlue,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'PRICING DETAILS',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                                color: _kMfgBlue,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _priceCell(
                                label: 'MRP / CASE',
                                value: formatInr(p.mrpCase),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _priceCell(
                                label: 'MRP / BOTTLE',
                                value: formatInr(p.mrpBottle),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _priceCell(
                                label: 'BILLING / CASE',
                                value: formatInr(p.billingCase),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _priceCell(
                                label: 'BILLING / BOTTLE',
                                value: formatInr(billingBottleValue),
                                labelColor: const Color(0xFF10B981),
                                valueColor: const Color(0xFF10B981),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Description',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  const Divider(height: 16, color: AppColors.border),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      p.details.isNotEmpty
                          ? p.details
                          : 'No description available.',
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.5,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.of(context).pop(_changed),
                          icon: const Icon(Icons.arrow_back_rounded, size: 17),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Back to Inventory'),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: const Color(0xFFF1F5F9),
                            foregroundColor: AppColors.text,
                            side: const BorderSide(color: Color(0xFFE2E8F0)),
                            minimumSize: const Size(0, 44),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      if (widget.permissions.canUpdate &&
                          widget.onEdit != null) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _handleEdit,
                            icon: const Icon(Icons.edit_outlined, size: 17),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Edit Product'),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF10B981),
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 44),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ManufacturerProductFormSheet extends StatefulWidget {
  final ManufacturerInventoryItem? existing;
  final String inventoryType;
  final List<ManufacturerInventoryCategory> categories;
  final List<String> brands;
  final bool canAddCategory;
  final ValueChanged<ManufacturerInventoryCategory> onCategoryAdded;

  const _ManufacturerProductFormSheet({
    this.existing,
    required this.inventoryType,
    required this.categories,
    required this.brands,
    required this.canAddCategory,
    required this.onCategoryAdded,
  });

  @override
  State<_ManufacturerProductFormSheet> createState() =>
      _ManufacturerProductFormSheetState();
}

class _ManufacturerProductFormSheetState
    extends State<_ManufacturerProductFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _brandCtrl;
  late final TextEditingController _stockCtrl;
  late final TextEditingController _billingCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _mrpCaseCtrl;
  late final TextEditingController _mrpBottleCtrl;
  late final TextEditingController _unitsCtrl;
  late final TextEditingController _unitSizeCtrl;
  late final TextEditingController _packingTypeCtrl;
  late final TextEditingController _detailsCtrl;

  late List<ManufacturerInventoryCategory> _categories =
      List<ManufacturerInventoryCategory>.from(widget.categories);
  int _categoryId = 0;
  String _status = 'Available';
  String? _pickedImagePath;
  bool _saving = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _brandCtrl = TextEditingController(text: e?.brand ?? '');
    _stockCtrl = TextEditingController(text: e != null ? '${e.stock}' : '0');
    _billingCtrl = TextEditingController(
      text: e != null && e.billingCase > 0 ? '${e.billingCase}' : '',
    );
    _priceCtrl = TextEditingController(
      text: e != null && e.price > 0 ? '${e.price}' : '',
    );
    _mrpCaseCtrl = TextEditingController(
      text: e != null && e.mrpCase > 0 ? '${e.mrpCase}' : '',
    );
    _mrpBottleCtrl = TextEditingController(
      text: e != null && e.mrpBottle > 0 ? '${e.mrpBottle}' : '',
    );
    _unitsCtrl = TextEditingController(
      text: e != null && e.units > 0 ? '${e.units}' : '',
    );
    _unitSizeCtrl = TextEditingController(text: e?.unitSize ?? '');
    _packingTypeCtrl = TextEditingController(
      text: (e?.packingType.isNotEmpty ?? false)
          ? e!.packingType
          : 'PET Bottles per Case',
    );
    _detailsCtrl = TextEditingController(text: e?.details ?? '');

    if (e != null) {
      if (e.categoryId > 0) {
        _categoryId = e.categoryId;
      } else if (e.categoryName.isNotEmpty) {
        _categoryId = _categories
                .where(
                  (c) => c.name.toLowerCase() == e.categoryName.toLowerCase(),
                )
                .map((c) => c.id)
                .firstOrNull ??
            0;
      }
      if (const ['Available', 'Upcoming', 'Unavailable', 'Hidden']
          .contains(e.availabilityStatus)) {
        _status = e.availabilityStatus;
      }
    }
    if (_categoryId == 0 && _categories.isNotEmpty) {
      _categoryId = _categories.first.id;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _brandCtrl.dispose();
    _stockCtrl.dispose();
    _billingCtrl.dispose();
    _priceCtrl.dispose();
    _mrpCaseCtrl.dispose();
    _mrpBottleCtrl.dispose();
    _unitsCtrl.dispose();
    _unitSizeCtrl.dispose();
    _packingTypeCtrl.dispose();
    _detailsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (file == null || !mounted) return;
      setState(() => _pickedImagePath = file.path);
    } catch (_) {
      if (mounted) {
        setState(() => _formError = 'Could not access image picker.');
      }
    }
  }

  Future<void> _promptAddCategory() async {
    final ctrl = TextEditingController();
    final createdName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Add Category'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: inputDecoration(hint: 'Enter category name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (createdName == null || createdName.isEmpty || !mounted) return;

    try {
      final cat = await ManufacturerService.addInventoryCategory(createdName);
      if (!mounted) return;
      setState(() {
        if (cat.id > 0) {
          if (_categories.every((c) => c.id != cat.id)) {
            _categories = [..._categories, cat]
              ..sort((a, b) => a.name.compareTo(b.name));
          }
          _categoryId = cat.id;
        }
      });
      if (cat.id > 0) widget.onCategoryAdded(cat);
      showStatus(context, 'Category "${cat.name}" added.');
    } on ApiException catch (e) {
      if (mounted) setState(() => _formError = e.message);
    } catch (_) {
      if (mounted) setState(() => _formError = 'Could not add category.');
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_categories.isNotEmpty && _categoryId <= 0) {
      setState(() => _formError = 'Please select a category.');
      return;
    }

    final billing = double.tryParse(_billingCtrl.text.trim()) ?? 0;
    final price = double.tryParse(_priceCtrl.text.trim()) ?? billing;
    final mrpCase = double.tryParse(_mrpCaseCtrl.text.trim()) ?? 0;
    final mrpBottle = double.tryParse(_mrpBottleCtrl.text.trim()) ?? 0;
    final stock = int.tryParse(_stockCtrl.text.trim()) ?? 0;
    final units = int.tryParse(_unitsCtrl.text.trim()) ?? 0;

    setState(() {
      _saving = true;
      _formError = null;
    });
    try {
      final msg = await ManufacturerService.saveInventoryProduct(
        productId: widget.existing?.id,
        inventoryType: widget.inventoryType,
        name: _nameCtrl.text,
        categoryId: _categoryId,
        brand: _brandCtrl.text,
        availabilityStatus: _status,
        stock: stock < 0 ? 0 : stock,
        price: price < 0 ? 0 : price,
        billingCase: billing < 0 ? 0 : billing,
        mrpCase: mrpCase < 0 ? 0 : mrpCase,
        mrpBottle: mrpBottle < 0 ? 0 : mrpBottle,
        units: units < 0 ? 0 : units,
        packingType: _packingTypeCtrl.text,
        unitSize: _unitSizeCtrl.text,
        details: _detailsCtrl.text,
        imagePath: _pickedImagePath,
      );
      if (!mounted) return;
      showStatus(context, msg);
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _formError = e.message;
        _saving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _formError = 'Could not save product.';
        _saving = false;
      });
    }
  }

  Widget _imagePreview() {
    final existingUrl = widget.existing?.photoUrl ?? '';
    Widget inner;
    if (_pickedImagePath != null && _pickedImagePath!.isNotEmpty) {
      inner = Image.file(
        File(_pickedImagePath!),
        width: 84,
        height: 84,
        fit: BoxFit.cover,
      );
    } else if (existingUrl.isNotEmpty) {
      inner = Image.network(
        existingUrl,
        width: 84,
        height: 84,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const Icon(
          Icons.inventory_2_outlined,
          size: 34,
          color: AppColors.muted,
        ),
      );
    } else {
      inner = const Icon(
        Icons.add_photo_alternate_outlined,
        size: 34,
        color: AppColors.muted,
      );
    }
    return Container(
      width: 84,
      height: 84,
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Center(child: inner),
    );
  }

  Widget _fieldLabel(String label) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.55,
        maxChildSize: 0.95,
        builder: (_, ctl) => Form(
          key: _formKey,
          child: ListView(
            controller: ctl,
            padding: EdgeInsets.fromLTRB(16, 12, 16, 20 + bottomPad),
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isEdit ? 'Edit Product' : 'Add Product',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              if (_formError != null) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.dangerBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _formError!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.dangerText,
                    ),
                  ),
                ),
              ],
              Row(
                children: [
                  _imagePreview(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _pickImage(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined, size: 16),
                          label: const Text('Gallery'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _pickImage(ImageSource.camera),
                          icon: const Icon(Icons.photo_camera_outlined, size: 16),
                          label: const Text('Camera'),
                        ),
                        if (_pickedImagePath != null)
                          TextButton(
                            onPressed: _saving
                                ? null
                                : () => setState(() => _pickedImagePath = null),
                            child: const Text('Remove'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _fieldLabel('Product Name *'),
              TextFormField(
                controller: _nameCtrl,
                validator: requiredValidator,
                decoration: inputDecoration(hint: 'Enter product name'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Category *',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                  if (widget.canAddCategory)
                    TextButton.icon(
                      onPressed: _saving ? null : _promptAddCategory,
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('New Category'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                ],
              ),
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: _categories.any((c) => c.id == _categoryId)
                    ? _categoryId
                    : null,
                items: [
                  for (final c in _categories)
                    DropdownMenuItem<int>(
                      value: c.id,
                      child: Text(c.name),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (v) => setState(() => _categoryId = v ?? 0),
                decoration: inputDecoration(
                  hint: _categories.isEmpty
                      ? 'Add a category first'
                      : 'Select category',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldLabel('Brand'),
                        TextFormField(
                          controller: _brandCtrl,
                          decoration: inputDecoration(hint: 'e.g. Zebronics'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldLabel('Status'),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _status,
                          items: const [
                            DropdownMenuItem(
                              value: 'Available',
                              child: Text('Available'),
                            ),
                            DropdownMenuItem(
                              value: 'Upcoming',
                              child: Text('Upcoming'),
                            ),
                            DropdownMenuItem(
                              value: 'Unavailable',
                              child: Text('Unavailable'),
                            ),
                            DropdownMenuItem(
                              value: 'Hidden',
                              child: Text('Hidden'),
                            ),
                          ],
                          onChanged: _saving
                              ? null
                              : (v) => setState(
                                    () => _status = v ?? 'Available',
                                  ),
                          decoration: inputDecoration(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (widget.brands.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final b in widget.brands.take(8))
                      ActionChip(
                        label: Text(b, style: const TextStyle(fontSize: 11.5)),
                        onPressed: _saving
                            ? null
                            : () => setState(() => _brandCtrl.text = b),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldLabel('Stock Qty'),
                        TextFormField(
                          controller: _stockCtrl,
                          keyboardType: TextInputType.number,
                          decoration: inputDecoration(hint: '0'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldLabel('Units / Case'),
                        TextFormField(
                          controller: _unitsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: inputDecoration(hint: 'e.g. 24'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldLabel('Billing Rate / Case (₹)'),
                        TextFormField(
                          controller: _billingCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: inputDecoration(hint: '0.00'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldLabel('Base Price (₹)'),
                        TextFormField(
                          controller: _priceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: inputDecoration(hint: 'Auto if blank'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldLabel('MRP / Case (₹)'),
                        TextFormField(
                          controller: _mrpCaseCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: inputDecoration(hint: '0.00'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldLabel('MRP / Bottle (₹)'),
                        TextFormField(
                          controller: _mrpBottleCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: inputDecoration(hint: '0.00'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldLabel('Unit Size'),
                        TextFormField(
                          controller: _unitSizeCtrl,
                          decoration: inputDecoration(hint: 'e.g. 500 ml'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldLabel('Packing Type'),
                        TextFormField(
                          controller: _packingTypeCtrl,
                          decoration: inputDecoration(
                            hint: 'PET Bottles per Case',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _fieldLabel('Product Details / Description'),
              TextFormField(
                controller: _detailsCtrl,
                maxLines: 3,
                decoration: inputDecoration(
                  hint: 'Enter full product description or specifications...',
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _saving ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: _kMfgBlue,
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        isEdit ? 'Save Changes' : 'Add Product',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mapped Network Accounts screen opened from Mapped Network -> View accounts.
class ManufacturerNetworkAccountsScreen extends StatefulWidget {
  final String initialRole;
  final List<ManufacturerNetworkAccount> initialAccounts;

  const ManufacturerNetworkAccountsScreen({
    super.key,
    this.initialRole = 'All',
    this.initialAccounts = const [],
  });

  @override
  State<ManufacturerNetworkAccountsScreen> createState() =>
      _ManufacturerNetworkAccountsScreenState();
}

class _ManufacturerNetworkAccountsScreenState
    extends State<ManufacturerNetworkAccountsScreen> {
  static const List<String> _roles = [
    'All',
    'Retailers',
    'Distributors',
    'Salesmen',
  ];

  late String _role =
      _roles.contains(widget.initialRole) ? widget.initialRole : 'All';
  List<ManufacturerNetworkAccount> _accounts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _accounts = widget.initialAccounts;
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final fetched = await ManufacturerService.getNetworkAccounts();
      if (!mounted) return;
      setState(() {
        _accounts = fetched.isNotEmpty ? fetched : widget.initialAccounts;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<ManufacturerNetworkAccount> get _visible {
    if (_role == 'All') return _accounts;
    final key = _role.toLowerCase();
    return _accounts.where((a) {
      final r = a.role.toLowerCase();
      if (key == 'retailers') return r.contains('retailer');
      if (key == 'distributors') return r.contains('distributor');
      if (key == 'salesmen') return r.contains('salesman');
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Mapped Network Accounts',
          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.text),
        ),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: _roles.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final r = _roles[i];
                final sel = r == _role;
                return ChoiceChip(
                  label: Text(r),
                  selected: sel,
                  onSelected: (_) => setState(() => _role = r),
                  selectedColor: _kMfgBlue.withValues(alpha: 0.14),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: sel ? _kMfgBlue : AppColors.text,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading && _accounts.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: visible.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: const [
                              SizedBox(height: 80),
                              Center(
                                child: Text(
                                  'No mapped accounts found.',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                            itemCount: visible.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, i) {
                              final a = visible[i];
                              final sub = [
                                if (a.mobile.isNotEmpty) a.mobile,
                                if (a.email.isNotEmpty) a.email,
                                if (a.city.isNotEmpty) a.city,
                              ].join(' • ');
                              return Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.card,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            a.name.isNotEmpty
                                                ? a.name
                                                : 'Account #${a.id}',
                                            style: const TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.text,
                                            ),
                                          ),
                                          if (sub.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              sub,
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                color: AppColors.muted,
                                              ),
                                            ),
                                          ],
                                          if (a.lastLoginDisplay.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              'Last login: ${a.lastLoginDisplay}',
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: AppColors.muted,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (a.role.isNotEmpty)
                                      StatusPill(
                                        label: a.role,
                                        color: _kMfgBlue,
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Shared list screen for Manufacturer Returns & Stock Transfers.
class ManufacturerRecordsScreen extends StatefulWidget {
  final String title;
  final String route;
  final String emptyText;

  const ManufacturerRecordsScreen({
    super.key,
    required this.title,
    required this.route,
    required this.emptyText,
  });

  @override
  State<ManufacturerRecordsScreen> createState() =>
      _ManufacturerRecordsScreenState();
}

class _ManufacturerRecordsScreenState extends State<ManufacturerRecordsScreen> {
  List<ManufacturerRecordItem> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ManufacturerService.getSectionRecords(
        widget.route,
        rethrowNotFound: true,
      );
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.statusCode == 404
            ? '${widget.title} API is not available on the server yet.'
            : e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load ${widget.title.toLowerCase()}.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          widget.title,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : RefreshIndicator(
              onRefresh: _load,
              child: _items.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 80),
                        Center(
                          child: Text(
                            widget.emptyText,
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: _items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final item = _items[i];
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.title.isNotEmpty
                                          ? item.title
                                          : '${widget.title} #${item.id}',
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.text,
                                      ),
                                    ),
                                    if (item.subtitle.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        item.subtitle,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (item.amount > 0)
                                    Text(
                                      formatInr(item.amount),
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.text,
                                      ),
                                    ),
                                  if (item.status.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    StatusPill(
                                      label: item.status,
                                      color: _statusBadgeColor(item.status),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

/// Manufacturer Reports tab (stock, brand breakdown, and dispatch/order summary).
class ManufacturerReportsTab extends StatelessWidget {
  final ManufacturerDashboardData? dashboard;
  final VoidCallback onRefresh;

  const ManufacturerReportsTab({
    super.key,
    required this.dashboard,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final d = dashboard ?? const ManufacturerDashboardData();
    final ov = d.businessOverview;
    final pad = context.pagePad;

    return RefreshIndicator(
      onRefresh: () async => onRefresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(pad, 12, pad, 24 + kBottomNavSpace),
        children: [
          _reportCard(
            title: 'Inventory & Dispatch Summary',
            children: [
              _row('Total Orders', '${ov.totalOrders} (${formatInr(ov.totalOrderValue)})'),
              _row("Today's Orders", '${ov.todaysOrders} (${formatInr(ov.todaysOrderValue)})'),
              _row('Ready for Dispatch', '${ov.readyForDispatch}'),
              _row('Dispatched Orders', '${ov.dispatchedOrders}'),
              _row('Received Orders', '${ov.receivedOrders}'),
              _row('Manufacturer Stock', '${ov.manufacturerStockUnits} units'),
              _row('Total Stock Value', formatInr(ov.manufacturerStockValue)),
            ],
          ),
          const SizedBox(height: 14),
          _reportCard(
            title: 'Brand Inventory Breakdown',
            children: d.brands.isEmpty
                ? const [
                    Text(
                      'No brand stock data loaded yet.',
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ]
                : [
                    for (final b in d.brands)
                      _row(
                        '${b.name} (${b.stockUnits} units)',
                        formatInr(b.inventoryValue),
                      ),
                  ],
          ),
          const SizedBox(height: 14),
          _reportCard(
            title: 'Mapped Network Summary',
            children: [
              _row('Mapped Retailers', '${d.mappedNetwork.mappedRetailers}'),
              _row('Mapped Distributors', '${d.mappedNetwork.mappedDistributors}'),
              _row('Mapped Salesmen', '${d.mappedNetwork.mappedSalesmen}'),
              _row('Total Mapped Users', '${d.mappedNetwork.totalMappedUsers}'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _reportCard({
    required String title,
    required List<Widget> children,
  }) =>
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      );

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
              child: Text(
                k,
                style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
              ),
            ),
            Text(
              v,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
          ],
        ),
      );
}

/// Manufacturer Settings tab matching the app's Distributor/Salesman Settings pattern.
class ManufacturerSettingsTab extends StatefulWidget {
  final Session session;
  final ValueChanged<int> onSelectTab;
  final List<ManufacturerDistributorOrder> recentOrders;
  final List<ManufacturerNetworkAccount> networkAccounts;

  const ManufacturerSettingsTab({
    super.key,
    required this.session,
    required this.onSelectTab,
    this.recentOrders = const [],
    this.networkAccounts = const [],
  });

  @override
  State<ManufacturerSettingsTab> createState() =>
      _ManufacturerSettingsTabState();
}

class _ManufacturerSettingsTabState extends State<ManufacturerSettingsTab> {
  ProfileData? _profile;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final p = await ProfileService.get();
      if (!mounted) return;
      setState(() => _profile = p);
    } catch (_) {}
  }

  Future<void> _push(Widget page) =>
      Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _confirmLogout() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Logout'),
        content: const Text('Do you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: _kMfgRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) await logoutAndGoToLogin(context);
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    final u = widget.session.user;
    final p = _profile;
    final name = (p?.name != null && p!.name!.trim().isNotEmpty)
        ? p.name!.trim()
        : u.displayName;
    final sub = p?.email ?? p?.mobile ?? u.email ?? u.mobile ?? 'Manufacturer Workspace';

    return ListView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(
        pad,
        8,
        pad,
        24 + kBottomNavSpace + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _push(const ProfileScreen()).then((_) => _loadProfile()),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                ProfileAvatar(name: name, photoUrl: p?.photoUrl, radius: 26),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _settingsSection(
          title: 'Manufacturer Operations',
          children: [
            _settingsTile(
              icon: Icons.description_outlined,
              color: _kMfgBlue,
              title: 'Distributor Orders',
              onTap: () => _push(
                ManufacturerOrdersScreen(initialOrders: widget.recentOrders),
              ),
            ),
            _settingsTile(
              icon: Icons.local_shipping_outlined,
              color: const Color(0xFFF97316),
              title: 'Ready to Dispatch',
              onTap: () => _push(const ManufacturerDispatchOrdersScreen()),
            ),
            _settingsTile(
              icon: Icons.inventory_2_outlined,
              color: _kMfgTeal,
              title: 'Inventory',
              onTap: () => _push(const ManufacturerInventoryScreen()),
            ),
            _settingsTile(
              icon: Icons.card_giftcard_outlined,
              color: _kMfgGreen,
              title: 'Schemes',
              onTap: () => widget.onSelectTab(3),
            ),
            _settingsTile(
              icon: Icons.assignment_return_outlined,
              color: _kMfgRed,
              title: 'Returns',
              onTap: () => _push(
                const ManufacturerRecordsScreen(
                  title: 'Returns',
                  route: ManufacturerService.returnsRoute,
                  emptyText: 'No manufacturer return requests found.',
                ),
              ),
            ),
            _settingsTile(
              icon: Icons.swap_horiz_rounded,
              color: _kMfgPurple,
              title: 'Stock Transfers',
              onTap: () => _push(
                const ManufacturerRecordsScreen(
                  title: 'Stock Transfers',
                  route: ManufacturerService.stockTransfersRoute,
                  emptyText: 'No stock transfers recorded.',
                ),
              ),
            ),
            _settingsTile(
              icon: Icons.hub_outlined,
              color: _kMfgBlue,
              title: 'Mapped Network',
              onTap: () => _push(
                ManufacturerNetworkAccountsScreen(
                  initialAccounts: widget.networkAccounts,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _settingsSection(
          title: 'Account & App',
          children: [
            _settingsTile(
              icon: Icons.mic_none_rounded,
              color: _kMfgTeal,
              title: 'Voice Order',
              onTap: () => _push(const OrderboxScreen.distributor()),
            ),
            _settingsTile(
              icon: Icons.notifications_none_rounded,
              color: kAmber,
              title: 'Notifications',
              onTap: () => _push(
                const NotificationsScreen(
                  route: ManufacturerService.notificationsRoute,
                ),
              ),
            ),
            _settingsTile(
              icon: Icons.lock_outline_rounded,
              color: _kMfgBlue,
              title: 'Change Password',
              onTap: () => _push(const ChangePasswordScreen()),
            ),
          ],
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: _confirmLogout,
          icon: const Icon(Icons.logout_rounded, color: _kMfgRed),
          label: const Text(
            'Logout',
            style: TextStyle(color: _kMfgRed, fontWeight: FontWeight.w700),
          ),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: _kMfgRed.withValues(alpha: 0.35)),
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ],
    );
  }

  Widget _settingsSection({
    required String title,
    required List<Widget> children,
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
              ),
            ),
          ),
          Material(
            color: AppColors.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(children: children),
          ),
        ],
      );

  Widget _settingsTile({
    required IconData icon,
    required Color color,
    required String title,
    required VoidCallback onTap,
  }) =>
      ListTile(
        onTap: onTap,
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 19, color: color),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: AppColors.text,
          ),
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: AppColors.muted,
        ),
      );
}
