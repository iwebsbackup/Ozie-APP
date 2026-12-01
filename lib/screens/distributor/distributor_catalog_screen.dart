import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/pill_bottom_nav.dart';
import 'core/distributor_catalog_models.dart';
import 'distributor_cart_screen.dart';
import 'distributor_cart_widgets.dart';
import 'distributor_widgets.dart';
import 'service/distributor_cart_service.dart';
import 'service/distributor_catalog_service.dart';

/// Master switch for the Catalog quick action on Distributor Home.
/// false -> tapping "Catalog" shows "coming soon".
/// true  -> tapping "Catalog" opens [DistributorCatalogScreen].
const bool kCatalogEnabled = true;

/// 1234567 -> ₹12,34,567 (Indian grouping).
String _rs(double v) {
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
  return '₹$s';
}

/// Distributor catalog. Data from GET v1/distributor/products.
/// Search + category/brand filters, loads more as you scroll.
class DistributorCatalogScreen extends StatefulWidget {
  /// Called with the shell tab index (0 Home, 1 Reports, 2 Voice,
  /// 3 Dispatch, 4 Settings) after this screen closes.
  final ValueChanged<int>? onSelectTab;

  /// false -> "Catalog" (v1/manage/products, browse only).
  /// true  -> "Place Order" (v1/distributor/catalog + cart, add to cart).
  final bool orderMode;

  /// Shell tab to highlight in the bottom nav (0 Home ... 4 Settings).
  final int navIndex;
  const DistributorCatalogScreen(
      {super.key,
      this.onSelectTab,
      this.orderMode = false,
      this.navIndex = 0});

  @override
  State<DistributorCatalogScreen> createState() =>
      _DistributorCatalogScreenState();
}

class _DistributorCatalogScreenState extends State<DistributorCatalogScreen> {
  final _scroll = ScrollController();
  final _searchCtl = TextEditingController();
  bool _searching = false;
  Timer? _debounce;
  final _cart = DistributorCartService.instance;

  List<CatalogProduct> _products = [];
  List<CatalogOption> _categories = [];
  List<String> _brands = [];

  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _page = 1;
  int _totalPages = 1;
  int _total = 0;
  int _req = 0; // ignore stale responses

  String _search = '';
  int _categoryId = 0;
  String _brand = '';
  late bool _includeUnavailable = !widget.orderMode; // own products: show all

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    if (widget.orderMode) {
      _cart.addListener(_onCartChange);
      _cart.refresh().catchError((_) {}); // sync qty steppers + badge
    }
    _load();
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
          duration: const Duration(seconds: 2)));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _cart.removeListener(_onCartChange);
    _scroll.dispose();
    _searchCtl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 320) {
      _load(reset: false);
    }
  }

  Future<void> _load({bool reset = true}) async {
    if (!reset && (_loadingMore || _loading || _page >= _totalPages)) return;
    final id = ++_req;
    setState(() {
      if (reset) {
        _loading = true;
        _error = null;
      } else {
        _loadingMore = true;
      }
    });
    try {
      final r = await DistributorCatalogService.get(
        orderMode: widget.orderMode,
        page: reset ? 1 : _page + 1,
        search: _search,
        categoryId: _categoryId,
        brand: _brand,
        includeUnavailable: _includeUnavailable,
      );
      if (!mounted || id != _req) return;
      setState(() {
        _page = r.page;
        _totalPages = r.totalPages;
        _total = r.total;
        _products = reset ? r.products : [..._products, ...r.products];
        // keep filter chips stable: fill once
        if (_categories.isEmpty) _categories = r.categories;
        if (_brands.isEmpty) _brands = r.brands;
        _loading = false;
        _loadingMore = false;
      });
    } on ApiException catch (e) {
      if (!mounted || id != _req) return;
      setState(() {
        _error = e.message;
        _loading = false;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || id != _req) return;
      setState(() {
        _error = 'Could not load catalog.';
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final q = v.trim();
      if (q == _search) return;
      _search = q;
      _load();
    });
  }

  void _setCategory(int id) {
    if (id == _categoryId) return;
    _categoryId = id;
    _load();
  }

  void _setBrand(String b) {
    if (b == _brand) return;
    _brand = b;
    _load();
  }

  bool get _defaultIncludeUnavailable => !widget.orderMode;

  int get _activeFilters =>
      (_categoryId > 0 ? 1 : 0) +
      (_brand.isNotEmpty ? 1 : 0) +
      (_includeUnavailable != _defaultIncludeUnavailable ? 1 : 0);

  void _clearFilters() {
    if (_activeFilters == 0) return;
    _categoryId = 0;
    _brand = '';
    _includeUnavailable = _defaultIncludeUnavailable;
    _load();
  }

  /// Bottom sheet with every filter. Applies only on "Apply".
  Future<void> _openFilters() async {
    var cat = _categoryId;
    var brand = _brand;
    var unavailable = _includeUnavailable;

    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          Widget title(String t) => Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 8),
                child: Text(t,
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text)),
              );
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.82),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
                  child: Row(children: [
                    const Expanded(
                      child: Text('Filters',
                          style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: AppColors.text)),
                    ),
                    TextButton(
                      onPressed: () => setSheet(() {
                        cat = 0;
                        brand = '';
                        unavailable = _defaultIncludeUnavailable;
                      }),
                      child: const Text('Reset'),
                    ),
                  ]),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_categories.isNotEmpty) ...[
                            title('Category'),
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              _FilterChip(
                                label: 'All',
                                selected: cat == 0,
                                onTap: () => setSheet(() => cat = 0),
                              ),
                              for (final o in _categories)
                                _FilterChip(
                                  label: o.name,
                                  selected: cat == o.id,
                                  onTap: () => setSheet(() => cat = o.id),
                                ),
                            ]),
                          ],
                          if (_brands.isNotEmpty) ...[
                            title('Brand'),
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              _FilterChip(
                                label: 'All',
                                selected: brand.isEmpty,
                                onTap: () => setSheet(() => brand = ''),
                              ),
                              for (final b in _brands)
                                _FilterChip(
                                  label: b,
                                  selected: brand == b,
                                  onTap: () => setSheet(() => brand = b),
                                ),
                            ]),
                          ],
                          title('Availability'),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Show out of stock'),
                            value: unavailable,
                            onChanged: (v) => setSheet(() => unavailable = v),
                          ),
                          const SizedBox(height: 8),
                        ]),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Apply'),
                    ),
                  ),
                ),
              ]),
            ),
          );
        },
      ),
    );

    if (applied != true || !mounted) return;
    if (cat == _categoryId &&
        brand == _brand &&
        unavailable == _includeUnavailable) {
      return;
    }
    _categoryId = cat;
    _brand = brand;
    _includeUnavailable = unavailable;
    _load();
  }

  void _toggleSearch() {
    setState(() {
      if (_searching) {
        _searching = false;
        if (_searchCtl.text.isNotEmpty) {
          _searchCtl.clear();
          _onSearch('');
        }
      } else {
        _searching = true;
      }
    });
  }

  void _openCart() => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const DistributorCartScreen()),
      );

  /// Close the catalog, then switch the shell to [i].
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
      builder: (_) => _ProductSheet(p),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    return Scaffold(
      backgroundColor: AppColors.bg,
      extendBody: true, // products scroll behind the glass bottom nav
      appBar: AppBar(
        automaticallyImplyLeading: false, // no back arrow
        titleSpacing: 16,
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        title: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (c, a) => FadeTransition(
            opacity: a,
            child: SizeTransition(
                sizeFactor: a, axis: Axis.horizontal, axisAlignment: -1, child: c),
          ),
          child: _searching
              ? _searchPill()
              : Align(
                  key: const ValueKey('title'),
                  alignment: Alignment.centerLeft,
                  child: Text(widget.orderMode ? 'Place Order' : 'Catalog',
                      style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text)),
                ),
        ),
        // while searching the pill takes the whole bar (no icons beside it)
        actions: _searching
            ? const []
            : [
                IconButton(
                  tooltip: 'Search',
                  icon: const Icon(Icons.search_rounded,
                      color: AppColors.text),
                  onPressed: _toggleSearch,
                ),
                if (widget.orderMode) _cartIcon() else const SizedBox(width: 4),
              ],
      ),
      bottomNavigationBar: _bottomNav(),
      body: Builder(
        // body MediaQuery already includes the nav height (extendBody)
        builder: (ctx) => Column(children: [
          _filterRow(pad),
          Expanded(child: _body(pad, MediaQuery.paddingOf(ctx).bottom)),
        ]),
      ),
    );
  }

  /// X inside the pill: clears + closes search.
  Widget _searchClose() => IconButton(
        tooltip: 'Close search',
        icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.text),
        onPressed: _toggleSearch,
      );

  /// Pill-shaped search field shown inside the app bar.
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
            suffixIcon: _searchClose(),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 11),
          ),
        ),
      );

  Widget _cartIcon() {
    final n = _cart.totalCases;
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Badge(
        isLabelVisible: n > 0,
        label: Text(n > 99 ? '99+' : '$n'),
        backgroundColor: AppColors.blue,
        offset: const Offset(-4, 4),
        child: IconButton(
          tooltip: 'Cart',
          icon: const Icon(Icons.shopping_cart_outlined,
              color: AppColors.text),
          onPressed: _openCart,
        ),
      ),
    );
  }

  /// All | brand chips ... | [filter button]
  Widget _filterRow(double pad) => Container(
        height: 56,
        decoration: const BoxDecoration(
          color: AppColors.card,
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Row(children: [
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(pad, 8, 8, 12),
              itemCount: _brands.length + 1,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                if (i == 0) {
                  return _FilterChip(
                    label: 'All',
                    selected: _activeFilters == 0,
                    onTap: _clearFilters,
                  );
                }
                final b = _brands[i - 1];
                return _FilterChip(
                  label: b,
                  selected: _brand == b,
                  onTap: () => _setBrand(_brand == b ? '' : b),
                );
              },
            ),
          ),
          Padding(
            padding: EdgeInsets.only(right: pad, bottom: 4),
            child: _filterButton(),
          ),
        ]),
      );

  Widget _filterButton() {
    final n = _activeFilters;
    return Badge(
      isLabelVisible: n > 0,
      label: Text('$n'),
      backgroundColor: AppColors.blue,
      child: Material(
        color: n > 0 ? AppColors.blue.withOpacity(0.1) : AppColors.card,
        shape: CircleBorder(
          side: BorderSide(color: n > 0 ? AppColors.blue : AppColors.border),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: _openFilters,
          child: Padding(
            padding: const EdgeInsets.all(9),
            child: Icon(Icons.tune_rounded,
                size: 20, color: n > 0 ? AppColors.blue : AppColors.text),
          ),
        ),
      ),
    );
  }

  Widget _body(double pad, double navInset) {
    if (_loading && _products.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _products.isEmpty) {
      return ErrorView(message: _error!, onRetry: _load);
    }
    if (_products.isEmpty) {
      return const EmptyView(
          icon: Icons.inventory_2_outlined, text: 'No products found.');
    }
    final gap = context.fit(12);
    final cardW = (MediaQuery.sizeOf(context).width - pad * 2 - gap) / 2;
    final cardH = cardW + context.fitText(138);
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics()),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad + 2, 14, pad, 10),
              child: Text(
                _total == 1 ? '1 product' : '$_total products',
                style: TextStyle(
                    fontSize: context.fit(13),
                    fontWeight: FontWeight.w500,
                    color: AppColors.muted),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: gap,
                crossAxisSpacing: gap,
                mainAxisExtent: cardH,
              ),
              delegate: SliverChildBuilderDelegate(
                (_, i) {
                  final p = _products[i];
                  return _ProductCard(
                    p,
                    orderMode: widget.orderMode,
                    cart: _cart,
                    onTap: () => _openDetails(p),
                    onAction: _cartAction,
                  );
                },
                childCount: _products.length,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _loadingMore
                ? Padding(
                    padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + navInset),
                    child: const Center(
                        child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5))),
                  )
                : SizedBox(height: 24 + navInset),
          ),
        ],
      ),
    );
  }
}

// ───────────── widgets ─────────────

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool small;
  final VoidCallback onTap;
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.small = false,
  });

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        decoration: ShapeDecoration(
          color: selected ? AppColors.blue : AppColors.card,
          shape: StadiumBorder(
            side: BorderSide(
                color: selected ? AppColors.blue : AppColors.border),
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: context.fit(small ? 12 : 16),
                  vertical: context.fit(small ? 6 : 8)),
              child: Text(label,
                  style: TextStyle(
                      fontSize: context.fit(small ? 12.5 : 13.5),
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : AppColors.text)),
            ),
          ),
        ),
      );
}

class _Photo extends StatelessWidget {
  final String url;
  final double size;
  const _Photo(this.url, this.size);

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      color: AppColors.bg,
      child: Icon(Icons.inventory_2_outlined,
          size: size * 0.4, color: AppColors.muted),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: url.isEmpty
          ? fallback
          : Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => fallback,
              loadingBuilder: (_, child, p) => p == null ? child : fallback,
            ),
    );
  }
}

class _StockBadge extends StatelessWidget {
  final CatalogProduct p;
  const _StockBadge(this.p);

  @override
  Widget build(BuildContext context) {
    final ok = p.isOrderable;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: ok ? AppColors.successBg : AppColors.dangerBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(ok ? 'In stock' : 'Out of stock',
          style: TextStyle(
              fontSize: context.fit(11.5),
              fontWeight: FontWeight.w700,
              color: ok ? AppColors.successText : AppColors.dangerText)),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final CatalogProduct p;
  final bool orderMode;
  final DistributorCartService cart;
  final VoidCallback onTap;
  final Future<void> Function(Future<void> Function()) onAction;
  const _ProductCard(this.p,
      {required this.orderMode,
      required this.cart,
      required this.onTap,
      required this.onAction});

  @override
  Widget build(BuildContext context) {
    final qty = cart.qtyOf(p.id);
    final wished = cart.isWished(p.id);
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // photo + wishlist
            AspectRatio(
              aspectRatio: 1.25,
              child: Stack(fit: StackFit.expand, children: [
                ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(17)),
                  child: LayoutBuilder(
                    builder: (_, c) => p.photoUrl.isEmpty
                        ? Container(
                            color: AppColors.bg,
                            child: const Icon(Icons.inventory_2_outlined,
                                size: 36, color: AppColors.muted))
                        : Image.network(p.photoUrl,
                            width: c.maxWidth,
                            height: c.maxHeight,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                                color: AppColors.bg,
                                child: const Icon(Icons.inventory_2_outlined,
                                    size: 36, color: AppColors.muted)),
                            loadingBuilder: (_, child, pr) => pr == null
                                ? child
                                : Container(color: AppColors.bg)),
                  ),
                ),
                if (orderMode)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Material(
                    color: Colors.white,
                    elevation: 1.5,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => cart.toggleWish(p.id),
                      child: Padding(
                        padding: const EdgeInsets.all(7),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          transitionBuilder: (c, a) =>
                              ScaleTransition(scale: a, child: c),
                          child: Icon(
                            wished
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            key: ValueKey(wished),
                            size: 19,
                            color: wished
                                ? const Color(0xFFE5334B)
                                : AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (orderMode && !p.isOrderable)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: _StockBadge(p),
                  ),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: context.fit(13.5),
                              height: 1.2,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text)),
                      if (p.brand.isNotEmpty)
                        Text(p.brand,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: context.fit(11.5),
                                color: AppColors.muted)),
                      const Spacer(),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(_rs(p.billingCase),
                              style: TextStyle(
                                  fontSize: context.fit(15.5),
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.blue)),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                                p.hasDiscount
                                    ? _rs(p.mrpCase)
                                    : '/ case',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: context.fit(11),
                                    color: AppColors.muted,
                                    decoration: p.hasDiscount
                                        ? TextDecoration.lineThrough
                                        : null)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (!orderMode)
                        Row(children: [
                          _StockBadge(p),
                          if (p.unitsPerCase > 0) ...[
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text('${p.unitsPerCase}/case',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: context.fit(11),
                                      color: AppColors.muted)),
                            ),
                          ],
                        ])
                      else
                      CartQtyControl(
                        quantity: qty,
                        maxQty: p.stock,
                        enabled: p.isOrderable,
                        busy: cart.isBusy(p.id),
                        onAdd: () => onAction(() => cart.add(p.id)),
                        onMinus: () =>
                            onAction(() => cart.setQty(p.id, qty - 1)),
                        onPlus: () =>
                            onAction(() => cart.setQty(p.id, qty + 1)),
                      ),
                    ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ProductSheet extends StatelessWidget {
  final CatalogProduct p;
  const _ProductSheet(this.p);

  Widget _row(BuildContext context, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 120,
            child: Text(k,
                style: TextStyle(
                    fontSize: context.fit(13.5), color: AppColors.muted)),
          ),
          Expanded(
            child: Text(v,
                style: TextStyle(
                    fontSize: context.fit(14),
                    fontWeight: FontWeight.w600,
                    color: AppColors.text)),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      ('Price / case', _rs(p.billingCase)),
      if (p.mrpCase > 0) ('MRP / case', _rs(p.mrpCase)),
      if (p.unitsPerCase > 0) ('Units / case', '${p.unitsPerCase}'),
      if (p.packLine.isNotEmpty) ('Pack', p.packLine),
      ('Stock', '${p.stock}'),
    ];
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
          Center(child: _Photo(p.photoUrl, context.fit(150))),
          const SizedBox(height: 16),
          Text(p.name,
              style: TextStyle(
                  fontSize: context.fit(20),
                  fontWeight: FontWeight.w800,
                  color: AppColors.text)),
          if (p.brand.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(p.brand,
                style: TextStyle(
                    fontSize: context.fit(14), color: AppColors.muted)),
          ],
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerLeft, child: _StockBadge(p)),
          const SizedBox(height: 12),
          const Divider(color: AppColors.border),
          for (final r in rows) _row(context, r.$1, r.$2),
          if (p.details.isNotEmpty) ...[
            const Divider(color: AppColors.border),
            const SizedBox(height: 6),
            Text('Details',
                style: TextStyle(
                    fontSize: context.fit(14),
                    fontWeight: FontWeight.w700,
                    color: AppColors.text)),
            const SizedBox(height: 6),
            Text(p.details,
                style: TextStyle(
                    fontSize: context.fit(13.5),
                    height: 1.4,
                    color: AppColors.muted)),
          ],
        ],
      ),
    );
  }
}