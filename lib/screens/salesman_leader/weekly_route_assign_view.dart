import 'package:material_ui/material_ui.dart';
// import 'package:mappls_gl/mappls_gl.dart'; // MAPPLS removed
import '../../core/map_stub.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../distributor/distributor_widgets.dart' show StatusPill, kAmber;
import '../distributor/manage/manage_models.dart';
import '../salesman/salesman_models.dart';
import 'salesman_leader_models.dart';

enum WeeklyRouteTab { planRoute, today, completed, mapView }

typedef WeeklyRouteSubmitFn = Future<String> Function({
  required int salesmanId,
  required String weekSelection,
  required List<WeeklyBeatDayInput> days,
  Map<int, String> shopNames,
});

typedef WeeklyTasksLoaderFn = Future<List<LeaderTask>> Function({
  int? salesmanId,
  String? weekSelection,
});

typedef WeeklyRetailersLoaderFn = Future<List<SalesmanAddress>> Function({
  int? salesmanId,
});

typedef WeeklyTaskStatusUpdaterFn = Future<String> Function({
  required int taskId,
  required String status,
});

/// Shared 4-tab Weekly Route Plan ("Geo & Beat Routing") view used by both
/// Team Leader (`LeaderAssignTaskScreen`) and Salesman (`SalesmanAssignTaskScreen`).
class WeeklyRouteAssignView extends StatefulWidget {
  final bool showSalesmanPicker;
  final int? fixedSalesmanId;
  final String? fixedSalesmanName;
  final SalesmanItem? preselectedSalesman;
  final List<SalesmanItem>? initialSalesmen;
  final List<SalesmanAddress>? initialRetailers;
  final List<LeaderTask>? initialTasks;
  final Future<List<SalesmanItem>> Function()? loadSalesmen;
  final WeeklyRetailersLoaderFn loadRetailers;
  final WeeklyTasksLoaderFn loadTasks;
  final WeeklyRouteSubmitFn onSubmitWeeklyRoute;
  final WeeklyTaskStatusUpdaterFn onUpdateTaskStatus;
  final VoidCallback? onSuccessPop;
  final bool enableMapWidget;

  const WeeklyRouteAssignView({
    super.key,
    this.showSalesmanPicker = true,
    this.fixedSalesmanId,
    this.fixedSalesmanName,
    this.preselectedSalesman,
    this.initialSalesmen,
    this.initialRetailers,
    this.initialTasks,
    this.loadSalesmen,
    required this.loadRetailers,
    required this.loadTasks,
    required this.onSubmitWeeklyRoute,
    required this.onUpdateTaskStatus,
    this.onSuccessPop,
    this.enableMapWidget = true,
  });

  @override
  State<WeeklyRouteAssignView> createState() => _WeeklyRouteAssignViewState();
}

class _WeeklyRouteAssignViewState extends State<WeeklyRouteAssignView> {
  WeeklyRouteTab _tab = WeeklyRouteTab.planRoute;

  List<SalesmanItem> _salesmen = [];
  List<SalesmanAddress> _retailers = [];
  List<LeaderTask> _tasks = [];
  int? _salesmanId;
  late String _weekSelection = formatIsoWeekSelection(null);

  final List<WeeklyBeatDayInput> _days = WeeklyBeatDayInput.emptyWeek();
  final Map<int, TextEditingController> _notesCtrls = {
    for (final (num, _) in WeeklyBeatDayInput.weekDays)
      num: TextEditingController(),
  };
  final Set<int> _expandedDays = {1}; // Monday expanded by default

  bool _loading = true;
  bool _tasksLoading = false;
  bool _submitting = false;
  final Set<int> _updatingTaskIds = <int>{};
  int? _mapDayFilter; // null = all days

  MapplsMapController? _mapCtrl;
  bool _mapStyleReady = false;
  final List<Circle> _mapCircles = [];
  final List<Symbol> _mapLabels = [];
  Line? _mapLine;

  @override
  void initState() {
    super.initState();
    _salesmanId = widget.fixedSalesmanId ?? widget.preselectedSalesman?.id;
    final hasInitOptions =
        (!widget.showSalesmanPicker || widget.initialSalesmen != null) &&
            widget.initialRetailers != null;
    if (hasInitOptions) {
      _salesmen = widget.initialSalesmen ?? const [];
      if (widget.preselectedSalesman != null &&
          !_salesmen.any((s) => s.id == widget.preselectedSalesman!.id)) {
        _salesmen = [widget.preselectedSalesman!, ..._salesmen];
      }
      _retailers = widget.initialRetailers ?? const [];
      _tasks = widget.initialTasks ?? const [];
      _salesmanId ??= _salesmen.isNotEmpty ? _salesmen.first.id : null;
      _loading = false;
    } else {
      _loadInitial();
    }
  }

  @override
  void dispose() {
    for (final c in _notesCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() => _loading = true);
    var salesmen = widget.initialSalesmen ?? <SalesmanItem>[];
    if (widget.showSalesmanPicker && widget.initialSalesmen == null) {
      try {
        salesmen = await (widget.loadSalesmen?.call() ?? Future.value(const []));
      } catch (_) {}
    }
    if (widget.preselectedSalesman != null &&
        !salesmen.any((s) => s.id == widget.preselectedSalesman!.id)) {
      salesmen = [widget.preselectedSalesman!, ...salesmen];
    }
    final activeSid = widget.fixedSalesmanId ??
        _salesmanId ??
        (salesmen.isNotEmpty ? salesmen.first.id : null);

    var retailers = widget.initialRetailers ?? <SalesmanAddress>[];
    if (widget.initialRetailers == null) {
      try {
        retailers = await widget.loadRetailers(salesmanId: activeSid);
      } catch (_) {}
    }

    var tasks = widget.initialTasks ?? <LeaderTask>[];
    if (widget.initialTasks == null) {
      try {
        tasks = await widget.loadTasks(
          salesmanId: activeSid,
          weekSelection: _weekSelection,
        );
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _salesmen = salesmen;
      _retailers = retailers;
      _tasks = tasks;
      _salesmanId = activeSid;
      _loading = false;
    });
  }

  Future<void> _onSalesmanChanged(int? sid) async {
    setState(() {
      _salesmanId = sid;
      if (widget.initialRetailers == null) {
        for (var i = 0; i < _days.length; i++) {
          _days[i] = _days[i].copyWith(retailerIds: const []);
        }
      }
    });
    if (sid == null || sid <= 0) return;
    await Future.wait([
      if (widget.initialRetailers == null)
        widget.loadRetailers(salesmanId: sid).then((r) {
          if (mounted && _salesmanId == sid) {
            setState(() => _retailers = r);
          }
        }).catchError((_) {}),
      if (widget.initialTasks == null) _refreshTasks(salesmanId: sid),
    ]);
  }

  Future<void> _refreshTasks({int? salesmanId}) async {
    if (widget.initialTasks != null) return;
    setState(() => _tasksLoading = true);
    try {
      final list = await widget.loadTasks(
        salesmanId: salesmanId ?? _salesmanId,
        weekSelection: _weekSelection,
      );
      if (!mounted) return;
      setState(() {
        _tasks = list;
        _tasksLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _tasksLoading = false);
    }
  }

  void _shiftWeek(int deltaWeeks) {
    final monday = isoWeekMonday(_weekSelection);
    final next = monday.add(Duration(days: deltaWeeks * 7));
    setState(() {
      _weekSelection = formatIsoWeekSelection(_ymd(next));
    });
    _refreshTasks();
  }

  Future<void> _pickWeekDate() async {
    final initial = isoWeekMonday(_weekSelection);
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1, 1, 1),
      lastDate: DateTime(now.year + 2, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() {
        _weekSelection = formatIsoWeekSelection(_ymd(picked));
      });
      _refreshTasks();
    }
  }

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _weekLabel(String isoWeek) {
    final m = RegExp(r'^(\d{4})-W(\d{2})$').firstMatch(isoWeek);
    if (m == null) return isoWeek;
    final weekNo = int.tryParse(m.group(2)!) ?? 1;
    return 'Week $weekNo, ${m.group(1)}';
  }

  String _weekRangeLabel(String isoWeek) {
    final mon = isoWeekMonday(isoWeek);
    final sun = mon.add(const Duration(days: 6));
    return '${formatDate(_ymd(mon))} – ${formatDate(_ymd(sun))} · $isoWeek';
  }

  int get _selectedDaysCount =>
      _days.where((d) => d.retailerIds.isNotEmpty).length;

  int get _selectedShopsCount =>
      _days.fold<int>(0, (sum, d) => sum + d.retailerIds.length);

  Future<void> _openMultiShopPicker(int dayIndex) async {
    final day = _days[dayIndex];
    if (_retailers.isEmpty) {
      showStatus(
        context,
        'No retailers available for this salesman.',
        error: true,
      );
      return;
    }
    final picked = await showModalBottomSheet<List<int>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _MultiShopPickerSheet(
        dayName: day.dayName,
        retailers: _retailers,
        initialSelected: day.retailerIds,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _days[dayIndex] = _days[dayIndex].copyWith(retailerIds: picked);
    });
    _redrawMapOverlays();
  }

  Future<void> _submit() async {
    final sid = widget.fixedSalesmanId ?? _salesmanId ?? 0;
    if (widget.showSalesmanPicker && sid <= 0) {
      showStatus(context, 'Please select a salesman.', error: true);
      return;
    }
    if (_selectedShopsCount == 0) {
      showStatus(
        context,
        'Please select at least one shop for a beat day.',
        error: true,
      );
      return;
    }

    final daysWithNotes = <WeeklyBeatDayInput>[
      for (final d in _days)
        d.copyWith(notes: _notesCtrls[d.dayNumber]?.text.trim() ?? ''),
    ];
    final shopNames = <int, String>{
      for (final r in _retailers)
        if (r.retailerId > 0) r.retailerId: r.shopName,
    };

    setState(() => _submitting = true);
    try {
      final msg = await widget.onSubmitWeeklyRoute(
        salesmanId: sid,
        weekSelection: _weekSelection,
        days: daysWithNotes,
        shopNames: shopNames,
      );
      if (!mounted) return;
      showStatus(context, msg);
      if (widget.onSuccessPop != null) {
        widget.onSuccessPop!();
      } else {
        await _refreshTasks();
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showStatus(context, 'Could not assign weekly route.', error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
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
              const Text(
                'Update Task Status',
                style: TextStyle(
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
    setState(() => _updatingTaskIds.add(task.id));
    try {
      final msg = await widget.onUpdateTaskStatus(
        taskId: task.id,
        status: selected,
      );
      if (!mounted) return;
      setState(() {
        _tasks = _tasks
            .map((t) => t.id == task.id ? t.copyWith(status: selected) : t)
            .toList();
      });
      showStatus(context, msg);
    } on ApiException catch (e) {
      if (!mounted) return;
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showStatus(context, 'Could not update task status.', error: true);
    } finally {
      if (mounted) setState(() => _updatingTaskIds.remove(task.id));
    }
  }

  List<LeaderTask> get _todayTasks {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return _tasks.where((t) {
      if (t.status == 'completed') return false;
      final d = t.dueDate;
      if (d == null) return true;
      return DateTime(d.year, d.month, d.day) == today;
    }).toList();
  }

  List<LeaderTask> get _completedTasks =>
      _tasks.where((t) => t.status == 'completed').toList();

  List<_MapStop> get _mapStops {
    final byId = {for (final r in _retailers) r.retailerId: r};
    final out = <_MapStop>[];

    // 1. Include shops selected in Plan Route (filtered by day if chosen)
    for (final d in _days) {
      if (_mapDayFilter != null && d.dayNumber != _mapDayFilter) continue;
      for (final rid in d.retailerIds) {
        final shop = byId[rid];
        if (shop != null && shop.hasLocation) {
          out.add(_MapStop(dayLabel: d.dayName, shop: shop));
        }
      }
    }
    if (out.isNotEmpty) return out;

    // 2. Fallback to all mapped assigned retailers for the selected salesman
    for (final r in _retailers) {
      if (r.hasLocation) {
        out.add(_MapStop(dayLabel: 'Assigned', shop: r));
      }
    }
    return out;
  }

  Future<void> _redrawMapOverlays() async {
    final c = _mapCtrl;
    if (c == null || !_mapStyleReady) return;

    for (final x in _mapCircles) {
      try {
        await c.removeCircle(x);
      } catch (_) {}
    }
    for (final x in _mapLabels) {
      try {
        await c.removeSymbol(x);
      } catch (_) {}
    }
    if (_mapLine != null) {
      try {
        await c.removeLine(_mapLine!);
      } catch (_) {}
      _mapLine = null;
    }
    _mapCircles.clear();
    _mapLabels.clear();

    final stops = _mapStops;
    if (stops.isEmpty) return;

    final pts = <LatLng>[];
    for (var i = 0; i < stops.length; i++) {
      final s = stops[i].shop;
      final ll = LatLng(s.latitude, s.longitude);
      pts.add(ll);
      _mapCircles.add(await c.addCircle(CircleOptions(
        geometry: ll,
        circleRadius: i == 0 ? 11 : 9,
        circleColor: i == 0 ? '#1B8F3A' : '#2563EB',
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 2.5,
      )));
      _mapLabels.add(await c.addSymbol(SymbolOptions(
        geometry: ll,
        textField: '${i + 1}. ${s.shopName}',
        textSize: 11.5,
        textOffset: const Offset(0, 1.7),
      )));
    }
    if (pts.length >= 2) {
      _mapLine = await c.addLine(LineOptions(
        geometry: pts,
        lineColor: '#2563EB',
        lineWidth: 3.5,
        lineOpacity: 0.85,
      ));
    }
    if (pts.length == 1) {
      await c.animateCamera(CameraUpdate.newLatLngZoom(pts.first, 14));
    } else {
      var minLat = pts.first.latitude, maxLat = pts.first.latitude;
      var minLng = pts.first.longitude, maxLng = pts.first.longitude;
      for (final p in pts) {
        if (p.latitude < minLat) minLat = p.latitude;
        if (p.latitude > maxLat) maxLat = p.latitude;
        if (p.longitude < minLng) minLng = p.longitude;
        if (p.longitude > maxLng) maxLng = p.longitude;
      }
      await c.animateCamera(CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(minLat, minLng),
          northeast: LatLng(maxLat, maxLng),
        ),
        left: 48,
        right: 48,
        top: 48,
        bottom: 48,
      ));
    }
  }

  Future<void> _openExternalMap(SalesmanAddress shop) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${shop.latitude},${shop.longitude}',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      children: [
        Container(
          width: double.infinity,
          color: AppColors.card,
          padding: EdgeInsets.fromLTRB(
            context.pagePad,
            10,
            context.pagePad,
            12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Dashboard  /  Weekly Route Plan',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 6),
              const Row(
                children: [
                  Icon(Icons.map_outlined, size: 20, color: AppColors.blue),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Geo & Beat Routing',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _tabPill(
                      tab: WeeklyRouteTab.planRoute,
                      icon: Icons.add_circle_outline_rounded,
                      label: 'Plan Route',
                    ),
                    const SizedBox(width: 8),
                    _tabPill(
                      tab: WeeklyRouteTab.today,
                      icon: Icons.calendar_today_outlined,
                      label: 'Today',
                      count: _todayTasks.length,
                    ),
                    const SizedBox(width: 8),
                    _tabPill(
                      tab: WeeklyRouteTab.completed,
                      icon: Icons.check_circle_outline_rounded,
                      label: 'Completed',
                      count: _completedTasks.length,
                    ),
                    const SizedBox(width: 8),
                    _tabPill(
                      tab: WeeklyRouteTab.mapView,
                      icon: Icons.alt_route_rounded,
                      label: 'Map View',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.border),
        Expanded(
          child: switch (_tab) {
            WeeklyRouteTab.planRoute => _buildPlanRouteTab(),
            WeeklyRouteTab.today => _buildTasksListTab(
                tasks: _todayTasks,
                emptyTitle: 'No tasks scheduled for today.',
                emptyIcon: Icons.today_outlined,
              ),
            WeeklyRouteTab.completed => _buildTasksListTab(
                tasks: _completedTasks,
                emptyTitle: 'No completed tasks yet.',
                emptyIcon: Icons.check_circle_outline_rounded,
              ),
            WeeklyRouteTab.mapView => _buildMapViewTab(),
          },
        ),
      ],
    );
  }

  Widget _tabPill({
    required WeeklyRouteTab tab,
    required IconData icon,
    required String label,
    int count = 0,
  }) {
    final selected = _tab == tab;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        setState(() => _tab = tab);
        if (tab == WeeklyRouteTab.mapView) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _redrawMapOverlays());
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.blue.withValues(alpha: 0.12) : AppColors.bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.blue.withValues(alpha: 0.35) : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? AppColors.blue : AppColors.muted,
            ),
            const SizedBox(width: 6),
            Text(
              count > 0 ? '$label ($count)' : label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? AppColors.blue : AppColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlanRouteTab() {
    final monday = isoWeekMonday(_weekSelection);

    return ListView(
      padding: EdgeInsets.fromLTRB(
        context.pagePad,
        14,
        context.pagePad,
        28 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.showSalesmanPicker) ...[
                _fieldLabel('SELECT SALESMAN *'),
                const SizedBox(height: 6),
                DropdownButtonFormField<int>(
                  initialValue: _salesmanId,
                  isExpanded: true,
                  decoration: inputDecoration(
                    hint: _salesmen.isEmpty
                        ? 'No salesmen available'
                        : 'Choose a salesman...',
                  ),
                  items: _salesmen
                      .map(
                        (s) => DropdownMenuItem<int>(
                          value: s.id,
                          child: Text(
                            s.name.isEmpty ? 'Salesman #${s.id}' : s.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _onSalesmanChanged,
                ),
                const SizedBox(height: 14),
              ] else if ((widget.fixedSalesmanName ?? '').isNotEmpty) ...[
                _fieldLabel('SALESMAN'),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  decoration: BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    widget.fixedSalesmanName!,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              _fieldLabel('SELECT WEEK *'),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.inputBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Previous week',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _shiftWeek(-1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: _pickWeekDate,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              _weekLabel(_weekSelection),
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text,
                              ),
                            ),
                            Text(
                              _weekRangeLabel(_weekSelection),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Pick date',
                      visualDensity: VisualDensity.compact,
                      onPressed: _pickWeekDate,
                      icon: const Icon(
                        Icons.calendar_today_outlined,
                        size: 18,
                        color: AppColors.muted,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next week',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _shiftWeek(1),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  const Icon(
                    Icons.event_note_outlined,
                    size: 18,
                    color: AppColors.blue,
                  ),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'Assign Beat Days',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                  if (_selectedShopsCount > 0)
                    StatusPill(
                      label: '$_selectedDaysCount d · $_selectedShopsCount shops',
                      color: AppColors.blue,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < _days.length; i++)
                _buildDayCard(i, monday.add(Duration(days: i))),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: _submitting ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.blue,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline_rounded, size: 18),
                  label: Text(
                    _selectedShopsCount > 0
                        ? 'Assign Weekly Route ($_selectedDaysCount days · $_selectedShopsCount shops)'
                        : 'Assign Weekly Route',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDayCard(int index, DateTime dayDate) {
    final day = _days[index];
    final expanded = _expandedDays.contains(day.dayNumber);
    final byId = {for (final r in _retailers) r.retailerId: r};
    final selectedShops = [
      for (final rid in day.retailerIds)
        if (byId.containsKey(rid)) byId[rid]!,
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.bg.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: day.retailerIds.isNotEmpty
              ? AppColors.blue.withValues(alpha: 0.4)
              : AppColors.border,
        ),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              setState(() {
                if (expanded) {
                  _expandedDays.remove(day.dayNumber);
                } else {
                  _expandedDays.add(day.dayNumber);
                }
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.blue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.calendar_view_day_outlined,
                      size: 16,
                      color: AppColors.blue,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${day.dayName} · ${formatDate(_ymd(dayDate))}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                  if (day.retailerIds.isNotEmpty) ...[
                    StatusPill(
                      label:
                          '${day.retailerIds.length} ${day.retailerIds.length == 1 ? 'shop' : 'shops'}',
                      color: AppColors.blue,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppColors.muted,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            const Divider(height: 1, color: AppColors.border),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _openMultiShopPicker(index),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.storefront_outlined,
                            size: 18,
                            color: AppColors.blue,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              day.retailerIds.isEmpty
                                  ? 'Select shops for ${day.dayName}'
                                  : '${day.retailerIds.length} shop(s) selected',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: day.retailerIds.isEmpty
                                    ? FontWeight.w500
                                    : FontWeight.w700,
                                color: day.retailerIds.isEmpty
                                    ? AppColors.muted
                                    : AppColors.text,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.checklist_rounded,
                            size: 18,
                            color: AppColors.blue,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (selectedShops.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final shop in selectedShops)
                          InputChip(
                            label: Text(
                              shop.shopName.isNotEmpty
                                  ? shop.shopName
                                  : 'Retailer #${shop.retailerId}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            backgroundColor: AppColors.card,
                            side: const BorderSide(color: AppColors.border),
                            visualDensity: VisualDensity.compact,
                            onDeleted: () {
                              final next = List<int>.from(day.retailerIds)
                                ..remove(shop.retailerId);
                              setState(() {
                                _days[index] = day.copyWith(retailerIds: next);
                              });
                              _redrawMapOverlays();
                            },
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _fieldLabel('PRIORITY'),
                            const SizedBox(height: 4),
                            DropdownButtonFormField<String>(
                              initialValue: day.priority,
                              isExpanded: true,
                              decoration: inputDecoration(),
                              items: const [
                                DropdownMenuItem(
                                    value: 'high', child: Text('High')),
                                DropdownMenuItem(
                                    value: 'medium', child: Text('Medium')),
                                DropdownMenuItem(
                                    value: 'low', child: Text('Low')),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() {
                                    _days[index] = day.copyWith(priority: v);
                                  });
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _fieldLabel('NOTES (OPTIONAL)'),
                            const SizedBox(height: 4),
                            TextField(
                              controller: _notesCtrls[day.dayNumber],
                              decoration: inputDecoration(
                                hint: 'Instructions...',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTasksListTab({
    required List<LeaderTask> tasks,
    required String emptyTitle,
    required IconData emptyIcon,
  }) {
    if (_tasksLoading && tasks.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      onRefresh: () => _refreshTasks(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          context.pagePad,
          14,
          context.pagePad,
          28 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (tasks.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 36),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  Icon(emptyIcon, size: 40, color: AppColors.muted),
                  const SizedBox(height: 10),
                  Text(
                    emptyTitle,
                    style: const TextStyle(
                      fontSize: 14.5,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            )
          else
            for (final t in tasks) _taskCard(t),
        ],
      ),
    );
  }

  Widget _taskCard(LeaderTask task) {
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
    final updating = _updatingTaskIds.contains(task.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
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
          if (task.salesmanName.isNotEmpty || task.shopName.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              [
                if (task.salesmanName.isNotEmpty) task.salesmanName,
                if (task.shopName.isNotEmpty) task.shopName,
              ].join(' · '),
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          ],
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
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: updating ? null : () => _openStatusPicker(task),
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
          ),
        ],
      ),
    );
  }

  Widget _buildMapViewTab() {
    final stops = _mapStops;
    final hasRouteSelection = _selectedShopsCount > 0;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        context.pagePad,
        14,
        context.pagePad,
        28 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (hasRouteSelection) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _dayFilterChip(null, 'All Days'),
                const SizedBox(width: 8),
                for (final d in _days)
                  if (d.retailerIds.isNotEmpty) ...[
                    _dayFilterChip(d.dayNumber, d.dayName.substring(0, 3)),
                    const SizedBox(width: 8),
                  ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (stops.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 36),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: const Column(
              children: [
                Icon(Icons.location_off_outlined,
                    size: 40, color: AppColors.muted),
                SizedBox(height: 10),
                Text(
                  'No GPS coordinates found for selected shops.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14.5, color: AppColors.muted),
                ),
              ],
            ),
          )
        else ...[
          if (widget.enableMapWidget)
            Container(
              height: 300,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: MapplsMap(
                initialCameraPosition: CameraPosition(
                  target: LatLng(
                    stops.first.shop.latitude,
                    stops.first.shop.longitude,
                  ),
                  zoom: 12.5,
                ),
                onMapCreated: (c) => _mapCtrl = c,
                onStyleLoadedCallback: () {
                  _mapStyleReady = true;
                  _redrawMapOverlays();
                },
              ),
            ),
          if (widget.enableMapWidget) const SizedBox(height: 14),
          Text(
            'Route Stops (${stops.length})',
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < stops.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: AppColors.blue.withValues(alpha: 0.12),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.blue,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                stops[i].shop.shopName.isNotEmpty
                                    ? stops[i].shop.shopName
                                    : 'Shop #${stops[i].shop.retailerId}',
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text,
                                ),
                              ),
                            ),
                            StatusPill(
                              label: stops[i].dayLabel,
                              color: AppColors.blue,
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          stops[i].shop.displayAddress,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Open in Maps',
                    icon: const Icon(
                      Icons.directions_outlined,
                      color: AppColors.blue,
                    ),
                    onPressed: () => _openExternalMap(stops[i].shop),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _dayFilterChip(int? dayNum, String label) {
    final selected = _mapDayFilter == dayNum;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () {
        setState(() => _mapDayFilter = dayNum);
        _redrawMapOverlays();
      },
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

  Widget _fieldLabel(String text) => Text(
        text,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
          color: AppColors.muted,
        ),
      );
}

class _MapStop {
  final String dayLabel;
  final SalesmanAddress shop;
  const _MapStop({required this.dayLabel, required this.shop});
}

class _MultiShopPickerSheet extends StatefulWidget {
  final String dayName;
  final List<SalesmanAddress> retailers;
  final List<int> initialSelected;

  const _MultiShopPickerSheet({
    required this.dayName,
    required this.retailers,
    required this.initialSelected,
  });

  @override
  State<_MultiShopPickerSheet> createState() => _MultiShopPickerSheetState();
}

class _MultiShopPickerSheetState extends State<_MultiShopPickerSheet> {
  final _searchCtrl = TextEditingController();
  late final Set<int> _selected = Set<int>.from(widget.initialSelected);
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<SalesmanAddress> get _filtered {
    if (_query.isEmpty) return widget.retailers;
    final q = _query.toLowerCase();
    return widget.retailers.where((r) {
      return r.shopName.toLowerCase().contains(q) ||
          r.city.toLowerCase().contains(q) ||
          r.areaLocality.toLowerCase().contains(q) ||
          r.fullAddress.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _filtered;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Select Shops for ${widget.dayName}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        for (final r in visible) {
                          if (r.retailerId > 0) _selected.add(r.retailerId);
                        }
                      });
                    },
                    child: const Text('Select All'),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _selected.clear()),
                    child: const Text('Clear'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v.trim()),
                decoration: inputDecoration(
                  hint: 'Search shop, area, city...',
                ).copyWith(
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: visible.isEmpty
                  ? const Center(
                      child: Text(
                        'No matching shops found.',
                        style: TextStyle(color: AppColors.muted),
                      ),
                    )
                  : ListView.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: AppColors.border),
                      itemBuilder: (_, i) {
                        final r = visible[i];
                        final checked = _selected.contains(r.retailerId);
                        return CheckboxListTile(
                          value: checked,
                          activeColor: AppColors.blue,
                          title: Text(
                            r.shopName.isNotEmpty
                                ? r.shopName
                                : 'Retailer #${r.retailerId}',
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.text,
                            ),
                          ),
                          subtitle: Text(
                            r.displayAddress,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                          onChanged: (v) {
                            setState(() {
                              if (v == true) {
                                _selected.add(r.retailerId);
                              } else {
                                _selected.remove(r.retailerId);
                              }
                            });
                          },
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                height: 46,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.blue,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () =>
                      Navigator.of(context).pop(_selected.toList()),
                  child: Text(
                    'Done (${_selected.length} selected)',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
