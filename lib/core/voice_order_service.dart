import '../screens/distributor/core/distributor_cart_models.dart';
import '../screens/distributor/service/distributor_cart_service.dart';
import '../screens/salesman/salesman_models.dart';
import '../screens/salesman/salesman_service.dart';
import 'api_client.dart';
import 'models.dart';
import 'retailer_service.dart';

/// OrderBox (AI voice order) ->
///   Retailer: v1/retailer/voice-order
///   Distributor: v1/distributor/voice-order
///   Salesman: v1/salesman/voice_order
///
/// Actions: process_audio, process_text, preview, search_products, confirm.
/// The server draft is kept as raw maps and sent back untouched on
/// preview/confirm, so server-side fields are never lost.

double _num(Map<String, dynamic> j, List<String> keys, [double def = 0]) {
  for (final k in keys) {
    final v = j[k];
    if (v is num) return v.toDouble();
    if (v is String) {
      final d = double.tryParse(v.replaceAll(',', '').replaceAll('₹', '').trim());
      if (d != null) return d;
    }
  }
  return def;
}

String _str(Map<String, dynamic> j, List<String> keys) {
  for (final k in keys) {
    final v = j[k];
    if (v != null && v.toString().trim().isNotEmpty) return v.toString();
  }
  return '';
}

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

/// One order line of the draft. Wraps the raw server map.
class VoiceItem {
  final Map<String, dynamic> raw;
  VoiceItem(this.raw);

  static const _qtyKeys = ['quantity', 'qty', 'product_quantity'];

  int get productId => _num(raw, ['product_id', 'id']).toInt();
  String get name => _str(raw, ['product_name', 'name', 'matched_name']);
  String get spoken => _str(raw, ['spoken_name', 'extracted_name']);
  String get unitSize => _str(raw, ['unit_size', 'pack']);
  String get packingType => _str(raw, ['packing_type', 'pack_size']);
  String get imageUrl =>
      _str(raw, ['image_url', 'image', 'thumbnail', 'product_image', 'photo']);
  double get price =>
      _num(raw, ['price', 'billing_case', 'unit_price', 'product_price', 'selling_price']);
  int get quantity => _num(raw, _qtyKeys, 1).toInt().clamp(0, 100000);
  bool get isMatched => productId > 0 && raw['matched'] != false;
  String get displayName => name.isNotEmpty ? name : spoken;
  double get lineTotal =>
      _num(raw, ['line_total', 'subtotal', 'total'], quantity * price);

  set quantity(int v) {
    var wrote = false;
    for (final k in _qtyKeys) {
      if (raw.containsKey(k)) {
        raw[k] = v;
        wrote = true;
      }
    }
    if (!wrote) raw['quantity'] = v;
  }

  /// Point this line at a catalog product picked by the user.
  void assign(VoiceProduct p) {
    raw['product_id'] = p.id;
    raw['name'] = p.name;
    raw['product_name'] = p.name;
    raw['price'] = p.price;
    if (p.unitSize.isNotEmpty) raw['unit_size'] = p.unitSize;
    if (p.packingType.isNotEmpty) raw['packing_type'] = p.packingType;
    if (p.imageUrl.isNotEmpty) raw['image_url'] = p.imageUrl;
    if (p.brand.isNotEmpty) raw['brand'] = p.brand;
    raw['matched'] = true;
  }

  factory VoiceItem.fromProduct(VoiceProduct p) => VoiceItem({
        'product_id': p.id,
        'name': p.name,
        'product_name': p.name,
        'price': p.price,
        'unit_size': p.unitSize,
        if (p.packingType.isNotEmpty) 'packing_type': p.packingType,
        if (p.imageUrl.isNotEmpty) 'image_url': p.imageUrl,
        if (p.brand.isNotEmpty) 'brand': p.brand,
        'quantity': 1,
        'product_quantity': 1,
        'matched': true,
      });
}

class VoiceProduct {
  final int id;
  final String name;
  final String brand;
  final String unitSize;
  final String packingType;
  final String imageUrl;
  final double price;
  const VoiceProduct({
    required this.id,
    required this.name,
    this.brand = '',
    this.unitSize = '',
    this.packingType = '',
    this.imageUrl = '',
    this.price = 0,
  });

  factory VoiceProduct.fromJson(Map<String, dynamic> j) => VoiceProduct(
        id: _num(j, ['id', 'product_id']).toInt(),
        name: _str(j, ['name', 'product_name']),
        brand: _str(j, ['brand']),
        unitSize: _str(j, ['unit_size']),
        packingType: _str(j, ['packing_type', 'pack_size']),
        imageUrl: _str(j, ['image_url', 'photo_url', 'image', 'thumbnail', 'product_image']),
        price: _num(j, ['price', 'billing_case', 'unit_price', 'selling_price']),
      );
}

/// `data.draft` of process_* / preview.
class VoiceDraft {
  final List<VoiceItem> items;
  final String transcript;
  final String notes;
  final double subtotal;
  final double discount;
  final double total;
  final String couponMessage;
  final int retailerId;
  final String retailerName;
  final String paymentMethod;
  final Map<String, dynamic> raw;

  const VoiceDraft({
    required this.items,
    this.transcript = '',
    this.notes = '',
    this.subtotal = 0,
    this.discount = 0,
    this.total = 0,
    this.couponMessage = '',
    this.retailerId = 0,
    this.retailerName = '',
    this.paymentMethod = '',
    this.raw = const {},
  });

  factory VoiceDraft.fromJson(
    Map<String, dynamic> j, {
    String transcript = '',
    String notes = '',
    int retailerId = 0,
    String retailerName = '',
    String paymentMethod = '',
  }) {
    final items = <VoiceItem>[];
    final rawItems = j['items'] ?? j['lines'];
    if (rawItems is List) {
      for (final e in rawItems) {
        if (e is Map) items.add(VoiceItem(Map<String, dynamic>.from(e)));
      }
    }
    final totals = _map(j['totals'] ?? j['summary']);
    final src = totals.isEmpty ? j : {...j, ...totals};
    final sub = _num(src, ['subtotal', 'total_price', 'gross_total'],
        items.fold<double>(0, (a, e) => a + e.lineTotal));
    final disc = _num(src, ['discount', 'total_discount', 'total_savings', 'savings']);
    final tot = _num(src, ['net_payable', 'grand_total', 'total'], sub - disc);
    final coupon = _map(j['coupon']);
    final matchedRetailer = _map(j['retailer'] ?? j['matched_retailer']);
    final resolvedRetailerId = _num(j, ['retailer_id']).toInt() > 0
        ? _num(j, ['retailer_id']).toInt()
        : (_num(matchedRetailer, ['retailer_id', 'id']).toInt() > 0
            ? _num(matchedRetailer, ['retailer_id', 'id']).toInt()
            : retailerId);
    final resolvedRetailerName = _str(j, ['retailer_name', 'shop_name']).isNotEmpty
        ? _str(j, ['retailer_name', 'shop_name'])
        : (_str(matchedRetailer, ['shop_name', 'retailer_name', 'name']).isNotEmpty
            ? _str(matchedRetailer, ['shop_name', 'retailer_name', 'name'])
            : retailerName);
    final resolvedPayment = _str(j, ['payment_method']).isNotEmpty
        ? _str(j, ['payment_method'])
        : paymentMethod;
    return VoiceDraft(
      items: items,
      transcript: _str(j, ['transcript']).isNotEmpty ? _str(j, ['transcript']) : transcript,
      notes: _str(j, ['order_notes', 'notes']).isNotEmpty ? _str(j, ['order_notes', 'notes']) : notes,
      subtotal: sub,
      discount: disc,
      total: tot,
      couponMessage: _str(coupon, ['message']),
      retailerId: resolvedRetailerId,
      retailerName: resolvedRetailerName,
      paymentMethod: resolvedPayment,
      raw: j,
    );
  }
}

/// Context loaded for Salesman Voice Order (`GET v1/salesman/voice_order`
/// with fallback to assigned outlets from `v1/salesman/addresses`).
class SalesmanVoiceContext {
  final List<SalesmanAddress> retailers;
  final List<String> paymentMethods;

  const SalesmanVoiceContext({
    this.retailers = const [],
    this.paymentMethods = const ['Credit', 'Cash on Delivery', 'Cash', 'Online'],
  });
}

/// Result of `POST v1/salesman/voice_order` with `action=confirm`.
class SalesmanVoiceConfirmResult {
  final int orderId;
  final String orderNumber;
  final String retailerName;
  final double totalAmount;
  final int itemsCount;
  final String paymentMethod;
  final String status;
  final String message;

  const SalesmanVoiceConfirmResult({
    this.orderId = 0,
    this.orderNumber = '',
    this.retailerName = '',
    this.totalAmount = 0,
    this.itemsCount = 0,
    this.paymentMethod = '',
    this.status = '',
    this.message = 'Voice order confirmed successfully.',
  });

  bool get isOrderPlaced => orderId > 0 || orderNumber.isNotEmpty;

  factory SalesmanVoiceConfirmResult.fromResponse(Map<String, dynamic> res) {
    final rawData = res['data'];
    final dataMap = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : Map<String, dynamic>.from(res);
    final nestedOrder = _map(dataMap['order'] ?? dataMap['result']);
    final src = nestedOrder.isEmpty ? dataMap : {...dataMap, ...nestedOrder};
    final cart = _map(src['cart']);

    final id = _num(src, ['order_id', 'id']).toInt();
    final orderNo = _str(src, [
      'order_number',
      'po_number',
      'invoice_number',
      'reference_no',
      'display_number',
    ]).trim();
    final msg = _str(src, ['message']).isNotEmpty
        ? _str(src, ['message'])
        : (_str(res, ['message']).isNotEmpty
            ? _str(res, ['message'])
            : 'Voice order confirmed successfully.');

    return SalesmanVoiceConfirmResult(
      orderId: id,
      orderNumber: orderNo.isNotEmpty ? orderNo : (id > 0 ? 'ORD-$id' : ''),
      retailerName: _str(src, [
        'retailer_name',
        'shop_name',
        'customer_name',
        'shipping_name',
      ]).trim(),
      totalAmount: _num(
        src,
        ['total_amount', 'net_payable', 'grand_total', 'total', 'amount', 'subtotal'],
        _num(cart, ['net_payable', 'total']),
      ),
      itemsCount: _num(
        src,
        ['items_count', 'total_items', 'item_count'],
        _num(cart, ['items_count']),
      ).toInt(),
      paymentMethod: _str(src, ['payment_method']).trim(),
      status: _str(src, ['order_status', 'status', 'invoice_status', 'payment_status']).trim(),
      message: msg,
    );
  }
}

/// Result of `POST v1/retailer/voice-order` with `action=confirm`.
class RetailerVoiceConfirmResult {
  final String message;
  final int cartItemsCount;
  final double cartTotal;
  final bool hasCartSummary;

  const RetailerVoiceConfirmResult({
    this.message = 'Saved to cart.',
    this.cartItemsCount = 0,
    this.cartTotal = 0,
    this.hasCartSummary = false,
  });

  factory RetailerVoiceConfirmResult.fromResponse(Map<String, dynamic> res) {
    final rawData = res['data'];
    final Map<String, dynamic> dataMap;
    if (rawData is Map) {
      dataMap = Map<String, dynamic>.from(rawData);
    } else if (res.containsKey('cart') || res.containsKey('message')) {
      dataMap = Map<String, dynamic>.from(res);
    } else {
      throw ApiException('Unexpected server response.');
    }

    final cart = _map(dataMap['cart']);
    final msg = _str(dataMap, ['message']).isNotEmpty
        ? _str(dataMap, ['message'])
        : ((res['message'] as String?) ?? 'Saved to cart.');

    return RetailerVoiceConfirmResult(
      message: msg,
      cartItemsCount: _num(cart, ['items_count', 'item_count', 'count']).toInt(),
      cartTotal: _num(cart, ['net_payable', 'total']),
      hasCartSummary: cart.isNotEmpty,
    );
  }
}

/// Result of `POST v1/distributor/voice-order` with `action=confirm`.
class DistributorVoiceConfirmResult {
  final bool isOrderPlaced;
  final int orderId;
  final String orderNumber;
  final double totalAmount;
  final int itemsCount;
  final String status;
  final int cartItemsCount;
  final double cartTotal;
  final bool hasCartSummary;
  final String message;

  const DistributorVoiceConfirmResult({
    this.isOrderPlaced = false,
    this.orderId = 0,
    this.orderNumber = '',
    this.totalAmount = 0,
    this.itemsCount = 0,
    this.status = '',
    this.cartItemsCount = 0,
    this.cartTotal = 0,
    this.hasCartSummary = false,
    this.message = 'Saved to cart.',
  });

  factory DistributorVoiceConfirmResult.fromResponse(Map<String, dynamic> res) {
    final rawData = res['data'];
    final Map<String, dynamic> dataMap;
    if (rawData is Map) {
      dataMap = Map<String, dynamic>.from(rawData);
    } else if (res.containsKey('cart') ||
        res.containsKey('order') ||
        res.containsKey('order_id') ||
        res.containsKey('order_number') ||
        res.containsKey('message')) {
      dataMap = Map<String, dynamic>.from(res);
    } else {
      throw ApiException('Unexpected server response.');
    }

    final nestedOrder = _map(dataMap['order'] ?? dataMap['result']);
    final src = nestedOrder.isEmpty ? dataMap : {...dataMap, ...nestedOrder};
    final cart = _map(src['cart']);
    final orderId = _num(src, ['order_id', 'id']).toInt();
    final orderNo = _str(src, [
      'order_number',
      'po_number',
      'invoice_number',
      'reference_no',
      'display_number',
    ]).trim();
    final msg = _str(src, ['message']).isNotEmpty
        ? _str(src, ['message'])
        : (_str(res, ['message']).isNotEmpty
            ? _str(res, ['message'])
            : (orderId > 0 || orderNo.isNotEmpty
                ? 'Voice order placed successfully.'
                : 'Saved to cart.'));

    if (orderId > 0 || orderNo.isNotEmpty) {
      return DistributorVoiceConfirmResult(
        isOrderPlaced: true,
        orderId: orderId,
        orderNumber: orderNo.isNotEmpty ? orderNo : 'ORD-$orderId',
        totalAmount: _num(
          src,
          ['total_amount', 'net_payable', 'grand_total', 'total', 'amount', 'subtotal'],
          _num(cart, ['net_payable', 'subtotal', 'total']),
        ),
        itemsCount: _num(
          src,
          ['items_count', 'total_items', 'item_count', 'total_cases'],
          _num(cart, ['items_count', 'total_cases']),
        ).toInt(),
        status: _str(src, ['order_status', 'status', 'payment_status']).trim(),
        message: msg,
      );
    }

    return DistributorVoiceConfirmResult(
      isOrderPlaced: false,
      cartItemsCount:
          _num(cart, ['items_count', 'item_count', 'count', 'total_cases']).toInt(),
      cartTotal: _num(cart, ['net_payable', 'subtotal', 'total']),
      hasCartSummary: cart.isNotEmpty,
      message: msg,
    );
  }
}

class VoiceOrderService {
  VoiceOrderService._();

  static final ApiClient _api = ApiClient.instance;
  static const String retailerPath = 'v1/retailer/voice-order';
  static const String distributorPath = 'v1/distributor/voice-order';
  static const String salesmanPath = 'v1/salesman/voice_order';

  static Map<String, dynamic> _data(Map<String, dynamic> res) {
    final d = res['data'];
    if (d is Map) return Map<String, dynamic>.from(d);
    if (res.containsKey('draft') || res.containsKey('products') || res.containsKey('items')) {
      return res;
    }
    throw ApiException('Unexpected server response.');
  }

  static List<Map<String, dynamic>> _itemsJson(List<VoiceItem> items) =>
      items.map((e) {
        final copy = Map<String, dynamic>.from(e.raw);
        if (e.productId > 0) copy['product_id'] = e.productId;
        copy['quantity'] = e.quantity;
        if (copy.containsKey('product_quantity')) {
          copy['product_quantity'] = e.quantity;
        }
        return copy;
      }).toList();

  static VoiceDraft _draftFrom(Map<String, dynamic> d) {
    final draftMap = _map(d['draft']);
    final effective = draftMap.isNotEmpty ? draftMap : d;
    final matchedRetailer = _map(d['retailer'] ?? d['matched_retailer']);
    return VoiceDraft.fromJson(
      effective,
      transcript: _str(d, ['transcript']),
      notes: _str(d, ['order_notes', 'notes']),
      retailerId: _num(d, ['retailer_id']).toInt() > 0
          ? _num(d, ['retailer_id']).toInt()
          : _num(matchedRetailer, ['retailer_id', 'id']).toInt(),
      retailerName: _str(d, ['retailer_name', 'shop_name']).isNotEmpty
          ? _str(d, ['retailer_name', 'shop_name'])
          : _str(matchedRetailer, ['shop_name', 'retailer_name', 'name']),
      paymentMethod: _str(d, ['payment_method']),
    );
  }

  /// Loads salesman voice-order metadata (`GET v1/salesman/voice_order`)
  /// and ensures assigned retailers are populated.
  static Future<SalesmanVoiceContext> getSalesmanContext({int? retailerId}) async {
    var retailers = <SalesmanAddress>[];
    var paymentMethods = const ['Credit', 'Cash on Delivery', 'Cash', 'Online'];

    try {
      final res = await _api.get(
        salesmanPath,
        query: {
          if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
        },
      );
      final rawData = res['data'];
      final map = rawData is Map ? Map<String, dynamic>.from(rawData) : res;

      final rawRetailers = map['retailers'] ?? map['addresses'] ?? map['outlets'];
      if (rawRetailers is List) {
        retailers = rawRetailers
            .whereType<Map>()
            .map((e) => SalesmanAddress.fromJson(Map<String, dynamic>.from(e)))
            .where((r) => r.retailerId > 0)
            .toList();
      }

      final rawMethods = map['payment_methods'];
      if (rawMethods is List) {
        final parsed = rawMethods
            .map((e) => '$e'.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        if (parsed.isNotEmpty) paymentMethods = parsed;
      }
    } on ApiException {
      // Endpoint may return only status/counts; fall back to assigned outlets below.
    }

    if (retailers.isEmpty) {
      try {
        retailers = await SalesmanService.getAllAddresses();
      } catch (_) {}
    }

    if (retailers.isEmpty) {
      try {
        final formData = await SalesmanService.getPlaceOrderFormData(
          retailerId: retailerId,
        );
        retailers = formData.retailers;
      } catch (_) {}
    }

    return SalesmanVoiceContext(
      retailers: retailers,
      paymentMethods: paymentMethods,
    );
  }

  /// Spoken audio (base64 data URI) -> transcript + matched draft.
  static Future<VoiceDraft> processAudio(
    String base64Audio, {
    String mime = 'audio/mp4',
    String route = retailerPath,
    int? retailerId,
  }) async {
    final res = await _api.post(
      route,
      body: {
        'action': 'process_audio',
        'audio_base64': 'data:$mime;base64,$base64Audio',
        if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      },
      receiveTimeout: const Duration(seconds: 120),
    );
    return _draftFrom(_data(res));
  }

  /// Typed Hinglish/English order -> matched draft.
  static Future<VoiceDraft> processText(
    String text, {
    String route = retailerPath,
    int? retailerId,
  }) async {
    final res = await _api.post(
      route,
      body: {
        'action': 'process_text',
        'transcript': text,
        if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      },
      receiveTimeout: const Duration(seconds: 90),
    );
    return _draftFrom(_data(res));
  }

  /// Recalculate after edits (qty, product, promo).
  static Future<VoiceDraft> preview(
    List<VoiceItem> items, {
    String promoCode = '',
    String transcript = '',
    String notes = '',
    String route = retailerPath,
    int? retailerId,
  }) async {
    final res = await _api.post(route, body: {
      'action': 'preview',
      'items': _itemsJson(items),
      if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      if (promoCode.isNotEmpty) 'promo_code': promoCode,
      'transcript': transcript,
      'order_notes': notes,
    });
    return _draftFrom(_data(res));
  }

  static Future<List<VoiceProduct>> searchProducts(
    String query, {
    String route = retailerPath,
    int? retailerId,
  }) async {
    final res = await _api.post(
      route,
      body: {
        'action': 'search_products',
        'query': query,
        if (retailerId != null && retailerId > 0) 'retailer_id': retailerId,
      },
    );
    final list = _data(res)['products'];
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => VoiceProduct.fromJson(Map<String, dynamic>.from(e)))
        .where((p) => p.id > 0)
        .toList();
  }

  static Map<int, int> _cartQtyMap(RetailerCart cart) {
    final map = <int, int>{};
    for (final item in cart.items) {
      if (item.isReturn || item.productId <= 0 || item.quantity <= 0) continue;
      map[item.productId] = (map[item.productId] ?? 0) + item.quantity;
    }
    return map;
  }

  /// Saves retailer lines to cart and ensures items exist in `retailer_cart`.
  static Future<RetailerVoiceConfirmResult> confirmRetailerOrder(
    List<VoiceItem> items, {
    String promoCode = '',
    Future<Map<String, dynamic>> Function(
      List<VoiceItem> items, {
      String promoCode,
    })?
        confirmPost,
    Future<RetailerCart> Function()? getCart,
    Future<AddToCartResult> Function(int productId, {int quantity})? addToCart,
  }) async {
    final fetchCart = getCart ?? RetailerService.getCart;
    final addCartItem = addToCart ??
        (int productId, {int quantity = 1}) =>
            RetailerService.addToCart(productId, quantity: quantity);

    final matched = items.where((e) => e.isMatched && e.quantity > 0).toList();
    final requestedByProduct = <int, int>{};
    for (final it in matched) {
      requestedByProduct[it.productId] =
          (requestedByProduct[it.productId] ?? 0) + it.quantity;
    }

    var beforeSnapshotOk = false;
    var beforeByProduct = const <int, int>{};
    if (requestedByProduct.isNotEmpty) {
      try {
        beforeByProduct = _cartQtyMap(await fetchCart());
        beforeSnapshotOk = true;
      } catch (_) {}
    }

    RetailerVoiceConfirmResult? parsed;
    ApiException? confirmErr;
    try {
      final res = confirmPost != null
          ? await confirmPost(items, promoCode: promoCode)
          : await _api.post(retailerPath, body: {
              'action': 'confirm',
              'items': _itemsJson(items),
              if (promoCode.isNotEmpty) 'promo_code': promoCode,
            });
      parsed = RetailerVoiceConfirmResult.fromResponse(res);
    } on ApiException catch (e) {
      final code = e.statusCode ?? 0;
      if (requestedByProduct.isEmpty || (code >= 400 && code < 500)) {
        rethrow;
      }
      confirmErr = e;
    }

    if (requestedByProduct.isNotEmpty) {
      try {
        var afterCart = await fetchCart();
        var afterByProduct = _cartQtyMap(afterCart);
        var added = 0;
        ApiException? addErr;

        for (final entry in requestedByProduct.entries) {
          final pid = entry.key;
          final reqQty = entry.value;
          final currentQty = afterByProduct[pid] ?? 0;
          final missing = beforeSnapshotOk
              ? ((beforeByProduct[pid] ?? 0) + reqQty) - currentQty
              : (currentQty == 0 ? reqQty : 0);
          if (missing > 0) {
            try {
              await addCartItem(pid, quantity: missing);
              added++;
            } on ApiException catch (e) {
              addErr = e;
            }
          }
        }

        if (added == 0 && confirmErr != null) {
          throw addErr ?? confirmErr;
        }
        if (added > 0) {
          afterCart = await fetchCart();
        }
        return RetailerVoiceConfirmResult(
          message: parsed?.message ?? 'Added to Cart',
          cartItemsCount: afterCart.itemsCount,
          cartTotal: afterCart.summary.netPayable,
          hasCartSummary: true,
        );
      } on ApiException {
        if (confirmErr != null) rethrow;
        if (parsed != null) return parsed;
        rethrow;
      }
    }

    if (parsed != null) return parsed;
    throw confirmErr ?? ApiException('Could not add items to cart.');
  }

  /// Saves retailer lines to cart. Returns server message.
  static Future<String> confirm(
    List<VoiceItem> items, {
    String promoCode = '',
  }) async {
    final res = await confirmRetailerOrder(items, promoCode: promoCode);
    return res.message;
  }

  /// Saves distributor voice lines to distributor cart (or handles direct
  /// order confirmation if returned by `POST v1/distributor/voice-order`).
  static Future<DistributorVoiceConfirmResult> confirmDistributorOrder(
    List<VoiceItem> items, {
    String promoCode = '',
    String orderNotes = '',
    String transcript = '',
    Future<Map<String, dynamic>> Function(
      List<VoiceItem> items, {
      String promoCode,
      String orderNotes,
      String transcript,
    })?
        confirmPost,
    Future<DistributorCart> Function()? refreshCart,
    Future<void> Function(int productId, int qty)? setCartQty,
  }) async {
    final cartSvc = DistributorCartService.instance;
    final fetchCart = refreshCart ??
        () async {
          await cartSvc.refresh();
          return cartSvc.cart;
        };
    final updateCartQty = setCartQty ??
        (int productId, int qty) => cartSvc.setQty(productId, qty);

    Map<int, int> distCartQtyMap(DistributorCart cart) {
      final map = <int, int>{};
      for (final item in cart.items) {
        if (item.productId <= 0 || item.quantity <= 0) continue;
        map[item.productId] = (map[item.productId] ?? 0) + item.quantity;
      }
      return map;
    }

    final matched = items.where((e) => e.isMatched && e.quantity > 0).toList();
    final requestedByProduct = <int, int>{};
    for (final it in matched) {
      requestedByProduct[it.productId] =
          (requestedByProduct[it.productId] ?? 0) + it.quantity;
    }

    var beforeSnapshotOk = false;
    var beforeByProduct = const <int, int>{};
    if (requestedByProduct.isNotEmpty) {
      try {
        beforeByProduct = distCartQtyMap(await fetchCart());
        beforeSnapshotOk = true;
      } catch (_) {}
    }

    DistributorVoiceConfirmResult? parsed;
    ApiException? confirmErr;
    try {
      final res = confirmPost != null
          ? await confirmPost(
              items,
              promoCode: promoCode,
              orderNotes: orderNotes,
              transcript: transcript,
            )
          : await _api.post(distributorPath, body: {
              'action': 'confirm',
              'items': _itemsJson(items),
              if (promoCode.isNotEmpty) 'promo_code': promoCode,
              if (orderNotes.trim().isNotEmpty) ...{
                'order_notes': orderNotes.trim(),
                'notes': orderNotes.trim(),
              },
              if (transcript.trim().isNotEmpty)
                'transcript': transcript.trim(),
            });
      parsed = DistributorVoiceConfirmResult.fromResponse(res);
    } on ApiException catch (e) {
      final code = e.statusCode ?? 0;
      if (requestedByProduct.isEmpty || (code >= 400 && code < 500)) {
        rethrow;
      }
      confirmErr = e;
    }

    if (parsed != null && parsed.isOrderPlaced) {
      try {
        await fetchCart();
      } catch (_) {}
      return parsed;
    }

    if (requestedByProduct.isNotEmpty) {
      try {
        var afterCart = await fetchCart();
        final afterByProduct = distCartQtyMap(afterCart);
        var added = 0;
        ApiException? addErr;

        for (final entry in requestedByProduct.entries) {
          final pid = entry.key;
          final reqQty = entry.value;
          final currentQty = afterByProduct[pid] ?? 0;
          final missing = beforeSnapshotOk
              ? ((beforeByProduct[pid] ?? 0) + reqQty) - currentQty
              : (currentQty == 0 ? reqQty : 0);
          if (missing > 0) {
            try {
              await updateCartQty(pid, currentQty + missing);
              added++;
            } on ApiException catch (e) {
              addErr = e;
            }
          }
        }

        if (added == 0 && confirmErr != null) {
          throw addErr ?? confirmErr;
        }
        if (added > 0) {
          afterCart = await fetchCart();
        }
        return DistributorVoiceConfirmResult(
          isOrderPlaced: false,
          message: parsed?.message ?? 'Added to Cart',
          cartItemsCount: afterCart.items.length,
          cartTotal: afterCart.subtotal,
          hasCartSummary: true,
        );
      } on ApiException {
        if (confirmErr != null) rethrow;
        if (parsed != null) return parsed;
        rethrow;
      }
    }

    if (parsed != null) return parsed;
    throw confirmErr ?? ApiException('Could not add items to cart.');
  }

  /// Confirms a salesman voice order via `POST v1/salesman/voice_order`.
  static Future<SalesmanVoiceConfirmResult> confirmSalesmanOrder({
    required int retailerId,
    required List<VoiceItem> items,
    String paymentMethod = 'Credit',
    String orderNotes = '',
    String transcript = '',
    String promoCode = '',
    SalesmanAddress? retailer,
  }) async {
    final res = await _api.post(salesmanPath, body: {
      'action': 'confirm',
      'retailer_id': retailerId,
      'items': _itemsJson(items),
      if (paymentMethod.trim().isNotEmpty)
        'payment_method': paymentMethod.trim(),
      if (orderNotes.trim().isNotEmpty) ...{
        'order_notes': orderNotes.trim(),
        'notes': orderNotes.trim(),
      },
      if (transcript.trim().isNotEmpty) 'transcript': transcript.trim(),
      if (promoCode.trim().isNotEmpty) 'promo_code': promoCode.trim(),
      if (retailer != null) ...{
        if (retailer.fullAddress.isNotEmpty)
          'bill_address': retailer.fullAddress,
        if (retailer.city.isNotEmpty) 'bill_city': retailer.city,
        if (retailer.state.isNotEmpty) 'bill_state': retailer.state,
        if (retailer.pincode.isNotEmpty) 'bill_pincode': retailer.pincode,
        if (retailer.contactNumber.isNotEmpty)
          'bill_contactnumber': retailer.contactNumber,
        if (retailer.shopName.isNotEmpty || retailer.ownerName.isNotEmpty)
          'shipping_name': retailer.shopName.isNotEmpty
              ? retailer.shopName
              : retailer.ownerName,
        if (retailer.fullAddress.isNotEmpty)
          'shipping_address': retailer.fullAddress,
        if (retailer.city.isNotEmpty) 'shipping_city': retailer.city,
        if (retailer.state.isNotEmpty) 'shipping_state': retailer.state,
        if (retailer.pincode.isNotEmpty) 'shipping_pincode': retailer.pincode,
        if (retailer.contactNumber.isNotEmpty)
          'shipping_contact': retailer.contactNumber,
      },
    });
    return SalesmanVoiceConfirmResult.fromResponse(res);
  }
}