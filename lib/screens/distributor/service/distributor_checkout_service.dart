import '../../../core/api_client.dart';
import '../core/distributor_checkout_models.dart';

/// Distributor checkout + Razorpay payment APIs.
///
/// Flow: [getPreview] -> [placeOrder] (order saved, payment Pending)
/// -> [createPayment] (Razorpay order) -> Razorpay sheet in the app
/// -> [verifyPayment] (server checks signature, approves order, clears cart).
/// On cancel / failure call [reportFailure]; the same order can be paid again
/// with [createPayment].
class DistributorCheckoutService {
  DistributorCheckoutService._();

  static final ApiClient _api = ApiClient.instance;

  static Map<String, dynamic> _data(Map<String, dynamic> res) {
    final data = res['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    throw ApiException('Unexpected server response.');
  }

  /// GET v1/distributor/checkout  (profile + current cart)
  static Future<DistributorCheckoutPreview> getPreview() async {
    final res = await _api.get('v1/distributor/checkout');
    return DistributorCheckoutPreview.fromJson(_data(res));
  }

  /// POST v1/distributor/checkout  (order is built from the server cart)
  static Future<PlacedOrder> placeOrder(CheckoutAddressInput input) async {
    final res = await _api.post('v1/distributor/checkout', body: input.toJson());
    final order = PlacedOrder.fromJson(_data(res));
    if (order.orderId <= 0) throw ApiException('Order could not be created.');
    return order;
  }

  /// POST v1/distributor/payments/create
  static Future<RazorpayOrder> createPayment(int orderId) async {
    final res = await _api
        .post('v1/distributor/payments/create', body: {'order_id': orderId});
    final data = _data(res);
    final rz = data['razorpay'];
    if (rz is! Map) throw ApiException('Payment could not be started.');
    final order = RazorpayOrder.fromJson(Map<String, dynamic>.from(rz));
    if (order.orderId.isEmpty || order.amountPaise <= 0) {
      throw ApiException('Payment could not be started.');
    }
    return order;
  }

  /// POST v1/distributor/payments/verify
  static Future<PaymentVerifyResult> verifyPayment({
    required int orderId,
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
    double amount = 0,
  }) async {
    final res = await _api.post('v1/distributor/payments/verify', body: {
      'order_id': orderId,
      'razorpay_order_id': razorpayOrderId,
      'razorpay_payment_id': razorpayPaymentId,
      'razorpay_signature': razorpaySignature,
    });
    return PaymentVerifyResult.fromJson(_data(res), amount: amount);
  }

  /// POST v1/distributor/payments/failure  (best effort, cart is kept)
  static Future<void> reportFailure({
    required int orderId,
    required String razorpayOrderId,
    String reason = 'Payment was cancelled or failed by the user.',
  }) async {
    await _api.post('v1/distributor/payments/failure', body: {
      'order_id': orderId,
      'razorpay_order_id': razorpayOrderId,
      'reason': reason,
    });
  }
}
