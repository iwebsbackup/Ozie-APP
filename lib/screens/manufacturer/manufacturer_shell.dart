import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/push_service.dart';
import '../../widgets/ai_header_assistant.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/pill_bottom_nav.dart';
import '../notifications_screen.dart';
import '../orderbox_screen.dart';
import '../schemes_screen.dart';
import 'manufacturer_home_tab.dart';
import 'manufacturer_models.dart';
import 'manufacturer_reports_tab.dart';
import 'manufacturer_screens.dart';
import 'manufacturer_service.dart';

/// Manufacturer app shell: Home | Reports | Voice | Schemes | Settings.
/// Reuses the exact same header (Ozie + AI Assistant + Notifications) and
/// floating glass pill bottom nav as the Distributor & Salesman panels.
class ManufacturerShell extends StatefulWidget {
  final Session session;
  final ManufacturerDashboardData? initialDashboard;
  final Future<ManufacturerDashboardData> Function()? dashboardLoader;

  const ManufacturerShell({
    super.key,
    required this.session,
    this.initialDashboard,
    this.dashboardLoader,
  });

  @override
  State<ManufacturerShell> createState() => _ManufacturerShellState();
}

class _ManufacturerShellState extends State<ManufacturerShell> {
  int _index = 0;
  bool _schemesReady = false;
  ManufacturerDashboardData? _dashboard;
  final _homeKey = GlobalKey<ManufacturerHomeTabState>();

  static const _titles = [
    'Home',
    'Reports & Analytics',
    'Voice',
    'Schemes',
    'Settings',
  ];

  @override
  void initState() {
    super.initState();
    _dashboard = widget.initialDashboard;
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
      if (i == 3) _schemesReady = true;
      _index = i;
    });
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
          Text(
            'Ozie',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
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
    return Text(
      _titles[_index],
      style: const TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: AppColors.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      ManufacturerHomeTab(
        key: _homeKey,
        session: widget.session,
        initialDashboard: widget.initialDashboard,
        dashboardLoader: widget.dashboardLoader,
        onOpenSchemes: () => _select(3),
        onDashboardLoaded: (d) {
          if (mounted) setState(() => _dashboard = d);
        },
      ),
      ManufacturerReportsTab(
        dashboard: _dashboard,
        onRefresh: () => _homeKey.currentState?.refreshSilent(),
        isActive: _index == 1,
      ),
      const SizedBox.shrink(),
      _schemesReady || _index == 3
          ? const SchemesScreen(embedded: true)
          : const SizedBox.shrink(),
      ManufacturerSettingsTab(
        session: widget.session,
        onSelectTab: _select,
        recentOrders: _dashboard?.recentOrders ?? const [],
        networkAccounts: _dashboard?.networkAccounts ?? const [],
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
        extendBody: true,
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
                  builder: (_) => const NotificationsScreen(
                    route: ManufacturerService.notificationsRoute,
                  ),
                ),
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
                icon: HugeIcons.strokeRoundedHome03,
                color: c,
                size: s,
              ),
            ),
            PillNavItem(
              label: 'Reports',
              selected: _index == 1,
              onTap: () => _select(1),
              icon: (c, s) => HugeIcon(
                icon: HugeIcons.strokeRoundedChart,
                color: c,
                size: s,
                strokeWidth: 1.5,
              ),
            ),
          ],
          right: [
            PillNavItem(
              label: 'Schemes',
              selected: _index == 3,
              onTap: () => _select(3),
              icon: (c, s) => HugeIcon(
                icon: HugeIcons.strokeRoundedDiscount,
                color: c,
                size: s,
                strokeWidth: 1.5,
              ),
            ),
            PillNavItem(
              label: 'Settings',
              selected: _index == 4,
              onTap: () => _select(4),
              icon: (c, s) => HugeIcon(
                icon: HugeIcons.strokeRoundedSettings01,
                color: c,
                size: s,
                strokeWidth: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
