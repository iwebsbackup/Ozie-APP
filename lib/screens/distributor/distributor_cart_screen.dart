import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import 'core/distributor_cart_models.dart';
import 'core/distributor_catalog_models.dart';
import 'distributor_cart_widgets.dart';
import 'distributor_checkout_screen.dart';
import 'distributor_widgets.dart';
import 'service/distributor_cart_service.dart';
import 'service/distributor_catalog_service.dart';

/// Distributor cart. Data from v1/distributor/cart.
class DistributorCartScreen extends StatefulWidget {
  const DistributorCartScreen({super.key});

  @override
  State<DistributorCartScreen> createState() => _DistributorCartScreenState();
}

class _DistributorCartScreenState extends State<DistributorCartScreen> {
  final _svc = DistributorCartService.instance;
  bool _loading = true;
  String? _error;

  // "Explore more Products": brand title, then its products in a horizontal row
  final List<CatalogProduct> _explore = []; // all orderable, one row
  bool _exploreLoading = true;
  String? _exploreError;
  int _exploreReq = 0;

  @override
  void initState() {
    super.initState();
    _svc.addListener(_onChange);
    // one after the other: cart first, then explore products
    _load().whenComplete(_loadExplore);
  }

  @override
  void dispose() {
    _svc.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = _svc.cart.items.isEmpty;
      _error = null;
    });
    try {
      await _svc.refresh();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load cart.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadExplore() async {
    if (!mounted) return;
    final id = ++_exploreReq;
    setState(() {
      _exploreLoading = true;
      _exploreError = null;
    });
    try {
      final all = <CatalogProduct>[];
      var page = 1;
      var pages = 1;
      // API max 50 per page; pull a few pages so all products show
      do {
        final r = await DistributorCatalogService.get(
                orderMode: true, page: page, limit: 50)
            .timeout(const Duration(seconds: 25));
        if (!mounted || id != _exploreReq) return;
        all.addAll(r.products);
        pages = r.totalPages;
        page++;
      } while (page <= pages && page <= 5);

      setState(() {
        _explore
          ..clear()
          ..addAll(all.where((p) => p.isOrderable));
        _exploreLoading = false;
      });
    } on ApiException catch (e) {
      _exploreFail(id, e.message);
    } on TimeoutException {
      _exploreFail(id, 'Server took too long.');
    } catch (e) {
      debugPrint('[cart explore] $e');
      _exploreFail(id, 'Could not load products.');
    }
  }

  void _exploreFail(int id, String msg) {
    if (!mounted || id != _exploreReq) return;
    setState(() {
      _exploreLoading = false;
      _exploreError = msg;
    });
  }

  Future<void> _run(Future<void> Function() f) async {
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

  Future<void> _confirmClear() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Discard cart'),
        content: const Text('Discard all products from cart?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.dangerText),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Discard')),
        ],
      ),
    );
    if (yes == true) _run(_svc.clear);
  }

  Future<void> _checkout() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const DistributorCheckoutScreen()),
    );
    if (!mounted) return;
    // Cart may have been cleared by a paid order; reload it either way.
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final cart = _svc.cart;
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
              strokeWidth: 1.5),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Cart',
            style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: AppColors.text)),
        actions: [
          if (cart.items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: IconButton(
                tooltip: 'Discard',
                onPressed: _confirmClear,
                icon: const Icon(Icons.delete_outline_rounded,
                    size: 24, color: Colors.black),
              ),
            ),
        ],
      ),
      body: _body(cart),
      bottomNavigationBar: cart.items.isEmpty ? null : _checkoutBar(cart),
    );
  }

  Widget _body(DistributorCart cart) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && cart.items.isEmpty) {
      return ErrorView(message: _error!, onRetry: _load);
    }
    if (cart.items.isEmpty) {
      return const EmptyView(
          icon: Icons.shopping_cart_outlined, text: 'Your cart is empty.');
    }
    final pad = context.pagePad;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 12, bottom: 24),
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (cart.hasStockIssue) ...[
                    _stockWarning(),
                    const SizedBox(height: 12),
                  ],
                  _sectionTitle('Product Details & Packaging'),
                  for (final item in cart.items) ...[
                    _CartTile(
                      item,
                      busy: _svc.isBusy(item.productId),
                      onQty: (q) =>
                          _run(() => _svc.setQty(item.productId, q)),
                      onRemove: () => _run(() => _svc.remove(item.productId)),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 10),
                  _sectionTitle('Explore more Products'),
                ]),
          ),
          _exploreSection(pad),
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 18, pad, 0),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle('Order Requisition Summary'),
                  _summaryCard(cart),
                ]),
          ),
        ],
      ),
    );
  }

  Widget _exploreSection(double pad) {
    if (_exploreLoading) {
      return const SizedBox(
          height: 160, child: Center(child: CircularProgressIndicator()));
    }
    if (_exploreError != null) {
      return SizedBox(
        height: 120,
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_exploreError!,
                style: const TextStyle(color: AppColors.muted)),
            TextButton(onPressed: _loadExplore, child: const Text('Retry')),
          ]),
        ),
      );
    }
    if (_explore.isEmpty) {
      return const SizedBox(
        height: 100,
        child: Center(
            child: Text('No products found.',
                style: TextStyle(color: AppColors.muted))),
      );
    }
    final cardW = context.fit(150);
    final cardH = context.fit(112) + context.fitText(128);
    return SizedBox(
      height: cardH,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: pad),
        itemCount: _explore.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final p = _explore[i];
          return _ExploreCard(
            p,
            width: cardW,
            qty: _svc.qtyOf(p.id),
            busy: false,
            onAdd: () => _run(() => _svc.add(p.id, product: p)),
            onQty: (q) => _run(() => _svc.setQty(p.id, q, product: p)),
          );
        },
      ),
    );
  }

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 10),
        child: Text(t,
            style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.text)),
      );

  Widget _stockWarning() => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.dangerBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(children: [
          Icon(Icons.info_outline_rounded,
              size: 18, color: AppColors.dangerText),
          SizedBox(width: 8),
          Expanded(
            child: Text('Some items are low on stock or unavailable.',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.dangerText)),
          ),
        ]),
      );

  Widget _summaryCard(DistributorCart cart) {
    Widget line(String k, String v, {bool bold = false, Color? c}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(
              child: Text(k,
                  style: TextStyle(
                      fontSize: bold ? 15 : 13.5,
                      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                      color: bold ? AppColors.text : AppColors.muted)),
            ),
            Text(v,
                style: TextStyle(
                    fontSize: bold ? 18 : 13.5,
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
                    color: c ?? AppColors.text)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(children: [
        line('Items', '${cart.items.length}  ·  ${cart.totalCases} cases'),
        if (cart.totalMrp > 0) line('Total MRP', formatRupees(cart.totalMrp)),
        if (cart.estimatedMargin > 0)
          line('Est. margin', formatRupees(cart.estimatedMargin),
              c: AppColors.successText),
        const Divider(height: 16, color: AppColors.border),
        line('Subtotal', formatRupees(cart.subtotal), bold: true),
      ]),
    );
  }

  /// Fixed bottom bar: checkout button only.
  Widget _checkoutBar(DistributorCart cart) => Container(
        decoration: const BoxDecoration(
          color: AppColors.card,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding:
                EdgeInsets.fromLTRB(context.pagePad, 12, context.pagePad, 12),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.blue,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: cart.hasStockIssue ? null : _checkout,
                child: const Text('Proceed to checkout',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ),
      );
}

class _CartTile extends StatelessWidget {
  final DistributorCartItem item;
  final bool busy;
  final ValueChanged<int> onQty;
  final VoidCallback onRemove;
  const _CartTile(this.item,
      {required this.busy, required this.onQty, required this.onRemove});

  Widget _swipeBg(Alignment a) => Container(
        alignment: a,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: AppColors.dangerBg,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.delete_outline_rounded, color: AppColors.dangerText),
            SizedBox(width: 6),
            Text('Discard',
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.dangerText)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: ValueKey('cart-${item.cartItemId}'),
      direction: DismissDirection.horizontal, // swipe left or right
      confirmDismiss: (_) async {
        onRemove(); // list rebuilds once server confirms
        return false;
      },
      background: _swipeBg(Alignment.centerLeft),
      secondaryBackground: _swipeBg(Alignment.centerRight),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: item.stockValid ? AppColors.border : AppColors.dangerText),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CartPhoto(item.photoUrl, context.fit(76)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Text(item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: context.fit(14.5),
                              fontWeight: FontWeight.w700,
                              color: AppColors.text)),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: busy ? null : onRemove,
                      child: const Padding(
                        padding: EdgeInsets.all(2),
                        child: Icon(Icons.close_rounded,
                            size: 18, color: AppColors.muted),
                      ),
                    ),
                  ]),
                  if (item.brand.isNotEmpty)
                    Text(item.brand,
                        style: TextStyle(
                            fontSize: context.fit(12),
                            color: AppColors.muted)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('${formatRupees(item.billingCase)} / case',
                          style: TextStyle(
                              fontSize: context.fit(13),
                              fontWeight: FontWeight.w700,
                              color: AppColors.blue)),
                      if (item.hasDiscount)
                        Text(formatRupees(item.mrpCase),
                            style: TextStyle(
                                fontSize: context.fit(11.5),
                                color: AppColors.muted,
                                decoration: TextDecoration.lineThrough)),
                    ],
                  ),
                  if (item.packLine.isNotEmpty || item.unitsPerCase > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                          [
                            if (item.packLine.isNotEmpty) item.packLine,
                            if (item.unitsPerCase > 0)
                              '${item.unitsPerCase} units/case',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: context.fit(11.5),
                              color: AppColors.muted)),
                    ),
                  if (!item.stockValid)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                          item.availableStock > 0
                              ? 'Only ${item.availableStock} left'
                              : 'Out of stock',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.dangerText)),
                    ),
                  const SizedBox(height: 10),
                  Row(children: [
                    SizedBox(
                      width: 118,
                      child: CartQtyControl(
                        compact: true,
                        quantity: item.quantity,
                        maxQty: item.availableStock,
                        busy: busy,
                        onAdd: () {},
                        onMinus: () => onQty(item.quantity - 1),
                        onPlus: () => onQty(item.quantity + 1),
                      ),
                    ),
                    const Spacer(),
                    Text(formatRupees(item.lineTotal),
                        style: TextStyle(
                            fontSize: context.fit(16),
                            fontWeight: FontWeight.w800,
                            color: AppColors.text)),
                  ]),
                ]),
          ),
        ]),
      ),
    );
  }
}

class _ExploreCard extends StatelessWidget {
  final CatalogProduct p;
  final double width;
  final int qty;
  final bool busy;
  final VoidCallback onAdd;
  final ValueChanged<int> onQty;
  const _ExploreCard(this.p,
      {required this.width,
      required this.qty,
      required this.busy,
      required this.onAdd,
      required this.onQty});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
          child: SizedBox(
            height: context.fit(112),
            width: double.infinity,
            child: p.photoUrl.isEmpty
                ? Container(
                    color: AppColors.bg,
                    child: const Icon(Icons.inventory_2_outlined,
                        size: 32, color: AppColors.muted))
                : Image.network(p.photoUrl,
                    fit: BoxFit.cover,
                    cacheWidth: 360,
                    filterQuality: FilterQuality.low,
                    errorBuilder: (_, _, _) => Container(
                        color: AppColors.bg,
                        child: const Icon(Icons.inventory_2_outlined,
                            size: 32, color: AppColors.muted)),
                    loadingBuilder: (_, c, pr) =>
                        pr == null ? c : Container(color: AppColors.bg)),
          ),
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
                          fontSize: context.fit(12.5),
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text)),
                  if (p.brand.isNotEmpty)
                    Text(p.brand,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: context.fit(11),
                            color: AppColors.muted)),
                  const Spacer(),
                  Text('${formatRupees(p.billingCase)} / case',
                      style: TextStyle(
                          fontSize: context.fit(13),
                          fontWeight: FontWeight.w800,
                          color: AppColors.blue)),
                  const SizedBox(height: 6),
                  CartQtyControl(
                    quantity: qty,
                    maxQty: p.stock,
                    enabled: p.isOrderable,
                    busy: busy,
                    onAdd: onAdd,
                    onMinus: () => onQty(qty - 1),
                    onPlus: () => onQty(qty + 1),
                  ),
                ]),
          ),
        ),
      ]),
    );
  }
}