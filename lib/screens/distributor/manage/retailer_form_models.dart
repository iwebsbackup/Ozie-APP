import 'dart:convert';

int _fi(dynamic v) {
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? ''}') ?? 0;
}

double _fd(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse('${v ?? ''}') ?? 0;
}

String _fs(dynamic v) => (v ?? '').toString().trim();

/// "["A","B"]" -> [A, B]. Server sometimes sends broken nesting like
/// ["["Gin","Beer"]"], so fall back to a quoted-word regex.
List<String> _fList(dynamic v) {
  if (v is List) return v.map(_fs).where((e) => e.isNotEmpty).toList();
  final s = _fs(v);
  if (s.isEmpty) return const [];
  try {
    final d = jsonDecode(s);
    if (d is List) {
      return d
          .expand((e) => e is List ? e : [e])
          .map(_fs)
          .where((e) => e.isNotEmpty)
          .toList();
    }
  } catch (_) {}
  final quoted = RegExp(r'"([^"\[\]]+)"')
      .allMatches(s)
      .map((m) => m.group(1)!.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  if (quoted.isNotEmpty) return quoted;
  return s
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
}

/// One row of GET v1/distributor/retailer-form-history -> data.forms[].
class RetailerForm {
  final int id;
  final String shopName;
  final String vendorName; // license_vendor_name
  final String licenseNumber;
  final String contact;
  final String altContact;
  final String email;
  final String address;
  final String city;
  final String state;
  final String pincode;
  final String outletType;
  final String gps;
  final List<String> brands;
  final List<String> categories;
  final int avgMonthlyCases;
  final String ourBrandAvailability;
  final String outOfStock;
  final int stockHolding;
  final int purchasing;
  final int paymentBehavior;
  final int visibility;
  final int support;
  final int totalScore;
  final String averageScore;
  final String tlStatus;
  final String tlCategory;
  final double tlCreditLimit;
  final int tlCreditDays;
  final String tlComments;
  final String tlReviewedAt;
  final String distStatus;
  final String distCategory;
  final double distCreditLimit;
  final int distCreditDays;
  final String distComments;
  final String distApprovedAt;
  final String finalStatus;
  final String createdAt;
  final String salesmanName;
  final String licensePhotoUrl;
  final List<String> shopPhotoUrls;
  final Map<String, dynamic> raw;

  const RetailerForm({
    required this.id,
    this.shopName = '',
    this.vendorName = '',
    this.licenseNumber = '',
    this.contact = '',
    this.altContact = '',
    this.email = '',
    this.address = '',
    this.city = '',
    this.state = '',
    this.pincode = '',
    this.outletType = '',
    this.gps = '',
    this.brands = const [],
    this.categories = const [],
    this.avgMonthlyCases = 0,
    this.ourBrandAvailability = '',
    this.outOfStock = '',
    this.stockHolding = 0,
    this.purchasing = 0,
    this.paymentBehavior = 0,
    this.visibility = 0,
    this.support = 0,
    this.totalScore = 0,
    this.averageScore = '',
    this.tlStatus = '',
    this.tlCategory = '',
    this.tlCreditLimit = 0,
    this.tlCreditDays = 0,
    this.tlComments = '',
    this.tlReviewedAt = '',
    this.distStatus = '',
    this.distCategory = '',
    this.distCreditLimit = 0,
    this.distCreditDays = 0,
    this.distComments = '',
    this.distApprovedAt = '',
    this.finalStatus = '',
    this.createdAt = '',
    this.salesmanName = '',
    this.licensePhotoUrl = '',
    this.shopPhotoUrls = const [],
    this.raw = const {},
  });

  factory RetailerForm.fromJson(Map<String, dynamic> j) {
    final addr = _fs(j['full_address']).isNotEmpty
        ? _fs(j['full_address'])
        : _fs(j['exact_location']);
    final vendor = _fs(j['license_vendor_name']).isNotEmpty
        ? _fs(j['license_vendor_name'])
        : (_fs(j['license_retailer_name']).isNotEmpty
            ? _fs(j['license_retailer_name'])
            : _fs(j['vendor_name']));
    final contact = _fs(j['contact_number']).isNotEmpty
        ? _fs(j['contact_number'])
        : _fs(j['mobile']);
    final tlStatus = _fs(j['tl_review_status']).isNotEmpty
        ? _fs(j['tl_review_status'])
        : _fs(j['review_status']);
    final finalStatus = _fs(j['final_status']).isNotEmpty
        ? _fs(j['final_status'])
        : _fs(j['status']);
    final created = _fs(j['created_at']).isNotEmpty
        ? _fs(j['created_at'])
        : (_fs(j['submitted_at']).isNotEmpty
            ? _fs(j['submitted_at'])
            : _fs(j['date_created']));
    return RetailerForm(
      id: _fi(j['id']),
      shopName: _fs(j['shop_name']),
      vendorName: vendor,
      licenseNumber: _fs(j['license_number']),
      contact: contact,
      altContact: _fs(j['alternate_contact_number']),
      email: _fs(j['email']),
      address: addr,
      city: _fs(j['city']),
      state: _fs(j['state']),
      pincode: _fs(j['pincode']),
      outletType: _fs(j['outlet_type']),
      gps: _fs(j['gps_coordinates']),
      brands: _fList(j['most_selling_brands']),
      categories: _fList(j['category_preference']),
      avgMonthlyCases: _fi(j['avg_monthly_purchase_cases']),
      ourBrandAvailability: _fs(j['our_brand_availability']),
      outOfStock: _fs(j['out_of_stock_frequency']),
      stockHolding: _fi(j['stock_holding_capacity']),
      purchasing: _fi(j['purchasing_capacity']),
      paymentBehavior: _fi(j['payment_behavior']),
      visibility: _fi(j['our_brand_visibility']),
      support: _fi(j['support_towards_brand']),
      totalScore: _fi(j['total_score']),
      averageScore: _fs(j['average_score']),
      tlStatus: tlStatus,
      tlCategory: _fs(j['tl_category']),
      tlCreditLimit: _fd(j['tl_suggested_credit_limit']),
      tlCreditDays: _fi(j['tl_suggested_credit_duration']),
      tlComments: _fs(j['tl_comments']),
      tlReviewedAt: _fs(j['tl_reviewed_at']),
      distStatus: _fs(j['distributor_status']),
      distCategory: _fs(j['distributor_final_category']),
      distCreditLimit: _fd(j['distributor_credit_limit']),
      distCreditDays: _fi(j['distributor_credit_duration']),
      distComments: _fs(j['distributor_comments']),
      distApprovedAt: _fs(j['distributor_approved_at']),
      finalStatus: finalStatus,
      createdAt: created,
      salesmanName: _fs(j['salesman_name']),
      licensePhotoUrl: _fs(j['license_photo_url']),
      shopPhotoUrls: j['shop_photo_urls'] is List
          ? (j['shop_photo_urls'] as List)
              .map(_fs)
              .where((e) => e.isNotEmpty)
              .toList()
          : const [],
      raw: Map<String, dynamic>.from(j),
    );
  }

  String get title {
    if (shopName.isNotEmpty) return shopName;
    if (vendorName.isNotEmpty) return vendorName;
    return id > 0 ? 'Form #$id' : 'Retailer Form';
  }
  String get place => [city, state].where((e) => e.isNotEmpty).join(', ');
}

/// GET v1/distributor/retailer-form-history -> data.
class RetailerFormPage {
  final int total;
  final int page;
  final int totalPages;
  final int? reviewedCount;
  final int? pendingCount;
  final List<RetailerForm> forms;

  const RetailerFormPage({
    this.total = 0,
    this.page = 1,
    this.totalPages = 1,
    this.reviewedCount,
    this.pendingCount,
    this.forms = const [],
  });

  factory RetailerFormPage.fromJson(Map<String, dynamic> j) {
    final pg = j['pagination'] is Map
        ? Map<String, dynamic>.from(j['pagination'] as Map)
        : const <String, dynamic>{};
    final rawList = j['forms'] ??
        j['retailer_forms'] ??
        j['vendors'] ??
        j['vendor_reviews'] ??
        j['reviews'] ??
        j['items'] ??
        j['records'] ??
        j['history'] ??
        j['list'] ??
        j['rows'] ??
        (j['data'] is List ? j['data'] : null);
    final raw = rawList is List ? rawList : const [];
    final page = _fi(pg['page'] ?? pg['current_page']);
    final pages = _fi(pg['total_pages']);
    final summary = <String, dynamic>{
      if (j['counts'] is Map) ...Map<String, dynamic>.from(j['counts'] as Map),
      if (j['summary'] is Map) ...Map<String, dynamic>.from(j['summary'] as Map),
    };
    int? optInt(List<String> keys) {
      for (final k in keys) {
        if (summary.containsKey(k) && summary[k] != null) return _fi(summary[k]);
        if (j.containsKey(k) && j[k] != null) return _fi(j[k]);
      }
      return null;
    }

    final forms = raw
        .whereType<Map>()
        .map((e) => RetailerForm.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final parsedTotal = _fi(
      pg['total'] ??
          pg['total_items'] ??
          pg['total_records'] ??
          summary['total'] ??
          summary['total_forms'] ??
          summary['total_records'],
    );
    return RetailerFormPage(
      total: parsedTotal == 0 && forms.isNotEmpty ? forms.length : parsedTotal,
      page: page < 1 ? 1 : page,
      totalPages: pages < 1 ? 1 : pages,
      reviewedCount: optInt(['reviewed', 'reviewed_count', 'approved_count']),
      pendingCount: optInt(['pending', 'pending_count']),
      forms: forms,
    );
  }
}
