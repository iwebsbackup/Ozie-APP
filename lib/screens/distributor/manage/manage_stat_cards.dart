import 'package:material_ui/material_ui.dart';

import '../../../widgets/app_widgets.dart';

/// One big summary card: coloured left edge, caps label, big number, icon box.
class ManageStatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final Color tint;
  final IconData icon;
  final double width;

  const ManageStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    required this.tint,
    required this.icon,
    this.width = 200,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
              color: Color(0x141E2A3B), blurRadius: 10, offset: Offset(0, 3)),
        ],
      ),
      padding: const EdgeInsets.only(left: 5), // coloured left edge
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
        decoration: const BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.horizontal(
              left: Radius.circular(14), right: Radius.circular(18)),
        ),
        child: Row(children: [
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.6,
                          color: AppColors.muted)),
                  const SizedBox(height: 8),
                  Text(value,
                      style: TextStyle(
                          fontSize: 32,
                          height: 1,
                          fontWeight: FontWeight.w800,
                          color: color)),
                ]),
          ),
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
                color: tint, borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: color, size: 26),
          ),
        ]),
      ),
    );
  }
}

/// Horizontal, side-scrolling row of [ManageStatCard]s.
class ManageStatCardsRow extends StatelessWidget {
  final List<ManageStatCard> cards;
  const ManageStatCardsRow(this.cards, {super.key});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            cards[i],
          ],
        ]),
      );
}
