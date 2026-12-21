import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../widgets/app_widgets.dart';

/// Product photo with rounded corners and a neutral fallback.
class CartPhoto extends StatelessWidget {
  final String url;
  final double size;
  final double radius;
  const CartPhoto(this.url, this.size, {super.key, this.radius = 12});

  @override
  Widget build(BuildContext context) {
    final cacheSize = (size * MediaQuery.devicePixelRatioOf(context))
        .ceil()
        .clamp(120, 400);
    final fallback = Container(
      width: size,
      height: size,
      color: AppColors.bg,
      child: Icon(Icons.inventory_2_outlined,
          size: size * 0.4, color: AppColors.muted),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url.isEmpty
          ? fallback
          : Image.network(url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              cacheWidth: cacheSize,
              filterQuality: FilterQuality.low,
              errorBuilder: (_, _, _) => fallback,
              loadingBuilder: (_, child, p) => p == null ? child : fallback),
    );
  }
}

/// "Add to cart" button that turns into  -  qty  +  once qty > 0.
class CartQtyControl extends StatelessWidget {
  final int quantity;
  final int maxQty;
  final bool busy;
  final bool enabled;
  final VoidCallback onAdd;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final bool compact; // true = stepper only (no add label)

  const CartQtyControl({
    super.key,
    required this.quantity,
    required this.onAdd,
    required this.onMinus,
    required this.onPlus,
    this.maxQty = 100000,
    this.busy = false,
    this.enabled = true,
    this.compact = false,
  });

  static const double _h = 38;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (child, a) => FadeTransition(
          opacity: a, child: ScaleTransition(scale: a, child: child)),
      child: quantity <= 0 && !compact ? _add() : _stepper(),
    );
  }

  Widget _add() => SizedBox(
        key: const ValueKey('add'),
        height: _h,
        width: double.infinity,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.blue,
            disabledBackgroundColor: AppColors.border,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: (!enabled || busy)
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onAdd();
                },
          icon: busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.add_shopping_cart_rounded, size: 17),
          label: Text(enabled ? 'Add to cart' : 'Out of stock',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        ),
      );

  Widget _stepper() => Container(
        key: const ValueKey('stepper'),
        height: _h,
        width: compact ? null : double.infinity,
        decoration: BoxDecoration(
          color: AppColors.blue.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.blue),
        ),
        child: Row(
          mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _btn(Icons.remove_rounded, onMinus, true),
            SizedBox(
              width: 34,
              child: Center(
                child: busy
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Text('$quantity',
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.blue)),
              ),
            ),
            _btn(Icons.add_rounded, onPlus, quantity < maxQty),
          ],
        ),
      );

  Widget _btn(IconData icon, VoidCallback onTap, bool on) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: (busy || !on)
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap();
              },
        child: SizedBox(
          width: 38,
          height: _h,
          child: Icon(icon,
              size: 20, color: on ? AppColors.blue : AppColors.muted),
        ),
      );
}
