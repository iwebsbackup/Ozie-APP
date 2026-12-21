/// Models for v1/distributor/cart.
library;

double _d(dynamic v) => v == null ? 0 : (double.tryParse('$v') ?? 0);
int _i(dynamic v) => v == null ? 0 : (int.tryParse('$v') ?? 0);
String _s(dynamic v) => v == null ? '' : v.toString().trim();

class DistributorCartItem {
  final int cartItemId;
  final int productId;
  final String name;
  final String brand;
  final String photoUrl;
  final int unitsPerCase;
  final String unitSize;
  final String packingType;
  final int quantity;
  final int availableStock;
  final double billingCase;
  final double mrpCase;
  final double lineTotal;
  final bool stockValid;

  const DistributorCartItem({
    required this.cartItemId,
    required this.productId,
    required this.name,
    this.brand = '',
    this.photoUrl = '',
    this.unitsPerCase = 1,
    this.unitSize = '',
    this.packingType = '',
    this.quantity = 0,
    this.availableStock = 0,
    this.billingCase = 0,
    this.mrpCase = 0,
    this.lineTotal = 0,
    this.stockValid = true,
  });

  factory DistributorCartItem.fromJson(Map<String, dynamic> j) =>
      DistributorCartItem(
        cartItemId: _i(j['cart_item_id']),
        productId: _i(j['product_id']),
        name: _s(j['product_name']),
        brand: _s(j['brand']),
        photoUrl: _s(j['photo_url']),
        unitsPerCase: _i(j['units_per_case']),
        unitSize: _s(j['unit_size']),
        packingType: _s(j['packing_type']),
        quantity: _i(j['quantity']),
        availableStock: _i(j['available_stock']),
        billingCase: _d(j['billing_case']),
        mrpCase: _d(j['mrp_case']),
        lineTotal: _d(j['line_total']),
        stockValid: j['stock_valid'] == true || '${j['stock_valid']}' == '1',
      );

  String get packLine => [
        if (unitSize.isNotEmpty) unitSize,
        if (packingType.isNotEmpty) packingType,
      ].join(' · ');

  bool get hasDiscount => mrpCase > billingCase && billingCase > 0;
}

class DistributorCart {
  final List<DistributorCartItem> items;
  final int totalCases;
  final double subtotal;
  final double totalMrp;
  final double estimatedMargin;
  final bool hasStockIssue;

  const DistributorCart({
    this.items = const [],
    this.totalCases = 0,
    this.subtotal = 0,
    this.totalMrp = 0,
    this.estimatedMargin = 0,
    this.hasStockIssue = false,
  });

  factory DistributorCart.fromJson(Map<String, dynamic> j) => DistributorCart(
        items: [
          if (j['items'] is List)
            for (final e in j['items'] as List)
              if (e is Map)
                DistributorCartItem.fromJson(Map<String, dynamic>.from(e)),
        ],
        totalCases: _i(j['total_cases']),
        subtotal: _d(j['subtotal']),
        totalMrp: _d(j['total_mrp']),
        estimatedMargin: _d(j['estimated_margin']),
        hasStockIssue:
            j['has_stock_issue'] == true || '${j['has_stock_issue']}' == '1',
      );
}

/// 1234567 -> ₹12,34,567 (Indian grouping).
String formatRupees(double v) {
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
