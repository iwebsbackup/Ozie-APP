import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../core/location_tracker.dart';
import '../../core/models.dart';
import '../../core/push_service.dart';
import '../../widgets/ai_header_assistant.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/pill_bottom_nav.dart';
import '../notifications_screen.dart';
import '../orderbox_screen.dart';
import '../schemes_screen.dart';
import 'salesman_dsr_tab.dart';
import 'salesman_home_tab.dart';
import 'salesman_models.dart';
import 'salesman_service.dart';
import 'salesman_settings_tab.dart';

/// Salesman app shell: Home | DSR | Voice | Schemes | Settings.
/// Uses the same header (Ozie + AI Assistant + Notifications) and floating
/// glass pill bottom nav as the Retailer & Distributor panels.
class SalesmanShell extends StatefulWidget {
  final Session session;
  const SalesmanShell({super.key, required this.session});

  @override
  State<SalesmanShell> createState() => _SalesmanShellState();
}

class _SalesmanShellState extends State<SalesmanShell>
    with WidgetsBindingObserver {
  int _index = 0;
  int _unreadNotifications = 0;
  bool _schemesReady = false;
  final _homeKey = GlobalKey<SalesmanHomeTabState>();
  final _dsrKey = GlobalKey<SalesmanDsrTabState>();

  static const _titles = [
    'Home',
    'DSR & Visits',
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

  /// Permissions are asked up-front; tracking runs only when online toggle is ON.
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
      _dsrKey.currentState?.refreshSilent();
    }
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
    final placed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const OrderboxScreen.salesman(),
      ),
    );
    if (placed == true && mounted) {
      _homeKey.currentState?.refreshSilent();
    }
  }

  void _onDashboardLoaded(SalesmanDashboard dashboard) {
    if (!mounted) return;
    final unread = dashboard.notifications.unreadCount;
    if (unread != _unreadNotifications) {
      setState(() => _unreadNotifications = unread);
    }
    _dsrKey.currentState?.syncDashboardTasks(dashboard.dailyTasks);
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const NotificationsScreen(
          route: SalesmanService.notificationsRoute,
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
    if (_index == 3) _schemesReady = true;

    final pages = <Widget>[
      SalesmanHomeTab(
        key: _homeKey,
        session: widget.session,
        onOpenDsr: () => _select(1),
        onOpenSchemes: () => _select(3),
        onDashboardLoaded: _onDashboardLoaded,
      ),
      SalesmanDsrTab(
        key: _dsrKey,
        session: widget.session,
      ),
      const SizedBox.shrink(),
      _schemesReady
          ? const SchemesScreen(embedded: true)
          : const SizedBox.shrink(),
      SalesmanSettingsTab(
        session: widget.session,
        onOpenDsr: () => _select(1),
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
              label: 'DSR',
              selected: _index == 1,
              onTap: () => _select(1),
              icon: (c, s) => Icon(
                Icons.directions_walk_rounded,
                color: c,
                size: s,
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
