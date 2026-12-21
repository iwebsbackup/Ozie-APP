import 'package:material_ui/material_ui.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../widgets/app_widgets.dart';
import '../../widgets/pill_bottom_nav.dart';
import 'order_tracking_tab.dart';

/// Distributor Orders screen = approved orders (search, date range, infinite
/// scroll, tap for detail). Opened from Home: Orders quick action and
/// "Latest Approved Orders -> View all". Dispatch stays a bottom-nav tab.
class DistributorOrdersScreen extends StatelessWidget {
  /// Shell tab index (0 Home, 1 Reports, 2 Voice, 3 Dispatch, 4 Settings)
  /// to switch to after this screen closes.
  final ValueChanged<int>? onSelectTab;
  const DistributorOrdersScreen({super.key, this.onSelectTab});

  void _goTab(BuildContext context, int i) {
    Navigator.of(context).pop();
    onSelectTab?.call(i);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      extendBody: true, // list scrolls behind the glass bottom nav
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        title: const Text('Orders',
            style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: AppColors.text)),
      ),
      bottomNavigationBar: PillBottomNav(
        onMicTap: () => _goTab(context, 2),
        left: [
          PillNavItem(
            label: 'Home',
            selected: true, // opened from Home
            onTap: () => _goTab(context, 0),
            icon: (c, s) =>
                HugeIcon(icon: HugeIcons.strokeRoundedHome03, color: c, size: s),
          ),
          PillNavItem(
            label: 'Reports',
            selected: false,
            onTap: () => _goTab(context, 1),
            icon: (c, s) => HugeIcon(
                icon: HugeIcons.strokeRoundedChart,
                color: c,
                size: s,
                strokeWidth: 1.5),
          ),
        ],
        right: [
          PillNavItem(
            label: 'Dispatch',
            selected: false,
            onTap: () => _goTab(context, 3),
            icon: (c, s) => HugeIcon(
                icon: HugeIcons.strokeRoundedDeliveryTruck01,
                color: c,
                size: s,
                strokeWidth: 1.5),
          ),
          PillNavItem(
            label: 'Settings',
            selected: false,
            onTap: () => _goTab(context, 4),
            icon: (c, s) => HugeIcon(
                icon: HugeIcons.strokeRoundedSettings01,
                color: c,
                size: s,
                strokeWidth: 1.5),
          ),
        ],
      ),
      body: const OrderTrackingTab(mode: 'orders', lockTab: true),
    );
  }
}