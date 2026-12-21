import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../core/api_client.dart';
import '../../core/razorpay_service.dart';
import '../../widgets/app_widgets.dart';
import 'core/distributor_cart_models.dart';
import 'core/distributor_checkout_models.dart';
import 'distributor_checkout_success_screen.dart';
import 'distributor_widgets.dart';
import 'service/distributor_cart_service.dart';
import 'service/distributor_catalog_service.dart';
import 'service/distributor_checkout_service.dart';

/// Distributor checkout.
///
/// 1. GET v1/distributor/checkout          -> profile + cart (pre-fills form)
/// 2. POST v1/distributor/checkout         -> order saved, payment Pending
/// 3. POST v1/distributor/payments/create  -> Razorpay order
/// 4. Razorpay sheet in app
/// 5. POST v1/distributor/payments/verify  -> order Approved, cart cleared
///
/// Once the order exists the form is locked, and "Retry" reuses the same
/// order (no duplicate orders). If the money was taken but verification
/// failed, "Retry" only re-verifies and never charges again.
/// Pops with `true` once the order is paid.
class DistributorCheckoutScreen extends StatefulWidget {
  const DistributorCheckoutScreen({super.key});

  @override
  State<DistributorCheckoutScreen> createState() =>
      _DistributorCheckoutScreenState();
}

class _DistributorCheckoutScreenState extends State<DistributorCheckoutScreen> {
  static const Color _tint = Color(0xFFE8F1FC);

  final _formKey = GlobalKey<FormState>();

  final _billAddress = TextEditingController();
  final _billCity = TextEditingController();
  final _billState = TextEditingController();
  final _billPincode = TextEditingController();
  final _billContact = TextEditingController();

  final _shipName = TextEditingController();
  final _shipAddress = TextEditingController();
  final _shipCity = TextEditingController();
  final _shipState = TextEditingController();
  final _shipPincode = TextEditingController();
  final _shipContact = TextEditingController();

  final _notes = TextEditingController();

  DistributorCheckoutPreview? _data;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  bool _sameAsBilling = true;

  // Retry state (see class doc).
  PlacedOrder? _order;
  RazorpayOrder? _gateway;
  RazorpayOutcome? _paid;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _billAddress,
      _billCity,
      _billState,
      _billPincode,
      _billContact,
      _shipName,
      _shipAddress,
      _shipCity,
      _shipState,
      _shipPincode,
      _shipContact,
      _notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _locked => _busy || _order != null;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await DistributorCheckoutService.getPreview();
      if (!mounted) return;
      void fill(TextEditingController c, String v) {
        if (c.text.trim().isEmpty) c.text = v;
      }

      fill(_billAddress, d.profile.address);
      fill(_billCity, d.profile.city);
      fill(_billState, d.profile.state);
      fill(_billPincode, d.profile.pincode);
      fill(_billContact, d.profile.mobile);
      fill(_shipName, d.profile.name);
      setState(() {
        _data = d;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load checkout.';
        _loading = false;
      });
    }
  }

  String _t(TextEditingController c) => c.text.trim();

  CheckoutAddressInput _input() {
    final same = _sameAsBilling;
    return CheckoutAddressInput(
      billAddress: _t(_billAddress),
      billCity: _t(_billCity),
      billState: _t(_billState),
      billPincode: _t(_billPincode),
      billContact: _t(_billContact),
      shippingName: _t(_shipName),
      shippingAddress: same ? _t(_billAddress) : _t(_shipAddress),
      shippingCity: same ? _t(_billCity) : _t(_shipCity),
      shippingState: same ? _t(_billState) : _t(_shipState),
      shippingPincode: same ? _t(_billPincode) : _t(_shipPincode),
      shippingContact: same ? _t(_billContact) : _t(_shipContact),
      notes: _t(_notes),
    );
  }

  bool get _canPay {
    final d = _data;
    if (_busy || d == null) return false;
    if (d.cart.items.isEmpty) return false;
    // Stock is re-checked on the server; only block before the order exists.
    if (_order == null && d.cart.hasStockIssue) return false;
    return true;
  }

  String get _payLabel {
    if (_paid != null) return 'Retry confirming payment';
    if (_order != null) return 'Retry payment';
    final total = _data?.cart.subtotal ?? 0;
    return 'Place order & pay ${formatRupees(total)}';
  }

  Future<void> _pay() async {
    if (!_canPay) return;
    if (_order == null && !(_formKey.currentState?.validate() ?? false)) {
      showStatus(context, 'Please complete the highlighted details.',
          error: true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      // Money already taken, only the server confirmation is missing.
      if (_paid != null && _order != null && _gateway != null) {
        await _verify();
        return;
      }

      // 1. Order (created once, reused on retries).
      _order ??= await DistributorCheckoutService.placeOrder(_input());
      final order = _order!;

      // 2. Razorpay order.
      final gw = await DistributorCheckoutService.createPayment(order.orderId);
      _gateway = gw;

      // 3. Razorpay sheet.
      final out = await RazorpayService.pay(
        amount: gw.amountRupees,
        description: gw.description.isNotEmpty
            ? gw.description
            : 'Purchase order ${order.orderNumber}',
        contact: gw.prefillContact.isNotEmpty
            ? gw.prefillContact
            : _t(_billContact),
        email: gw.prefillEmail,
        razorpayOrderId: gw.orderId,
        keyId: gw.keyId,
      );
      if (!mounted) return;

      if (!out.success) {
        try {
          await DistributorCheckoutService.reportFailure(
            orderId: order.orderId,
            razorpayOrderId: gw.orderId,
            reason: out.cancelled
                ? 'Payment cancelled by the user.'
                : (out.error ?? 'Payment failed.'),
          );
        } catch (_) {
          // best effort only
        }
        if (!mounted) return;
        setState(() => _busy = false);
        showStatus(
          context,
          out.cancelled
              ? 'Payment cancelled. Your order is saved, tap Retry payment.'
              : (out.error ?? 'Payment failed.'),
          error: true,
        );
        return;
      }

      _paid = out;
      await _verify();
    } on ApiException catch (e) {
      _fail(e.message);
    } catch (_) {
      _fail('Something went wrong. Please try again.');
    }
  }

  Future<void> _verify() async {
    final order = _order!;
    final gw = _gateway!;
    final paid = _paid!;
    final sig = paid.signature ?? '';
    final payId = paid.paymentId ?? '';
    final rzpOrderId =
        (paid.orderId != null && paid.orderId!.isNotEmpty) ? paid.orderId! : gw.orderId;
    if (sig.isEmpty || payId.isEmpty) {
      _fail('Payment done (ID: $payId) but confirmation data is missing. '
          'Contact support with this payment ID.');
      return;
    }
    try {
      final res = await DistributorCheckoutService.verifyPayment(
        orderId: order.orderId,
        razorpayOrderId: rzpOrderId,
        razorpayPaymentId: payId,
        razorpaySignature: sig,
        amount: gw.amountRupees,
      );
      // Cart is cleared on the server; refresh badge and invalidate catalog cache.
      DistributorCatalogService.invalidateCache();
      try {
        await DistributorCartService.instance.refresh();
      } catch (_) {}
      if (!mounted) return;
      setState(() => _busy = false);
      Navigator.of(context).pushReplacement<void, bool>(
        MaterialPageRoute<void>(
          builder: (_) => DistributorCheckoutSuccessScreen(result: res),
        ),
        result: true,
      );
    } on ApiException catch (e) {
      _fail('Payment received (ID: $payId) but confirmation failed: '
          '${e.message} Tap Retry, do not pay again.');
    }
  }

  void _fail(String msg) {
    if (!mounted) return;
    setState(() => _busy = false);
    showStatus(context, msg,
        error: true, duration: const Duration(seconds: 6));
  }

  // ───────────────────────────── build ─────────────────────────────

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          title: const Text('Checkout',
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text)),
          titleSpacing: 0,
          backgroundColor: AppColors.card,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: AppColors.border),
          ),
          leading: IconButton(
            tooltip: 'Back',
            icon: const HugeIcon(
                icon: HugeIcons.strokeRoundedChevronLeft,
                color: AppColors.text,
                strokeWidth: 1.5),
            onPressed: _busy ? null : () => Navigator.of(context).maybePop(false),
          ),
        ),
        body: _body(),
        bottomNavigationBar: (_data == null || _data!.cart.items.isEmpty)
            ? null
            : _bottomBar(_data!.cart),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    final d = _data!;
    if (d.cart.items.isEmpty) {
      return const EmptyView(
          icon: Icons.shopping_cart_outlined, text: 'Your cart is empty.');
    }
    final pad = context.pagePad;
    return Form(
      key: _formKey,
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(pad, 14, pad, 24),
        children: [
          if (_order != null) _orderBanner(_order!),
          if (d.cart.hasStockIssue && _order == null) _stockWarning(),
          _title('Billing details'),
          _card(Column(children: [
            _field('Address', _billAddress,
                lines: 2, caps: TextCapitalization.sentences),
            _two(
              _field('City', _billCity, caps: TextCapitalization.words),
              _field('State', _billState, caps: TextCapitalization.words),
            ),
            _two(
              _field('Pincode', _billPincode,
                  type: TextInputType.number,
                  maxLen: 6,
                  digitsOnly: true,
                  extra: (t) => RegExp(r'^\d{6}$').hasMatch(t)
                      ? null
                      : 'Enter 6-digit pincode'),
              _field('Contact number', _billContact,
                  type: TextInputType.phone,
                  maxLen: 15,
                  extra: (t) => t.replaceAll(RegExp(r'\D'), '').length >= 10
                      ? null
                      : 'Enter valid number'),
            ),
          ])),
          const SizedBox(height: 16),
          _title('Delivery details'),
          _card(Column(children: [
            _field('Receiver name', _shipName, caps: TextCapitalization.words),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Deliver to billing address',
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text)),
              value: _sameAsBilling,
              onChanged:
                  _locked ? null : (v) => setState(() => _sameAsBilling = v),
            ),
            if (!_sameAsBilling) ...[
              const SizedBox(height: 8),
              _field('Address', _shipAddress,
                  lines: 2, caps: TextCapitalization.sentences),
              _two(
                _field('City', _shipCity, caps: TextCapitalization.words),
                _field('State', _shipState, caps: TextCapitalization.words),
              ),
              _two(
                _field('Pincode', _shipPincode,
                    type: TextInputType.number,
                    maxLen: 6,
                    digitsOnly: true,
                    extra: (t) => RegExp(r'^\d{6}$').hasMatch(t)
                        ? null
                        : 'Enter 6-digit pincode'),
                _field('Contact number', _shipContact,
                    type: TextInputType.phone,
                    maxLen: 15,
                    extra: (t) => t.replaceAll(RegExp(r'\D'), '').length >= 10
                        ? null
                        : 'Enter valid number'),
              ),
            ],
          ])),
          const SizedBox(height: 16),
          _title('Payment method'),
          _payTile(),
          const SizedBox(height: 16),
          _title('Order notes (optional)'),
          _card(_field('Notes for the manufacturer', _notes,
              lines: 3,
              maxLen: 500,
              required: false,
              caps: TextCapitalization.sentences)),
          const SizedBox(height: 16),
          _title('Order summary'),
          _summary(d.cart),
          const SizedBox(height: 14),
          _secureNote(),
        ],
      ),
    );
  }

  // ───────────────────────────── widgets ─────────────────────────────

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
        child: Text(t,
            style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.text)),
      );

  Widget _card(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: child,
      );

  Widget _two(Widget a, Widget b) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: a),
          const SizedBox(width: 10),
          Expanded(child: b),
        ],
      );

  Widget _field(
    String label,
    TextEditingController c, {
    TextInputType? type,
    int lines = 1,
    int? maxLen,
    bool digitsOnly = false,
    bool required = true,
    TextCapitalization caps = TextCapitalization.none,
    String? Function(String)? extra,
  }) {
    OutlineInputBorder border(Color color, [double w = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: w),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        enabled: !_locked,
        keyboardType: type,
        textCapitalization: caps,
        minLines: lines,
        maxLines: lines,
        maxLength: maxLen,
        inputFormatters: [if (digitsOnly) FilteringTextInputFormatter.digitsOnly],
        style: const TextStyle(fontSize: 14, color: AppColors.text),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(fontSize: 13, color: AppColors.muted),
          counterText: '',
          isDense: true,
          filled: true,
          fillColor: AppColors.inputBg,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          border: border(AppColors.border),
          enabledBorder: border(AppColors.border),
          disabledBorder: border(AppColors.border),
          focusedBorder: border(AppColors.blue, 1.5),
          errorBorder: border(AppColors.dangerText),
          focusedErrorBorder: border(AppColors.dangerText, 1.5),
        ),
        validator: (v) {
          final t = (v ?? '').trim();
          if (required && t.isEmpty) return 'Required';
          if (extra != null && t.isNotEmpty) return extra(t);
          return null;
        },
      ),
    );
  }

  Widget _payTile() => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F8FE),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.blue, width: 1.5),
        ),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
                color: _tint, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.account_balance_wallet_outlined,
                size: 21, color: AppColors.blue),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Pay Online',
                      style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text)),
                  SizedBox(height: 2),
                  Text('UPI, card or net banking via Razorpay',
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ]),
          ),
          const Icon(Icons.check_circle_rounded,
              size: 22, color: AppColors.blue),
        ]),
      );

  Widget _summary(DistributorCart cart) {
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
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(children: [
        for (final i in cart.items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Text('${i.name}  ×  ${i.quantity}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text)),
              ),
              const SizedBox(width: 10),
              Text(formatRupees(i.lineTotal),
                  style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text)),
            ]),
          ),
        const Divider(height: 18, color: AppColors.border),
        line('Items', '${cart.items.length}  ·  ${cart.totalCases} cases'),
        if (cart.totalMrp > 0) line('Total MRP', formatRupees(cart.totalMrp)),
        if (cart.estimatedMargin > 0)
          line('Est. margin', formatRupees(cart.estimatedMargin),
              c: AppColors.successText),
        const Divider(height: 18, color: AppColors.border),
        line('Amount payable', formatRupees(cart.subtotal), bold: true),
      ]),
    );
  }

  Widget _secureNote() => const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.lock_outline_rounded, size: 14, color: AppColors.muted),
          SizedBox(width: 6),
          Text('Secure payment. Order is approved after payment.',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
      );

  Widget _stockWarning() => Container(
        margin: const EdgeInsets.only(bottom: 14),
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
            child: Text(
                'Some items are low on stock or unavailable. Fix your cart first.',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.dangerText)),
          ),
        ]),
      );

  Widget _orderBanner(PlacedOrder o) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _tint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          const Icon(Icons.receipt_long_outlined,
              size: 18, color: AppColors.blue),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
                _paid != null
                    ? 'Order ${o.orderNumber}: payment received, confirmation pending.'
                    : 'Order ${o.orderNumber} is saved. Complete payment to confirm it.',
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text)),
          ),
        ]),
      );

  Widget _bottomBar(DistributorCart cart) => Container(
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
              height: 50,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.blue,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _canPay ? _pay : null,
                child: _busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.5, color: Colors.white))
                    : Text(_payLabel,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ),
      );
}
