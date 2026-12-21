/// Models for GET v1/distributor/products (manufacturer catalog).
library;

double _d(dynamic v) => v == null ? 0 : (double.tryParse('$v') ?? 0);
int _i(dynamic v) => v == null ? 0 : (int.tryParse('$v') ?? 0);
String _s(dynamic v) => v == null ? '' : v.toString().trim();

class CatalogProduct {
  final int id;
  final int categoryId;
  final String name;
  final String brand;
  final String photoUrl;
  final int unitsPerCase;
  final String packingType;
  final String unitSize;
  final double billingCase;
  final double mrpCase;
  final String details;
  final int stock;
  final String availability;
  final bool isOrderable;
  final int cartQuantity;

  const CatalogProduct({
    required this.id,
    required this.name,
    this.categoryId = 0,
    this.brand = '',
    this.photoUrl = '',
    this.unitsPerCase = 0,
    this.packingType = '',
    this.unitSize = '',
    this.billingCase = 0,
    this.mrpCase = 0,
    this.details = '',
    this.stock = 0,
    this.availability = '',
    this.isOrderable = false,
    this.cartQuantity = 0,
  });

  factory CatalogProduct.fromJson(Map<String, dynamic> j) => CatalogProduct(
        id: _i(j['id']),
        categoryId: _i(j['category_id']),
        name: _s(j['name']),
        brand: _s(j['brand']),
        photoUrl: _s(j['photo_url']),
        unitsPerCase: _i(j['units_per_case'] ?? j['units']),
        packingType: _s(j['packing_type']),
        unitSize: _s(j['unit_size']),
        billingCase:
            _d(j['billing_case']) > 0 ? _d(j['billing_case']) : _d(j['price']),
        mrpCase: _d(j['mrp_case']),
        details: _s(j['details']),
        stock: _i(j['stock']),
        availability: _s(j['availability_status']),
        // catalog API sends is_orderable; manage-products API does not.
        isOrderable: j.containsKey('is_orderable')
            ? (j['is_orderable'] == true || '${j['is_orderable']}' == '1')
            : (_s(j['availability_status']).toLowerCase() == 'available' &&
                _i(j['stock']) > 0),
        cartQuantity: _i(j['cart_quantity']),
      );

  /// "500ml · Bottle" style pack line (empty when nothing known).
  String get packLine => [
        if (unitSize.isNotEmpty) unitSize,
        if (packingType.isNotEmpty) packingType,
      ].join(' · ');

  bool get hasDiscount => mrpCase > billingCase && billingCase > 0;

  int get discountPct {
    if (!hasDiscount) return 0;
    return (((mrpCase - billingCase) / mrpCase) * 100).round().clamp(0, 99);
  }

  bool get isLowStock => isOrderable && stock > 0 && stock <= 5;
}

class CatalogOption {
  final int id;
  final String name;
  const CatalogOption(this.id, this.name);
}

class CatalogPage {
  final List<CatalogProduct> products;
  final List<CatalogOption> categories;
  final List<String> brands;
  final int page;
  final int totalPages;
  final int total;

  const CatalogPage({
    this.products = const [],
    this.categories = const [],
    this.brands = const [],
    this.page = 1,
    this.totalPages = 1,
    this.total = 0,
  });

  factory CatalogPage.fromJson(Map<String, dynamic> j) {
    Map<String, dynamic> m(dynamic v) =>
        v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
    final pg = m(j['pagination']);
    return CatalogPage(
      products: [
        if (j['products'] is List)
          for (final e in j['products'] as List)
            if (e is Map) CatalogProduct.fromJson(Map<String, dynamic>.from(e)),
      ],
      categories: [
        if (j['categories'] is List)
          for (final e in j['categories'] as List)
            if (e is Map) CatalogOption(_i(e['id']), _s(e['name'])),
      ],
      brands: [
        if (j['brands'] is List)
          for (final e in j['brands'] as List)
            if (_s(e).isNotEmpty) _s(e),
      ],
      page: _i(pg['page']) == 0 ? 1 : _i(pg['page']),
      totalPages: _i(pg['total_pages']) == 0 ? 1 : _i(pg['total_pages']),
      total: _i(pg['total']),
    );
  }
}