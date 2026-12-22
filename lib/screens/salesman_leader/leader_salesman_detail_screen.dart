import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../distributor/distributor_widgets.dart' show StatusPill;
import '../distributor/manage/manage_models.dart';
import '../distributor/manage/manage_widgets.dart';
import 'leader_assign_task_screen.dart';
import 'leader_report_screen.dart';
import 'leader_salesman_form_sheet.dart';
import 'salesman_leader_models.dart';
import 'salesman_leader_service.dart';

typedef LeaderSalesmanDetailLoader = Future<LeaderSalesmanDetail> Function(
    int salesmanId);

/// Salesman Details screen (`GET v1/leader/salesman`), with Edit
/// (`POST v1/leader/salesman`) and Assign Task actions.
class LeaderSalesmanDetailScreen extends StatefulWidget {
  final int salesmanId;
  final SalesmanItem? initialSalesman;
  final LeaderSalesmanDetail? initialDetail;
  final LeaderSalesmanDetailLoader? loader;
  final LeaderSaveSalesmanFn? onSaveSalesman;

  const LeaderSalesmanDetailScreen({
    super.key,
    required this.salesmanId,
    this.initialSalesman,
    this.initialDetail,
    this.loader,
    this.onSaveSalesman,
  });

  @override
  State<LeaderSalesmanDetailScreen> createState() =>
      _LeaderSalesmanDetailScreenState();
}

class _LeaderSalesmanDetailScreenState
    extends State<LeaderSalesmanDetailScreen> {
  LeaderSalesmanDetail? _detail;
  bool _loading = true;
  String? _error;
  bool _modified = false;
  late String _dateFrom;
  late String _dateTo;

  static String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _dateFrom = _fmtDate(DateTime(now.year, now.month, 1));
    _dateTo = _fmtDate(DateTime(now.year, now.month + 1, 0));
    if (widget.initialDetail != null) {
      _detail = widget.initialDetail;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = _detail == null;
        _error = null;
      });
    }
    try {
      final res = widget.loader != null
          ? await widget.loader!(widget.salesmanId)
          : await SalesmanLeaderService.getSalesmanDetails(
              widget.salesmanId,
              dateFrom: _dateFrom,
              dateTo: _dateTo,
            );
      if (!mounted) return;
      setState(() {
        _detail = res;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_detail == null && widget.initialSalesman != null) {
          _detail = LeaderSalesmanDetail(salesman: widget.initialSalesman!);
        }
        if (_detail == null) _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_detail == null && widget.initialSalesman != null) {
          _detail = LeaderSalesmanDetail(salesman: widget.initialSalesman!);
        }
        if (_detail == null) _error = 'Could not load salesman details.';
      });
    }
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final current =
        DateTime.tryParse(isFrom ? _dateFrom : _dateTo) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null || !mounted) return;
    final formatted = _fmtDate(picked);
    setState(() {
      if (isFrom) {
        _dateFrom = formatted;
        final toDate = DateTime.tryParse(_dateTo);
        if (toDate != null && toDate.isBefore(picked)) {
          _dateTo = formatted;
        }
      } else {
        _dateTo = formatted;
        final fromDate = DateTime.tryParse(_dateFrom);
        if (fromDate != null && picked.isBefore(fromDate)) {
          _dateFrom = formatted;
        }
      }
      _loading = true;
    });
    await _load(silent: true);
  }

  Future<void> _call(String mobile) async {
    final clean = mobile.trim();
    if (clean.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: clean);
    try {
      await launchUrl(uri);
    } catch (_) {
      if (mounted) showStatus(context, 'Could not open dialer.', error: true);
    }
  }

  Future<void> _openEdit(SalesmanItem salesman) async {
    final updated = await showLeaderSalesmanFormSheet(
      context,
      salesman: salesman,
      onSave: widget.onSaveSalesman,
    );
    if (updated && mounted) {
      _modified = true;
      await _load(silent: true);
    }
  }

  bool _hasApiReportData(LeaderSalesmanDetail d) =>
      d.salesmanId > 0 ||
      d.profile.id > 0 ||
      !d.leader.isEmpty ||
      !d.period.isEmpty ||
      d.today.date.isNotEmpty ||
      d.retailers.items.isNotEmpty ||
      d.distributors.items.isNotEmpty ||
      d.visits.items.isNotEmpty ||
      d.visits.summary.isNotEmpty ||
      d.orders.items.isNotEmpty ||
      d.retailerForms.items.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    final s = d?.salesman;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.of(context).pop(_modified);
      },
      child: Scaffold(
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
            onPressed: () => Navigator.of(context).pop(_modified),
          ),
          title: const Text(
            'Salesman Details',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          actions: [
            if (s != null)
              IconButton(
                tooltip: 'Edit Salesman',
                icon: const Icon(Icons.edit_outlined, color: AppColors.blue),
                onPressed: () => _openEdit(s),
              ),
          ],
        ),
        body: _loading && d == null
            ? const Center(child: CircularProgressIndicator())
            : _error != null && d == null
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
                        28 + MediaQuery.paddingOf(context).bottom,
                      ),
                      children: [
                        if (_hasApiReportData(d!)) ...[
                          if (widget.loader == null) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: ReportDatePickChip(
                                    label: 'Date From',
                                    value: _dateFrom,
                                    onTap: () => _pickDate(isFrom: true),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ReportDatePickChip(
                                    label: 'Date To',
                                    value: _dateTo,
                                    onTap: () => _pickDate(isFrom: false),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (_loading) ...[
                            const LinearProgressIndicator(minHeight: 2.5),
                            const SizedBox(height: 10),
                          ],
                          SalesmanApiReportView(detail: d),
                        ] else ...[
                          _profileHeader(s!),
                          const SizedBox(height: 14),
                          _metricsGrid(s, d),
                          const SizedBox(height: 14),
                          _infoCard(s, d),
                          if (d.recentTasks.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            _recentTasksCard(d.recentTasks),
                          ],
                        ],
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            if (s!.mobile.isNotEmpty) ...[
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _call(s.mobile),
                                  icon: const Icon(Icons.call_outlined, size: 18),
                                  label: const Text('Call'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.text,
                                    side: const BorderSide(
                                        color: AppColors.border),
                                    minimumSize: const Size(0, 46),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _openEdit(s),
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                label: const Text('Edit'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.blue,
                                  side: const BorderSide(color: AppColors.blue),
                                  minimumSize: const Size(0, 46),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => LeaderAssignTaskScreen(
                                      preselectedSalesman: s,
                                    ),
                                  ),
                                ),
                                icon: const Icon(
                                    Icons.event_available_outlined,
                                    size: 18),
                                label: const Text('Assign Task'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.blue,
                                  minimumSize: const Size(0, 46),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _profileHeader(SalesmanItem s) {
    final active = s.status.toLowerCase() != 'inactive';
    final statusColor = active ? AppColors.successText : AppColors.muted;
    final statusLabel = s.status.isEmpty
        ? 'Active'
        : '${s.status[0].toUpperCase()}${s.status.substring(1)}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: AppColors.green.withValues(alpha: 0.12),
            backgroundImage:
                s.photoUrl.isNotEmpty ? NetworkImage(s.photoUrl) : null,
            child: s.photoUrl.isEmpty
                ? Text(
                    s.name.isEmpty ? '?' : s.name[0].toUpperCase(),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.successText,
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.name.isEmpty ? 'Salesman #${s.id}' : s.name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
                if (s.code.isNotEmpty || s.postName.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    [s.code, s.postName]
                        .where((e) => e.isNotEmpty)
                        .join(' · '),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.muted,
                    ),
                  ),
                ],
                if (s.place.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    s.place,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          StatusPill(label: statusLabel, color: statusColor),
        ],
      ),
    );
  }

  Widget _metricsGrid(SalesmanItem s, LeaderSalesmanDetail d) {
    Widget stat(String label, String value, Color color) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        );

    return Column(
      children: [
        Row(
          children: [
            stat('Retailers', '${s.assignedRetailers}', AppColors.blue),
            const SizedBox(width: 8),
            stat('Visits Today', '${s.todayVisits}', const Color(0xFFF59E0B)),
            const SizedBox(width: 8),
            stat(
              'Collected',
              formatInr(s.todayCollections, decimals: false),
              AppColors.successText,
            ),
          ],
        ),
        if (d.totalVisits > 0 ||
            d.totalOrders > 0 ||
            d.totalCollections > 0 ||
            d.pendingTasks > 0) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              stat('Total Visits', '${d.totalVisits}', AppColors.blue),
              const SizedBox(width: 8),
              stat('Total Orders', '${d.totalOrders}', const Color(0xFF7C3AED)),
              const SizedBox(width: 8),
              stat('Pending Tasks', '${d.pendingTasks}', const Color(0xFFEF4444)),
            ],
          ),
        ],
      ],
    );
  }

  Widget _infoCard(SalesmanItem s, LeaderSalesmanDetail d) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'PROFILE & TERRITORY',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 8),
          InfoRow('Salesman ID', s.code.isNotEmpty ? s.code : '#${s.id}'),
          InfoRow('Designation', s.postName),
          InfoRow('Mobile', s.mobile),
          InfoRow('Email', s.email),
          InfoRow('Address', s.address),
          InfoRow('City', s.city),
          InfoRow('State', s.state),
          InfoRow('Pincode', d.pincode),
          InfoRow('Beat route', s.beatRoute),
          InfoRow('Route days', s.routeDays),
          InfoRow(
            'App login',
            s.hasLoggedIn ? 'Logged in before' : 'Never logged in',
          ),
          if (d.lastActive.isNotEmpty) InfoRow('Last active', d.lastActive),
          if (d.totalCollections > 0)
            InfoRow(
              'Total collections',
              formatInr(d.totalCollections, decimals: false),
              color: AppColors.successText,
              bold: true,
            ),
        ],
      ),
    );
  }

  Widget _recentTasksCard(List<LeaderTask> tasks) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'RECENT TASKS',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < tasks.length; i++) ...[
            if (i > 0) const Divider(height: 16, color: AppColors.border),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tasks[i].title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text,
                        ),
                      ),
                      if (tasks[i].shopName.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          tasks[i].shopName,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(
                  label: tasks[i]
                      .status
                      .split('_')
                      .map((w) => w.isEmpty
                          ? w
                          : '${w[0].toUpperCase()}${w.substring(1)}')
                      .join(' '),
                  color: tasks[i].status == 'completed'
                      ? AppColors.successText
                      : (tasks[i].status == 'in_progress'
                          ? AppColors.blue
                          : const Color(0xFFB45309)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
