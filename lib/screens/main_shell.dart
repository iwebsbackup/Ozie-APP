import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';

import '../core/models.dart';
import '../core/push_service.dart';
import '../widgets/adaptive_app_bar.dart';
import '../widgets/ai_header_assistant.dart';
import '../widgets/app_widgets.dart';
import '../widgets/pill_bottom_nav.dart';
import 'bank_card_screen.dart';
import 'catalog_screen.dart';
import 'notifications_screen.dart';
import 'orderbox_screen.dart';
import 'schemes_screen.dart';
import 'tabs/home_tab.dart';
import 'tabs/orders_tab.dart';
import 'tabs/settings_tab.dart';
import 'where_is_my_order_screen.dart';

/// App shell after login: top bar (logo + notifications) and bottom menu.
class MainShell extends StatefulWidget {
  final Session session;
  const MainShell({super.key, required this.session});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  bool _schemesReady = false;
  bool _ordersReady = false;
  int _ordersTab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => PushService.openPendingIfAny(),
    );
  }

  static const List<String> _titles = ['Home', 'Schemes', 'View Orders', 'Settings'];

  /// How far (dp) the bar is lowered into the system gesture / 3-button
  /// inset. Bigger = bar sits lower. Set to 0 for the old position.
  static const double _navLowerBy = 8;

  /// Lift above the screen bottom from the system inset. Phones with no
  /// inset get 0 (only the small gap above is used).
  double _navSystemLift(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    if (inset <= 0) return 0;
    return math.max(0, inset - _navLowerBy);
  }

  /// Nav bar width: full width minus margin on phones, capped on wide screens.
  double _navBarWidth(BuildContext context) {
    final margin = context.isSmallPhone ? 12.0 : 16.0;
    final w = context.sw - margin * 2;
    return w > 560 ? 560 : w;
  }

  /// Width of one tab slot (bar minus the gap under the mic, split in 4).
  double _navSlot(BuildContext context) =>
      (_navBarWidth(context) - 76) / 4;

  /// Home shows logo + app name. Other tabs show the tab name.
  Widget _buildTitle(Color fg) {
    if (_index == 0) {
      return const Row(
        mainAxisSize: MainAxisSize.min,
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
        ],
      );
    }
    return Text(
      _titles[_index],
      style: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: fg,
      ),
    );
  }

  void _openNotifications() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()),
    );
  }

  /// Track pill -> Where is my order screen.
  void _openTrackOrder() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const WhereIsMyOrderScreen()),
    );
  }

  void _openBankCard() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const BankCardScreen()),
    );
  }

  void _openCatalog({int? productId, String? productName}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CatalogScreen(
          highlightProductId: productId,
          highlightProductName: productName,
        ),
      ),
    );
  }

  void _selectPage(int i) => setState(() {
        if (i == 1) _schemesReady = true;
        if (i == 2) _ordersReady = true;
        _index = i;
      });

  void _onMicTap() {
    HapticFeedback.lightImpact();
    // Mic opens OrderBox By Ozie (AI voice order, API: v1/retailer/voice-order).
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const OrderboxScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_index == 1) _schemesReady = true;
    if (_index == 2) _ordersReady = true;

    final pages = <Widget>[
      HomeTab(
        session: widget.session,
        onViewCatalog: () => _openCatalog(),
        onViewOrders: () => setState(() {
          _ordersReady = true;
          _index = 2;
        }),
      ),
      _schemesReady
          ? SchemesScreen(
              embedded: true,
              onApply: _openCatalog,
            )
          : const SizedBox.shrink(),
      _ordersReady
          ? OrdersTab(
              onTabChanged: (i) {
                if (i != _ordersTab) setState(() => _ordersTab = i);
              },
            )
          : const SizedBox.shrink(),
      SettingsTab(
        session: widget.session,
        onViewCatalog: () => _openCatalog(),
        onViewOrders: () => setState(() {
          _ordersReady = true;
          _index = 2;
        }),
      ),
    ];

    final onOrders = _index == 2;
    // Settings tab: no bottom nav / pills, back arrow in the app bar instead.
    final onSettings = _index == 3;

    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) setState(() => _index = 0);
      },
      child: Scaffold(
        // Body runs under the floating nav; the nav blurs what is behind it.
        extendBody: true,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight),
          child: ValueListenableBuilder<int>(
            valueListenable: OrdersTab.activeTab,
            builder: (context, tab, _) {
              final fg =
                  onOrders ? OrdersTab.headerForeground(tab) : AppColors.text;
              return AdaptiveAppBar(
                backgroundColor:
                    onOrders ? OrdersTab.headerColor(tab) : AppColors.bg,
                foregroundColor: fg,
                systemOverlayStyle: onOrders && tab == 1
                    ? SystemUiOverlayStyle.light
                    : SystemUiOverlayStyle.dark,
                // Back arrow only on View Orders tab -> goes back to Home.
                leading: (onOrders || onSettings)
                    ? IconButton(
                        tooltip: 'Back',
                        icon: Icon(Icons.arrow_back_rounded, color: fg),
                        onPressed: () => setState(() => _index = 0),
                      )
                    : null,
                titleSpacing: (onOrders || onSettings) ? 0 : 16,
                titleMinWidth: _index == 0 ? 96 : 112,
                actionsWidth: _index == 0 ? (context.isSmallPhone ? 174 : 192) : null,
                title: _buildTitle(fg),
                // Bank card CTA: full label -> "Apply" -> icon, by free space.
                primaryAction: onOrders
                    ? null
                    : AdaptiveHeaderAction(
                        label: 'Apply For Card',
                        shortLabel: 'Apply',
                        icon: Icons.credit_card_rounded,
                        onPressed: _openBankCard,
                      ),
                actions: [
                  if (_index == 0)
                    AiHeaderAssistant(
                      robotSize: context.isSmallPhone ? 34 : 40,
                      fontSize: context.isSmallPhone ? 10 : 11,
                    ),
                  IconButton(
                    tooltip: 'Notifications',
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 40),
                    icon: HugeIcon(
                      icon: HugeIcons.strokeRoundedNotification01,
                      color: fg,
                    ),
                    onPressed: _openNotifications,
                  ),
                ],
              );
            },
          ),
        ),
        // Nav bar sits above the system gesture/3-button bar (SafeArea), so
        // push the pages up by the same inset (body is extended under the nav).
        body: Padding(
          padding: EdgeInsets.only(
            bottom: _navSystemLift(context),
          ),
          child: IndexedStack(index: _index, children: pages),
        ),
        bottomNavigationBar: onSettings
            ? null
            : PillBottomNav(
                onMicTap: _onMicTap,
                above: Row(
                  children: [
                    const Expanded(
                      child: _NavTopPill(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Here is your Order',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.text,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: _NavTopPills.centerGap),
                    Expanded(
                      child: _NavTopPill(
                        onTap: _openTrackOrder,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.local_shipping_outlined,
                                    size: 16, color: AppColors.blue),
                                SizedBox(width: 6),
                                Text(
                                  'Track',
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.blue,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                left: [
                  PillNavItem(
                    label: 'Home',
                    selected: _index == 0,
                    onTap: () => _selectPage(0),
                    icon: (c, s) => HugeIcon(
                        icon: HugeIcons.strokeRoundedHome03,
                        color: c,
                        size: s),
                  ),
                  PillNavItem(
                    label: 'Schemes',
                    selected: _index == 1,
                    onTap: () => _selectPage(1),
                    icon: (c, s) => HugeIcon(
                        icon: HugeIcons.strokeRoundedDiscountTag01,
                        color: c,
                        size: s,
                        strokeWidth: 1.5),
                  ),
                ],
                right: [
                  PillNavItem(
                    // "View Orders" only when the slot is wide enough.
                    label: _navSlot(context) >= 80 ? 'View Orders' : 'Orders',
                    selected: _index == 2,
                    onTap: () => _selectPage(2),
                    icon: (c, s) => HugeIcon(
                        icon: HugeIcons.strokeRoundedShoppingBag01,
                        color: c,
                        size: s,
                        strokeWidth: 1.5),
                  ),
                  PillNavItem(
                    label: 'Settings',
                    selected: _index == 3,
                    onTap: () => _selectPage(3),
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

/// Sizes of the pill containers above the bottom nav.
class _NavTopPills {
  static const double height = 40;
  static const double spacing = 6; // gap between pills and the nav bar
  static const double centerGap = 84; // small gap around the mic bump
  static const double extra = height + spacing;
}

/// Pill-shaped container shown above the bottom nav (content added later).
class _NavTopPill extends StatelessWidget {
  final Widget? child;
  final VoidCallback? onTap;
  const _NavTopPill({this.child, this.onTap});

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(_NavTopPills.height / 2));
    return Material(
      color: AppColors.card,
      elevation: 2,
      shadowColor: const Color(0x33000000),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: AppColors.blue.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: SizedBox(
          height: _NavTopPills.height,
          child: Center(child: child),
        ),
      ),
    );
  }
}