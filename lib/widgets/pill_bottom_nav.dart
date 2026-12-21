import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app_widgets.dart';

/// One tab of [PillBottomNav].
class PillNavItem {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget Function(Color color, double size) icon;
  const PillNavItem({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.icon,
  });
}

/// Floating glass pill bottom nav with a raised mic bump in the centre
/// (same look as the retailer nav). 2 tabs left, mic, 2 tabs right.
///
/// Use as `Scaffold.bottomNavigationBar`. Phones, foldables and tablets are
/// handled (bar width, icon / label size and system-inset lift follow the
/// real screen size).
class PillBottomNav extends StatelessWidget {
  final List<PillNavItem> left; // exactly 2
  final List<PillNavItem> right; // exactly 2
  final VoidCallback onMicTap;

  /// Optional row shown just above the bar, beside the mic bump (e.g. two
  /// small pill buttons). It is laid out in the bar's width; keep the centre
  /// ~84dp free for the bump. Null for no extra row.
  final Widget? above;
  const PillBottomNav({
    super.key,
    required this.left,
    required this.right,
    required this.onMicTap,
    this.above,
  }) : assert(left.length == 2 && right.length == 2);

  static const double _aboveHeight = 40;
  static const double _aboveSpacing = 6;

  static const double _micGap = 76;

  static double _bottomGap(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    if (inset > 0) return 2;
    return context.isSmallPhone ? 4 : 6;
  }

  /// How far (dp) the bar is lowered into the system gesture inset.
  static const double _lowerBy = 8;

  static double _systemLift(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    if (inset <= 0) return 0;
    return math.max(0, inset - _lowerBy);
  }

  static double _iconSize(BuildContext context) {
    if (context.isSmallPhone) return 22;
    if (context.isTablet) return 26;
    return 24;
  }

  static double _barWidth(BuildContext context) {
    final margin = context.isSmallPhone ? 12.0 : 16.0;
    final w = context.sw - margin * 2;
    return w > 560 ? 560 : w;
  }

  static double _labelSize(BuildContext context) {
    final slot = (_barWidth(context) - _micGap) / 4;
    if (slot < 56) return 10.5;
    if (slot < 66) return 11;
    return 12;
  }

  Widget _item(BuildContext context, PillNavItem it) => _NavItem(
        label: it.label,
        selected: it.selected,
        onTap: it.onTap,
        icon: it.icon,
        fontSize: _labelSize(context),
        iconSize: _iconSize(context),
      );

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: _systemLift(context)),
        child: SizedBox(
          height: _NavBarShape.totalHeight +
              _bottomGap(context) +
              (above != null ? _aboveHeight + _aboveSpacing : 0),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (above != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: _bottomGap(context) +
                      _NavBarShape.barHeight +
                      _aboveSpacing,
                  height: _aboveHeight,
                  child: Center(
                    child: SizedBox(width: _barWidth(context), child: above),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: _bottomGap(context),
                height: _NavBarShape.totalHeight,
                child: Center(
                  child: SizedBox(
                    width: _barWidth(context),
                    height: _NavBarShape.totalHeight,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: ClipPath(
                            clipper: _NavBarClipper(),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: CustomPaint(painter: _NavBarPainter()),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: _NavBarShape.barHeight,
                          child: Row(children: [
                            for (final it in left) _item(context, it),
                            const SizedBox(width: _micGap),
                            for (final it in right) _item(context, it),
                          ]),
                        ),
                        Positioned(
                          top: _NavBarShape.micTop,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: _MicButton(onTap: () {
                              HapticFeedback.lightImpact();
                              onMicTap();
                            }),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MicButton extends StatelessWidget {
  final VoidCallback onTap;
  const _MicButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Voice assistant',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 64,
          height: 64,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.card,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AppColors.blue.withValues(alpha: 0.25),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.blue, AppColors.green],
              ),
            ),
            child: const Icon(Icons.mic_rounded, color: Colors.white, size: 30),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final Widget Function(Color color, double size) icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double fontSize;
  final double iconSize;
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.fontSize,
    required this.iconSize,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.blue : AppColors.text;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 64,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon(color, iconSize),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavBarShape {
  static const double barHeight = 64;
  static const double haloRadius = 40;
  static const double haloDrop = -11;
  static const double fillet = 16;
  static const double corner = 20;
  static const double barTop = haloRadius + haloDrop;
  static const double totalHeight = barTop + barHeight;
  static const double micTop = barTop - haloDrop - 32;
}

Path _navBarPath(Size size) {
  final w = size.width;
  final cx = w / 2;
  const t = _NavBarShape.barTop;
  const r = _NavBarShape.haloRadius;
  const d = _NavBarShape.haloDrop;
  const f = _NavBarShape.fillet;
  const c = _NavBarShape.corner;
  final h = size.height;

  final dx = math.sqrt((r + f) * (r + f) - (f - d) * (f - d));
  final alpha = math.atan2(f - d, dx);

  final halo = Rect.fromCircle(center: Offset(cx, t - d), radius: r);
  final fl = Rect.fromCircle(center: Offset(cx - dx, t - f), radius: f);
  final fr = Rect.fromCircle(center: Offset(cx + dx, t - f), radius: f);

  return Path()
    ..moveTo(c, t)
    ..lineTo(cx - dx, t)
    ..arcTo(fl, math.pi / 2, -(math.pi / 2 - alpha), false)
    ..arcTo(halo, -math.pi + alpha, math.pi - 2 * alpha, false)
    ..arcTo(fr, math.pi - alpha, -(math.pi / 2 - alpha), false)
    ..lineTo(w - c, t)
    ..arcToPoint(Offset(w, t + c), radius: const Radius.circular(c))
    ..lineTo(w, h - c)
    ..arcToPoint(Offset(w - c, h), radius: const Radius.circular(c))
    ..lineTo(c, h)
    ..arcToPoint(Offset(0, h - c), radius: const Radius.circular(c))
    ..lineTo(0, t + c)
    ..arcToPoint(Offset(c, t), radius: const Radius.circular(c))
    ..close();
}

class _NavBarClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => _navBarPath(size);

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _NavBarPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = _navBarPath(size);
    canvas.drawShadow(path, const Color(0x40000000), 10, false);
    canvas.drawPath(path, Paint()..color = AppColors.card.withValues(alpha: 0.72));
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = AppColors.border.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}