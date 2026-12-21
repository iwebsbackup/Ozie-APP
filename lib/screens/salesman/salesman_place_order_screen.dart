import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/product_qty_button.dart';
import 'salesman_models.dart';
import 'salesman_service.dart';

typedef SalesmanPlaceOrderSubmitter = Future<SalesmanPlaceOrderResult> Function({
  required int retailerId,
  required List<SalesmanOrderLine> items,
  required String paymentMethod,
  required String orderNotes,
  required String billAddress,
  required String billCity,
  required String billState,
  required String billPincode,
  required String billContact,
  required String shippingName,
  required String shippingAddress,
  required String shippingCity,
  required String shippingState,
  required String shippingPincode,
  required String shippingContact,
});

typedef SalesmanPlaceOrderLoader = Future<SalesmanPlaceOrderFormData> Function({
  int? retailerId,
});

typedef SalesmanCartLoader = Future<SalesmanCart> Function({
  int? retailerId,
});

typedef SalesmanCartAdder = Future<SalesmanCart> Function({
  required int productId,
  required int quantity,
  int? retailerId,
});

typedef SalesmanCartUpdater = Future<SalesmanCart> Function({
  required int productId,
  required int quantity,
  int? retailerId,
  int? cartId,
});

typedef SalesmanCartRemover = Future<SalesmanCart> Function({
  int? productId,
  int? cartId,
  int? retailerId,
});

typedef SalesmanCartClearer = Future<SalesmanCart> Function({
  int? retailerId,
});

typedef SalesmanCartRetailerSetter = Future<SalesmanCart> Function(
  int retailerId,
);

/// Salesman Dashboard -> "Place Orders" (Book Retailer Order).
class SalesmanPlaceOrderScreen extends StatefulWidget {
  final Session session;
  final SalesmanPlaceOrderFormData? initialData;
  final SalesmanAddress? initialRetailer;
  final SalesmanPlaceOrderLoader? onLoadData;
  final SalesmanPlaceOrderSubmitter? onPlaceOrder;
  final SalesmanCartLoader? onLoadCart;
  final SalesmanCartAdder? onAddToCart;
  final SalesmanCartUpdater? onUpdateCartItem;
  final SalesmanCartRemover? onRemoveFromCart;
  final SalesmanCartClearer? onClearCart;
  final SalesmanCartRetailerSetter? onSetCartRetailer;

  const SalesmanPlaceOrderScreen({
    super.key,
    required this.session,
    this.initialData,
    this.initialRetailer,
    this.onLoadData,
    this.onPlaceOrder,
    this.onLoadCart,
    this.onAddToCart,
    this.onUpdateCartItem,
    this.onRemoveFromCart,
    this.onClearCart,
    this.onSetCartRetailer,
  });

  @override
  State<SalesmanPlaceOrderScreen> createState() =>
      _SalesmanPlaceOrderScreenState();
}

class _SalesmanPlaceOrderScreenState extends State<SalesmanPlaceOrderScreen> {
  final _notesCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();

  List<SalesmanAddress> _retailers = const [];
  List<SalesmanOrderProduct> _products = const [];
  List<ProductCategory> _categories = const [];
  List<String> _brands = const [];
  List<String> _paymentMethods = const [
    'Credit',
    'Cash on Delivery',
    'Cash',
    'Online',
  ];

  SalesmanAddress? _selectedRetailer;
  String _selectedPaymentMethod = 'Credit';
  final List<SalesmanOrderLine> _lines = [];
  final Map<int, SalesmanCartItem> _serverCartItems = {};
  final Map<int, int> _pendingQty = {};
  final Map<int, int> _mutationSeq = {};
  final Map<int, SalesmanOrderProduct> _productHints = {};
  final Map<int, Future<void>> _inflightSync = {};

  int _categoryId = 0;
  String _brand = '';
  String _searchQuery = '';
  bool _searching = false;

  bool _loading = true;
  bool _refreshingProducts = false;
  bool _clearingCart = false;
  bool _submitting = false;
  String? _loadError;
  int _catalogRequestSeq = 0;
  int _cartRetailerEpoch = 0;
  VoidCallback? _sheetRefreshCallback;

  bool get _hasCartCallbacks =>
      widget.onLoadCart != null ||
      widget.onAddToCart != null ||
      widget.onUpdateCartItem != null ||
      widget.onRemoveFromCart != null ||
      widget.onClearCart != null ||
      widget.onSetCartRetailer != null;

  bool get _useServerCart =>
      _hasCartCallbacks ||
      (widget.initialData == null &&
          widget.onLoadData == null &&
          widget.onPlaceOrder == null);

  @override
  void initState() {
    super.initState();
    _selectedRetailer = widget.initialRetailer;
    final init = widget.initialData;
    if (init != null) {
      _applyFormData(init);
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _applyFormData(SalesmanPlaceOrderFormData data) {
    if (data.retailers.isNotEmpty || _retailers.isEmpty) {
      _retailers = data.retailers;
    }
    if (_selectedRetailer != null) {
      final idx = _retailers.indexWhere(
        (r) => r.retailerId == _selectedRetailer!.retailerId,
      );
      if (idx >= 0) {
        _selectedRetailer = _retailers[idx];
      }
    }
    _products = data.products;
    _categories = data.categories;
    _brands = data.brands.isNotEmpty
        ? data.brands
        : data.products
            .map((p) => p.brand.trim())
            .where((b) => b.isNotEmpty)
            .toSet()
            .toList()
      ..sort();
    if (_categoryId > 0 && !_categories.any((c) => c.id == _categoryId)) {
      _categoryId = 0;
    }
    if (_brand.isNotEmpty && !_brands.contains(_brand)) {
      _brand = '';
    }
    if (_lines.isNotEmpty) {
      final byId = {for (final p in data.products) p.id: p};
      final syncedLines = <SalesmanOrderLine>[];
      for (final line in _lines) {
        final updated = byId[line.product.id];
        if (updated != null) {
          syncedLines.add(
            SalesmanOrderLine(
              product: updated,
              quantity: line.quantity,
            ),
          );
        }
      }
      _lines
        ..clear()
        ..addAll(syncedLines);
    }
    if (data.paymentMethods.isNotEmpty) {
      _paymentMethods = data.paymentMethods;
      if (!_paymentMethods.contains(_selectedPaymentMethod)) {
        _selectedPaymentMethod = _paymentMethods.first;
      }
    }
  }

  void _applyServerCart(SalesmanCart cart) {
    _serverCartItems
      ..clear()
      ..addEntries(cart.items.map((i) => MapEntry(i.productId, i)));
    _rebuildLinesFromCart();
  }

  void _rebuildLinesFromCart() {
    final catalogById = {for (final p in _products) p.id: p};
    final nextLines = <SalesmanOrderLine>[];
    final seen = <int>{};

    for (final item in _serverCartItems.values) {
      seen.add(item.productId);
      final override = _pendingQty[item.productId];
      final qty = override ?? item.quantity;
      if (qty <= 0) continue;
      final product = catalogById[item.productId] ??
          _productHints[item.productId] ??
          item.toOrderProduct();
      nextLines.add(SalesmanOrderLine(product: product, quantity: qty));
    }

    for (final entry in _pendingQty.entries) {
      if (seen.contains(entry.key) || entry.value <= 0) continue;
      final product = catalogById[entry.key] ?? _productHints[entry.key];
      if (product == null) continue;
      nextLines.add(SalesmanOrderLine(product: product, quantity: entry.value));
    }

    _lines
      ..clear()
      ..addAll(nextLines);
    _sheetRefreshCallback?.call();
  }

  Future<SalesmanCart?> _fetchServerCart({int? retailerId}) async {
    if (!_useServerCart) return null;
    try {
      final loader = widget.onLoadCart ?? SalesmanService.getCart;
      return await loader(retailerId: retailerId);
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() async {
    final seq = ++_catalogRequestSeq;
    final retailerId = _selectedRetailer?.retailerId;
    setState(() {
      _loading = true;
      _refreshingProducts = false;
      _loadError = null;
    });
    try {
      final loader = widget.onLoadData ?? SalesmanService.getPlaceOrderFormData;
      final formFuture = loader(retailerId: retailerId);
      final cartFuture = _fetchServerCart(retailerId: retailerId);
      final data = await formFuture;
      final cart = await cartFuture;
      if (!mounted || seq != _catalogRequestSeq) return;

      var resolvedCart = cart;
      if (_selectedRetailer == null &&
          resolvedCart != null &&
          resolvedCart.items.isNotEmpty &&
          resolvedCart.retailerId > 0) {
        final matchIdx = data.retailers.indexWhere(
          (r) => r.retailerId == resolvedCart!.retailerId,
        );
        if (matchIdx >= 0) {
          _selectedRetailer = data.retailers[matchIdx];
          final retailerData = await loader(
            retailerId: _selectedRetailer!.retailerId,
          );
          if (!mounted || seq != _catalogRequestSeq) return;
          _applyFormData(retailerData);
          if (resolvedCart.items.isEmpty) {
            resolvedCart = await _fetchServerCart(
              retailerId: _selectedRetailer!.retailerId,
            );
          }
          if (!mounted || seq != _catalogRequestSeq) return;
          if (resolvedCart != null) {
            _applyServerCart(resolvedCart);
          }
          setState(() {
            _loading = false;
            _refreshingProducts = false;
          });
          return;
        }
      }

      setState(() {
        _applyFormData(data);
        if (resolvedCart != null) {
          _applyServerCart(resolvedCart);
        }
        _loading = false;
        _refreshingProducts = false;
      });
    } on ApiException catch (e) {
      if (!mounted || seq != _catalogRequestSeq) return;
      setState(() {
        _loading = false;
        _refreshingProducts = false;
        _loadError = e.message;
      });
    } catch (_) {
      if (!mounted || seq != _catalogRequestSeq) return;
      setState(() {
        _loading = false;
        _refreshingProducts = false;
        _loadError = 'Could not load retailers and product catalog.';
      });
    }
  }

  Future<void> _refreshProductsForRetailer(
    int retailerId, {
    bool migrateLocalCart = false,
  }) async {
    if ((widget.initialData != null &&
            widget.onLoadData == null &&
            !_hasCartCallbacks) ||
        retailerId <= 0) {
      return;
    }
    final seq = ++_catalogRequestSeq;
    final epoch = _cartRetailerEpoch;
    setState(() => _refreshingProducts = true);
    try {
      final loader = widget.onLoadData ?? SalesmanService.getPlaceOrderFormData;
      final dataFuture = loader(retailerId: retailerId);

      Future<SalesmanCart?> cartFuture;
      if (_useServerCart) {
        if (migrateLocalCart) {
          cartFuture = () async {
            if (_inflightSync.isNotEmpty) {
              await Future.wait(
                _inflightSync.values.map((f) => f.catchError((_) {})),
              );
            }
            try {
              final setter =
                  widget.onSetCartRetailer ?? SalesmanService.setCartRetailer;
              return await setter(retailerId);
            } catch (_) {
              return _fetchServerCart(retailerId: retailerId);
            }
          }();
        } else {
          cartFuture = _fetchServerCart(retailerId: retailerId);
        }
      } else {
        cartFuture = Future.value(null);
      }

      final data = await dataFuture;
      final cart = await cartFuture;
      if (!mounted ||
          seq != _catalogRequestSeq ||
          _selectedRetailer?.retailerId != retailerId) {
        return;
      }
      setState(() {
        _applyFormData(data);
        if (cart != null && epoch == _cartRetailerEpoch) {
          _applyServerCart(cart);
        }
        _refreshingProducts = false;
      });
    } on ApiException catch (e) {
      if (!mounted || seq != _catalogRequestSeq) return;
      setState(() => _refreshingProducts = false);
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted || seq != _catalogRequestSeq) return;
      setState(() => _refreshingProducts = false);
      showStatus(
        context,
        'Could not load products for selected retailer.',
        error: true,
      );
    }
  }

  int get _totalUnits => _lines.fold<int>(0, (sum, l) => sum + l.quantity);
  double get _grandTotal =>
      _lines.fold<double>(0, (sum, l) => sum + l.lineTotal);

  int _cartQtyFor(int productId) {
    for (final l in _lines) {
      if (l.product.id == productId) return l.quantity;
    }
    return 0;
  }

  Future<void> _pickRetailer() async {
    if (_retailers.isEmpty) {
      showStatus(context, 'No assigned retailers found.', error: true);
      return;
    }
    final picked = await showModalBottomSheet<SalesmanAddress>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _RetailerPickerSheet(
        retailers: _retailers,
        selectedId: _selectedRetailer?.retailerId,
      ),
    );
    if (picked == null || !mounted) return;
    final hadNoRetailer = _selectedRetailer == null;
    final migrateLocalCart = hadNoRetailer && _lines.isNotEmpty;
    final changed = _selectedRetailer?.retailerId != picked.retailerId;
    setState(() {
      _selectedRetailer = picked;
      if (changed) {
        _categoryId = 0;
        _brand = '';
        if (_useServerCart && !hadNoRetailer) {
          _cartRetailerEpoch++;
          _pendingQty.clear();
          _mutationSeq.clear();
          _serverCartItems.clear();
          _lines.clear();
        }
      }
    });
    await _refreshProductsForRetailer(
      picked.retailerId,
      migrateLocalCart: migrateLocalCart,
    );
  }

  int get _activeFilterCount =>
      (_categoryId != 0 ? 1 : 0) + (_brand.isNotEmpty ? 1 : 0);

  List<SalesmanOrderProduct> get _filteredProducts {
    final q = _searchQuery.trim().toLowerCase();
    return _products.where((p) {
      if (_categoryId > 0 && p.categoryId != _categoryId) return false;
      if (_brand.isNotEmpty && p.brand != _brand) return false;
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.brand.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          p.unitSize.toLowerCase().contains(q);
    }).toList();
  }

  void _openSearch() {
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _closeSearch() {
    _searchCtrl.clear();
    setState(() {
      _searchQuery = '';
      _searching = false;
    });
  }

  void _applyFilters(int categoryId, String brand) {
    setState(() {
      _categoryId = categoryId;
      _brand = brand;
    });
  }

  void _incrementProduct(SalesmanOrderProduct p) {
    if (!p.isAvailable) return;
    final next = (_cartQtyFor(p.id) + 1).clamp(1, 100000);
    _setProductQty(p, next);
  }

  void _decrementProduct(SalesmanOrderProduct p) {
    final current = _cartQtyFor(p.id);
    if (current <= 0) return;
    _setProductQty(p, current - 1);
  }

  void _removeProduct(SalesmanOrderProduct p) {
    _setProductQty(p, 0);
  }

  void _changeCartQty(int index, int delta) {
    if (index < 0 || index >= _lines.length) return;
    final line = _lines[index];
    final next = line.quantity + delta;
    if (next > 100000) return;
    _setProductQty(line.product, next <= 0 ? 0 : next);
  }

  void _setProductQty(SalesmanOrderProduct p, int targetQty) {
    if (targetQty > 0 && !p.isAvailable) return;
    final next = targetQty <= 0 ? 0 : targetQty.clamp(1, 100000);

    setState(() {
      if (_useServerCart) {
        _productHints[p.id] = p;
        _pendingQty[p.id] = next;
        _mutationSeq[p.id] = (_mutationSeq[p.id] ?? 0) + 1;
        _rebuildLinesFromCart();
      } else {
        final idx = _lines.indexWhere((l) => l.product.id == p.id);
        if (next <= 0) {
          if (idx >= 0) _lines.removeAt(idx);
        } else if (idx >= 0) {
          _lines[idx].quantity = next;
        } else {
          _lines.add(SalesmanOrderLine(product: p, quantity: next));
        }
      }
    });

    if (_useServerCart) {
      _inflightSync.putIfAbsent(p.id, () => _flushCartProduct(p.id));
    }
  }

  Future<void> _flushCartProduct(int productId) async {
    final epoch = _cartRetailerEpoch;
    final retailerId = _selectedRetailer?.retailerId;
    try {
      while (true) {
        if (!mounted || epoch != _cartRetailerEpoch) break;
        final targetQty = _pendingQty[productId];
        if (targetQty == null) break;
        final sentSeq = _mutationSeq[productId] ?? 0;
        final existing = _serverCartItems[productId];

        final SalesmanCart updatedCart;
        if (targetQty <= 0) {
          final remover =
              widget.onRemoveFromCart ?? SalesmanService.removeFromCart;
          updatedCart = await remover(
            productId: productId,
            cartId: existing?.cartId,
            retailerId: retailerId,
          );
        } else if (existing == null) {
          final adder = widget.onAddToCart ?? SalesmanService.addToCart;
          updatedCart = await adder(
            productId: productId,
            quantity: targetQty,
            retailerId: retailerId,
          );
        } else {
          final updater =
              widget.onUpdateCartItem ?? SalesmanService.updateCartItem;
          updatedCart = await updater(
            productId: productId,
            quantity: targetQty,
            cartId: existing.cartId,
            retailerId: retailerId,
          );
        }

        if (!mounted || epoch != _cartRetailerEpoch) break;
        _serverCartItems
          ..clear()
          ..addEntries(updatedCart.items.map((i) => MapEntry(i.productId, i)));

        if ((_mutationSeq[productId] ?? 0) == sentSeq) {
          _pendingQty.remove(productId);
          setState(_rebuildLinesFromCart);
          break;
        }
      }
    } on ApiException catch (e) {
      if (mounted && epoch == _cartRetailerEpoch) {
        _pendingQty.remove(productId);
        setState(_rebuildLinesFromCart);
        showStatus(context, e.message, error: true);
      }
    } catch (_) {
      if (mounted && epoch == _cartRetailerEpoch) {
        _pendingQty.remove(productId);
        setState(_rebuildLinesFromCart);
        showStatus(context, 'Could not update cart.', error: true);
      }
    } finally {
      _inflightSync.remove(productId);
    }
  }

  Future<void> _confirmClearCart() async {
    if (_lines.isEmpty || _clearingCart) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Clear cart'),
        content: const Text('Remove all items from this cart?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.dangerText),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      await _clearCart();
    }
  }

  Future<void> _clearCart() async {
    if (_clearingCart) return;
    if (!_useServerCart) {
      setState(() {
        _lines.clear();
        _sheetRefreshCallback?.call();
      });
      return;
    }

    final epoch = _cartRetailerEpoch;
    final retailerId = _selectedRetailer?.retailerId;
    setState(() {
      _clearingCart = true;
      _pendingQty.clear();
      _mutationSeq.clear();
      _lines.clear();
      _sheetRefreshCallback?.call();
    });
    try {
      if (_inflightSync.isNotEmpty) {
        await Future.wait(
          _inflightSync.values.map((f) => f.catchError((_) {})),
        );
      }
      final clearer = widget.onClearCart ?? SalesmanService.clearCart;
      final cart = await clearer(retailerId: retailerId);
      if (!mounted || epoch != _cartRetailerEpoch) return;
      setState(() {
        _clearingCart = false;
        _applyServerCart(cart);
      });
    } on ApiException catch (e) {
      if (!mounted || epoch != _cartRetailerEpoch) return;
      setState(() {
        _clearingCart = false;
        _rebuildLinesFromCart();
      });
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted || epoch != _cartRetailerEpoch) return;
      setState(() {
        _clearingCart = false;
        _rebuildLinesFromCart();
      });
      showStatus(context, 'Could not clear cart.', error: true);
    }
  }

  Future<void> _submitOrder() async {
    final retailer = _selectedRetailer;
    if (retailer == null) {
      showStatus(context, 'Please select a retailer first.', error: true);
      return;
    }

    if (_inflightSync.isNotEmpty) {
      setState(() => _submitting = true);
      await Future.wait(_inflightSync.values.map((f) => f.catchError((_) {})));
      if (!mounted) return;
      setState(() => _submitting = false);
    }

    final validLines = _lines.where((l) => l.quantity > 0).toList();
    if (validLines.isEmpty) {
      showStatus(context, 'Please add at least one product.', error: true);
      return;
    }

    FocusScope.of(context).unfocus();
    final confirmed = await _confirmPlaceOrder(retailer, validLines);
    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);

    try {
      final submit = widget.onPlaceOrder ?? SalesmanService.placeOrder;
      final res = await submit(
        retailerId: retailer.retailerId,
        items: validLines,
        paymentMethod: _selectedPaymentMethod,
        orderNotes: _notesCtrl.text.trim(),
        billAddress: retailer.fullAddress,
        billCity: retailer.city,
        billState: retailer.state,
        billPincode: retailer.pincode,
        billContact: retailer.contactNumber,
        shippingName: retailer.shopName.isNotEmpty
            ? retailer.shopName
            : retailer.ownerName,
        shippingAddress: retailer.fullAddress,
        shippingCity: retailer.city,
        shippingState: retailer.state,
        shippingPincode: retailer.pincode,
        shippingContact: retailer.contactNumber,
      );
      if (!mounted) return;
      if (_useServerCart) {
        try {
          final clearer = widget.onClearCart ?? SalesmanService.clearCart;
          await clearer(retailerId: retailer.retailerId);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => _submitting = false);
      await _showSuccessDialog(res, retailer);
      if (!mounted) return;
      _pendingQty.clear();
      _mutationSeq.clear();
      _serverCartItems.clear();
      _lines.clear();
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showStatus(context, 'Could not place order. Please try again.',
          error: true);
    }
  }

  Future<bool?> _confirmPlaceOrder(
    SalesmanAddress retailer,
    List<SalesmanOrderLine> validLines,
  ) {
    final displayRetailer = retailer.shopName.isNotEmpty
        ? retailer.shopName
        : (retailer.ownerName.isNotEmpty
            ? retailer.ownerName
            : 'Retailer #${retailer.retailerId}');
    final totalUnits = validLines.fold<int>(0, (s, l) => s + l.quantity);
    final totalAmount =
        validLines.fold<double>(0, (s, l) => s + l.lineTotal);

    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Confirm Order',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Are you sure you want to place this order?',
              style: TextStyle(fontSize: 13.5, color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  _summaryRow('Retailer', displayRetailer),
                  _summaryRow(
                    'Items',
                    '${validLines.length} ${validLines.length == 1 ? 'item' : 'items'} ($totalUnits ${totalUnits == 1 ? 'unit' : 'units'})',
                  ),
                  if (_selectedPaymentMethod.trim().isNotEmpty)
                    _summaryRow('Payment', _selectedPaymentMethod),
                  const Divider(height: 16, color: AppColors.border),
                  _summaryRow(
                    'Total Amount',
                    formatInr(totalAmount),
                    highlight: true,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.blue),
            child: const Text('Confirm Order'),
          ),
        ],
      ),
    );
  }

  Future<void> _showSuccessDialog(
    SalesmanPlaceOrderResult res,
    SalesmanAddress retailer,
  ) {
    final displayRetailer = res.retailerName.isNotEmpty
        ? res.retailerName
        : (retailer.shopName.isNotEmpty
            ? retailer.shopName
            : retailer.ownerName);
    final displayTotal =
        res.totalAmount > 0 ? res.totalAmount : _grandTotal;
    final displayItems =
        res.itemsCount > 0 ? res.itemsCount : _lines.length;

    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: const BoxDecoration(
                color: AppColors.successBg,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: AppColors.successText,
                size: 34,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Order Placed!',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              res.message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  if (res.orderNumber.isNotEmpty)
                    _summaryRow('Order No.', res.orderNumber),
                  _summaryRow('Retailer', displayRetailer),
                  _summaryRow('Items', '$displayItems lines ($_totalUnits qty)'),
                  if (res.paymentMethod.isNotEmpty)
                    _summaryRow('Payment', res.paymentMethod)
                  else
                    _summaryRow('Payment', _selectedPaymentMethod),
                  if (res.status.isNotEmpty) _summaryRow('Status', res.status),
                  const Divider(height: 16, color: AppColors.border),
                  _summaryRow(
                    'Total Amount',
                    formatInr(displayTotal),
                    highlight: true,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.blue,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Done',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool highlight = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
                color: highlight ? AppColors.text : AppColors.muted,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: highlight ? 15 : 13,
                  fontWeight: FontWeight.w700,
                  color: highlight ? AppColors.successText : AppColors.text,
                ),
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredProducts;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded, color: AppColors.text),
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
                controller: _searchCtrl,
                focusNode: _searchFocus,
                textInputAction: TextInputAction.search,
                onSubmitted: (v) => setState(() => _searchQuery = v),
                onChanged: (v) => setState(() => _searchQuery = v),
                decoration: const InputDecoration(
                  hintText: 'Search products',
                  hintStyle: TextStyle(fontSize: 16, color: AppColors.muted),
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
                'Place Orders',
                style: TextStyle(
                  fontSize: 19,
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
          else ...[
            IconButton(
              tooltip: 'Search',
              onPressed: _loading ? null : _openSearch,
              icon: const Icon(Icons.search, color: AppColors.text),
            ),
            IconButton(
              tooltip: 'Cart',
              onPressed: _loading ? null : _openCartSheet,
              icon: Badge(
                isLabelVisible: _totalUnits > 0,
                label: Text('$_totalUnits'),
                child: const Icon(
                  Icons.shopping_cart_outlined,
                  color: AppColors.text,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Refresh',
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh_rounded, color: AppColors.text),
            ),
          ],
          const SizedBox(width: 4),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null && _retailers.isEmpty && _products.isEmpty
              ? _errorView(_loadError!)
              : Column(
                  children: [
                    if (_refreshingProducts)
                      const LinearProgressIndicator(minHeight: 2),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final w = constraints.maxWidth;
                          final pad =
                              w <= 360 ? 12.0 : (w < 600 ? 16.0 : 24.0);
                          final gap = w <= 360 ? 8.0 : 12.0;
                          final cols = ((w - 2 * pad + gap) / (160 + gap))
                              .floor()
                              .clamp(2, 5);
                          final tileW =
                              (w - 2 * pad - gap * (cols - 1)) / cols;
                          final scale =
                              (w / 392.0).clamp(0.82, 1.18).toDouble();
                          final textScale =
                              MediaQuery.textScalerOf(context).scale(1.0);
                          final extent =
                              tileW * 0.78 + 24 + 92 * scale * textScale;

                          return RefreshIndicator(
                            onRefresh: _load,
                            child: CustomScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              slivers: [
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding:
                                        EdgeInsets.fromLTRB(pad, 14, pad, 2),
                                    child: _retailerCard(),
                                  ),
                                ),
                                SliverToBoxAdapter(
                                  child: _catalogFilters(pad),
                                ),
                                if (filtered.isEmpty)
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: pad,
                                        vertical: 36,
                                      ),
                                      child: const Center(
                                        child: Text(
                                          'No products found',
                                          style: TextStyle(
                                              color: AppColors.muted),
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  SliverPadding(
                                    padding:
                                        EdgeInsets.fromLTRB(pad, 0, pad, 14),
                                    sliver: SliverGrid(
                                      gridDelegate:
                                          SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: cols,
                                        mainAxisSpacing: gap,
                                        crossAxisSpacing: gap,
                                        mainAxisExtent: extent,
                                      ),
                                      delegate: SliverChildBuilderDelegate(
                                        (context, i) {
                                          final p = filtered[i];
                                          return _SalesmanCatalogCard(
                                            product: p,
                                            quantity: _cartQtyFor(p.id),
                                            scale: scale,
                                            tileWidth: tileW,
                                            onAdd: () => _incrementProduct(p),
                                            onPlus: () => _incrementProduct(p),
                                            onMinus: () => _decrementProduct(p),
                                          );
                                        },
                                        childCount: filtered.length,
                                      ),
                                    ),
                                  ),
                                if (_lines.isNotEmpty)
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding:
                                          EdgeInsets.fromLTRB(pad, 0, pad, 14),
                                      child: _orderItemsCard(),
                                    ),
                                  ),
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding:
                                        EdgeInsets.fromLTRB(pad, 0, pad, 24),
                                    child: _paymentAndNotesCard(),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    _bottomCheckoutBar(),
                  ],
                ),
    );
  }

  Widget _retailerCard() {
    final r = _selectedRetailer;
    final title = r == null
        ? ''
        : (r.shopName.isNotEmpty
            ? r.shopName
            : (r.ownerName.isNotEmpty
                ? r.ownerName
                : 'Retailer #${r.retailerId}'));
    final sub = r == null
        ? ''
        : [
            if (r.ownerName.isNotEmpty && r.ownerName != title) r.ownerName,
            if (r.city.isNotEmpty) r.city,
            if (r.contactNumber.isNotEmpty) r.contactNumber,
          ].join(' · ');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.storefront_outlined,
                  size: 20, color: AppColors.blue),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Retailer / Outlet',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: _pickRetailer,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Text(
                    r == null ? 'Select' : 'Change',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.blue,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Material(
            color: AppColors.bg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: r == null
                    ? AppColors.border
                    : AppColors.blue.withValues(alpha: 0.5),
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _pickRetailer,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                child: r == null
                    ? const Row(
                        children: [
                          Icon(Icons.search_rounded,
                              size: 22, color: AppColors.muted),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Tap to select retailer or outlet',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded,
                              size: 22, color: AppColors.muted),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.text,
                                  ),
                                ),
                                if (sub.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    sub,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                                if (r.fullAddress.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    r.fullAddress,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.chevron_right_rounded,
                              size: 22, color: AppColors.blue),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _orderItemsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.shopping_bag_outlined,
                  size: 20, color: AppColors.blue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Order Items (${_lines.length})',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
              if (_lines.isNotEmpty)
                TextButton.icon(
                  onPressed: _clearingCart ? null : _confirmClearCart,
                  icon: const Icon(
                    Icons.delete_sweep_outlined,
                    size: 17,
                    color: AppColors.dangerText,
                  ),
                  label: const Text(
                    'Clear',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.dangerText,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _lines.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 20, color: AppColors.border),
            itemBuilder: (_, i) => _orderItemRow(i),
          ),
        ],
      ),
    );
  }

  Widget _orderItemRow(int index) {
    final line = _lines[index];
    final p = line.product;
    final meta = [
      if (p.brand.isNotEmpty) p.brand,
      if (p.unitSize.isNotEmpty) p.unitSize,
    ].join(' · ');

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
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
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              if (meta.isNotEmpty) ...[
                const SizedBox(height: 1),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
              const SizedBox(height: 2),
              Text(
                '${formatInr(p.price)} / case',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Decrease',
                onPressed: () => _changeCartQty(index, -1),
                icon: const Icon(Icons.remove_rounded, size: 18),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  '${line.quantity}',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Increase',
                onPressed: () => _changeCartQty(index, 1),
                icon: const Icon(Icons.add_rounded, size: 18),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              formatInr(line.lineTotal),
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            InkWell(
              onTap: () => _removeProduct(p),
              child: const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Text(
                  'Remove',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.dangerText,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _paymentAndNotesCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.payments_outlined, size: 20, color: AppColors.blue),
              SizedBox(width: 8),
              Text(
                'Payment & Notes',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
            ],
          ),
          const Divider(height: 22, color: AppColors.border),
          const Text(
            'Payment Method',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _paymentMethods.map(_paymentMethodChip).toList(),
          ),
          const SizedBox(height: 16),
          const Text(
            'Order Notes (Optional)',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _notesCtrl,
            minLines: 2,
            maxLines: 3,
            textInputAction: TextInputAction.done,
            decoration: inputDecoration(
              hint: 'Add delivery instructions or remarks...',
            ),
          ),
        ],
      ),
    );
  }

  Widget _paymentMethodChip(String method) {
    final selected = _selectedPaymentMethod == method;
    return Material(
      color: selected ? const Color(0xFFDCE9FA) : AppColors.bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected ? AppColors.blue : AppColors.border,
          width: selected ? 1.3 : 1.0,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _selectedPaymentMethod = method),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(Icons.check_rounded,
                    size: 16, color: AppColors.text),
                const SizedBox(width: 6),
              ],
              Text(
                method,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? AppColors.blue : AppColors.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomCheckoutBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$_totalUnits ${_totalUnits == 1 ? 'unit' : 'units'} · ${_lines.length} ${_lines.length == 1 ? 'item' : 'items'}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatInr(_grandTotal),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: _submitting ? null : _submitOrder,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.blue,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_circle_outline_rounded, size: 20),
              label: Text(
                _submitting ? 'Placing...' : 'Place Order',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorView(String message) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded,
                  size: 46, color: AppColors.dangerText),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
  Widget _catalogFilters(double pad) {
    final allSelected = _categoryId == 0 && _brand.isEmpty;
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
                  _pill('All', allSelected, () => _applyFilters(0, '')),
                  ..._brands.map(
                    (b) => _pill(
                      b,
                      _brand == b,
                      () => _applyFilters(_categoryId, _brand == b ? '' : b),
                    ),
                  ),
                ],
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
                  color:
                      _activeFilterCount > 0 ? AppColors.blue : AppColors.border,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: _openFilterSheet,
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(
                    Icons.tune_rounded,
                    size: 20,
                    color:
                        _activeFilterCount > 0 ? AppColors.blue : AppColors.text,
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

  Future<void> _openFilterSheet() async {
    var cat = _categoryId;
    var brand = _brand;
    await showModalBottomSheet<void>(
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
                              _chip(
                                'All',
                                cat == 0,
                                () => setSheet(() => cat = 0),
                              ),
                              ..._categories.map(
                                (c) => _chip(
                                  c.name,
                                  cat == c.id,
                                  () => setSheet(() => cat = c.id),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (_brands.isNotEmpty) ...[
                          _sheetTitle('Brand'),
                          Wrap(
                            children: [
                              _chip(
                                'All brands',
                                brand.isEmpty,
                                () => setSheet(() => brand = ''),
                              ),
                              ..._brands.map(
                                (b) => _chip(
                                  b,
                                  brand == b,
                                  () => setSheet(() => brand = b),
                                ),
                              ),
                            ],
                          ),
                        ],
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
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            if (cat != _categoryId || brand != _brand) {
                              _applyFilters(cat, brand);
                            }
                          },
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
  }

  Future<void> _openCartSheet() async {
    var sheetSyncing = _useServerCart;
    var syncStarted = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          _sheetRefreshCallback = () {
            if (ctx.mounted) setSheetState(() {});
          };

          if (sheetSyncing && !syncStarted) {
            syncStarted = true;
            final epoch = _cartRetailerEpoch;
            final retailerId = _selectedRetailer?.retailerId;
            () async {
              if (_inflightSync.isNotEmpty) {
                await Future.wait(
                  _inflightSync.values.map((f) => f.catchError((_) {})),
                );
              }
              final cart = await _fetchServerCart(retailerId: retailerId);
              if (!mounted || !ctx.mounted || epoch != _cartRetailerEpoch) {
                return;
              }
              if (cart != null && _inflightSync.isEmpty) {
                setState(() => _applyServerCart(cart));
              }
              setSheetState(() => sheetSyncing = false);
            }();
          }

          void mutate(VoidCallback fn) {
            fn();
            if (ctx.mounted) setSheetState(() {});
          }

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.82,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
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
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                    child: Row(
                      children: [
                        const Icon(Icons.shopping_cart_outlined,
                            color: AppColors.blue),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Cart (${_lines.length} ${_lines.length == 1 ? 'item' : 'items'})',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                        if (_lines.isNotEmpty)
                          TextButton(
                            onPressed: _clearingCart ? null : _confirmClearCart,
                            child: const Text(
                              'Clear Cart',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.dangerText,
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
                  if (sheetSyncing || _clearingCart)
                    const LinearProgressIndicator(minHeight: 2),
                  const Divider(height: 1, color: AppColors.border),
                  if (_lines.isEmpty)
                    const Padding(
                      padding:
                          EdgeInsets.symmetric(vertical: 42, horizontal: 20),
                      child: Column(
                        children: [
                          Icon(Icons.shopping_cart_outlined,
                              size: 40, color: AppColors.muted),
                          SizedBox(height: 10),
                          Text(
                            'Your cart is empty',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Tap + on products in the catalog to add items.',
                            textAlign: TextAlign.center,
                            style:
                                TextStyle(fontSize: 13, color: AppColors.muted),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.all(16),
                        itemCount: _lines.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 20, color: AppColors.border),
                        itemBuilder: (_, i) {
                          final line = _lines[i];
                          final p = line.product;
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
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
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.text,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${formatInr(p.price, decimals: false)} / case',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.muted,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                decoration: BoxDecoration(
                                  color: AppColors.bg,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'Decrease',
                                      onPressed: () =>
                                          mutate(() => _changeCartQty(i, -1)),
                                      icon: const Icon(Icons.remove_rounded,
                                          size: 18),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                          minWidth: 32, minHeight: 32),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8),
                                      child: Text(
                                        '${line.quantity}',
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.text,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Increase',
                                      onPressed: () =>
                                          mutate(() => _changeCartQty(i, 1)),
                                      icon:
                                          const Icon(Icons.add_rounded, size: 18),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                          minWidth: 32, minHeight: 32),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    formatInr(line.lineTotal, decimals: false),
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.text,
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () => mutate(
                                        () => _removeProduct(p)),
                                    child: const Padding(
                                      padding: EdgeInsets.only(top: 2),
                                      child: Text(
                                        'Remove',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.dangerText,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      decoration: const BoxDecoration(
                        color: AppColors.bg,
                        border: Border(top: BorderSide(color: AppColors.border)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$_totalUnits ${_totalUnits == 1 ? 'unit' : 'units'} · ${_lines.length} ${_lines.length == 1 ? 'item' : 'items'}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.muted,
                                  ),
                                ),
                                Text(
                                  formatInr(_grandTotal),
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.blue,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 22, vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Done',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
    _sheetRefreshCallback = null;
  }
}

class _SalesmanCatalogCard extends StatelessWidget {
  final SalesmanOrderProduct product;
  final int quantity;
  final double scale;
  final double tileWidth;
  final VoidCallback onAdd;
  final VoidCallback onPlus;
  final VoidCallback onMinus;

  const _SalesmanCatalogCard({
    required this.product,
    required this.quantity,
    required this.scale,
    required this.tileWidth,
    required this.onAdd,
    required this.onPlus,
    required this.onMinus,
  });

  @override
  Widget build(BuildContext context) {
    final p = product;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheW = (tileWidth * dpr).ceil().clamp(200, 800);
    return Container(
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
                  child: (p.photoUrl ?? '').isNotEmpty
                      ? Image.network(
                          p.photoUrl!,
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
                if (quantity > 0 || p.isAvailable)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: ProductQtyButton(
                      quantity: quantity,
                      canIncrease: p.isAvailable,
                      color: AppColors.blue,
                      onAdd: onAdd,
                      onPlus: onPlus,
                      onMinus: onMinus,
                    ),
                  ),
                if (p.discountPct > 0)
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
                        '${p.discountPct}% OFF',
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
                      formatInr(p.price, decimals: false),
                      style: TextStyle(
                        fontSize: 14 * scale,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    if (p.mrp > p.price) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          formatInr(p.mrp, decimals: false),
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
                  !p.isAvailable
                      ? 'Out of stock'
                      : p.isLowStock
                          ? 'Low stock · ${p.availableStock}'
                          : 'Stock ${p.availableStock}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11 * scale,
                    color: !p.isAvailable
                        ? AppColors.dangerText
                        : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RetailerPickerSheet extends StatefulWidget {
  final List<SalesmanAddress> retailers;
  final int? selectedId;
  const _RetailerPickerSheet({required this.retailers, this.selectedId});

  @override
  State<_RetailerPickerSheet> createState() => _RetailerPickerSheetState();
}

class _RetailerPickerSheetState extends State<_RetailerPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.retailers
        : widget.retailers.where((r) {
            return r.shopName.toLowerCase().contains(q) ||
                r.ownerName.toLowerCase().contains(q) ||
                r.city.toLowerCase().contains(q) ||
                r.contactNumber.toLowerCase().contains(q) ||
                '${r.retailerId}'.contains(q);
          }).toList();

    return SafeArea(
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.78,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Select Retailer',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: inputDecoration(
                    hint: 'Search shop, owner, city or mobile...',
                    suffix: const Icon(Icons.search_rounded),
                  ),
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'No matching retailers found.',
                          style: TextStyle(color: AppColors.muted),
                        ),
                      )
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, color: AppColors.border),
                        itemBuilder: (_, i) {
                          final r = filtered[i];
                          final selected = r.retailerId == widget.selectedId;
                          final title = r.shopName.isNotEmpty
                              ? r.shopName
                              : (r.ownerName.isNotEmpty
                                  ? r.ownerName
                                  : 'Retailer #${r.retailerId}');
                          final sub = [
                            if (r.ownerName.isNotEmpty &&
                                r.ownerName != title)
                              r.ownerName,
                            if (r.city.isNotEmpty) r.city,
                            if (r.contactNumber.isNotEmpty) r.contactNumber,
                          ].join(' · ');
                          return ListTile(
                            onTap: () => Navigator.of(context).pop(r),
                            title: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text,
                              ),
                            ),
                            subtitle: sub.isEmpty
                                ? null
                                : Text(
                                    sub,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.muted,
                                    ),
                                  ),
                            trailing: selected
                                ? const Icon(Icons.check_circle_rounded,
                                    color: AppColors.blue)
                                : null,
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
