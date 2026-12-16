import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../screens/ai_assistant_screen.dart';
import 'app_widgets.dart';

/// Robot face placed in the home AppBar next to a floating speech bubble
/// that animates through helpful assistant prompts. Tapping opens [AiAssistantScreen].
class AiHeaderAssistant extends StatefulWidget {
  final double robotSize;
  final double fontSize;
  const AiHeaderAssistant({
    super.key,
    this.robotSize = 44,
    this.fontSize = 11.5,
  });

  @override
  State<AiHeaderAssistant> createState() => _AiHeaderAssistantState();
}

class _AiHeaderAssistantState extends State<AiHeaderAssistant>
    with SingleTickerProviderStateMixin {
  static const List<String> _messages = [
    'How can I\nhelp you?',
    'Need help\nwith orders?',
    'Check invoices\n& payments?',
    'Track your\ndeliveries!',
    'Ask about\nreturns & more',
  ];

  late final AnimationController _floatCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  Timer? _msgTimer;
  int _msgIndex = 0;

  @override
  void initState() {
    super.initState();
    _msgTimer = Timer.periodic(const Duration(milliseconds: 3400), (_) {
      if (!mounted) return;
      setState(() => _msgIndex = (_msgIndex + 1) % _messages.length);
    });
  }

  @override
  void dispose() {
    _msgTimer?.cancel();
    _floatCtrl.dispose();
    super.dispose();
  }

  void _openAssistant() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/ai-assistant'),
        builder: (_) => const AiAssistantScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentMsg = _messages[_msgIndex];
    return Tooltip(
      message: 'AI Business Assistant',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _openAssistant,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            AnimatedBuilder(
              animation: _floatCtrl,
              builder: (context, child) {
                final dy = math.sin(_floatCtrl.value * 2 * math.pi) * 1.5;
                return Transform.translate(
                  offset: Offset(0, dy),
                  child: child,
                );
              },
              child: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: CustomPaint(
                  painter: const _SpeechBubblePainter(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 380),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        layoutBuilder: (currentChild, previousChildren) => Stack(
                          alignment: Alignment.center,
                          children: [
                            ...previousChildren,
                            ?currentChild,
                          ],
                        ),
                        transitionBuilder: (child, animation) {
                          final isIncoming =
                              child.key == ValueKey<int>(_msgIndex);
                          final slide = Tween<Offset>(
                            begin: Offset(0, isIncoming ? 0.4 : -0.4),
                            end: Offset.zero,
                          ).animate(animation);
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: slide,
                              child: child,
                            ),
                          );
                        },
                        child: Text(
                          currentMsg,
                          key: ValueKey<int>(_msgIndex),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: TextStyle(
                            fontSize: widget.fontSize,
                            height: 1.15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
            Image.asset(
              'assets/images/robot_face.png',
              width: widget.robotSize,
              height: widget.robotSize,
              fit: BoxFit.contain,
            ),
          ],
        ),
      ),
    );
  }
}

class _SpeechBubblePainter extends CustomPainter {
  const _SpeechBubblePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = math.min(h / 2, 16.0);

    final path = Path()
      ..moveTo(r, 0)
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, r), radius: Radius.circular(r))
      ..lineTo(w, h - r * 0.72)
      ..quadraticBezierTo(w + 1.5, h - 1.5, w + 7, h + 2.5)
      ..quadraticBezierTo(w - 2.5, h + 1.5, w - 9.5, h)
      ..lineTo(r, h)
      ..arcToPoint(Offset(0, h - r), radius: Radius.circular(r))
      ..lineTo(0, r)
      ..arcToPoint(Offset(r, 0), radius: Radius.circular(r))
      ..close();

    canvas.drawShadow(path, const Color(0x30000000), 4.5, false);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _SpeechBubblePainter oldDelegate) => false;
}
