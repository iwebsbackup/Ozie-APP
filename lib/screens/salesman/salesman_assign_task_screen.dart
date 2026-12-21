import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../widgets/app_widgets.dart';
import '../salesman_leader/salesman_leader_models.dart';
import '../salesman_leader/weekly_route_assign_view.dart';
import 'salesman_models.dart';
import 'salesman_service.dart';

/// Assign Tasks (Weekly Route Plan / Geo & Beat Routing) screen for the
/// Salesman panel (`POST v1/team-leader/assign-tasks`).
class SalesmanAssignTaskScreen extends StatelessWidget {
  final Session session;
  final List<SalesmanAddress>? initialRetailers;
  final List<LeaderTask>? initialTasks;
  final WeeklyRouteSubmitFn? onSubmitWeeklyRoute;
  final WeeklyTaskStatusUpdaterFn? onUpdateTaskStatus;
  final bool enableMapWidget;

  const SalesmanAssignTaskScreen({
    super.key,
    required this.session,
    this.initialRetailers,
    this.initialTasks,
    this.onSubmitWeeklyRoute,
    this.onUpdateTaskStatus,
    this.enableMapWidget = true,
  });

  @override
  Widget build(BuildContext context) {
    final sid = session.user.id > 0 ? session.user.id : 0;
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
        showSalesmanPicker: false,
        fixedSalesmanId: sid,
        fixedSalesmanName: session.user.displayName,
        initialRetailers: initialRetailers,
        initialTasks: initialTasks,
        enableMapWidget: enableMapWidget,
        loadRetailers: ({int? salesmanId}) => SalesmanService.getAllAddresses(),
        loadTasks: ({int? salesmanId, String? weekSelection}) async {
          final items = await SalesmanService.getAssignedTasks(
            salesmanId: sid > 0 ? sid : null,
          );
          return [
            for (final t in items)
              LeaderTask(
                id: t.id,
                salesmanId: sid,
                salesmanName: session.user.displayName,
                shopName: t.shopName,
                title: t.title,
                priority: t.priority,
                status: t.status,
                dueDate: t.dueDate,
                notes: t.notes,
              ),
          ];
        },
        onSubmitWeeklyRoute: ({
          required salesmanId,
          required weekSelection,
          required days,
          shopNames = const {},
        }) {
          if (onSubmitWeeklyRoute != null) {
            return onSubmitWeeklyRoute!(
              salesmanId: salesmanId,
              weekSelection: weekSelection,
              days: days,
              shopNames: shopNames,
            );
          }
          return SalesmanService.assignWeeklyRoute(
            salesmanId: salesmanId > 0 ? salesmanId : null,
            weekSelection: weekSelection,
            days: days,
            shopNames: shopNames,
          );
        },
        onUpdateTaskStatus:
            onUpdateTaskStatus ?? SalesmanService.updateTaskStatus,
        onSuccessPop: () {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop(true);
          }
        },
      ),
    );
  }
}
