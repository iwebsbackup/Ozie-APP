import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/api_client.dart';
import '../core/distributor_cart_models.dart';
import '../core/distributor_catalog_models.dart';

/// Talks to v1/distributor/cart and keeps the latest cart in memory so the
/// catalog (quantity steppers, badge) and the cart screen stay in sync.
class DistributorCartService extends ChangeNotifier {
  DistributorCartService._();
  static final DistributorCartService instance = DistributorCartService._();

  final ApiClient _api = ApiClient.instance;

  @visibleForTesting
  Future<Map<String, dynamic>> Function(String path)? testGet;

  @visibleForTesting
  Future<Map<String, dynamic>> Function(String path,
      {Map<String, dynamic>? body})? testPost;

  DistributorCart _serverCart = const DistributorCart();
  DistributorCart _cart = const DistributorCart();
  final Map<int, int> _pendingQty = {};
  final Map<int, int> _mutationSeq = {};
  final Map<int, CatalogProduct> _productHints = {};
  final Map<int, Future<void>> _inflightSync = {};
  final Set<int> _busy = {};
  final Set<int> _wishlist = {};

  DistributorCart get cart => _cart;
  int get totalCases => _cart.totalCases;
  int get itemCount => _cart.items.length;

  /// Cases of [productId] in cart (0 when absent).
  int qtyOf(int productId) {
    final pending = _pendingQty[productId];
    if (pending != null) return pending;
    for (final i in _cart.items) {
      if (i.productId == productId) return i.quantity;
    }
    return 0;
  }

  /// True only for legacy callers; catalog +/- uses optimistic instant updates.
  bool isBusy(int productId) => _busy.contains(productId);

  // Wishlist is kept on device for the running session (no API yet).
  bool isWished(int productId) => _wishlist.contains(productId);
  void toggleWish(int productId) {
    if (!_wishlist.remove(productId)) _wishlist.add(productId);
    notifyListeners();
  }

  DistributorCart _parse(Map<String, dynamic> res) {
    final data = res['data'];
    if (data is Map) {
      final m = Map<String, dynamic>.from(data);
      final c = m['cart'] is Map ? m['cart'] : m;
      return DistributorCart.fromJson(Map<String, dynamic>.from(c as Map));
    }
    throw ApiException('Unexpected server response.');
  }

  void _rebuildOptimisticCart() {
    if (_pendingQty.isEmpty) {
      _cart = _serverCart;
      return;
    }
    final items = <DistributorCartItem>[];
    final seen = <int>{};
    for (final item in _serverCart.items) {
      seen.add(item.productId);
      final override = _pendingQty[item.productId];
      if (override == null) {
        items.add(item);
        continue;
      }
      if (override <= 0) continue;
      items.add(DistributorCartItem(
        cartItemId: item.cartItemId,
        productId: item.productId,
        name: item.name,
        brand: item.brand,
        photoUrl: item.photoUrl,
        unitsPerCase: item.unitsPerCase,
        unitSize: item.unitSize,
        packingType: item.packingType,
        quantity: override,
        availableStock: item.availableStock,
        billingCase: item.billingCase,
        mrpCase: item.mrpCase,
        lineTotal: item.billingCase * override,
        stockValid: item.availableStock <= 0 || override <= item.availableStock,
      ));
    }
    for (final entry in _pendingQty.entries) {
      if (seen.contains(entry.key) || entry.value <= 0) continue;
      final p = _productHints[entry.key];
      if (p == null) continue;
      final q = entry.value;
      items.add(DistributorCartItem(
        cartItemId: 0,
        productId: p.id,
        name: p.name,
        brand: p.brand,
        photoUrl: p.photoUrl,
        unitsPerCase: p.unitsPerCase,
        unitSize: p.unitSize,
        packingType: p.packingType,
        quantity: q,
        availableStock: p.stock,
        billingCase: p.billingCase,
        mrpCase: p.mrpCase,
        lineTotal: p.billingCase * q,
        stockValid: p.stock <= 0 || q <= p.stock,
      ));
    }

    final totalCases = items.fold<int>(0, (s, i) => s + i.quantity);
    final subtotal = items.fold<double>(0, (s, i) => s + i.lineTotal);
    final totalMrp = items.fold<double>(
        0,
        (s, i) =>
            s + (i.mrpCase > 0 ? i.mrpCase : i.billingCase) * i.quantity);
    _cart = DistributorCart(
      items: items,
      totalCases: totalCases,
      subtotal: subtotal,
      totalMrp: totalMrp,
      estimatedMargin: (totalMrp - subtotal).clamp(0, double.infinity),
      hasStockIssue: items.any((i) => !i.stockValid),
    );
  }

  /// GET v1/distributor/cart
  Future<void> refresh() async {
    final res = await (testGet != null
        ? testGet!('v1/distributor/cart')
        : _api.get('v1/distributor/cart'));
    _serverCart = _parse(res);
    _rebuildOptimisticCart();
    notifyListeners();
  }

  Future<void> _flushProduct(int productId) async {
    try {
      while (true) {
        final targetQty = _pendingQty[productId];
        if (targetQty == null) break;
        final sentSeq = _mutationSeq[productId] ?? 0;
        final body = targetQty <= 0
            ? <String, dynamic>{'action': 'remove', 'product_id': productId}
            : <String, dynamic>{
                'action': 'set',
                'product_id': productId,
                'quantity': targetQty,
              };
        final res = await (testPost != null
            ? testPost!('v1/distributor/cart', body: body)
            : _api.post('v1/distributor/cart', body: body));
        _serverCart = _parse(res);
        if ((_mutationSeq[productId] ?? 0) == sentSeq) {
          _pendingQty.remove(productId);
          _rebuildOptimisticCart();
          notifyListeners();
          break;
        }
      }
    } catch (_) {
      _pendingQty.remove(productId);
      _rebuildOptimisticCart();
      notifyListeners();
      rethrow;
    } finally {
      _inflightSync.remove(productId);
    }
  }

  /// Set exact case count optimistically. qty <= 0 removes the item.
  Future<void> setQty(int productId, int qty, {CatalogProduct? product}) {
    if (product != null) _productHints[productId] = product;
    final clamped = qty <= 0 ? 0 : qty.clamp(1, 100000);
    _pendingQty[productId] = clamped;
    _mutationSeq[productId] = (_mutationSeq[productId] ?? 0) + 1;
    _rebuildOptimisticCart();
    notifyListeners();
    return _inflightSync.putIfAbsent(
        productId, () => _flushProduct(productId));
  }

  Future<void> add(int productId, {CatalogProduct? product}) {
    final next = qtyOf(productId) + 1;
    return setQty(productId, next, product: product);
  }

  Future<void> remove(int productId) => setQty(productId, 0);

  Future<void> clear() async {
    _pendingQty.clear();
    _mutationSeq.clear();
    final res = await (testPost != null
        ? testPost!('v1/distributor/cart', body: {'action': 'clear'})
        : _api.post('v1/distributor/cart', body: {'action': 'clear'}));
    _serverCart = _parse(res);
    _rebuildOptimisticCart();
    notifyListeners();
  }

  @visibleForTesting
  void resetForTest() {
    testGet = null;
    testPost = null;
    _serverCart = const DistributorCart();
    _cart = const DistributorCart();
    _pendingQty.clear();
    _mutationSeq.clear();
    _productHints.clear();
    _inflightSync.clear();
    _busy.clear();
    _wishlist.clear();
  }
}
