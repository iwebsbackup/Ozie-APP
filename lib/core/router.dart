import 'package:material_ui/material_ui.dart';

import '../screens/distributor/distributor_shell.dart';
import '../screens/generic_home_screen.dart';
import '../screens/main_shell.dart';
import '../screens/manufacturer/manufacturer_shell.dart';
import '../screens/login_screen.dart';
import '../screens/role_selection_screen.dart';
import '../screens/salesman/salesman_shell.dart';
import '../screens/salesman_leader/salesman_leader_shell.dart';
import '../screens/test/distributor_test_screen.dart';
import '../screens/test/retailer_test_screen.dart';
import '../screens/wait_for_approval_screen.dart';
import 'auth_service.dart';
import 'debug_log.dart';
import 'models.dart';
import 'push_service.dart';
import 'test_mode.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// Logs route transitions (push / pop / replace) into [DebugLog].
class DebugNavigatorObserver extends NavigatorObserver {
  String _name(Route<dynamic>? route) {
    if (route == null) return 'none';
    final n = route.settings.name;
    if (n != null && n.isNotEmpty) return n;
    return route.runtimeType.toString();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    DebugLog.log(
      'push ${_name(route)} (from ${_name(previousRoute)})',
      tag: 'NAV',
    );
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    DebugLog.log(
      'replace ${_name(oldRoute)} -> ${_name(newRoute)}',
      tag: 'NAV',
    );
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    DebugLog.log(
      'pop ${_name(route)} -> ${_name(previousRoute)}',
      tag: 'NAV',
    );
  }
}

/// User types that already have a dedicated dashboard in the app.
const Set<String> kDedicatedDashboards = {'retailer'};

Widget screenFor(Session s) {
  final type = (s.user.userType ?? '').toLowerCase();
  final isLeader = type == 'sales_team_leader' ||
      type == 'salesman_leader' ||
      type == 'team_leader';
  PushService.notificationsRoute = (type == 'salesman' || isLeader)
      ? 'v1/salesman/notifications'
      : 'v1/retailer/notifications';

  switch (s.nextScreen) {
    case 'wait_for_approval':
      return WaitForApprovalScreen(session: s);
    case 'role_selection':
      return RoleSelectionScreen(session: s);
    case 'dashboard':
    default:
      // Test mode: bare test homes (quick actions only, no bottom menu).
      if (TestMode.enabled.value) {
        if (type == 'retailer') return RetailerTestHome(session: s);
        if (type == 'distributor') return DistributorTestHome(session: s);
      }
      // Dedicated screen exists -> use it. Otherwise generic home.
      if (kDedicatedDashboards.contains(type)) return MainShell(session: s);
      if (isLeader) return SalesmanLeaderShell(session: s);
      if (type == 'salesman') return SalesmanShell(session: s);
      if (type == 'distributor') return DistributorShell(session: s);
      if (type == 'manufacturer') return ManufacturerShell(session: s);
      return GenericHomeScreen(session: s);
  }
}

void goToSession(BuildContext context, Session s) {
  final target = screenFor(s);
  DebugLog.log(
    'goToSession -> ${target.runtimeType} (type=${s.user.userType}, next=${s.nextScreen})',
    tag: 'NAV',
  );
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => target),
    (route) => false,
  );
}

void goToLogin(BuildContext context) {
  PushService.notificationsRoute = 'v1/retailer/notifications';
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
    (route) => false,
  );
}

Future<void> logoutAndGoToLogin(BuildContext context) async {
  await AuthService.logout();
  if (!context.mounted) return;
  goToLogin(context);
}