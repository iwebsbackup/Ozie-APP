import 'dart:async';

import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../widgets/app_widgets.dart';
import '../distributor/distributor_widgets.dart' show StatusPill, kAmber;
import '../invoice_webview_screen.dart';
import 'salesman_models.dart';
import 'salesman_service.dart';

typedef SalesmanOrdersLoader = Future<SalesmanOrdersPage> Function({
  int page,
  int limit,
  String search,
  String startDate,
  String endDate,
});

typedef SalesmanOrderDetailLoader = Future<SalesmanApprovedOrder?> Function(
  int orderId,
);

/// Approved Orders list screen for Salesman, backed by `GET v1/salesman/orders`.
/// Opened from Home -> "View Orders" tile and "Latest Booked Orders -> View All".
class SalesmanOrdersScreen extends StatefulWidget {
  final Session session;
  final SalesmanOrdersPage? initialPage;
  final SalesmanOrdersLoader? loader;
  final SalesmanOrderDetailLoader? detailLoader;

  const SalesmanOrdersScreen({
    super.key,
    required this.session,
    this.initialPage,
    this.loader,
    this.detailLoader,
  });

  @override
  State<SalesmanOrdersScreen> createState() => _SalesmanOrdersScreenState();
}

class _SalesmanOrdersScreenState extends State<SalesmanOrdersScreen> {
  static const int _pageSize = 20;

  final ScrollController _scroll = ScrollController();
  final TextEditingController _searchCtrl = TextEditingController();
  final List<SalesmanApprovedOrder> _orders = [];
  Timer? _debounce;

  SalesmanOrdersSummary _summary = const SalesmanOrdersSummary();
  int _page = 1;
  int _total = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _searching = false;
  String? _error;
  String? _moreError;
  String _searchQuery = '';
  String _paymentFilter = 'All'; // All | Paid | Pending
  DateTime? _startDate;
  DateTime? _endDate;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    final init = widget.initialPage;
    if (init != null) {
      _applyFirstPage(init);
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  SalesmanOrdersLoader get _fetch =>
      widget.loader ?? SalesmanService.getApprovedOrders;

  bool get _hasExternalData =>
      widget.initialPage != null && widget.loader == null;

  static String _ymd(DateTime? d) {
    if (d == null) return '';
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }

  static String _displayDate(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return '-';
    if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(s)) return formatDate(s);
    return s;
  }

  void _applyFirstPage(SalesmanOrdersPage p) {
    _orders
      ..clear()
      ..addAll(p.orders);
    _summary = p.summary;
    _page = p.page;
    _total = p.total;
    _hasMore = p.hasMore;
    _loading = false;
    _error = null;
    _moreError = null;
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final p = await _fetch(
        page: 1,
        limit: _pageSize,
        search: _searchQuery,
        startDate: _ymd(_startDate),
        endDate: _ymd(_endDate),
      );
      if (!mounted) return;
      setState(() => _applyFirstPage(p));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (silent && _orders.isNotEmpty) {
        showStatus(context, e.message, error: true);
        return;
      }
      if (SalesmanService.isFallbackServerError(e) && _orders.isEmpty) {
        setState(() => _applyFirstPage(const SalesmanOrdersPage()));
        return;
      }
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      if (silent && _orders.isNotEmpty) return;
      setState(() {
        _loading = false;
        _error = 'Could not load approved orders. Please try again.';
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore || _hasExternalData) return;
    setState(() {
      _loadingMore = true;
      _moreError = null;
    });
    try {
      final p = await _fetch(
        page: _page + 1,
        limit: _pageSize,
        search: _searchQuery,
        startDate: _ymd(_startDate),
        endDate: _ymd(_endDate),
      );
      if (!mounted) return;
      final existingIds = _orders.map((e) => e.orderId).where((id) => id > 0).toSet();
      setState(() {
        _orders.addAll(
          p.orders.where((e) => e.orderId <= 0 || !existingIds.contains(e.orderId)),
        );
        _page = p.page;
        _total = p.total;
        _hasMore = p.hasMore && p.orders.isNotEmpty;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _moreError = e is ApiException ? e.message : 'Could not load more orders.';
      });
    }
  }

  void _onSearchChanged(String value) {
    setState(() => _searchQuery = value.trim());
    if (_hasExternalData) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (mounted) _load();
    });
  }

  void _toggleSearch() {
    setState(() => _searching = !_searching);
    if (!_searching && (_searchQuery.isNotEmpty || _searchCtrl.text.isNotEmpty)) {
      _debounce?.cancel();
      _searchCtrl.clear();
      setState(() => _searchQuery = '');
      if (!_hasExternalData) _load();
    }
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final initialRange = (_startDate != null && _endDate != null)
        ? DateTimeRange(start: _startDate!, end: _endDate!)
        : null;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: initialRange,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _startDate = picked.start;
      _endDate = picked.end;
    });
    if (!_hasExternalData) _load();
  }

  void _clearFilters() {
    _debounce?.cancel();
    _searchCtrl.clear();
    setState(() {
      _searchQuery = '';
      _paymentFilter = 'All';
      _startDate = null;
      _endDate = null;
    });
    if (!_hasExternalData) _load();
  }

  List<SalesmanApprovedOrder> get _visibleOrders {
    final q = _searchQuery.toLowerCase();
    return _orders.where((o) {
      if (_paymentFilter == 'Paid' && !o.isPaid) return false;
      if (_paymentFilter == 'Pending' && o.isPaid) return false;
      if (q.isNotEmpty) {
        final matchesQuery = o.retailerName.toLowerCase().contains(q) ||
            o.orderNumber.toLowerCase().contains(q) ||
            (o.invoiceNumber ?? '').toLowerCase().contains(q) ||
            (o.poNumber ?? '').toLowerCase().contains(q) ||
            (o.city ?? '').toLowerCase().contains(q);
        if (!matchesQuery) return false;
      }
      if (_hasExternalData && (_startDate != null || _endDate != null)) {
        final rawDate = (o.createdAt ?? '').split(' ').first;
        final d = DateTime.tryParse(rawDate);
        if (d != null) {
          if (_startDate != null && d.isBefore(_startDate!)) return false;
          if (_endDate != null && d.isAfter(_endDate!)) return false;
        }
      }
      return true;
    }).toList();
  }

  void _openDetail(SalesmanApprovedOrder order) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SalesmanOrderDetailScreen(
          order: order,
          detailLoader: widget.detailLoader,
          autoFetchDetail: !_hasExternalData || widget.detailLoader != null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    final visible = _visibleOrders;
    final hasDateFilter = _startDate != null || _endDate != null;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: const HugeIcon(
            icon: HugeIcons.strokeRoundedChevronLeft,
            color: AppColors.text,
            strokeWidth: 1.5,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: _searching
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                onChanged: _onSearchChanged,
                onSubmitted: (_) {
                  if (!_hasExternalData) _load();
                },
                textInputAction: TextInputAction.search,
                style: const TextStyle(fontSize: 16, color: AppColors.text),
                decoration: const InputDecoration(
                  hintText: 'Search order, invoice, retailer, city...',
                  hintStyle: TextStyle(fontSize: 14.5, color: AppColors.muted),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              )
            : const Text(
                'Approved Orders',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
        actions: [
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search',
            icon: Icon(
              _searching ? Icons.close_rounded : Icons.search_rounded,
              color: AppColors.text,
            ),
            onPressed: _toggleSearch,
          ),
          IconButton(
            tooltip: 'Filter by date',
            icon: Icon(
              Icons.date_range_outlined,
              color: hasDateFilter ? AppColors.blue : AppColors.text,
            ),
            onPressed: _pickDateRange,
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded, color: AppColors.text),
            onPressed: () => _load(),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            pad,
            12,
            pad,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            _summaryRow(),
            const SizedBox(height: 12),
            _paymentFilterBar(),
            if (hasDateFilter) ...[
              const SizedBox(height: 10),
              _dateFilterChip(),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Orders List',
                    style: TextStyle(
                      fontSize: context.fit(17),
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ),
                if (!_loading)
                  Text(
                    '${_paymentFilter == 'All' && _searchQuery.isEmpty ? (_total > 0 ? _total : visible.length) : visible.length} orders',
                    style: TextStyle(
                      fontSize: context.fit(13),
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              _stateMessage(
                icon: Icons.cloud_off_outlined,
                text: _error!,
                actionLabel: 'Retry',
                onAction: _load,
              )
            else if (visible.isEmpty)
              _stateMessage(
                icon: _orders.isEmpty
                    ? Icons.receipt_long_outlined
                    : Icons.search_off_rounded,
                text: _orders.isEmpty
                    ? 'No approved orders found yet.'
                    : 'No approved orders match your current filters.',
                actionLabel: _orders.isEmpty ? 'Refresh' : 'Clear Filters',
                onAction: _orders.isEmpty ? _load : _clearFilters,
              )
            else ...[
              for (final o in visible)
                _SalesmanOrderCard(
                  order: o,
                  dateText: _displayDate(o.displayDate),
                  onTap: () => _openDetail(o),
                ),
              if (_loadingMore)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                ),
              if (_moreError != null)
                _stateMessage(
                  icon: Icons.error_outline,
                  text: _moreError!,
                  actionLabel: 'Try again',
                  onAction: _loadMore,
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _summaryRow() {
    final s = _summary;
    final thirdValue = s.totalDue > 0
        ? formatInr(s.totalDue, decimals: false)
        : '${s.paidOrders}';
    final thirdLabel = s.totalDue > 0 ? 'DUE PAY' : 'PAID';

    return Row(
      children: [
        _kpiTile(
          value: '${s.totalOrders}',
          label: 'APPROVED',
          bgColor: const Color(0xFFF1F6FD),
          borderColor: const Color(0xFFCDE0FA),
          labelColor: const Color(0xFF1D64C8),
          valueColor: const Color(0xFF1D6CE0),
        ),
        const SizedBox(width: 10),
        _kpiTile(
          value: formatInr(s.totalAmount, decimals: false),
          label: 'VALUE',
          bgColor: const Color(0xFFECF8F2),
          borderColor: const Color(0xFFCDE9DB),
          labelColor: const Color(0xFF1F7A52),
          valueColor: const Color(0xFF168A57),
        ),
        const SizedBox(width: 10),
        _kpiTile(
          value: thirdValue,
          label: thirdLabel,
          bgColor: s.totalDue > 0
              ? const Color(0xFFFEF2F2)
              : const Color(0xFFFAF5EF),
          borderColor: s.totalDue > 0
              ? const Color(0xFFFECACA)
              : const Color(0xFFEDE2D5),
          labelColor: s.totalDue > 0
              ? AppColors.dangerText
              : const Color(0xFFD99B16),
          valueColor: s.totalDue > 0
              ? AppColors.dangerText
              : const Color(0xFFF5B400),
        ),
      ],
    );
  }

  Widget _kpiTile({
    required String value,
    required String label,
    required Color bgColor,
    required Color borderColor,
    required Color labelColor,
    required Color valueColor,
  }) =>
      Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: context.fit(19),
                    fontWeight: FontWeight.w800,
                    color: valueColor,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: context.fit(11),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: labelColor,
                ),
              ),
            ],
          ),
        ),
      );

  Widget _paymentFilterBar() {
    const filters = ['All', 'Paid', 'Pending'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < filters.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            ChoiceChip(
              label: Text(filters[i]),
              selected: _paymentFilter == filters[i],
              onSelected: (_) => setState(() => _paymentFilter = filters[i]),
              selectedColor: AppColors.blue.withValues(alpha: 0.14),
              backgroundColor: AppColors.card,
              side: BorderSide(
                color: _paymentFilter == filters[i]
                    ? AppColors.blue
                    : AppColors.border,
              ),
              labelStyle: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _paymentFilter == filters[i]
                    ? AppColors.blue
                    : AppColors.text,
              ),
              showCheckmark: false,
            ),
          ],
        ],
      ),
    );
  }

  Widget _dateFilterChip() {
    final rangeLabel =
        '${formatDate(_ymd(_startDate))} – ${formatDate(_ymd(_endDate))}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.blue.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.date_range_outlined, size: 16, color: AppColors.blue),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              rangeLabel,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
          ),
          InkWell(
            onTap: () {
              setState(() {
                _startDate = null;
                _endDate = null;
              });
              if (!_hasExternalData) _load();
            },
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.close_rounded, size: 16, color: AppColors.muted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stateMessage({
    required IconData icon,
    required String text,
    required String actionLabel,
    required VoidCallback onAction,
  }) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Icon(icon, size: 36, color: AppColors.muted),
            const SizedBox(height: 10),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: AppColors.muted),
            ),
            const SizedBox(height: 14),
            OutlinedButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      );
}

class _SalesmanOrderCard extends StatelessWidget {
  final SalesmanApprovedOrder order;
  final String dateText;
  final VoidCallback onTap;

  const _SalesmanOrderCard({
    required this.order,
    required this.dateText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final subParts = [
      order.displayTitle,
      if (order.invoiceNumber != null &&
          order.orderNumber.isNotEmpty &&
          order.invoiceNumber != order.orderNumber)
        order.orderNumber,
      if (order.city != null) order.city!,
      if (dateText.isNotEmpty && dateText != '-') dateText,
    ];
    final payColor = order.isPaid
        ? AppColors.successText
        : (order.isPartialPaid ? AppColors.blue : kAmber);
    final payLabel = order.isPaid
        ? 'Paid'
        : (order.isPartialPaid ? 'Partial' : order.paymentStatus);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            order.retailerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: context.fit(16),
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                          const SizedBox(height: 4),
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
                    StatusPill(
                      label: order.invoiceStatus,
                      color: AppColors.successText,
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: AppColors.border),
                ),
                Row(
                  children: [
                    Text(
                      formatInr(order.total, decimals: false),
                      style: TextStyle(
                        fontSize: context.fit(17),
                        fontWeight: FontWeight.w800,
                        color: AppColors.blue,
                      ),
                    ),
                    if (order.itemsCount > 0) ...[
                      const SizedBox(width: 8),
                      Text(
                        '· ${order.itemsCount} ${order.itemsCount == 1 ? 'item' : 'items'}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.muted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    const Spacer(),
                    if (order.isDispatched) ...[
                      const StatusPill(
                        label: 'Dispatched',
                        color: AppColors.blue,
                      ),
                      const SizedBox(width: 6),
                    ],
                    StatusPill(label: payLabel, color: payColor),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Detail view for a salesman approved/booked order.
/// Renders immediately with the passed [order] and fetches full details from
/// `GET v1/salesman/orders/detail?order_id=<id>`.
class SalesmanOrderDetailScreen extends StatefulWidget {
  final SalesmanApprovedOrder order;
  final SalesmanOrderDetailLoader? detailLoader;
  final bool autoFetchDetail;

  const SalesmanOrderDetailScreen({
    super.key,
    required this.order,
    this.detailLoader,
    this.autoFetchDetail = true,
  });

  @override
  State<SalesmanOrderDetailScreen> createState() =>
      _SalesmanOrderDetailScreenState();
}

class _SalesmanOrderDetailScreenState extends State<SalesmanOrderDetailScreen> {
  late SalesmanApprovedOrder _order;
  bool _loadingDetail = false;

  @override
  void initState() {
    super.initState();
    _order = widget.order;
    if (widget.autoFetchDetail && _order.orderId > 0) {
      _fetchDetail();
    }
  }

  Future<void> _fetchDetail() async {
    setState(() => _loadingDetail = true);
    try {
      final loader = widget.detailLoader ?? SalesmanService.getOrderDetail;
      final fetched = await loader(_order.orderId);
      if (!mounted) return;
      if (fetched != null) {
        setState(() {
          _order = fetched;
          _loadingDetail = false;
        });
      } else {
        setState(() => _loadingDetail = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loadingDetail = false);
    }
  }

  Future<void> _openInvoice(String url, {required bool inApp}) async {
    try {
      if (inApp) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => InvoiceWebViewScreen(
              invoiceId: _order.invoiceNumber ?? _order.orderNumber,
              url: url,
            ),
          ),
        );
        return;
      }
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) {
        showStatus(context, 'Could not open invoice PDF.', error: true);
      }
    } catch (_) {
      if (mounted) showStatus(context, 'Could not open link.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = _order;
    final viewUrl = o.invoiceViewUrl;
    final pdfUrl = o.invoicePdfUrl;
    final payColor = o.isPaid
        ? AppColors.successText
        : (o.isPartialPaid ? AppColors.blue : kAmber);
    final payLabel = o.isPaid
        ? 'Paid'
        : (o.isPartialPaid ? 'Partial' : o.paymentStatus);
    final locationParts = [
      if ((o.fullAddress ?? '').isNotEmpty) o.fullAddress!,
      if ((o.city ?? '').isNotEmpty) o.city!,
      if ((o.state ?? '').isNotEmpty) o.state!,
      if ((o.pincode ?? '').isNotEmpty) o.pincode!,
    ];
    final hasLogistics = o.isDispatched ||
        (o.carrier ?? '').isNotEmpty ||
        (o.trackingNumber ?? '').isNotEmpty ||
        (o.warehouse ?? '').isNotEmpty ||
        (o.eta ?? '').isNotEmpty ||
        (o.dispatchedAt ?? '').isNotEmpty ||
        (o.receivedAt ?? '').isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Text(
          'Order Details',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Back',
          icon: const HugeIcon(
            icon: HugeIcons.strokeRoundedChevronLeft,
            color: AppColors.text,
            strokeWidth: 1.5,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          if (o.orderId > 0)
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh_rounded, color: AppColors.text),
              onPressed: _loadingDetail ? null : _fetchDetail,
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchDetail,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  o.displayTitle,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    StatusPill(
                      label: o.invoiceStatus,
                      color: AppColors.successText,
                    ),
                    StatusPill(label: payLabel, color: payColor),
                    if (o.isDispatched)
                      const StatusPill(
                        label: 'Dispatched',
                        color: AppColors.blue,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0ECFB),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Order total',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.blue,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatInr(o.total),
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: AppColors.blue,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (o.displayDate.isNotEmpty)
                  _kv(
                    'Order date',
                    RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(o.displayDate)
                        ? formatDate(o.displayDate)
                        : o.displayDate,
                  ),
                if (o.orderNumber.isNotEmpty && o.orderNumber != o.displayTitle)
                  _kv('Order no.', o.orderNumber),
                if (o.invoiceNumber != null) _kv('Invoice', o.invoiceNumber!),
                if (o.poNumber != null) _kv('PO number', o.poNumber!),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionTitle('Retailer', Icons.storefront_outlined),
                const SizedBox(height: 10),
                _kv('Shop / Name', o.retailerName),
                if ((o.retailerMobile ?? '').isNotEmpty)
                  _kv('Contact', o.retailerMobile!),
                if (locationParts.isNotEmpty)
                  _kv('Address', locationParts.join(', ')),
                if ((o.billingAddress ?? '').isNotEmpty &&
                    o.billingAddress != locationParts.join(', '))
                  _kv('Billing', o.billingAddress!),
                if ((o.gst ?? '').isNotEmpty) _kv('GST', o.gst!),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionTitle('Payment', Icons.account_balance_wallet_outlined),
                const SizedBox(height: 10),
                _kv('Status', payLabel),
                if ((o.paymentMethod ?? '').isNotEmpty)
                  _kv('Method', o.paymentMethod!),
                if (o.paidAmount > 0) _kv('Paid', formatInr(o.paidAmount)),
                if (o.dueAmount > 0) _kv('Due', formatInr(o.dueAmount)),
                if ((o.dueDate ?? '').isNotEmpty)
                  _kv(
                    'Due date',
                    RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(o.dueDate!)
                        ? formatDate(o.dueDate!)
                        : o.dueDate!,
                  ),
                if ((o.paymentDate ?? '').isNotEmpty)
                  _kv(
                    'Paid on',
                    RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(o.paymentDate!)
                        ? formatDate(o.paymentDate!)
                        : o.paymentDate!,
                  ),
              ],
            ),
          ),
          if (o.timeline.isNotEmpty) ...[
            const SizedBox(height: 12),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle('Order Tracking', Icons.timeline_rounded),
                  const SizedBox(height: 10),
                  for (var i = 0; i < o.timeline.length; i++)
                    _timelineRow(o.timeline[i], isLast: i == o.timeline.length - 1),
                ],
              ),
            ),
          ],
          if (hasLogistics) ...[
            const SizedBox(height: 12),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle('Logistics', Icons.local_shipping_outlined),
                  const SizedBox(height: 10),
                  _kv('Dispatch', o.dispatchStatus),
                  if (o.packingStatus.isNotEmpty)
                    _kv('Packing', o.packingStatus),
                  if ((o.warehouse ?? '').isNotEmpty)
                    _kv('Warehouse', o.warehouse!),
                  if ((o.carrier ?? '').isNotEmpty) _kv('Carrier', o.carrier!),
                  if ((o.trackingNumber ?? '').isNotEmpty)
                    _kv('Tracking no.', o.trackingNumber!),
                  if ((o.eta ?? '').isNotEmpty) _kv('ETA', o.eta!),
                  if ((o.dispatchedAt ?? '').isNotEmpty)
                    _kv('Dispatched', o.dispatchedAt!),
                  if ((o.receivedAt ?? '').isNotEmpty)
                    _kv('Received', o.receivedAt!),
                ],
              ),
            ),
          ],
          if ((o.notes ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle('Order Notes', Icons.notes_rounded),
                  const SizedBox(height: 8),
                  Text(
                    o.notes!,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.text,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (o.items.isNotEmpty || o.itemsCount > 0 || _loadingDetail) ...[
            const SizedBox(height: 12),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle(
                    o.items.isNotEmpty
                        ? 'Items (${o.items.length})'
                        : 'Items (${o.itemsCount})',
                    Icons.inventory_2_outlined,
                  ),
                  const SizedBox(height: 10),
                  if (_loadingDetail)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else if (o.items.isEmpty)
                    Text(
                      '${o.itemsCount} ${o.itemsCount == 1 ? 'item' : 'items'} in this order.',
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppColors.muted,
                      ),
                    )
                  else
                    for (var i = 0; i < o.items.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 14, color: AppColors.border),
                      _itemRow(o.items[i]),
                    ],
                ],
              ),
            ),
          ],
        ],
      ),
    ),
    bottomNavigationBar: (viewUrl == null && pdfUrl == null)
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    if (viewUrl != null)
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => _openInvoice(viewUrl, inApp: true),
                          icon: const Icon(Icons.receipt_long_outlined, size: 20),
                          label: const Text('View Invoice'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.blue,
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(50),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    if (viewUrl != null && pdfUrl != null)
                      const SizedBox(width: 10),
                    if (pdfUrl != null)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _openInvoice(pdfUrl, inApp: false),
                          icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
                          label: const Text('Invoice PDF'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.blue,
                            minimumSize: const Size.fromHeight(50),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _card({required Widget child}) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: child,
      );

  Widget _sectionTitle(String title, IconData icon) => Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: const Color(0xFFE0ECFB),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 18, color: AppColors.blue),
          ),
          const SizedBox(width: 10),
          Text(
            title,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
        ],
      );

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 110,
              child: Text(
                k,
                style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
              ),
            ),
            Expanded(
              child: Text(
                v,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.text,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _timelineRow(SalesmanOrderTimelineStep step, {required bool isLast}) =>
      Padding(
        padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              step.done
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 18,
              color: step.done ? AppColors.successText : AppColors.muted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  if (step.subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      step.subtitle!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (step.at != null) ...[
              const SizedBox(width: 8),
              Text(
                step.at!,
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ],
          ],
        ),
      );

  Widget _itemRow(SalesmanOrderItem item) {
    final meta = [
      if ((item.brand ?? '').isNotEmpty) item.brand!,
      if ((item.unitSize ?? '').isNotEmpty) item.unitSize!,
      if ((item.packingType ?? '').isNotEmpty) item.packingType!,
    ].join(' · ');

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.name,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              if (meta.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  meta,
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
              const SizedBox(height: 2),
              Text(
                'Qty ${item.quantity} × ${formatInr(item.unitPrice)}',
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          formatInr(item.lineTotal),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
      ],
    );
  }
}
