import 'package:flutter/foundation.dart';

import '../../../core/api_client.dart';
import '../core/distributor_cart_models.dart';

/// Talks to v1/distributor/cart and keeps the latest cart in memory so the
/// catalog (quantity steppers, badge) and the cart screen stay in sync.
class DistributorCartService extends ChangeNotifier {
  DistributorCartService._();
  static final DistributorCartService instance = DistributorCartService._();

  final ApiClient _api = ApiClient.instance;

  DistributorCart _cart = const DistributorCart();
  final Set<int> _busy = {};
  final Set<int> _wishlist = {};

  DistributorCart get cart => _cart;
  int get totalCases => _cart.totalCases;
  int get itemCount => _cart.items.length;

  /// Cases of [productId] in cart (0 when absent).
  int qtyOf(int productId) {
    for (final i in _cart.items) {
      if (i.productId == productId) return i.quantity;
    }
    return 0;
  }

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

  /// GET v1/distributor/cart
  Future<void> refresh() async {
    final res = await _api.get('v1/distributor/cart');
    _cart = _parse(res);
    notifyListeners();
  }

  Future<void> _mutate(int productId, Map<String, dynamic> body) async {
    if (_busy.contains(productId)) return;
    _busy.add(productId);
    notifyListeners();
    try {
      final res = await _api.post('v1/distributor/cart', body: body);
      _cart = _parse(res);
    } finally {
      _busy.remove(productId);
      notifyListeners();
    }
  }

  /// Set exact case count. qty <= 0 removes the item.
  Future<void> setQty(int productId, int qty) {
    if (qty <= 0) {
      return _mutate(
          productId, {'action': 'remove', 'product_id': productId});
    }
    return _mutate(productId,
        {'action': 'set', 'product_id': productId, 'quantity': qty});
  }

  Future<void> add(int productId) => _mutate(
      productId, {'action': 'add', 'product_id': productId, 'quantity': 1});

  Future<void> remove(int productId) => setQty(productId, 0);

  Future<void> clear() async {
    final res = await _api.post('v1/distributor/cart', body: {'action': 'clear'});
    _cart = _parse(res);
    notifyListeners();
  }
}
