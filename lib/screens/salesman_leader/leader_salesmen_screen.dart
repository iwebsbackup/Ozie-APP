import 'dart:async';

import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../distributor/distributor_widgets.dart' show StatusPill;
import '../distributor/manage/manage_models.dart';
import '../salesman/salesman_service.dart';
import 'leader_assign_task_screen.dart';
import 'leader_salesman_detail_screen.dart';
import 'leader_salesman_form_sheet.dart';
import 'salesman_leader_service.dart';

typedef LeaderSalesmenLoader = Future<SalesmanPage> Function({
  int page,
  int limit,
  String search,
  String status,
});

/// Manage Salesmen & Salesman Details screen for the Salesman Leader.
class LeaderSalesmenScreen extends StatefulWidget {
  final SalesmanPage? initialPage;
  final LeaderSalesmenLoader? loader;
  final LeaderSalesmanDetailLoader? detailLoader;
  final LeaderSaveSalesmanFn? onSaveSalesman;
  final bool embedded;

  const LeaderSalesmenScreen({
    super.key,
    this.initialPage,
    this.loader,
    this.detailLoader,
    this.onSaveSalesman,
    this.embedded = false,
  });

  @override
  State<LeaderSalesmenScreen> createState() => LeaderSalesmenScreenState();
}

class LeaderSalesmenScreenState extends State<LeaderSalesmenScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  bool _searching = false;

  SalesmanPage? _page;
  bool _loading = true;
  String? _error;
  String _status = 'all';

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
      final res = await (widget.loader ?? SalesmanLeaderService.getSalesmen)(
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
      if (SalesmanService.isFallbackServerError(e) && _page == null) {
        setState(() {
          _page = const SalesmanPage();
          _error = null;
          _loading = false;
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
        _error = 'Could not load salesmen.';
        _loading = false;
      });
    }
  }

  void refreshSilent() => _load(silent: true);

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

  Future<void> _call(String mobile) async {
    final clean = mobile.trim();
    if (clean.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: clean);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _openForm([SalesmanItem? salesman]) async {
    final saved = await showLeaderSalesmanFormSheet(
      context,
      salesman: salesman,
      onSave: widget.onSaveSalesman,
    );
    if (saved && mounted) {
      await _load(silent: true);
    }
  }

  Future<void> _openDetails(SalesmanItem salesman) async {
    final modified = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => LeaderSalesmanDetailScreen(
          salesmanId: salesman.id,
          initialSalesman: salesman,
          loader: widget.detailLoader,
          onSaveSalesman: widget.onSaveSalesman,
        ),
      ),
    );
    if (modified == true && mounted) {
      await _load(silent: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _page;
    final items = p?.items ?? const <SalesmanItem>[];

    final body = _loading && p == null
        ? const Center(child: CircularProgressIndicator())
        : _error != null && p == null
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
                    24 +
                        (widget.embedded
                            ? kBottomNavSpace
                            : MediaQuery.paddingOf(context).bottom),
                  ),
                  children: [
                    if (widget.embedded) ...[
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _searchCtrl,
                              onChanged: _onSearchChanged,
                              textInputAction: TextInputAction.search,
                              decoration: inputDecoration(
                                hint: 'Search salesman name, mobile, city',
                              ).copyWith(
                                prefixIcon: const Icon(
                                  Icons.search_rounded,
                                  color: AppColors.muted,
                                  size: 20,
                                ),
                                suffixIcon: _searchCtrl.text.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.close_rounded,
                                            size: 18),
                                        onPressed: () {
                                          _debounce?.cancel();
                                          _searchCtrl.clear();
                                          _load();
                                        },
                                      )
                                    : null,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: 'Add Salesman',
                            onPressed: () => _openForm(),
                            icon: const Icon(Icons.person_add_alt_1_outlined),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    Row(
                      children: [
                        _StatBox(
                          label: 'Total',
                          value: '${p?.teamTotal ?? items.length}',
                          color: AppColors.blue,
                        ),
                        const SizedBox(width: 8),
                        _StatBox(
                          label: 'Active',
                          value: '${p?.active ?? 0}',
                          color: AppColors.successText,
                        ),
                        const SizedBox(width: 8),
                        _StatBox(
                          label: 'Inactive',
                          value: '${p?.inactive ?? 0}',
                          color: AppColors.muted,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        for (final opt in const [
                          ('all', 'All'),
                          ('active', 'Active'),
                          ('inactive', 'Inactive'),
                        ]) ...[
                          _StatusChip(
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
                    const SizedBox(height: 14),
                    if (items.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 36),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Column(
                          children: [
                            Icon(Icons.people_outline_rounded,
                                size: 40, color: AppColors.muted),
                            SizedBox(height: 10),
                            Text(
                              'No salesmen found.',
                              style: TextStyle(
                                  fontSize: 14.5, color: AppColors.muted),
                            ),
                          ],
                        ),
                      )
                    else
                      for (final s in items)
                        _SalesmanCard(
                          salesman: s,
                          onTap: () => _openDetails(s),
                          onEdit: () => _openForm(s),
                          onCall: () => _call(s.mobile),
                          onAssignTask: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => LeaderAssignTaskScreen(
                                preselectedSalesman: s,
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              );

    if (widget.embedded) return body;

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
                  hintText: 'Search name, mobile, city',
                  hintStyle: TextStyle(fontSize: 15, color: AppColors.muted),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              )
            : const Text(
                'Salesmen',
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
            tooltip: 'Add Salesman',
            icon: const Icon(Icons.person_add_alt_1_outlined,
                color: AppColors.blue),
            onPressed: () => _openForm(),
          ),
        ],
      ),
      body: body,
    );
  }
}

class _StatBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _StatBox({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _StatusChip({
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

class _SalesmanCard extends StatelessWidget {
  final SalesmanItem salesman;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onCall;
  final VoidCallback onAssignTask;

  const _SalesmanCard({
    required this.salesman,
    required this.onTap,
    required this.onEdit,
    required this.onCall,
    required this.onAssignTask,
  });

  @override
  Widget build(BuildContext context) {
    final active = salesman.status.toLowerCase() != 'inactive';
    final statusColor = active ? AppColors.successText : AppColors.muted;
    final locationParts = [
      if (salesman.city.isNotEmpty) salesman.city,
      if (salesman.state.isNotEmpty) salesman.state,
    ].join(', ');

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
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: AppColors.green.withValues(alpha: 0.12),
                      child: Text(
                        salesman.name.isEmpty
                            ? '?'
                            : salesman.name[0].toUpperCase(),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.successText,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            salesman.name.isEmpty
                                ? 'Salesman #${salesman.id}'
                                : salesman.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                          if (salesman.mobile.isNotEmpty ||
                              locationParts.isNotEmpty)
                            Text(
                              [
                                if (salesman.mobile.isNotEmpty) salesman.mobile,
                                if (locationParts.isNotEmpty) locationParts,
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                    StatusPill(
                      label: salesman.status.isEmpty
                          ? 'Active'
                          : '${salesman.status[0].toUpperCase()}${salesman.status.substring(1)}',
                      color: statusColor,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _MiniBadge('${salesman.assignedRetailers} Retailers'),
                    _MiniBadge('${salesman.todayVisits} Visits Today'),
                    _MiniBadge(
                      '${formatInr(salesman.todayCollections, decimals: false)} Collected',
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
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                    if (salesman.mobile.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: onCall,
                        icon: const Icon(Icons.call_outlined, size: 16),
                        label: const Text('Call'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.text,
                          side: const BorderSide(color: AppColors.border),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    OutlinedButton.icon(
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.blue,
                        side: const BorderSide(color: AppColors.border),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: onAssignTask,
                      icon: const Icon(Icons.event_available_outlined, size: 16),
                      label: const Text('Assign Task'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.blue,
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

class _MiniBadge extends StatelessWidget {
  final String text;
  const _MiniBadge(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: AppColors.muted,
        ),
      ),
    );
  }
}
