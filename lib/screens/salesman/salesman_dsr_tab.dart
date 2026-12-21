import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/location_tracker.dart';
import '../../core/models.dart';
import '../../widgets/app_widgets.dart';
import 'address_card.dart';
import 'online_toggle.dart';
import 'salesman_daily_visit_section.dart';
import 'salesman_merged_route_screen.dart';
import 'salesman_models.dart';
import 'salesman_retailer_form_section.dart';
import 'salesman_retailer_overview_section.dart';
import 'salesman_service.dart';

/// Sections inside the Salesman DSR tab.
enum DsrSection { dailyVisit, retailerForm, retailerOverview, assignedOutlets }

/// DSR & Assigned Retailers list with Daily Visit, Retailer Form, Assigned
/// Outlets tabs, Merge Addresses route, search, and Online/Offline tracking.
class SalesmanDsrTab extends StatefulWidget {
  final Session session;
  final bool showMergeButton;
  final bool showOnlineBar;
  final bool showDsrTabs;
  final DsrSection initialSection;
  final double bottomPadding;

  const SalesmanDsrTab({
    super.key,
    required this.session,
    this.showMergeButton = true,
    this.showOnlineBar = true,
    this.showDsrTabs = true,
    this.initialSection = DsrSection.dailyVisit,
    this.bottomPadding = 24 + kBottomNavSpace,
  });

  @override
  State<SalesmanDsrTab> createState() => SalesmanDsrTabState();
}

class SalesmanDsrTabState extends State<SalesmanDsrTab> {
  static const int _pageSize = 20;

  final ScrollController _scroll = ScrollController();
  final TextEditingController _searchCtrl = TextEditingController();
  final List<SalesmanAddress> _items = [];
  final List<DsrAssignedTask> _tasks = [];
  final List<DsrVisitEntry> _visits = [];

  late DsrSection _section = widget.initialSection;
  int _page = 1;
  int _total = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  String? _moreError;
  String _query = '';
  bool _merging = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void refreshSilent() {
    if (!_loading && !_loadingMore) _load(silent: true);
  }

  /// Replaces [_tasks] with tasks returned by `v1/salesman/dashboard -> daily_tasks`
  /// while preserving any in-session status changes by task id.
  void syncDashboardTasks(List<DsrAssignedTask> tasks) {
    if (!mounted) return;
    final statusById = {for (final t in _tasks) t.id: t.status};
    setState(() {
      _tasks
        ..clear()
        ..addAll(tasks.map((t) {
          final prev = statusById[t.id];
          return prev != null ? t.copyWith(status: prev) : t;
        }));
    });
  }

  void _onScroll() {
    if (_section != DsrSection.assignedOutlets) return;
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final p = await SalesmanService.getAddresses(page: 1, limit: _pageSize);
      List<DsrAssignedTask>? fetchedTasks;
      try {
        final sid = widget.session.user.id > 0 ? widget.session.user.id : null;
        fetchedTasks = await SalesmanService.getAssignedTasks(salesmanId: sid);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(p.addresses);
        if (fetchedTasks != null && fetchedTasks.isNotEmpty) {
          final statusById = {for (final t in _tasks) t.id: t.status};
          _tasks
            ..clear()
            ..addAll(fetchedTasks.map((t) {
              final prev = statusById[t.id];
              return prev != null && prev.isNotEmpty
                  ? t.copyWith(status: prev)
                  : t;
            }));
        }
        _page = p.page;
        _total = p.total;
        _hasMore = p.hasMore;
        _loading = false;
        _error = null;
        _moreError = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (silent && _items.isNotEmpty) return;
      if (SalesmanService.isFallbackServerError(e)) {
        setState(() {
          _items.clear();
          _page = 1;
          _total = 0;
          _hasMore = false;
          _loading = false;
          _error = null;
        });
        return;
      }
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      if (silent && _items.isNotEmpty) return;
      setState(() {
        _loading = false;
        _error = 'Something went wrong. Please try again.';
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    setState(() {
      _loadingMore = true;
      _moreError = null;
    });
    try {
      final p = await SalesmanService.getAddresses(
        page: _page + 1,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(p.addresses);
        _page = p.page;
        _total = p.total;
        _hasMore = p.hasMore && p.addresses.isNotEmpty;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _moreError = e is ApiException ? e.message : 'Could not load more.';
      });
    }
  }

  Future<void> _mergeAddresses() async {
    if (_merging) return;
    setState(() => _merging = true);
    try {
      final all = await SalesmanService.getAllAddresses();
      if (!mounted) return;
      final withPin = all.where((a) => a.hasLocation).toList();
      if (withPin.isEmpty) {
        showStatus(
          context,
          'No assigned address has a map location.',
          error: true,
        );
        return;
      }
      if (withPin.length < all.length) {
        showStatus(
          context,
          '${all.length - withPin.length} address(es) skipped: no map location.',
        );
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SalesmanMergedRouteScreen(stops: withPin),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showStatus(context, 'Could not merge addresses.', error: true);
    } finally {
      if (mounted) setState(() => _merging = false);
    }
  }

  List<SalesmanAddress> get _filtered {
    if (_query.isEmpty) return _items;
    final q = _query.toLowerCase();
    return _items.where((a) {
      return a.shopName.toLowerCase().contains(q) ||
          a.ownerName.toLowerCase().contains(q) ||
          a.city.toLowerCase().contains(q) ||
          a.areaLocality.toLowerCase().contains(q) ||
          a.contactNumber.toLowerCase().contains(q);
    }).toList();
  }

  double get _todayCollectionTotal =>
      _visits.fold<double>(0, (sum, v) => sum + v.collectionAmount);

  void _recordVisit(DsrVisitEntry entry) {
    setState(() => _visits.insert(0, entry));
  }

  Future<void> _updateTaskStatus(int taskId, String newStatus) async {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx == -1) return;
    final prevStatus = _tasks[idx].status;
    setState(() {
      _tasks[idx] = _tasks[idx].copyWith(status: newStatus);
    });
    try {
      final msg = await SalesmanService.updateTaskStatus(
        taskId: taskId,
        status: newStatus,
      );
      if (mounted) showStatus(context, msg);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        final i = _tasks.indexWhere((t) => t.id == taskId);
        if (i != -1) _tasks[i] = _tasks[i].copyWith(status: prevStatus);
      });
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        final i = _tasks.indexWhere((t) => t.id == taskId);
        if (i != -1) _tasks[i] = _tasks[i].copyWith(status: prevStatus);
      });
      showStatus(context, 'Could not update task status.', error: true);
    }
  }

  Future<void> _handleRetailerFormSubmit(Map<String, dynamic> form) async {
    if (!mounted) return;
    await SalesmanService.submitRetailerForm(form);
    if (!mounted) return;
    showStatus(context, 'Retailer form submitted successfully.');
    await _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    final visible = _filtered;
    final activeSection = widget.showDsrTabs
        ? _section
        : DsrSection.assignedOutlets;

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(pad, 12, pad, widget.bottomPadding),
        children: [
          if (widget.showOnlineBar) ...[
            _statusBanner(),
            const SizedBox(height: 14),
          ],
          if (widget.showDsrTabs) ...[
            _dsrHeader(context),
            const SizedBox(height: 12),
            _dsrTabBar(context),
            const SizedBox(height: 14),
          ],
          if (activeSection == DsrSection.dailyVisit)
            SalesmanDailyVisitSection(
              todayVisitsCount: _visits.length,
              todayCollection: _todayCollectionTotal,
              tasks: _tasks,
              visits: _visits,
              assignedShops: _items,
              onLogVisit: _recordVisit,
              onUpdateTaskStatus: _updateTaskStatus,
            )
          else if (activeSection == DsrSection.retailerForm)
            SalesmanRetailerFormSection(
              session: widget.session,
              onSubmitForm: _handleRetailerFormSubmit,
            )
          else if (activeSection == DsrSection.retailerOverview)
            SalesmanRetailerOverviewSection(
              session: widget.session,
              visits: _visits,
            )
          else ...[
            _searchBar(),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Assigned Outlets',
                    style: TextStyle(
                      fontSize: context.fit(17),
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ),
                if (!_loading)
                  Text(
                    '$_total total',
                    style: TextStyle(
                      fontSize: context.fit(13),
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              _message(
                icon: Icons.cloud_off_outlined,
                text: _error!,
                actionLabel: 'Retry',
                onAction: _load,
              )
            else if (_items.isEmpty)
              _message(
                icon: Icons.inbox_outlined,
                text: 'No address assigned yet.\nYour salesman leader will assign addresses to you.',
                actionLabel: 'Refresh',
                onAction: _load,
              )
            else ...[
              if (widget.showMergeButton) _mergeButton(),
              if (visible.isEmpty)
                _message(
                  icon: Icons.search_off_rounded,
                  text: 'No outlets match "$_query".',
                  actionLabel: 'Clear Search',
                  onAction: () {
                    _searchCtrl.clear();
                    setState(() => _query = '');
                  },
                )
              else
                for (var i = 0; i < visible.length; i++)
                  AddressCard(item: visible[i], index: i + 1),
              if (_loadingMore)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                ),
              if (_moreError != null)
                _message(
                  icon: Icons.error_outline,
                  text: _moreError!,
                  actionLabel: 'Try again',
                  onAction: _loadMore,
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _dsrHeader(BuildContext context) {
    final title = _section == DsrSection.assignedOutlets
        ? 'Assigned Outlets'
        : 'Daily Visit & Retailer Form';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Dashboard  /  Retailer Form Entry',
          style: TextStyle(
            fontSize: context.fit(12),
            fontWeight: FontWeight.w500,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(
              Icons.assignment_outlined,
              size: context.fit(20),
              color: AppColors.blue,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: context.fit(18),
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _dsrTabBar(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DsrTabButton(
            label: 'Daily Visit',
            icon: Icons.assignment_outlined,
            selected: _section == DsrSection.dailyVisit,
            onTap: () => setState(() => _section = DsrSection.dailyVisit),
          ),
          const SizedBox(width: 8),
          _DsrTabButton(
            label: 'Retailer Form',
            icon: Icons.description_outlined,
            selected: _section == DsrSection.retailerForm,
            onTap: () => setState(() => _section = DsrSection.retailerForm),
          ),
          const SizedBox(width: 8),
          _DsrTabButton(
            label: 'Retailer\nOverview',
            icon: Icons.bar_chart_rounded,
            selected: _section == DsrSection.retailerOverview,
            onTap: () => setState(() => _section = DsrSection.retailerOverview),
          ),
        ],
      ),
    );
  }

  Widget _statusBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.green.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.directions_walk_rounded,
              color: AppColors.green,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ValueListenableBuilder<bool>(
              valueListenable: LocationTracker.online,
              builder: (_, on, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    on ? 'Duty Active' : 'Duty Offline',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    on
                        ? 'Live GPS tracking is enabled'
                        : 'Switch online to start route tracking',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          const OnlineToggle(),
        ],
      ),
    );
  }

  Widget _searchBar() {
    return TextField(
      controller: _searchCtrl,
      onChanged: (v) => setState(() => _query = v.trim()),
      style: const TextStyle(fontSize: 14, color: AppColors.text),
      decoration: inputDecoration(
        hint: 'Search shop, owner, city or mobile...',
        suffix: _query.isEmpty
            ? const Icon(Icons.search_rounded, size: 20, color: AppColors.muted)
            : IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () {
                  _searchCtrl.clear();
                  setState(() => _query = '');
                },
              ),
      ),
    );
  }

  Widget _mergeButton() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: SizedBox(
      width: double.infinity,
      height: 46,
      child: FilledButton.icon(
        onPressed: _merging ? null : _mergeAddresses,
        icon: _merging
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.alt_route),
        label: Text(_merging ? 'Merging...' : 'Merge Addresses'),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.green,
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    ),
  );

  Widget _message({
    required IconData icon,
    required String text,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          Icon(icon, size: 44, color: AppColors.muted),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              height: 1.4,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}

class _DsrTabButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _DsrTabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.text;
    return Expanded(
      child: Material(
        color: selected ? AppColors.blue : AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? AppColors.blue : AppColors.border),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 16, color: fg),
                    const SizedBox(width: 5),
                    Text(
                      label,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: context.fit(12.5),
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                        color: fg,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
