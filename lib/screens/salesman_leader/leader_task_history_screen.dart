import 'dart:async';

import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../distributor/distributor_widgets.dart' show StatusPill, kAmber;
import '../distributor/manage/manage_widgets.dart';
import '../salesman/salesman_service.dart';
import 'leader_assign_task_screen.dart';
import 'salesman_leader_models.dart';
import 'salesman_leader_service.dart';

typedef LeaderTasksLoader = Future<LeaderTaskPage> Function({
  int page,
  int limit,
  String search,
  String status,
  String priority,
  int? salesmanId,
});

typedef LeaderTaskStatusUpdater = Future<String> Function({
  required int taskId,
  required String status,
});

/// Task History (Salesman Tasks) screen for the Salesman Leader.
class LeaderTaskHistoryScreen extends StatefulWidget {
  final LeaderTaskPage? initialPage;
  final LeaderTasksLoader? loader;
  final LeaderTaskStatusUpdater? onUpdateStatus;

  const LeaderTaskHistoryScreen({
    super.key,
    this.initialPage,
    this.loader,
    this.onUpdateStatus,
  });

  @override
  State<LeaderTaskHistoryScreen> createState() =>
      _LeaderTaskHistoryScreenState();
}

class _LeaderTaskHistoryScreenState extends State<LeaderTaskHistoryScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  bool _searching = false;

  LeaderTaskPage? _page;
  bool _loading = true;
  String? _error;
  String _status = 'all';
  final Set<int> _updatingTaskIds = <int>{};

  @override
  void initState() {
    super.initState();
    if (widget.initialPage != null) {
      _page = widget.initialPage;
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = _page == null;
        _error = null;
      });
    }
    try {
      final res = await (widget.loader ?? SalesmanLeaderService.getTasks)(
        page: 1,
        limit: 50,
        search: _searchCtrl.text.trim(),
        status: _status == 'all' ? '' : _status,
      );
      if (!mounted) return;
      setState(() {
        _page = res;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (SalesmanService.isFallbackServerError(e)) {
        setState(() {
          _page = const LeaderTaskPage();
          _loading = false;
          _error = null;
        });
        return;
      }
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load task history.';
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _load());
  }

  void _toggleSearch() {
    final had = _searchCtrl.text.isNotEmpty;
    setState(() => _searching = !_searching);
    if (!_searching && had) {
      _debounce?.cancel();
      _searchCtrl.clear();
      _load();
    }
  }

  Future<void> _openAssign() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const LeaderAssignTaskScreen()),
    );
    if (created == true && mounted) _load(silent: true);
  }

  Future<void> _openTaskDetails(LeaderTask task) async {
    await showManageSheet<void>(
      context,
      title: task.title,
      child: _TaskDetailSheet(
        task: task,
        onUpdateStatus: () {
          Navigator.of(context).pop();
          _openStatusPicker(task);
        },
      ),
    );
  }

  Future<void> _openStatusPicker(LeaderTask task) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Update Task Status',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                task.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              for (final opt in const [
                ('pending', 'Pending', kAmber),
                ('in_progress', 'In Progress', AppColors.blue),
                ('completed', 'Completed', AppColors.successText),
              ])
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  leading: Icon(
                    task.status == opt.$1
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: opt.$3,
                  ),
                  title: Text(
                    opt.$2,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                  trailing: task.status == opt.$1
                      ? StatusPill(label: 'Current', color: opt.$3)
                      : null,
                  onTap: () => Navigator.of(ctx).pop(opt.$1),
                ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || selected == task.status || !mounted) return;
    await _updateStatus(task, selected);
  }

  Future<void> _updateStatus(LeaderTask task, String newStatus) async {
    setState(() => _updatingTaskIds.add(task.id));
    try {
      final msg =
          await (widget.onUpdateStatus ?? SalesmanLeaderService.updateTaskStatus)(
        taskId: task.id,
        status: newStatus,
      );
      if (!mounted) return;
      final current = _page;
      if (current != null) {
        final updatedTasks = current.tasks
            .map((t) => t.id == task.id ? t.copyWith(status: newStatus) : t)
            .where((t) => _status == 'all' || t.status == _status)
            .toList();
        setState(() {
          _page = LeaderTaskPage(
            tasks: updatedTasks,
            page: current.page,
            totalPages: current.totalPages,
            total: current.total,
          );
        });
      }
      showStatus(context, msg);
    } on ApiException catch (e) {
      if (!mounted) return;
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showStatus(context, 'Could not update task status.', error: true);
    } finally {
      if (mounted) {
        setState(() => _updatingTaskIds.remove(task.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tasks = _page?.tasks ?? const <LeaderTask>[];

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
        title: _searching
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                style: const TextStyle(fontSize: 16, color: AppColors.text),
                decoration: const InputDecoration(
                  hintText: 'Search task, salesman, shop',
                  hintStyle: TextStyle(fontSize: 15, color: AppColors.muted),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              )
            : const Text(
                'Task History',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
        actions: [
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search',
            icon: Icon(
              _searching ? Icons.close_rounded : Icons.search_rounded,
              color: AppColors.text,
            ),
            onPressed: _toggleSearch,
          ),
          IconButton(
            tooltip: 'Assign Task',
            icon: const Icon(Icons.add_rounded, color: AppColors.blue),
            onPressed: _openAssign,
          ),
        ],
      ),
      body: _loading && _page == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _page == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_rounded,
                            size: 40, color: AppColors.muted),
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.dangerText),
                        ),
                        const SizedBox(height: 14),
                        FilledButton(
                            onPressed: _load, child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _load(silent: true),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      context.pagePad,
                      14,
                      context.pagePad,
                      24 + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final opt in const [
                              ('all', 'All'),
                              ('pending', 'Pending'),
                              ('in_progress', 'In Progress'),
                              ('completed', 'Completed'),
                            ]) ...[
                              _Chip(
                                label: opt.$2,
                                selected: _status == opt.$1,
                                onTap: () {
                                  setState(() => _status = opt.$1);
                                  _load();
                                },
                              ),
                              const SizedBox(width: 8),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (tasks.isEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 36),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            children: [
                              const Icon(Icons.checklist_rounded,
                                  size: 40, color: AppColors.muted),
                              const SizedBox(height: 10),
                              const Text(
                                'No salesman tasks found.',
                                style: TextStyle(
                                    fontSize: 14.5, color: AppColors.muted),
                              ),
                              const SizedBox(height: 14),
                              FilledButton.icon(
                                onPressed: _openAssign,
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('Assign New Task'),
                              ),
                            ],
                          ),
                        )
                      else
                        for (final t in tasks)
                          _TaskCard(
                            task: t,
                            updating: _updatingTaskIds.contains(t.id),
                            onViewDetails: () => _openTaskDetails(t),
                            onUpdateStatus: () => _openStatusPicker(t),
                          ),
                    ],
                  ),
                ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.blue : AppColors.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.blue : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.text,
          ),
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  final LeaderTask task;
  final bool updating;
  final VoidCallback onViewDetails;
  final VoidCallback onUpdateStatus;

  const _TaskCard({
    required this.task,
    required this.updating,
    required this.onViewDetails,
    required this.onUpdateStatus,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (task.status) {
      'completed' => AppColors.successText,
      'in_progress' => AppColors.blue,
      _ => kAmber,
    };
    final priorityColor = switch (task.priority) {
      'high' => AppColors.dangerText,
      'low' => AppColors.muted,
      _ => kAmber,
    };
    final statusLabel = task.status
        .split('_')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
    final dueLabel = task.dueDate == null
        ? ''
        : formatDate(task.dueDate!.toIso8601String());

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onViewDetails,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        task.title,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(label: statusLabel, color: statusColor),
                  ],
                ),
                const SizedBox(height: 6),
                if (task.salesmanName.isNotEmpty || task.shopName.isNotEmpty)
                  Text(
                    [
                      if (task.salesmanName.isNotEmpty) task.salesmanName,
                      if (task.shopName.isNotEmpty) task.shopName,
                    ].join(' · '),
                    style: const TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                if (task.notes.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    task.notes,
                    style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    StatusPill(
                      label: '${task.priority.toUpperCase()} PRIORITY',
                      color: priorityColor,
                    ),
                    const Spacer(),
                    if (dueLabel.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.calendar_today_outlined,
                              size: 13, color: AppColors.muted),
                          const SizedBox(width: 4),
                          Text(
                            dueLabel,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.end,
                    children: [
                      OutlinedButton.icon(
                        onPressed: onViewDetails,
                        icon: const Icon(Icons.visibility_outlined, size: 16),
                        label: const Text('View Details'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.text,
                          side: const BorderSide(color: AppColors.border),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: updating ? null : onUpdateStatus,
                        icon: updating
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.sync_rounded, size: 16),
                        label: Text(updating ? 'Updating...' : 'Update Status'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.blue,
                          side: const BorderSide(color: AppColors.border),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskDetailSheet extends StatelessWidget {
  final LeaderTask task;
  final VoidCallback onUpdateStatus;

  const _TaskDetailSheet({
    required this.task,
    required this.onUpdateStatus,
  });

  static const _handledKeys = {
    'id',
    'task_id',
    'salesman_id',
    'assigned_to',
    'salesman_name',
    'assigned_to_name',
    'assignee_name',
    'retailer_id',
    'vendor_id',
    'shop_name',
    'retailer_name',
    'outlet_name',
    'customer_name',
    'title',
    'task_title',
    'subject',
    'task_name',
    'purpose',
    'name',
    'priority',
    'task_priority',
    'status',
    'task_status',
    'due_date',
    'task_date',
    'scheduled_date',
    'visit_date',
    'notes',
    'description',
    'remarks',
    'created_at',
    'assigned_at',
  };

  String _titleCase(String raw) => raw
      .split('_')
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (task.status) {
      'completed' => AppColors.successText,
      'in_progress' => AppColors.blue,
      _ => kAmber,
    };
    final priorityColor = switch (task.priority) {
      'high' => AppColors.dangerText,
      'low' => AppColors.muted,
      _ => kAmber,
    };
    final dueLabel = task.dueDate == null
        ? ''
        : formatDate(task.dueDate!.toIso8601String());

    final extraEntries = task.raw.entries.where((e) {
      if (_handledKeys.contains(e.key)) return false;
      final v = e.value;
      if (v == null || v is Map || v is List) return false;
      return '$v'.trim().isNotEmpty;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            StatusPill(label: _titleCase(task.status), color: statusColor),
            StatusPill(
              label: '${task.priority.toUpperCase()} PRIORITY',
              color: priorityColor,
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (task.id > 0) InfoRow('Task ID', '#${task.id}'),
        InfoRow('Title', task.title),
        InfoRow('Salesman', task.salesmanName),
        if (task.salesmanId > 0) InfoRow('Salesman ID', '#${task.salesmanId}'),
        InfoRow('Shop / outlet', task.shopName),
        if (task.retailerId > 0) InfoRow('Retailer ID', '#${task.retailerId}'),
        InfoRow('Due date', dueLabel),
        InfoRow('Created at', task.createdAt),
        InfoRow('Notes', task.notes),
        if (extraEntries.isNotEmpty) ...[
          const Divider(height: 22, color: AppColors.border),
          const Text(
            'ADDITIONAL DETAILS',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 6),
          for (final e in extraEntries)
            InfoRow(_titleCase(e.key), '${e.value}'.trim()),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 46,
          child: FilledButton.icon(
            onPressed: onUpdateStatus,
            icon: const Icon(Icons.sync_rounded, size: 18),
            label: const Text('Update Status'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.blue),
          ),
        ),
      ],
    );
  }
}
