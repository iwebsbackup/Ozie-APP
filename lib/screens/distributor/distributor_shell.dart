import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../core/models.dart';
import '../../core/push_service.dart';
import '../../widgets/ai_header_assistant.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/pill_bottom_nav.dart';
import '../orderbox_screen.dart';
import 'manage/distributor_notifications_screen.dart';
import 'distributor_home_tab.dart';
import 'distributor_reports_tab.dart';
import 'distributor_settings_tab.dart';
import 'order_tracking_tab.dart';

/// Distributor app shell: Home | Reports | Voice | Dispatch Orders | Settings.
/// Voice opens OrderBox (v1/distributor/voice-order). Dispatch tab = v1/distributor/dispatch-orders.
class DistributorShell extends StatefulWidget {
  final Session session;
  const DistributorShell({super.key, required this.session});

  @override
  State<DistributorShell> createState() => _DistributorShellState();
}

class _DistributorShellState extends State<DistributorShell> {
  int _index = 0;
  bool _reportsReady = false; // load Reports only after first open
  final _trackingKey = GlobalKey<OrderTrackingTabState>();

  static const _titles = [
    'Home',
    'Reports & Analytics',
    'Voice',
    'Dispatch Orders',
    'Settings'
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => PushService.openPendingIfAny(),
    );
  }

  void _select(int i) {
    if (i == 2) {
      _openVoiceOrder();
      return;
    }
    setState(() {
      if (i == 1) _reportsReady = true;
      _index = i;
    });
    if (i == 3) _trackingKey.currentState?.refresh();
  }

  Future<void> _openVoiceOrder() async {
    HapticFeedback.lightImpact();
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const OrderboxScreen.distributor(),
      ),
    );
  }

  Widget _title() {
    if (_index == 0) {
      return const Row(
        children: [
          AppLogoImage(size: 32, radius: 8),
          SizedBox(width: 10),
          Text('Ozie',
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text)),
          SizedBox(width: 8),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: AiHeaderAssistant(),
              ),
            ),
          ),
        ],
      );
    }
    return Text(_titles[_index],
        style: const TextStyle(
            fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.text));
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      DistributorHomeTab(
        session: widget.session,
        onSelectTab: _select,
        onOpenDispatch: (tab) {
          setState(() => _index = 3);
          _trackingKey.currentState?.setTab(tab);
        },
      ),
      _reportsReady || _index == 1
          ? const DistributorReportsTab()
          : const SizedBox.shrink(),
      const SizedBox.shrink(),
      OrderTrackingTab(key: _trackingKey),
      DistributorSettingsTab(
        onSelectTab: _select,
        onOpenDispatch: () {
          setState(() => _index = 3);
          _trackingKey.currentState?.refresh();
        },
      ),
    ];

    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(() => _index = 0);
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        extendBody: true, // tab content scrolls behind the glass bottom nav
        appBar: AppBar(
          backgroundColor: AppColors.bg,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          elevation: 0,
          titleSpacing: 16,
          title: _title(),
          actions: [
            IconButton(
              tooltip: 'Notifications',
              icon: const HugeIcon(
                icon: HugeIcons.strokeRoundedNotification01,
                color: AppColors.text,
              ),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                    builder: (_) => const DistributorNotificationsScreen()),
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: IndexedStack(index: _index, children: pages),
        bottomNavigationBar: PillBottomNav(
          onMicTap: _openVoiceOrder,
          left: [
            PillNavItem(
              label: 'Home',
              selected: _index == 0,
              onTap: () => _select(0),
              icon: (c, s) => HugeIcon(
                  icon: HugeIcons.strokeRoundedHome03, color: c, size: s),
            ),
            PillNavItem(
              label: 'Reports',
              selected: _index == 1,
              onTap: () => _select(1),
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
              selected: _index == 3,
              onTap: () => _select(3),
              icon: (c, s) => HugeIcon(
                  icon: HugeIcons.strokeRoundedDeliveryTruck01,
                  color: c,
                  size: s,
                  strokeWidth: 1.5),
            ),
            PillNavItem(
              label: 'Settings',
              selected: _index == 4,
              onTap: () => _select(4),
              icon: (c, s) => HugeIcon(
                  icon: HugeIcons.strokeRoundedSettings01,
                  color: c,
                  size: s,
                  strokeWidth: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}