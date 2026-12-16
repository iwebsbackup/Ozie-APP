import 'distributor_cart_models.dart';

/// Models for v1/distributor/checkout (place_order) and
/// v1/distributor/payments/*.

double _d(dynamic v) => v == null ? 0 : (double.tryParse('$v') ?? 0);
int _i(dynamic v) => v == null ? 0 : (int.tryParse('$v') ?? 0);
String _s(dynamic v) => v == null ? '' : v.toString().trim();

/// Distributor details used to pre-fill the address form.
class CheckoutProfile {
  final String name;
  final String email;
  final String mobile;
  final String address;
  final String city;
  final String state;
  final String pincode;

  const CheckoutProfile({
    this.name = '',
    this.email = '',
    this.mobile = '',
    this.address = '',
    this.city = '',
    this.state = '',
    this.pincode = '',
  });

  factory CheckoutProfile.fromJson(Map<String, dynamic> j) => CheckoutProfile(
        name: _s(j['name']),
        email: _s(j['email']),
        mobile: _s(j['mobile']),
        address: _s(j['address']),
        city: _s(j['city']),
        state: _s(j['state']),
        pincode: _s(j['pincode']),
      );
}

/// GET v1/distributor/checkout
class DistributorCheckoutPreview {
  final CheckoutProfile profile;
  final DistributorCart cart;

  const DistributorCheckoutPreview({
    this.profile = const CheckoutProfile(),
    this.cart = const DistributorCart(),
  });

  factory DistributorCheckoutPreview.fromJson(Map<String, dynamic> j) =>
      DistributorCheckoutPreview(
        profile: j['distributor'] is Map
            ? CheckoutProfile.fromJson(
                Map<String, dynamic>.from(j['distributor'] as Map))
            : const CheckoutProfile(),
        cart: j['cart'] is Map
            ? DistributorCart.fromJson(
                Map<String, dynamic>.from(j['cart'] as Map))
            : const DistributorCart(),
      );
}

/// Billing + delivery details sent with POST v1/distributor/checkout.
class CheckoutAddressInput {
  final String billAddress;
  final String billCity;
  final String billState;
  final String billPincode;
  final String billContact;
  final String shippingName;
  final String shippingAddress;
  final String shippingCity;
  final String shippingState;
  final String shippingPincode;
  final String shippingContact;
  final String notes;

  const CheckoutAddressInput({
    required this.billAddress,
    required this.billCity,
    required this.billState,
    required this.billPincode,
    required this.billContact,
    required this.shippingName,
    required this.shippingAddress,
    required this.shippingCity,
    required this.shippingState,
    required this.shippingPincode,
    required this.shippingContact,
    this.notes = '',
  });

  Map<String, dynamic> toJson() => {
        'payment_method': 'online',
        'bill_address': billAddress,
        'bill_city': billCity,
        'bill_state': billState,
        'bill_pincode': billPincode,
        'bill_contactnumber': billContact,
        'shipping_name': shippingName,
        'shipping_address': shippingAddress,
        'shipping_city': shippingCity,
        'shipping_state': shippingState,
        'shipping_pincode': shippingPincode,
        'shipping_contact': shippingContact,
        if (notes.isNotEmpty) 'order_notes': notes,
      };
}

/// POST v1/distributor/checkout -> order created, payment still Pending.
class PlacedOrder {
  final int orderId;
  final String orderNumber;
  final int totalItems;
  final double totalAmount;
  final String paymentStatus;
  final String orderStatus;

  const PlacedOrder({
    required this.orderId,
    required this.orderNumber,
    this.totalItems = 0,
    this.totalAmount = 0,
    this.paymentStatus = 'Pending',
    this.orderStatus = 'Pending',
  });

  factory PlacedOrder.fromJson(Map<String, dynamic> j) => PlacedOrder(
        orderId: _i(j['order_id']),
        orderNumber: _s(j['order_number']),
        totalItems: _i(j['total_items']),
        totalAmount: _d(j['total_amount']),
        paymentStatus: _s(j['payment_status']),
        orderStatus: _s(j['order_status']),
      );
}

/// `razorpay` block of POST v1/distributor/payments/create.
class RazorpayOrder {
  final String keyId;
  final String orderId; // Razorpay order id (order_xxx)
  final int amountPaise;
  final String currency;
  final String description;
  final String prefillName;
  final String prefillEmail;
  final String prefillContact;

  const RazorpayOrder({
    required this.keyId,
    required this.orderId,
    required this.amountPaise,
    this.currency = 'INR',
    this.description = '',
    this.prefillName = '',
    this.prefillEmail = '',
    this.prefillContact = '',
  });

  double get amountRupees => amountPaise / 100.0;

  factory RazorpayOrder.fromJson(Map<String, dynamic> j) {
    final p = j['prefill'] is Map
        ? Map<String, dynamic>.from(j['prefill'] as Map)
        : <String, dynamic>{};
    return RazorpayOrder(
      keyId: _s(j['key_id']),
      orderId: _s(j['order_id']),
      amountPaise: _i(j['amount']),
      currency: _s(j['currency']).isEmpty ? 'INR' : _s(j['currency']),
      description: _s(j['description']),
      prefillName: _s(p['name']),
      prefillEmail: _s(p['email']),
      prefillContact: _s(p['contact']),
    );
  }
}

/// POST v1/distributor/payments/verify
class PaymentVerifyResult {
  final int orderId;
  final String orderNumber;
  final String invoiceNumber;
  final String paymentStatus;
  final String orderStatus;
  final double amount;

  const PaymentVerifyResult({
    required this.orderId,
    required this.orderNumber,
    this.invoiceNumber = '',
    this.paymentStatus = 'Paid',
    this.orderStatus = 'Approved',
    this.amount = 0,
  });

  factory PaymentVerifyResult.fromJson(Map<String, dynamic> j,
          {double amount = 0}) =>
      PaymentVerifyResult(
        orderId: _i(j['order_id']),
        orderNumber: _s(j['order_number']),
        invoiceNumber: _s(j['invoice_number']),
        paymentStatus: _s(j['payment_status']),
        orderStatus: _s(j['order_status']),
        amount: amount,
      );

  bool get isPaid => paymentStatus.toLowerCase() == 'paid';
}

