import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/location_tracker.dart';
import '../../core/models.dart';
import '../../core/push_service.dart';
import '../../widgets/ai_header_assistant.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/pill_bottom_nav.dart';
import '../notifications_screen.dart';
import '../orderbox_screen.dart';
import '../salesman/salesman_dsr_tab.dart';
import '../salesman/salesman_service.dart';
import '../schemes_screen.dart';
import 'leader_report_screen.dart';
import 'salesman_leader_home_tab.dart';
import 'salesman_leader_models.dart';
import 'salesman_leader_service.dart';
import 'salesman_leader_settings_tab.dart';

/// Salesman Leader app shell: Home | Report | Voice | Schemes | Settings.
/// Uses the exact same header (Ozie + AI Assistant + Notifications) and
/// floating glass pill bottom nav as the Retailer, Distributor & Salesman shells.
class SalesmanLeaderShell extends StatefulWidget {
  final Session session;
  const SalesmanLeaderShell({super.key, required this.session});

  @override
  State<SalesmanLeaderShell> createState() => _SalesmanLeaderShellState();
}

class _SalesmanLeaderShellState extends State<SalesmanLeaderShell>
    with WidgetsBindingObserver {
  int _index = 0;
  int _unreadNotifications = 0;
  bool _reportReady = false;
  bool _schemesReady = false;
  final _homeKey = GlobalKey<SalesmanLeaderHomeTabState>();
  final _reportKey = GlobalKey<LeaderReportScreenState>();

  static const _titles = [
    'Home',
    'Report',
    'Voice Order',
    'Schemes',
    'Settings',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      PushService.openPendingIfAny();
      _initTracking();
    });
  }

  Future<void> _initTracking() async {
    await LocationTracker.loadOnline();
    if (!mounted) return;
    await LocationTracker.requestPermissions(context);
    if (!mounted) return;
    await LocationTracker.resume();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      LocationTracker.resume();
      _homeKey.currentState?.refreshSilent();
      _reportKey.currentState?.refreshSilent();
    }
  }

  void _select(int i) {
    if (i == 2) {
      _openVoiceOrder();
      return;
    }
    setState(() {
      if (i == 1) _reportReady = true;
      if (i == 3) _schemesReady = true;
      _index = i;
    });
  }

  Future<void> _openDsr() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => Scaffold(
          backgroundColor: AppColors.bg,
          appBar: AppBar(
            backgroundColor: AppColors.card,
            surfaceTintColor: Colors.transparent,
            titleSpacing: 0,
            leading: IconButton(
              tooltip: 'Back',
              icon: const HugeIcon(
                icon: HugeIcons.strokeRoundedChevronLeft,
                color: AppColors.text,
                strokeWidth: 1.5,
              ),
              onPressed: () => Navigator.of(ctx).maybePop(),
            ),
            title: const Text(
              'DSR & Visits',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
          ),
          body: SalesmanDsrTab(session: widget.session),
        ),
      ),
    );
    if (mounted) _homeKey.currentState?.refreshSilent();
  }

  Future<void> _openVoiceOrder() async {
    HapticFeedback.lightImpact();
    final placed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const OrderboxScreen.salesman(),
      ),
    );
    if (placed == true && mounted) {
      _homeKey.currentState?.refreshSilent();
    }
  }

  void _onDashboardLoaded(LeaderDashboardData dashboard) {
    if (!mounted) return;
    if (dashboard.unreadNotifications != _unreadNotifications) {
      setState(() => _unreadNotifications = dashboard.unreadNotifications);
    }
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const NotificationsScreen(
          route: SalesmanLeaderService.notificationsRoute,
          fetchNotifications: SalesmanService.getNotifications,
        ),
      ),
    );
    if (mounted) _homeKey.currentState?.refreshSilent();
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
    if (_index == 1) _reportReady = true;
    if (_index == 3) _schemesReady = true;

    final pages = <Widget>[
      SalesmanLeaderHomeTab(
        key: _homeKey,
        session: widget.session,
        onOpenDsr: _openDsr,
        onOpenVoiceOrder: _openVoiceOrder,
        onDashboardLoaded: _onDashboardLoaded,
      ),
      _reportReady
          ? LeaderReportScreen(
              key: _reportKey,
              embedded: true,
            )
          : const SizedBox.shrink(),
      const SizedBox.shrink(),
      _schemesReady
          ? const SchemesScreen(embedded: true)
          : const SizedBox.shrink(),
      SalesmanLeaderSettingsTab(
        session: widget.session,
        onOpenDsr: _openDsr,
        onOpenSchemes: () => _select(3),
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
              icon: _NotificationBellIcon(unreadCount: _unreadNotifications),
              onPressed: _openNotifications,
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
              label: 'Report',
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
                icon: HugeIcons.strokeRoundedDiscountTag01,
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

class _NotificationBellIcon extends StatelessWidget {
  final int unreadCount;
  const _NotificationBellIcon({required this.unreadCount});

  @override
  Widget build(BuildContext context) {
    const bell = HugeIcon(
      icon: HugeIcons.strokeRoundedNotification01,
      color: AppColors.text,
    );
    if (unreadCount <= 0) return bell;
    final label = unreadCount > 99 ? '99+' : '$unreadCount';
    return Stack(
      clipBehavior: Clip.none,
      children: [
        bell,
        Positioned(
          right: -6,
          top: -5,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            constraints: const BoxConstraints(minWidth: 18, minHeight: 16),
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.bg, width: 1.5),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
