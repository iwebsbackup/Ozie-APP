import 'dart:async';

import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/pill_bottom_nav.dart';
import '../../widgets/product_qty_button.dart';
import 'core/distributor_catalog_models.dart';
import 'distributor_cart_screen.dart';
import 'distributor_widgets.dart';
import 'service/distributor_cart_service.dart';
import 'service/distributor_catalog_service.dart';

/// Master switch for the Catalog quick action on Distributor Home.
/// false -> tapping "Catalog" shows "coming soon".
/// true  -> tapping "Catalog" opens [DistributorCatalogScreen].
const bool kCatalogEnabled = true;

typedef DistributorCatalogLoader = Future<CatalogPage> Function({
  required bool orderMode,
  int page,
  int limit,
  String search,
  int categoryId,
  String brand,
  bool includeUnavailable,
  bool force,
});

/// Distributor catalog.
/// - [orderMode] == false -> "Catalog" (v1/manage/products, browse only).
/// - [orderMode] == true  -> "Place Order" (v1/distributor/catalog + cart,
///   using the fast Catalog grid UI).
class DistributorCatalogScreen extends StatefulWidget {
  /// Called with the shell tab index (0 Home, 1 Reports, 2 Voice,
  /// 3 Dispatch, 4 Settings) after this screen closes.
  final ValueChanged<int>? onSelectTab;

  /// false -> "Catalog" (v1/manage/products, browse only).
  /// true  -> "Place Order" (v1/distributor/catalog + cart, add to cart).
  final bool orderMode;

  /// Shell tab to highlight in the bottom nav (0 Home ... 4 Settings).
  final int navIndex;

  /// Optional test overrides.
  final CatalogPage? initialPage;
  final DistributorCatalogLoader? catalogLoader;

  const DistributorCatalogScreen({
    super.key,
    this.onSelectTab,
    this.orderMode = false,
    this.navIndex = 0,
    this.initialPage,
    this.catalogLoader,
  });

  @override
  State<DistributorCatalogScreen> createState() =>
      _DistributorCatalogScreenState();
}

class _DistributorCatalogScreenState extends State<DistributorCatalogScreen> {
  static const int _pageSize = 16;

  final _scroll = ScrollController();
  final _searchCtl = TextEditingController();
  final _searchFocus = FocusNode();
  bool _searching = false;
  Timer? _debounce;
  final _cart = DistributorCartService.instance;

  List<CatalogProduct> _products = [];
  List<CatalogOption> _categories = [];
  List<String> _brands = [];

  bool _loading = true;
  bool _refreshing = false;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  String? _error;
  int _page = 1;
  int _totalPages = 1;
  int _total = 0;
  int _req = 0;

  String _search = '';
  int _categoryId = 0;
  String _brand = '';
  late bool _includeUnavailable = !widget.orderMode;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    if (widget.orderMode) {
      _cart.addListener(_onCartChange);
      if (widget.initialPage == null && widget.catalogLoader == null) {
        _cart.refresh().catchError((_) {});
      }
    }

    if (widget.initialPage != null) {
      _applyPage(widget.initialPage!, reset: true);
      _loading = false;
      return;
    }

    final cached = widget.catalogLoader == null
        ? DistributorCatalogService.cached(
            orderMode: widget.orderMode,
            page: 1,
            limit: _pageSize,
            search: _search,
            categoryId: _categoryId,
            brand: _brand,
            includeUnavailable: _includeUnavailable,
          )
        : null;
    if (cached != null) {
      _applyPage(cached, reset: true);
      _loading = false;
      _load(reset: true, silent: true);
    } else {
      _load();
    }
  }

  void _onCartChange() {
    if (mounted) setState(() {});
  }

  Future<void> _cartAction(Future<void> Function() f) async {
    try {
      await f();
    } on ApiException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not update cart.');
    }
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(m),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _cart.removeListener(_onCartChange);
    _scroll.dispose();
    _searchCtl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loadingMore || _loading || _loadMoreFailed) return;
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) {
      if (_page < _totalPages) _load(reset: false);
    }
  }

  void _fillViewportIfNeeded() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _loading || _loadingMore || _loadMoreFailed) return;
      if (!_scroll.hasClients) return;
      if (_page >= _totalPages) return;
      final pos = _scroll.position;
      if (pos.maxScrollExtent - pos.pixels < 400) {
        _load(reset: false);
      }
    });
  }

  void _applyPage(CatalogPage r, {required bool reset}) {
    _page = r.page;
    _totalPages = r.totalPages;
    _total = r.total;
    if (reset) {
      _products = r.products;
    } else {
      final seen = _products.map((e) => e.id).toSet();
      _products = [
        ..._products,
        ...r.products.where((p) => seen.add(p.id)),
      ];
    }
    if (_categories.isEmpty && r.categories.isNotEmpty) {
      _categories = r.categories;
    }
    if (_brands.isEmpty && r.brands.isNotEmpty) {
      _brands = r.brands;
    }
  }

  Future<void> _load({
    bool reset = true,
    bool force = false,
    bool silent = false,
  }) async {
    if (!reset && (_loadingMore || _loading || _page >= _totalPages)) return;
    final id = ++_req;

    if (reset) {
      _loadMoreFailed = false;
      if (!force && widget.catalogLoader == null) {
        final hit = DistributorCatalogService.cached(
          orderMode: widget.orderMode,
          page: 1,
          limit: _pageSize,
          search: _search,
          categoryId: _categoryId,
          brand: _brand,
          includeUnavailable: _includeUnavailable,
        );
        if (hit != null && !silent) {
          setState(() {
            _applyPage(hit, reset: true);
            _loading = false;
            _refreshing = false;
            _error = null;
          });
          return;
        }
      }
      if (!silent) {
        setState(() {
          if (_products.isEmpty) {
            _loading = true;
          } else {
            _refreshing = true;
          }
          _error = null;
        });
      }
    } else {
      setState(() => _loadingMore = true);
    }

    try {
      final loader = widget.catalogLoader ?? DistributorCatalogService.get;
      final r = await loader(
        orderMode: widget.orderMode,
        page: reset ? 1 : _page + 1,
        limit: _pageSize,
        search: _search,
        categoryId: _categoryId,
        brand: _brand,
        includeUnavailable: _includeUnavailable,
        force: force,
      );
      if (!mounted || id != _req) return;
      setState(() {
        _applyPage(r, reset: reset);
        _loading = false;
        _refreshing = false;
        _loadingMore = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted || id != _req) return;
      setState(() {
        if (_products.isEmpty) _error = e.message;
        if (!reset) _loadMoreFailed = true;
        _loading = false;
        _refreshing = false;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || id != _req) return;
      setState(() {
        if (_products.isEmpty) _error = 'Could not load catalog.';
        if (!reset) _loadMoreFailed = true;
        _loading = false;
        _refreshing = false;
        _loadingMore = false;
      });
    }
  }

  void _openSearch() {
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _closeSearch() {
    _debounce?.cancel();
    _searchCtl.clear();
    final changed = _search.isNotEmpty;
    setState(() {
      _searching = false;
      _search = '';
    });
    if (changed) _load(reset: true);
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), () {
      final q = v.trim();
      if (q == _search) return;
      _search = q;
      _load(reset: true);
    });
  }

  void _onSearchSubmit(String v) {
    _debounce?.cancel();
    final q = v.trim();
    if (q == _search) return;
    _search = q;
    _load(reset: true);
  }

  void _setBrand(String b) {
    if (b == _brand) return;
    setState(() => _brand = b);
    _load(reset: true);
  }

  bool get _defaultIncludeUnavailable => !widget.orderMode;

  int get _activeFilters =>
      (_categoryId > 0 ? 1 : 0) +
      (_brand.isNotEmpty ? 1 : 0) +
      (_includeUnavailable != _defaultIncludeUnavailable ? 1 : 0);

  void _clearFilters() {
    if (_activeFilters == 0) return;
    setState(() {
      _categoryId = 0;
      _brand = '';
      _includeUnavailable = _defaultIncludeUnavailable;
    });
    _load(reset: true);
  }

  Future<void> _openFilters() async {
    var cat = _categoryId;
    var brand = _brand;
    var unavailable = _includeUnavailable;

    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 640),
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.8,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Filters',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close, color: AppColors.text),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_categories.isNotEmpty) ...[
                          _sheetTitle('Category'),
                          Wrap(
                            children: [
                              _chip('All', cat == 0,
                                  () => setSheet(() => cat = 0)),
                              for (final o in _categories)
                                _chip(o.name, cat == o.id,
                                    () => setSheet(() => cat = o.id)),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (_brands.isNotEmpty) ...[
                          _sheetTitle('Brand'),
                          Wrap(
                            children: [
                              _chip('All brands', brand.isEmpty,
                                  () => setSheet(() => brand = '')),
                              for (final b in _brands)
                                _chip(b, brand == b,
                                    () => setSheet(() => brand = b)),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Show out of stock',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.text,
                            ),
                          ),
                          value: unavailable,
                          onChanged: (v) => setSheet(() => unavailable = v),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => setSheet(() {
                            cat = 0;
                            brand = '';
                            unavailable = _defaultIncludeUnavailable;
                          }),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            foregroundColor: AppColors.text,
                            side: const BorderSide(color: AppColors.border),
                          ),
                          child: const Text('Reset'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => Navigator.of(ctx).pop(true),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.blue,
                            minimumSize: const Size(0, 44),
                          ),
                          child: const Text('Apply'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (applied != true || !mounted) return;
    if (cat == _categoryId &&
        brand == _brand &&
        unavailable == _includeUnavailable) {
      return;
    }
    setState(() {
      _categoryId = cat;
      _brand = brand;
      _includeUnavailable = unavailable;
    });
    _load(reset: true);
  }

  Future<void> _openCart() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const DistributorCartScreen()),
    );
    if (!mounted) return;
    _cart.refresh().catchError((_) {});
  }

  void _goTab(int i) {
    Navigator.of(context).pop();
    widget.onSelectTab?.call(i);
  }

  Widget _bottomNav() => PillBottomNav(
        onMicTap: () => _goTab(2),
        left: [
          PillNavItem(
            label: 'Home',
            selected: widget.navIndex == 0,
            onTap: () => _goTab(0),
            icon: (c, s) =>
                HugeIcon(icon: HugeIcons.strokeRoundedHome03, color: c, size: s),
          ),
          PillNavItem(
            label: 'Reports',
            selected: widget.navIndex == 1,
            onTap: () => _goTab(1),
            icon: (c, s) => HugeIcon(
                icon: HugeIcons.strokeRoundedChart,
                color: c,
                size: s,
                strokeWidth: 1.5),
          ),
        ],
        right: [
          PillNavItem(
            label: 'Dispatch',
            selected: widget.navIndex == 3,
            onTap: () => _goTab(3),
            icon: (c, s) => HugeIcon(
                icon: HugeIcons.strokeRoundedDeliveryTruck01,
                color: c,
                size: s,
                strokeWidth: 1.5),
          ),
          PillNavItem(
            label: 'Settings',
            selected: widget.navIndex == 4,
            onTap: () => _goTab(4),
            icon: (c, s) => HugeIcon(
                icon: HugeIcons.strokeRoundedSettings01,
                color: c,
                size: s,
                strokeWidth: 1.5),
          ),
        ],
      );

  void _openDetails(CatalogProduct p) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _ProductSheet(
        p,
        orderMode: widget.orderMode,
        cart: _cart,
        onAction: _cartAction,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalCases = _cart.totalCases;
    return Scaffold(
      backgroundColor: AppColors.bg,
      extendBody: !widget.orderMode,
      appBar: widget.orderMode
          ? AppBar(
              backgroundColor: AppColors.card,
              surfaceTintColor: Colors.transparent,
              centerTitle: false,
              titleSpacing: 0,
              leadingWidth: 48,
              leading: IconButton(
                tooltip: 'Back',
                icon: const HugeIcon(
                  icon: HugeIcons.strokeRoundedChevronLeft,
                  color: AppColors.text,
                  strokeWidth: 1.5,
                ),
                onPressed: () {
                  if (_searching) {
                    _closeSearch();
                    return;
                  }
                  Navigator.of(context).maybePop();
                },
              ),
              title: _searching
                  ? TextField(
                      controller: _searchCtl,
                      focusNode: _searchFocus,
                      textInputAction: TextInputAction.search,
                      onSubmitted: _onSearchSubmit,
                      onChanged: _onSearch,
                      decoration: const InputDecoration(
                        hintText: 'Search products',
                        hintStyle:
                            TextStyle(fontSize: 16, color: AppColors.muted),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text,
                      ),
                    )
                  : const Text(
                      'Place Order',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
              actions: [
                if (_searching)
                  IconButton(
                    tooltip: 'Close search',
                    onPressed: _closeSearch,
                    icon: const Icon(Icons.close, color: AppColors.text),
                  )
                else
                  IconButton(
                    tooltip: 'Search',
                    onPressed: _openSearch,
                    icon: const Icon(Icons.search, color: AppColors.text),
                  ),
                if (!_searching)
                  IconButton(
                    tooltip: 'Cart',
                    onPressed: _openCart,
                    icon: Badge(
                      isLabelVisible: totalCases > 0,
                      label: Text(totalCases > 99 ? '99+' : '$totalCases'),
                      child: const Icon(
                        Icons.shopping_cart_outlined,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                const SizedBox(width: 4),
              ],
            )
          : AppBar(
              automaticallyImplyLeading: false,
              titleSpacing: 16,
              backgroundColor: AppColors.card,
              surfaceTintColor: Colors.transparent,
              title: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (c, a) => FadeTransition(
                  opacity: a,
                  child: SizeTransition(
                      sizeFactor: a,
                      axis: Axis.horizontal,
                      alignment: Alignment.centerLeft,
                      child: c),
                ),
                child: _searching
                    ? _searchPill()
                    : const Align(
                        key: ValueKey('title'),
                        alignment: Alignment.centerLeft,
                        child: Text('Catalog',
                            style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text)),
                      ),
              ),
              actions: _searching
                  ? const []
                  : [
                      IconButton(
                        tooltip: 'Search',
                        icon: const Icon(Icons.search_rounded,
                            color: AppColors.text),
                        onPressed: _openSearch,
                      ),
                      const SizedBox(width: 4),
                    ],
            ),
      bottomNavigationBar: widget.orderMode ? null : _bottomNav(),
      body: SafeArea(
        top: false,
        bottom: false,
        child: _body(),
      ),
    );
  }

  Widget _searchPill() => Container(
        key: const ValueKey('search'),
        height: 42,
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: AppColors.border),
        ),
        child: TextField(
          controller: _searchCtl,
          autofocus: true,
          onChanged: _onSearch,
          textInputAction: TextInputAction.search,
          style: const TextStyle(fontSize: 15, color: AppColors.text),
          decoration: InputDecoration(
            hintText: 'Search product or brand',
            hintStyle: const TextStyle(color: AppColors.muted, fontSize: 14.5),
            prefixIcon: const Icon(Icons.search_rounded,
                size: 20, color: AppColors.muted),
            suffixIcon: IconButton(
              tooltip: 'Close search',
              icon: const Icon(Icons.close_rounded,
                  size: 20, color: AppColors.text),
              onPressed: _closeSearch,
            ),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 11),
          ),
        ),
      );

  Widget _body() {
    if (_loading && _products.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _products.isEmpty) {
      return ErrorView(message: _error!, onRetry: () => _load(reset: true));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final pad = w <= 360 ? 12.0 : (w < 600 ? 16.0 : 24.0);
        final gap = w <= 360 ? 8.0 : 12.0;
        final cols = ((w - 2 * pad + gap) / (160 + gap)).floor().clamp(2, 5);
        final tileW = (w - 2 * pad - gap * (cols - 1)) / cols;
        final scale = (w / 392.0).clamp(0.82, 1.18).toDouble();
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final extent = tileW * 0.78 + 24 + 92 * scale * textScale;
        final bottomInset = MediaQuery.paddingOf(context).bottom;

        _fillViewportIfNeeded();

        return RefreshIndicator(
          onRefresh: () => _load(reset: true, force: true),
          child: CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (_refreshing)
                const SliverToBoxAdapter(
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              SliverToBoxAdapter(child: _filters(pad)),
              if (!widget.orderMode && _products.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(pad + 2, 0, pad, 10),
                    child: Text(
                      _total == 1 ? '1 product' : '$_total products',
                      style: TextStyle(
                        fontSize: 13 * scale,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ),
              if (_products.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Text(
                      'No products found',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(pad, 0, pad, 24 + bottomInset),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      mainAxisSpacing: gap,
                      crossAxisSpacing: gap,
                      mainAxisExtent: extent,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, i) {
                        final p = _products[i];
                        return _OrderProductCard(
                          product: p,
                          orderMode: widget.orderMode,
                          qty: _cart.qtyOf(p.id),
                          wished: _cart.isWished(p.id),
                          scale: scale,
                          tileWidth: tileW,
                          onTap: () => _openDetails(p),
                          onWish: () => _cart.toggleWish(p.id),
                          onAdd: () => _cartAction(
                              () => _cart.add(p.id, product: p)),
                          onPlus: () => _cartAction(() => _cart.setQty(
                              p.id, _cart.qtyOf(p.id) + 1,
                              product: p)),
                          onMinus: () => _cartAction(() => _cart.setQty(
                              p.id, _cart.qtyOf(p.id) - 1,
                              product: p)),
                        );
                      },
                      childCount: _products.length,
                    ),
                  ),
                ),
              if (_loadingMore)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 24 + bottomInset),
                    child: const Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _filters(double pad) {
    final allSelected = _activeFilters == 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 12, pad, 12),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _pill('All', allSelected, _clearFilters),
                  ..._brands.map(
                    (b) => _pill(
                      b,
                      _brand == b,
                      () => _setBrand(_brand == b ? '' : b),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Badge(
            isLabelVisible: _activeFilters > 0,
            label: Text('$_activeFilters'),
            child: Material(
              color: AppColors.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: _activeFilters > 0 ? AppColors.blue : AppColors.border,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: _openFilters,
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(
                    Icons.tune_rounded,
                    size: 20,
                    color: _activeFilters > 0 ? AppColors.blue : AppColors.text,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sheetTitle(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 8),
        child: Text(
          t,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
      );

  Widget _pill(String label, bool selected, VoidCallback onTap) {
    const shapeBase = StadiumBorder();
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? const Color(0xFFDCE9FA) : AppColors.card,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? AppColors.blue : AppColors.border),
        ),
        child: InkWell(
          customBorder: shapeBase,
          onTap: onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: selected ? AppColors.blue : AppColors.text,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: const Color(0xFFDCE9FA),
        labelStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: selected ? AppColors.blue : AppColors.text,
        ),
        side: BorderSide(color: selected ? AppColors.blue : AppColors.border),
        backgroundColor: AppColors.card,
        showCheckmark: false,
      ),
    );
  }
}

class _OrderProductCard extends StatelessWidget {
  final CatalogProduct product;
  final bool orderMode;
  final int qty;
  final bool wished;
  final double scale;
  final double tileWidth;
  final VoidCallback onTap;
  final VoidCallback onWish;
  final VoidCallback onAdd;
  final VoidCallback onPlus;
  final VoidCallback onMinus;

  const _OrderProductCard({
    required this.product,
    required this.orderMode,
    required this.qty,
    required this.wished,
    required this.scale,
    required this.tileWidth,
    required this.onTap,
    required this.onWish,
    required this.onAdd,
    required this.onPlus,
    required this.onMinus,
  });

  @override
  Widget build(BuildContext context) {
    final p = product;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheW = (tileWidth * dpr).ceil().clamp(200, 800);
    final discount = p.discountPct;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: AppColors.inputBg,
                    child: p.photoUrl.isNotEmpty
                        ? Image.network(
                            p.photoUrl,
                            fit: BoxFit.cover,
                            cacheWidth: cacheW,
                            filterQuality: FilterQuality.low,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.image_outlined,
                              color: AppColors.muted,
                            ),
                          )
                        : const Icon(
                            Icons.image_outlined,
                            color: AppColors.muted,
                          ),
                  ),
                  if (orderMode)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        style:
                            IconButton.styleFrom(backgroundColor: Colors.white),
                        onPressed: onWish,
                        icon: Icon(
                          wished ? Icons.favorite : Icons.favorite_border,
                          color:
                              wished ? AppColors.dangerText : AppColors.muted,
                          size: 20,
                        ),
                      ),
                    ),
                  if (orderMode && (qty > 0 || p.isOrderable))
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: ProductQtyButton(
                        quantity: qty,
                        canIncrease: p.isOrderable && qty < p.stock,
                        color: AppColors.blue,
                        onAdd: onAdd,
                        onPlus: onPlus,
                        onMinus: onMinus,
                      ),
                    ),
                  if (discount > 0)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.successText,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '$discount% OFF',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10 * scale,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13 * scale,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                  if (p.brand.isNotEmpty)
                    Text(
                      p.brand,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11 * scale,
                        color: AppColors.muted,
                      ),
                    ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        formatInr(p.billingCase, decimals: false),
                        style: TextStyle(
                          fontSize: 14 * scale,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                      if (p.mrpCase > p.billingCase) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            formatInr(p.mrpCase, decimals: false),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11 * scale,
                              color: AppColors.muted,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    !p.isOrderable
                        ? 'Out of stock'
                        : p.isLowStock
                            ? 'Low stock · ${p.stock}'
                            : 'Stock ${p.stock}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11 * scale,
                      color: !p.isOrderable
                          ? AppColors.dangerText
                          : AppColors.muted,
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
}

class _ProductSheet extends StatelessWidget {
  final CatalogProduct p;
  final bool orderMode;
  final DistributorCartService cart;
  final Future<void> Function(Future<void> Function()) onAction;

  const _ProductSheet(
    this.p, {
    required this.orderMode,
    required this.cart,
    required this.onAction,
  });

  Widget _row(BuildContext context, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 120,
              child: Text(
                k,
                style: TextStyle(
                  fontSize: context.fit(13.5),
                  color: AppColors.muted,
                ),
              ),
            ),
            Expanded(
              child: Text(
                v,
                style: TextStyle(
                  fontSize: context.fit(14),
                  fontWeight: FontWeight.w600,
                  color: AppColors.text,
                ),
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      ('Price / case', formatInr(p.billingCase, decimals: false)),
      if (p.mrpCase > 0) ('MRP / case', formatInr(p.mrpCase, decimals: false)),
      if (p.unitsPerCase > 0) ('Units / case', '${p.unitsPerCase}'),
      if (p.packLine.isNotEmpty) ('Pack', p.packLine),
      ('Stock', '${p.stock}'),
    ];
    final fallback = Container(
      width: context.fit(150),
      height: context.fit(150),
      color: AppColors.bg,
      child: Icon(
        Icons.inventory_2_outlined,
        size: context.fit(60),
        color: AppColors.muted,
      ),
    );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.62,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      builder: (_, ctl) => ListView(
        controller: ctl,
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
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
          const SizedBox(height: 16),
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: p.photoUrl.isEmpty
                  ? fallback
                  : Image.network(
                      p.photoUrl,
                      width: context.fit(150),
                      height: context.fit(150),
                      fit: BoxFit.cover,
                      cacheWidth: 400,
                      filterQuality: FilterQuality.low,
                      errorBuilder: (_, _, _) => fallback,
                    ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            p.name,
            style: TextStyle(
              fontSize: context.fit(20),
              fontWeight: FontWeight.w800,
              color: AppColors.text,
            ),
          ),
          if (p.brand.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              p.brand,
              style: TextStyle(
                fontSize: context.fit(14),
                color: AppColors.muted,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: p.isOrderable
                      ? AppColors.successBg
                      : AppColors.dangerBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  p.isOrderable ? 'In stock' : 'Out of stock',
                  style: TextStyle(
                    fontSize: context.fit(11.5),
                    fontWeight: FontWeight.w700,
                    color: p.isOrderable
                        ? AppColors.successText
                        : AppColors.dangerText,
                  ),
                ),
              ),
              const Spacer(),
              if (orderMode && (cart.qtyOf(p.id) > 0 || p.isOrderable))
                AnimatedBuilder(
                  animation: cart,
                  builder: (_, _) {
                    final q = cart.qtyOf(p.id);
                    return ProductQtyButton(
                      quantity: q,
                      canIncrease: p.isOrderable && q < p.stock,
                      color: AppColors.blue,
                      onAdd: () => onAction(() => cart.add(p.id, product: p)),
                      onPlus: () =>
                          onAction(() => cart.setQty(p.id, q + 1, product: p)),
                      onMinus: () =>
                          onAction(() => cart.setQty(p.id, q - 1, product: p)),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(color: AppColors.border),
          for (final r in rows) _row(context, r.$1, r.$2),
          if (p.details.isNotEmpty) ...[
            const Divider(color: AppColors.border),
            const SizedBox(height: 6),
            Text(
              'Details',
              style: TextStyle(
                fontSize: context.fit(14),
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              p.details,
              style: TextStyle(
                fontSize: context.fit(13.5),
                height: 1.4,
                color: AppColors.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
