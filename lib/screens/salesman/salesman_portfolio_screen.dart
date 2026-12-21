import 'dart:async';

import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../widgets/app_widgets.dart';
import '../distributor/distributor_widgets.dart' show StatusPill, kAmber;
import 'salesman_mappls_nav_screen.dart';
import 'salesman_merged_route_screen.dart';
import 'salesman_models.dart';
import 'salesman_place_order_screen.dart';
import 'salesman_retailer_detail_sheet.dart';
import 'salesman_service.dart';

typedef SalesmanPortfolioLoader = Future<SalesmanPortfolioPage> Function({
  int page,
  int limit,
  String search,
  String status,
  String category,
});

typedef SalesmanPortfolioRemover = Future<String> Function({
  required int retailerId,
  int formId,
});

/// Dedicated Portfolio screen opened from the Salesman Dashboard "Portfolio"
/// tile or Settings, backed by `GET v1/salesman/portfolio`.
class SalesmanPortfolioScreen extends StatefulWidget {
  final Session session;
  final SalesmanPortfolioPage? initialPage;
  final SalesmanPortfolioLoader? loader;
  final SalesmanPortfolioRemover? remover;

  const SalesmanPortfolioScreen({
    super.key,
    required this.session,
    this.initialPage,
    this.loader,
    this.remover,
  });

  @override
  State<SalesmanPortfolioScreen> createState() =>
      _SalesmanPortfolioScreenState();
}

class _SalesmanPortfolioScreenState extends State<SalesmanPortfolioScreen> {
  static const int _pageSize = 20;

  final ScrollController _scroll = ScrollController();
  final TextEditingController _searchCtrl = TextEditingController();
  final List<SalesmanPortfolioItem> _items = [];
  final Set<int> _removingKeys = <int>{};
  Timer? _debounce;

  SalesmanPortfolioSummary _summary = const SalesmanPortfolioSummary();
  int _page = 1;
  int _total = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _searching = false;
  String? _error;
  String? _moreError;
  String _searchQuery = '';
  String _statusFilter = 'All';
  String _categoryFilter = 'ALL';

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

  SalesmanPortfolioLoader get _fetch =>
      widget.loader ?? SalesmanService.getPortfolio;

  void _applyFirstPage(SalesmanPortfolioPage p) {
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
        status: _statusFilter == 'All' ? '' : _statusFilter.toLowerCase(),
        category: _categoryFilter == 'ALL' ? '' : _categoryFilter,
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
        setState(() => _applyFirstPage(const SalesmanPortfolioPage()));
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
        _error = 'Could not load portfolio. Please try again.';
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    setState(() {
      _loadingMore = true;
      _moreError = null;
    });
    try {
      final p = await _fetch(
        page: _page + 1,
        limit: _pageSize,
        search: _searchQuery,
        status: _statusFilter == 'All' ? '' : _statusFilter.toLowerCase(),
        category: _categoryFilter == 'ALL' ? '' : _categoryFilter,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(p.items);
        _page = p.page;
        _total = p.total;
        _hasMore = p.hasMore && p.items.isNotEmpty;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _moreError = e is ApiException ? e.message : 'Could not load more.';
      });
    }
  }

  void _onSearchChanged(String value) {
    setState(() => _searchQuery = value.trim());
    if (widget.initialPage != null && widget.loader == null) return;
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
      if (widget.initialPage == null || widget.loader != null) {
        _load();
      }
    }
  }

  void _setStatusFilter(String status) {
    if (_statusFilter == status) return;
    setState(() => _statusFilter = status);
    if (widget.initialPage == null || widget.loader != null) {
      _load();
    }
  }

  void _setCategoryFilter(String category) {
    if (_categoryFilter == category) return;
    setState(() => _categoryFilter = category);
    if (widget.initialPage == null || widget.loader != null) {
      _load();
    }
  }

  List<String> get _availableCategories {
    final cats = _items
        .map((e) => e.category.trim().toUpperCase())
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return cats;
  }

  List<SalesmanPortfolioItem> get _filteredItems {
    final q = _searchQuery.toLowerCase();
    return _items.where((item) {
      if (_statusFilter == 'Active' && !item.isActive) return false;
      if (_statusFilter == 'Inactive' && item.isActive) return false;
      if (_categoryFilter != 'ALL' &&
          item.category.trim().toUpperCase() != _categoryFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return item.shopName.toLowerCase().contains(q) ||
          item.ownerName.toLowerCase().contains(q) ||
          item.retailerCode.toLowerCase().contains(q) ||
          item.mobile.toLowerCase().contains(q) ||
          item.city.toLowerCase().contains(q) ||
          item.areaLocality.toLowerCase().contains(q) ||
          item.state.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _openMergedRoute() async {
    final withPin =
        _filteredItems.where((e) => e.hasLocation).map((e) => e.toSalesmanAddress()).toList();
    if (withPin.isEmpty) {
      showStatus(context, 'No outlet has a GPS map location.', error: true);
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SalesmanMergedRouteScreen(stops: withPin),
      ),
    );
  }

  Future<void> _openPlaceOrder(SalesmanPortfolioItem item) async {
    final placed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => SalesmanPlaceOrderScreen(
          session: widget.session,
          initialRetailer: item.toSalesmanAddress(),
        ),
      ),
    );
    if (placed == true && mounted) {
      _load(silent: true);
    }
  }

  Future<void> _callRetailer(SalesmanPortfolioItem item) async {
    if (item.mobile.isEmpty) return;
    final launched = await launchUrl(Uri(scheme: 'tel', path: item.mobile));
    if (!launched && mounted) {
      showStatus(context, 'Could not open dialer.', error: true);
    }
  }

  void _openDirections(SalesmanPortfolioItem item) {
    if (!item.hasLocation) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            SalesmanMapplsNavScreen(target: item.toSalesmanAddress()),
      ),
    );
  }

  int _itemKey(SalesmanPortfolioItem item) =>
      item.formId > 0 ? item.formId : item.retailerId;

  Future<void> _confirmAndRemove(SalesmanPortfolioItem item) async {
    final key = _itemKey(item);
    if (_removingKeys.contains(key)) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Retailer'),
        content: Text('Remove "${item.displayName}" from your portfolio?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.dangerText),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _removingKeys.add(key));
    try {
      String msg;
      if (widget.remover != null) {
        msg = await widget.remover!(
          retailerId: item.retailerId,
          formId: item.formId,
        );
      } else if (widget.initialPage != null && widget.loader == null) {
        msg = 'Removed from portfolio.';
      } else {
        msg = await SalesmanService.removePortfolioItem(
          retailerId: item.retailerId,
          formId: item.formId,
        );
      }
      if (!mounted) return;
      setState(() {
        _items.removeWhere((e) => _itemKey(e) == key);
        if (_total > 0) _total--;
        _summary = SalesmanPortfolioSummary(
          totalRetailers: (_summary.totalRetailers - 1).clamp(0, 999999),
          activeRetailers: item.isActive
              ? (_summary.activeRetailers - 1).clamp(0, 999999)
              : _summary.activeRetailers,
          inactiveRetailers: !item.isActive
              ? (_summary.inactiveRetailers - 1).clamp(0, 999999)
              : _summary.inactiveRetailers,
          totalForms: (_summary.totalForms - 1).clamp(0, 999999),
          pendingForms: !item.isActive
              ? (_summary.pendingForms - 1).clamp(0, 999999)
              : _summary.pendingForms,
          approvedForms: item.isActive
              ? (_summary.approvedForms - 1).clamp(0, 999999)
              : _summary.approvedForms,
          totalSales: _summary.totalSales,
          totalDue: _summary.totalDue,
          overdueAmount: _summary.overdueAmount,
          totalOrders: _summary.totalOrders,
        );
      });
      showStatus(context, msg);
    } on ApiException catch (e) {
      if (mounted) showStatus(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        showStatus(
          context,
          'Could not remove retailer. Please try again.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _removingKeys.remove(key));
    }
  }

  void _openDetail(SalesmanPortfolioItem item) {
    showSalesmanRetailerDetailSheet(
      context,
      item: item,
      detailLoader: (widget.initialPage == null && widget.loader == null)
          ? SalesmanService.getRetailerInfoDetail
          : null,
      onCall: item.mobile.isNotEmpty
          ? () {
              Navigator.of(context).pop();
              _callRetailer(item);
            }
          : null,
      onDirections: item.hasLocation
          ? () {
              Navigator.of(context).pop();
              _openDirections(item);
            }
          : null,
      onPlaceOrder: () {
        Navigator.of(context).pop();
        _openPlaceOrder(item);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    final visible = _filteredItems;
    final categories = _availableCategories;
    final hasPinned = visible.any((e) => e.hasLocation);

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
                textInputAction: TextInputAction.search,
                style: const TextStyle(fontSize: 16, color: AppColors.text),
                decoration: const InputDecoration(
                  hintText: 'Search shop, owner, code, mobile, city...',
                  hintStyle: TextStyle(fontSize: 14.5, color: AppColors.muted),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              )
            : const Text(
                'Portfolio',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
        actions: [
          if (hasPinned)
            IconButton(
              tooltip: 'Route Map',
              icon: const Icon(Icons.alt_route_rounded, color: AppColors.green),
              onPressed: _openMergedRoute,
            ),
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search',
            icon: Icon(
              _searching ? Icons.close_rounded : Icons.search_rounded,
              color: AppColors.text,
            ),
            onPressed: _toggleSearch,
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
            _summaryGrid(),
            const SizedBox(height: 12),
            _filterBar(categories),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Retailers & Outlets',
                    style: TextStyle(
                      fontSize: context.fit(17),
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ),
                if (!_loading)
                  Text(
                    '${_total > 0 ? _total : visible.length} total',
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
                    ? Icons.storefront_outlined
                    : Icons.search_off_rounded,
                text: _items.isEmpty
                    ? 'No retailers in your portfolio yet.'
                    : 'No outlets match your current search or filters.',
                actionLabel: _items.isEmpty ? 'Refresh' : 'Clear Filters',
                onAction: () {
                  if (_items.isEmpty) {
                    _load();
                  } else {
                    _searchCtrl.clear();
                    setState(() {
                      _searchQuery = '';
                      _statusFilter = 'All';
                      _categoryFilter = 'ALL';
                    });
                    if (widget.initialPage == null || widget.loader != null) {
                      _load();
                    }
                  }
                },
              )
            else ...[
              for (var i = 0; i < visible.length; i++)
                _PortfolioCard(
                  item: visible[i],
                  index: i + 1,
                  removing: _removingKeys.contains(_itemKey(visible[i])),
                  onTap: () => _openDetail(visible[i]),
                  onCall: visible[i].mobile.isNotEmpty
                      ? () => _callRetailer(visible[i])
                      : null,
                  onDirections: visible[i].hasLocation
                      ? () => _openDirections(visible[i])
                      : null,
                  onRemove: () => _confirmAndRemove(visible[i]),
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

  Widget _summaryGrid() {
    final s = _summary;
    return Row(
      children: [
        _kpiTile(
          value: '${s.totalForms}',
          label: 'TOTAL FORMS',
          icon: Icons.description_outlined,
          bgColor: const Color(0xFFF1F6FD),
          borderColor: const Color(0xFFCDE0FA),
          activeBorderColor: const Color(0xFF1D6CE0),
          labelColor: const Color(0xFF1D64C8),
          valueColor: const Color(0xFF1D6CE0),
          selected: _statusFilter == 'All',
          onTap: () => _setStatusFilter('All'),
        ),
        const SizedBox(width: 10),
        _kpiTile(
          value: '${s.pendingForms}',
          label: 'PENDING',
          icon: Icons.schedule_rounded,
          bgColor: const Color(0xFFFAF5EF),
          borderColor: const Color(0xFFEDE2D5),
          activeBorderColor: const Color(0xFFE5A00D),
          labelColor: const Color(0xFFD99B16),
          valueColor: const Color(0xFFF5B400),
          selected: _statusFilter == 'Inactive',
          onTap: () => _setStatusFilter('Inactive'),
        ),
        const SizedBox(width: 10),
        _kpiTile(
          value: '${s.approvedForms}',
          label: 'APPROVED',
          icon: Icons.check_rounded,
          bgColor: const Color(0xFFECF8F2),
          borderColor: const Color(0xFFCDE9DB),
          activeBorderColor: const Color(0xFF168A57),
          labelColor: const Color(0xFF1F7A52),
          valueColor: const Color(0xFF168A57),
          selected: _statusFilter == 'Active',
          onTap: () => _setStatusFilter('Active'),
        ),
      ],
    );
  }

  Widget _kpiTile({
    required String value,
    required String label,
    required IconData icon,
    required Color bgColor,
    required Color borderColor,
    required Color activeBorderColor,
    required Color labelColor,
    required Color valueColor,
    required bool selected,
    required VoidCallback onTap,
  }) =>
      Expanded(
        child: Material(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected ? activeBorderColor : borderColor,
                  width: selected ? 1.6 : 1.0,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, size: context.fit(13), color: labelColor),
                        const SizedBox(width: 4),
                        Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: context.fit(10.5),
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.35,
                            color: labelColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: context.fit(22),
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                        color: valueColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _filterBar(List<String> categories) {
    const statuses = ['All', 'Active', 'Inactive'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final st in statuses) ...[
            ChoiceChip(
              label: Text(st),
              selected: _statusFilter == st,
              onSelected: (_) => _setStatusFilter(st),
              selectedColor: AppColors.blue,
              backgroundColor: AppColors.card,
              side: BorderSide(
                color: _statusFilter == st ? AppColors.blue : AppColors.border,
              ),
              labelStyle: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _statusFilter == st ? Colors.white : AppColors.text,
              ),
              showCheckmark: false,
            ),
            const SizedBox(width: 8),
          ],
          if (categories.isNotEmpty) ...[
            Container(width: 1, height: 24, color: AppColors.border),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('All Cats'),
              selected: _categoryFilter == 'ALL',
              onSelected: (_) => _setCategoryFilter('ALL'),
              selectedColor: const Color(0xFF7C3AED),
              backgroundColor: AppColors.card,
              side: BorderSide(
                color: _categoryFilter == 'ALL'
                    ? const Color(0xFF7C3AED)
                    : AppColors.border,
              ),
              labelStyle: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color:
                    _categoryFilter == 'ALL' ? Colors.white : AppColors.text,
              ),
              showCheckmark: false,
            ),
            const SizedBox(width: 8),
            for (final cat in categories) ...[
              ChoiceChip(
                label: Text('Cat $cat'),
                selected: _categoryFilter == cat,
                onSelected: (_) => _setCategoryFilter(cat),
                selectedColor: const Color(0xFF7C3AED),
                backgroundColor: AppColors.card,
                side: BorderSide(
                  color: _categoryFilter == cat
                      ? const Color(0xFF7C3AED)
                      : AppColors.border,
                ),
                labelStyle: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color:
                      _categoryFilter == cat ? Colors.white : AppColors.text,
                ),
                showCheckmark: false,
              ),
              const SizedBox(width: 8),
            ],
          ],
        ],
      ),
    );
  }

  Widget _stateMessage({
    required IconData icon,
    required String text,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Column(
        children: [
          Icon(icon, size: 44, color: AppColors.muted),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              height: 1.4,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}

class _PortfolioCard extends StatelessWidget {
  final SalesmanPortfolioItem item;
  final int index;
  final bool removing;
  final VoidCallback onTap;
  final VoidCallback? onCall;
  final VoidCallback? onDirections;
  final VoidCallback onRemove;

  const _PortfolioCard({
    required this.item,
    required this.index,
    this.removing = false,
    required this.onTap,
    required this.onCall,
    required this.onDirections,
    required this.onRemove,
  });

  Color get _statusColor {
    final s = item.effectiveStatus.trim().toLowerCase();
    return switch (s) {
      'active' || 'approved' => AppColors.successText,
      'rejected' || 'inactive' || 'blocked' => AppColors.dangerText,
      'under_review' || 'pending' => kAmber,
      _ => item.hasLoggedIn ? AppColors.successText : AppColors.muted,
    };
  }

  bool get _showMetrics =>
      item.totalOrders > 0 ||
      item.lifetimeOrderValue > 0 ||
      item.dueAmount > 0 ||
      item.creditLimit > 0;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.blue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$index',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.blue,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.displayName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                        if (item.ownerName.isNotEmpty ||
                            item.retailerCode.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              [
                                if (item.ownerName.isNotEmpty) item.ownerName,
                                if (item.retailerCode.isNotEmpty)
                                  item.retailerCode,
                              ].join(' Â· '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      StatusPill(label: item.statusLabel, color: _statusColor),
                      if (item.category.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        StatusPill(
                          label: 'Cat ${item.category.toUpperCase()}',
                          color: const Color(0xFF7C3AED),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _infoLine(Icons.location_on_outlined, item.displayAddress),
              if (item.mobile.isNotEmpty) ...[
                const SizedBox(height: 6),
                _infoLine(Icons.phone_outlined, item.mobile),
              ],
              if (_showMetrics) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.inputBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      _miniStat('Orders', '${item.totalOrders}', AppColors.text),
                      _miniStat(
                        'Sales',
                        formatInr(item.lifetimeOrderValue, decimals: false),
                        AppColors.green,
                      ),
                      _miniStat(
                        item.dueAmount > 0 ? 'Due' : 'Credit Limit',
                        formatInr(
                          item.dueAmount > 0 ? item.dueAmount : item.creditLimit,
                          decimals: false,
                        ),
                        item.dueAmount > 0
                            ? AppColors.dangerText
                            : AppColors.blue,
                      ),
                    ],
                  ),
                ),
              ],
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(height: 1, color: AppColors.border),
              ),
              Row(
                children: [
                  SizedBox(
                    width: 40,
                    height: 40,
                    child: OutlinedButton(
                      onPressed: onCall,
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: AppColors.successText,
                        side: BorderSide(
                          color: onCall != null
                              ? AppColors.successText
                              : AppColors.border,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Icon(Icons.call, size: 18),
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 40,
                    height: 40,
                    child: OutlinedButton(
                      onPressed: onDirections,
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: AppColors.blue,
                        side: BorderSide(
                          color: onDirections != null
                              ? AppColors.blue
                              : AppColors.border,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Icon(Icons.directions_outlined, size: 18),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: SizedBox(
                      height: 40,
                      child: FilledButton.icon(
                        onPressed: removing ? null : onTap,
                        icon: const Icon(Icons.visibility_outlined, size: 16),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('View', maxLines: 1),
                        ),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          backgroundColor: AppColors.blue,
                          textStyle: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: SizedBox(
                      height: 40,
                      child: OutlinedButton.icon(
                        onPressed: removing ? null : onRemove,
                        icon: removing
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.dangerText,
                                ),
                              )
                            : const Icon(Icons.delete_outline_rounded, size: 16),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Remove', maxLines: 1),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          foregroundColor: AppColors.dangerText,
                          side: const BorderSide(color: AppColors.dangerText),
                          textStyle: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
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

  Widget _infoLine(IconData icon, String text) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: AppColors.muted),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: AppColors.text,
              ),
            ),
          ),
        ],
      );

  Widget _miniStat(String label, String value, Color color) => Expanded(
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ],
        ),
      );
}
