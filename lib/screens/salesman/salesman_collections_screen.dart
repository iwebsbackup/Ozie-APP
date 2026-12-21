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

typedef SalesmanCollectionsLoader = Future<SalesmanCollectionsPage> Function({
  int page,
  int limit,
  String search,
  String status,
  String startDate,
  String endDate,
});

typedef SalesmanCollectionDetailLoader = Future<SalesmanCollectionItem?> Function({
  required int orderId,
  int invoiceId,
});

/// Dedicated Collections screen for Salesman, backed by
/// `GET v1/salesman/collections` and `GET v1/salesman/collections/detail?order_id=<id>`.
class SalesmanCollectionsScreen extends StatefulWidget {
  final Session session;
  final SalesmanCollectionsPage? initialPage;
  final SalesmanCollectionsLoader? loader;
  final SalesmanCollectionDetailLoader? detailLoader;

  const SalesmanCollectionsScreen({
    super.key,
    required this.session,
    this.initialPage,
    this.loader,
    this.detailLoader,
  });

  @override
  State<SalesmanCollectionsScreen> createState() =>
      _SalesmanCollectionsScreenState();
}

class _SalesmanCollectionsScreenState extends State<SalesmanCollectionsScreen> {
  static const int _pageSize = 20;

  final ScrollController _scroll = ScrollController();
  final TextEditingController _searchCtrl = TextEditingController();
  final List<SalesmanCollectionItem> _items = [];
  Timer? _debounce;

  SalesmanCollectionsSummary _summary = const SalesmanCollectionsSummary();
  int _page = 1;
  int _total = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _searching = false;
  String? _error;
  String? _moreError;
  String _searchQuery = '';
  String _statusFilter = 'All'; // All | Pending | Overdue | Partial | Paid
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

  SalesmanCollectionsLoader get _fetch =>
      widget.loader ?? SalesmanService.getCollections;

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
    if (s.isEmpty) return '';
    if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(s)) return formatDate(s);
    return s;
  }

  void _applyFirstPage(SalesmanCollectionsPage p) {
    _items
      ..clear()
      ..addAll(p.items);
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
      if (silent && _items.isNotEmpty) {
        showStatus(context, e.message, error: true);
        return;
      }
      if (SalesmanService.isFallbackServerError(e) && _items.isEmpty) {
        setState(() => _applyFirstPage(const SalesmanCollectionsPage()));
        return;
      }
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      if (silent && _items.isNotEmpty) return;
      setState(() {
        _loading = false;
        _error = 'Could not load collections. Please try again.';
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
      final existingKeys = _items
          .map((e) => '${e.orderId}:${e.invoiceId}')
          .where((k) => k != '0:0')
          .toSet();
      setState(() {
        _items.addAll(
          p.items.where((e) {
            final k = '${e.orderId}:${e.invoiceId}';
            return k == '0:0' || !existingKeys.contains(k);
          }),
        );
        _page = p.page;
        _total = p.total;
        _hasMore = p.hasMore && p.items.isNotEmpty;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _moreError =
            e is ApiException ? e.message : 'Could not load more collections.';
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
    if (!_searching &&
        (_searchQuery.isNotEmpty || _searchCtrl.text.isNotEmpty)) {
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
      _statusFilter = 'All';
      _startDate = null;
      _endDate = null;
    });
    if (!_hasExternalData) _load();
  }

  List<SalesmanCollectionItem> get _visibleItems {
    final q = _searchQuery.toLowerCase();
    return _items.where((item) {
      switch (_statusFilter) {
        case 'Overdue':
          if (!item.isOverdue) return false;
          break;
        case 'Partial':
          if (!item.isPartial) return false;
          break;
        case 'Paid':
          if (!item.isPaid) return false;
          break;
        case 'Pending':
          if (item.isPaid) return false;
          break;
      }
      if (q.isNotEmpty) {
        final match = item.displayRetailer.toLowerCase().contains(q) ||
            item.retailerName.toLowerCase().contains(q) ||
            item.invoiceNumber.toLowerCase().contains(q) ||
            item.orderNumber.toLowerCase().contains(q) ||
            (item.city ?? '').toLowerCase().contains(q) ||
            (item.retailerMobile ?? '').toLowerCase().contains(q);
        if (!match) return false;
      }
      if (_hasExternalData && (_startDate != null || _endDate != null)) {
        final rawDate = (item.dueDate ?? item.displayDate).split(' ').first;
        final d = DateTime.tryParse(rawDate);
        if (d != null) {
          if (_startDate != null && d.isBefore(_startDate!)) return false;
          if (_endDate != null && d.isAfter(_endDate!)) return false;
        }
      }
      return true;
    }).toList();
  }

  void _openDetail(SalesmanCollectionItem item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SalesmanCollectionDetailScreen(
          item: item,
          detailLoader: widget.detailLoader,
          autoFetchDetail:
              (!_hasExternalData || widget.detailLoader != null) &&
                  (item.detailOrderId > 0 || item.invoiceId > 0),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    final visible = _visibleItems;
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
                  hintText: 'Search invoice, order, retailer, city...',
                  hintStyle: TextStyle(fontSize: 14.5, color: AppColors.muted),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              )
            : const Text(
                'Collections',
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
            _filterBar(),
            if (hasDateFilter) ...[
              const SizedBox(height: 10),
              _dateFilterChip(),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Pending Dues & Collections',
                    style: TextStyle(
                      fontSize: context.fit(17),
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ),
                if (!_loading)
                  Text(
                    '${_statusFilter == 'All' && _searchQuery.isEmpty ? (_total > 0 ? _total : visible.length) : visible.length} records',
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
                icon: _items.isEmpty
                    ? Icons.account_balance_wallet_outlined
                    : Icons.search_off_rounded,
                text: _items.isEmpty
                    ? 'No pending collections found.'
                    : 'No collections match your current filters.',
                actionLabel: _items.isEmpty ? 'Refresh' : 'Clear Filters',
                onAction: _items.isEmpty ? _load : _clearFilters,
              )
            else ...[
              for (final item in visible)
                _CollectionCard(
                  item: item,
                  dueDateText: _displayDate(item.dueDate),
                  createdDateText: _displayDate(item.displayDate),
                  onTap: () => _openDetail(item),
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
    final pendingCount = s.pendingCount > 0 ? s.pendingCount : s.totalCount;
    final overdueValue = s.overdueAmount > 0
        ? formatInr(s.overdueAmount, decimals: false)
        : '${s.overdueCount}';

    return Row(
      children: [
        _kpiTile(
          value: formatInr(s.totalDue, decimals: false),
          label: 'DUE PAY',
          bgColor: const Color(0xFFFEF2F2),
          borderColor: const Color(0xFFFECACA),
          labelColor: AppColors.dangerText,
          valueColor: AppColors.dangerText,
        ),
        const SizedBox(width: 10),
        _kpiTile(
          value: '$pendingCount',
          label: 'PENDING',
          bgColor: const Color(0xFFF1F6FD),
          borderColor: const Color(0xFFCDE0FA),
          labelColor: const Color(0xFF1D64C8),
          valueColor: const Color(0xFF1D6CE0),
        ),
        const SizedBox(width: 10),
        _kpiTile(
          value: overdueValue,
          label: 'OVERDUE',
          bgColor: const Color(0xFFFAF5EF),
          borderColor: const Color(0xFFEDE2D5),
          labelColor: const Color(0xFFD99B16),
          valueColor: const Color(0xFFB45309),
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

  Widget _filterBar() {
    const filters = ['All', 'Pending', 'Overdue', 'Partial', 'Paid'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < filters.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            ChoiceChip(
              label: Text(filters[i]),
              selected: _statusFilter == filters[i],
              onSelected: (_) => setState(() => _statusFilter = filters[i]),
              selectedColor: AppColors.blue.withValues(alpha: 0.14),
              backgroundColor: AppColors.card,
              side: BorderSide(
                color: _statusFilter == filters[i]
                    ? AppColors.blue
                    : AppColors.border,
              ),
              labelStyle: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _statusFilter == filters[i]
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

class _CollectionCard extends StatelessWidget {
  final SalesmanCollectionItem item;
  final String dueDateText;
  final String createdDateText;
  final VoidCallback onTap;

  const _CollectionCard({
    required this.item,
    required this.dueDateText,
    required this.createdDateText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = item.isOverdue
        ? AppColors.dangerText
        : item.isPaid
            ? AppColors.successText
            : item.isPartial
                ? AppColors.blue
                : kAmber;
    final subParts = [
      item.displayTitle,
      if (item.orderNumber.isNotEmpty && item.orderNumber != item.displayTitle)
        item.orderNumber,
      if ((item.city ?? '').isNotEmpty) item.city!,
      if (createdDateText.isNotEmpty) createdDateText,
    ];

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
                            item.displayRetailer,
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
                      label: item.resolvedStatusLabel,
                      color: statusColor,
                    ),
                  ],
                ),
                if (item.totalAmount > 0 && item.paidAmount > 0) ...[
                  const SizedBox(height: 12),
                  _CollectionPaidBar(
                    paid: item.paidAmount,
                    total: item.totalAmount,
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (item.totalAmount > 0) ...[
                      _amountBox(
                        'Total',
                        formatInr(item.totalAmount, decimals: false),
                        AppColors.text,
                        AppColors.bg,
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (item.paidAmount > 0) ...[
                      _amountBox(
                        'Paid',
                        formatInr(item.paidAmount, decimals: false),
                        AppColors.successText,
                        const Color(0xFFE3F8EF),
                      ),
                      const SizedBox(width: 8),
                    ],
                    _amountBox(
                      'Due',
                      formatInr(item.dueAmount, decimals: false),
                      item.isPaid ? AppColors.successText : AppColors.dangerText,
                      item.isPaid
                          ? const Color(0xFFE3F8EF)
                          : const Color(0xFFFFE8E9),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (dueDateText.isNotEmpty) ...[
                      Icon(
                        item.isOverdue
                            ? Icons.warning_amber_rounded
                            : Icons.event_outlined,
                        size: 16,
                        color: item.isOverdue
                            ? AppColors.dangerText
                            : AppColors.muted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          item.isOverdue
                              ? (item.overdueDays > 0
                                  ? 'Overdue by ${item.overdueDays}d · $dueDateText'
                                  : 'Overdue since $dueDateText')
                              : 'Due on $dueDateText',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: item.isOverdue
                                ? AppColors.dangerText
                                : AppColors.muted,
                          ),
                        ),
                      ),
                    ] else
                      const Spacer(),
                    const Text(
                      'Details',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.blue,
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: AppColors.blue,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _amountBox(String label, String value, Color fg, Color bg) =>
      Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

class _CollectionPaidBar extends StatelessWidget {
  final double paid;
  final double total;
  const _CollectionPaidBar({required this.paid, required this.total});

  @override
  Widget build(BuildContext context) {
    final ratio = total > 0 ? (paid / total).clamp(0.0, 1.0) : 0.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: LinearProgressIndicator(
        value: ratio,
        minHeight: 6,
        backgroundColor: const Color(0xFFFFE8E9),
        valueColor: const AlwaysStoppedAnimation<Color>(AppColors.successText),
      ),
    );
  }
}

/// Detail view for a salesman collection / pending due order.
/// Renders immediately with [item] (if provided) and fetches full details from
/// `GET v1/salesman/collections/detail?order_id=<id>`.
class SalesmanCollectionDetailScreen extends StatefulWidget {
  final SalesmanCollectionItem item;
  final SalesmanCollectionDetailLoader? detailLoader;
  final bool autoFetchDetail;

  const SalesmanCollectionDetailScreen({
    super.key,
    required this.item,
    this.detailLoader,
    this.autoFetchDetail = true,
  });

  @override
  State<SalesmanCollectionDetailScreen> createState() =>
      _SalesmanCollectionDetailScreenState();
}

class _SalesmanCollectionDetailScreenState
    extends State<SalesmanCollectionDetailScreen> {
  late SalesmanCollectionItem _item;
  bool _loadingDetail = false;
  String? _detailError;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
    if (widget.autoFetchDetail &&
        (_item.detailOrderId > 0 || _item.invoiceId > 0)) {
      _fetchDetail();
    }
  }

  Future<void> _fetchDetail() async {
    setState(() {
      _loadingDetail = true;
      _detailError = null;
    });
    try {
      final loader = widget.detailLoader ?? SalesmanService.getCollectionDetail;
      final fetched = await loader(
        orderId: _item.detailOrderId,
        invoiceId: _item.invoiceId,
      );
      if (!mounted) return;
      if (fetched != null) {
        setState(() {
          _item = fetched;
          _loadingDetail = false;
        });
      } else {
        setState(() => _loadingDetail = false);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingDetail = false;
        _detailError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingDetail = false;
        _detailError = 'Could not refresh collection details.';
      });
    }
  }

  Future<void> _openInvoice(String url, {required bool inApp}) async {
    try {
      if (inApp) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => InvoiceWebViewScreen(
              invoiceId: _item.displayTitle,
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

  Future<void> _callRetailer(String mobile) async {
    final cleaned = mobile.trim();
    if (cleaned.isEmpty) return;
    try {
      final ok = await launchUrl(Uri(scheme: 'tel', path: cleaned));
      if (!ok && mounted) {
        showStatus(context, 'Could not open dialer.', error: true);
      }
    } catch (_) {
      if (mounted) showStatus(context, 'Could not open dialer.', error: true);
    }
  }

  static String _fmtDate(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return '';
    if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(s)) return formatDate(s);
    return s;
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final viewUrl = item.invoiceViewUrl;
    final pdfUrl = item.invoicePdfUrl;
    final statusColor = item.isOverdue
        ? AppColors.dangerText
        : item.isPaid
            ? AppColors.successText
            : item.isPartial
                ? AppColors.blue
                : kAmber;
    final locationParts = [
      if ((item.fullAddress ?? '').isNotEmpty) item.fullAddress!,
      if ((item.city ?? '').isNotEmpty) item.city!,
      if ((item.state ?? '').isNotEmpty) item.state!,
      if ((item.pincode ?? '').isNotEmpty) item.pincode!,
    ];

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Text(
          'Collection Details',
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
          if (item.detailOrderId > 0 || item.invoiceId > 0)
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
            if (_detailError != null) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFE8E9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline,
                        size: 18, color: AppColors.dangerText),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _detailError!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.dangerText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          item.displayTitle,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      StatusPill(
                        label: item.resolvedStatusLabel,
                        color: statusColor,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: item.isPaid
                          ? const Color(0xFFE3F8EF)
                          : const Color(0xFFFFE8E9),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.isPaid ? 'Amount paid' : 'Amount due',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: item.isPaid
                                ? AppColors.successText
                                : AppColors.dangerText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            formatInr(
                              item.isPaid ? item.totalAmount : item.dueAmount,
                            ),
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: item.isPaid
                                  ? AppColors.successText
                                  : AppColors.dangerText,
                            ),
                          ),
                        ),
                        if (item.totalAmount > 0) ...[
                          const SizedBox(height: 10),
                          _CollectionPaidBar(
                            paid: item.paidAmount,
                            total: item.totalAmount,
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Text(
                                'Paid ${formatInr(item.paidAmount)}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.successText,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                'Total ${formatInr(item.totalAmount)}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (item.orderNumber.isNotEmpty &&
                      item.orderNumber != item.displayTitle)
                    _kv('Order no.', item.orderNumber),
                  if (item.invoiceNumber.isNotEmpty &&
                      item.invoiceNumber != item.displayTitle)
                    _kv('Invoice', item.invoiceNumber),
                  if ((item.poNumber ?? '').isNotEmpty)
                    _kv('PO number', item.poNumber!),
                  if (_fmtDate(item.displayDate).isNotEmpty)
                    _kv('Date', _fmtDate(item.displayDate)),
                  if (_fmtDate(item.dueDate).isNotEmpty)
                    _kv(
                      'Due date',
                      _fmtDate(item.dueDate),
                      valueColor: item.isOverdue ? AppColors.dangerText : null,
                    ),
                  if ((item.paymentMethod ?? '').isNotEmpty)
                    _kv('Payment mode', item.paymentMethod!),
                  if (_fmtDate(item.paymentDate).isNotEmpty)
                    _kv('Last paid', _fmtDate(item.paymentDate)),
                  if ((item.orderStatus ?? '').isNotEmpty)
                    _kv('Order status', item.orderStatus!),
                  if ((item.invoiceStatus ?? '').isNotEmpty)
                    _kv('Invoice status', item.invoiceStatus!),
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
                  _kv('Shop / Name', item.displayRetailer),
                  if ((item.ownerName ?? '').isNotEmpty &&
                      item.ownerName != item.displayRetailer)
                    _kv('Owner', item.ownerName!),
                  if ((item.retailerCode ?? '').isNotEmpty)
                    _kv('Code', item.retailerCode!),
                  if ((item.retailerMobile ?? '').isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 110,
                            child: Text(
                              'Contact',
                              style: TextStyle(
                                  fontSize: 13.5, color: AppColors.muted),
                            ),
                          ),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: InkWell(
                                onTap: () =>
                                    _callRetailer(item.retailerMobile!),
                                child: Text(
                                  item.retailerMobile!,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.blue,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (locationParts.isNotEmpty)
                    _kv('Address', locationParts.join(', ')),
                  if ((item.billingAddress ?? '').isNotEmpty &&
                      item.billingAddress != locationParts.join(', '))
                    _kv('Billing', item.billingAddress!),
                  if ((item.gst ?? '').isNotEmpty) _kv('GST', item.gst!),
                ],
              ),
            ),
            if (item.payments.isNotEmpty) ...[
              const SizedBox(height: 12),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionTitle(
                      'Payment History (${item.payments.length})',
                      Icons.payments_outlined,
                    ),
                    const SizedBox(height: 10),
                    for (var i = 0; i < item.payments.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 14, color: AppColors.border),
                      _paymentRecordRow(item.payments[i]),
                    ],
                  ],
                ),
              ),
            ],
            if (item.timeline.isNotEmpty) ...[
              const SizedBox(height: 12),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionTitle('Timeline', Icons.timeline_rounded),
                    const SizedBox(height: 10),
                    for (var i = 0; i < item.timeline.length; i++)
                      _timelineRow(
                        item.timeline[i],
                        isLast: i == item.timeline.length - 1,
                      ),
                  ],
                ),
              ),
            ],
            if (item.items.isNotEmpty ||
                item.itemsCount > 0 ||
                _loadingDetail) ...[
              const SizedBox(height: 12),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionTitle(
                      item.items.isNotEmpty
                          ? 'Items (${item.items.length})'
                          : 'Items (${item.itemsCount})',
                      Icons.inventory_2_outlined,
                    ),
                    const SizedBox(height: 10),
                    if (_loadingDetail && item.items.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else if (item.items.isEmpty)
                      Text(
                        '${item.itemsCount} ${item.itemsCount == 1 ? 'item' : 'items'} in this order.',
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.muted,
                        ),
                      )
                    else
                      for (var i = 0; i < item.items.length; i++) ...[
                        if (i > 0)
                          const Divider(height: 14, color: AppColors.border),
                        _itemRow(item.items[i]),
                      ],
                  ],
                ),
              ),
            ],
            if ((item.notes ?? '').isNotEmpty) ...[
              const SizedBox(height: 12),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionTitle('Notes', Icons.notes_rounded),
                    const SizedBox(height: 8),
                    Text(
                      item.notes!,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppColors.text,
                      ),
                    ),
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
                          icon: const Icon(Icons.receipt_long_outlined,
                              size: 20),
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
                          icon: const Icon(Icons.picture_as_pdf_outlined,
                              size: 20),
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

  Widget _kv(String k, String v, {Color? valueColor}) => Padding(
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
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: valueColor ?? AppColors.text,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _paymentRecordRow(SalesmanCollectionPaymentRecord r) {
    final meta = [
      if (r.paymentMode.isNotEmpty) r.paymentMode,
      if (_fmtDate(r.paymentDate).isNotEmpty) _fmtDate(r.paymentDate),
      if (r.referenceNumber.isNotEmpty) 'Ref: ${r.referenceNumber}',
      if (r.collectedBy.isNotEmpty) r.collectedBy,
    ].join(' · ');

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                formatInr(r.amount),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.successText,
                ),
              ),
              if (meta.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  meta,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
              if (r.notes.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  r.notes,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.text,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (r.status.isNotEmpty)
          StatusPill(label: r.status, color: AppColors.successText),
      ],
    );
  }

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
