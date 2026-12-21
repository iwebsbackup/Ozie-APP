import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

import '../../widgets/app_widgets.dart';
import '../distributor/manage/manage_models.dart';
import '../salesman/salesman_models.dart';
import 'salesman_leader_models.dart';
import 'salesman_leader_service.dart';
import 'weekly_route_assign_view.dart';

/// Assign Tasks (Weekly Route Plan / Geo & Beat Routing) screen for the
/// Salesman Leader.
class LeaderAssignTaskScreen extends StatelessWidget {
  final SalesmanItem? preselectedSalesman;
  final List<SalesmanItem>? initialSalesmen;
  final List<SalesmanAddress>? initialRetailers;
  final List<LeaderTask>? initialTasks;
  final WeeklyRouteSubmitFn? onSubmitWeeklyRoute;
  final WeeklyTaskStatusUpdaterFn? onUpdateTaskStatus;
  final bool enableMapWidget;

  const LeaderAssignTaskScreen({
    super.key,
    this.preselectedSalesman,
    this.initialSalesmen,
    this.initialRetailers,
    this.initialTasks,
    this.onSubmitWeeklyRoute,
    this.onUpdateTaskStatus,
    this.enableMapWidget = true,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text(
          'Assign Tasks',
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
      ),
      body: WeeklyRouteAssignView(
        showSalesmanPicker: true,
        preselectedSalesman: preselectedSalesman,
        initialSalesmen: initialSalesmen,
        initialRetailers: initialRetailers,
        initialTasks: initialTasks,
        enableMapWidget: enableMapWidget,
        loadSalesmen: () async =>
            (await SalesmanLeaderService.getSalesmen(limit: 100)).items,
        loadRetailers: ({int? salesmanId}) => SalesmanLeaderService.getRetailers(
          limit: 200,
          salesmanId: salesmanId,
        ),
        loadTasks: ({int? salesmanId, String? weekSelection}) async =>
            (await SalesmanLeaderService.getTasks(
              limit: 100,
              salesmanId: salesmanId,
            ))
                .tasks,
        onSubmitWeeklyRoute:
            onSubmitWeeklyRoute ?? SalesmanLeaderService.assignWeeklyRoute,
        onUpdateTaskStatus:
            onUpdateTaskStatus ?? SalesmanLeaderService.updateTaskStatus,
        onSuccessPop: () {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop(true);
          }
        },
      ),
    );
  }
}
