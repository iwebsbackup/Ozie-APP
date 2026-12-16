import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../widgets/app_widgets.dart';
import 'core/distributor_cart_models.dart';
import 'core/distributor_checkout_models.dart';

/// Shown after the payment is verified and the order is approved.
class DistributorCheckoutSuccessScreen extends StatelessWidget {
  final PaymentVerifyResult result;
  const DistributorCheckoutSuccessScreen({super.key, required this.result});

  static const Color _green = Color(0xFF0C831F);

  void _done(BuildContext context) =>
      Navigator.of(context).popUntil((r) => r.isFirst);

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _done(context);
      },
      child: Scaffold(
        backgroundColor: _green,
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: pad + 8),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 96,
                      height: 96,
                      decoration: const BoxDecoration(
                          color: Colors.white, shape: BoxShape.circle),
                      child: const Icon(Icons.check_rounded,
                          size: 60, color: _green),
                    ),
                    const SizedBox(height: 22),
                    const Text('Order placed',
                        style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: Colors.white)),
                    const SizedBox(height: 6),
                    const Text('Payment received. Your order is approved.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: Colors.white70)),
                    const SizedBox(height: 24),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(children: [
                        _row(context, 'Order no.', result.orderNumber,
                            copy: true),
                        if (result.invoiceNumber.isNotEmpty &&
                            result.invoiceNumber != result.orderNumber)
                          _row(context, 'Invoice no.', result.invoiceNumber,
                              copy: true),
                        if (result.amount > 0)
                          _row(context, 'Amount paid',
                              formatRupees(result.amount)),
                        _row(context, 'Payment', result.paymentStatus,
                            color: AppColors.successText),
                        _row(context, 'Status', result.orderStatus),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 0, pad, 16),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: _green,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => _done(context),
                  child: const Text('Done',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String k, String v,
      {bool copy = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Text(k, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(v.isEmpty ? '-' : v,
              textAlign: TextAlign.right,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: color ?? AppColors.text)),
        ),
        if (copy && v.isNotEmpty)
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () {
              Clipboard.setData(ClipboardData(text: v));
              showStatus(context, 'Copied.',
                  duration: const Duration(seconds: 1));
            },
            child: const Padding(
              padding: EdgeInsets.only(left: 8),
              child: Icon(Icons.copy_rounded, size: 16, color: AppColors.muted),
            ),
          ),
      ]),
    );
  }
}
