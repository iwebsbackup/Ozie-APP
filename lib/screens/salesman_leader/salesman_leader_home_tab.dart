import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/location_tracker.dart';
import '../../core/models.dart';
import '../../widgets/app_widgets.dart';
import '../orderbox_screen.dart';
import 'leader_assign_task_screen.dart';
import 'leader_live_track_screen.dart';
import 'leader_review_forms_screen.dart';
import 'leader_salesmen_screen.dart';
import 'leader_task_history_screen.dart';
import 'salesman_leader_models.dart';
import 'salesman_leader_service.dart';

/// Salesman Leader Home Tab:
///   1. Location prompt banner (when location tracking is off)
///   2. 6-card Quick Action grid (Live Track, Salesmen, Assign Tasks, DSR Visit,
///      Task History, Review Forms)
///   3. Today's Overview (Visits, Orders, Collection)
///   4. AI Voice Ordering banner
class SalesmanLeaderHomeTab extends StatefulWidget {
  final Session session;
  final VoidCallback onOpenDsr;
  final VoidCallback? onOpenVoiceOrder;
  final ValueChanged<LeaderDashboardData>? onDashboardLoaded;
  final LeaderDashboardData? initialDashboard;
  final Future<LeaderDashboardData> Function()? loader;

  const SalesmanLeaderHomeTab({
    super.key,
    required this.session,
    required this.onOpenDsr,
    this.onOpenVoiceOrder,
    this.onDashboardLoaded,
    this.initialDashboard,
    this.loader,
  });

  @override
  State<SalesmanLeaderHomeTab> createState() => SalesmanLeaderHomeTabState();
}

class SalesmanLeaderHomeTabState extends State<SalesmanLeaderHomeTab> {
  LeaderDashboardData? _dashboard;
  bool _locationDismissed = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _dashboard = widget.initialDashboard;
    if (widget.initialDashboard != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onDashboardLoaded?.call(widget.initialDashboard!);
      });
    } else {
      _load();
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted && _error != null) {
      setState(() => _error = null);
    }
    try {
      final d = await (widget.loader ?? SalesmanLeaderService.getDashboard)();
      if (!mounted) return;
      setState(() {
        _dashboard = d;
        _error = null;
      });
      widget.onDashboardLoaded?.call(d);
    } on ApiException catch (e) {
      if (!mounted) return;
      // Keep the dashboard visible with defaults if leader endpoints are not
      // yet enabled on the server; surface only unexpected errors.
      if (e.statusCode != 404 && e.statusCode != 501 && _dashboard == null) {
        setState(() => _error = e.message);
      }
    } catch (_) {
      // Keep default empty dashboard visible offline.
    }
  }

  void refreshSilent() => _load(silent: true);

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _enableLocation() async {
    final missing = await LocationTracker.goOnline(context);
    if (!mounted) return;
    if (missing != null && missing.isNotEmpty) {
      showStatus(context, missing, error: true);
    } else {
      await LocationTracker.resume();
    }
  }

  void _openVoiceOrder() {
    if (widget.onOpenVoiceOrder != null) {
      widget.onOpenVoiceOrder!();
      return;
    }
    _push(const OrderboxScreen.salesman());
  }

  static String _today() {
    const m = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final n = DateTime.now();
    return '${n.day.toString().padLeft(2, '0')} ${m[n.month - 1]} ${n.year}';
  }

  static String _displayDate(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return _today();
    if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(s)) return formatDate(s);
    return s;
  }

  List<_LeaderAction> _actions(int pendingForms) => [
        _LeaderAction(
          title: 'Live Track',
          subtitle: 'Salesman Tracking',
          icon: Icons.location_on_outlined,
          color: const Color(0xFF2F6BFF),
          onTap: () => _push(const LeaderLiveTrackScreen()),
        ),
        _LeaderAction(
          title: 'Salesmen',
          subtitle: 'Manage Salesman',
          icon: Icons.people_outline_rounded,
          color: const Color(0xFF10B981),
          onTap: () => _push(const LeaderSalesmenScreen()),
        ),
        _LeaderAction(
          title: 'Assign Tasks',
          subtitle: 'Plan Visits',
          icon: Icons.event_available_outlined,
          color: const Color(0xFFF59E0B),
          onTap: () async {
            final created = await Navigator.of(context).push<bool>(
              MaterialPageRoute<bool>(
                builder: (_) => const LeaderAssignTaskScreen(),
              ),
            );
            if (created == true && mounted) refreshSilent();
          },
        ),
        _LeaderAction(
          title: 'DSR Visit',
          subtitle: 'Daily Visit Report',
          icon: Icons.directions_walk_rounded,
          color: const Color(0xFF06B6D4),
          onTap: widget.onOpenDsr,
        ),
        _LeaderAction(
          title: 'Task History',
          subtitle: 'Salesman Tasks',
          icon: Icons.checklist_rounded,
          color: const Color(0xFF7C3AED),
          onTap: () => _push(const LeaderTaskHistoryScreen()),
        ),
        _LeaderAction(
          title: 'Review Forms',
          subtitle: '$pendingForms Pending',
          icon: Icons.assignment_turned_in_outlined,
          color: const Color(0xFFEF4444),
          badgeCount: pendingForms,
          onTap: () async {
            await Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => const LeaderReviewFormsScreen(),
              ),
            );
            if (mounted) refreshSilent();
          },
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    final d = _dashboard ?? const LeaderDashboardData();
    final actions = _actions(d.pendingFormsCount);

    return Column(
      children: [
        _LocationBanner(
          dismissed: _locationDismissed,
          onEnable: _enableLocation,
          onDismiss: () => setState(() => _locationDismissed = true),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _load(silent: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(pad, 14, pad, 24 + kBottomNavSpace),
              children: [
                if (_error != null && _dashboard == null) ...[
                  _errorBanner(_error!),
                  SizedBox(height: context.fit(12)),
                ],
                _quickActionsGrid(actions),
                SizedBox(height: context.fit(16)),
                _todayOverview(d.todayOverview),
                SizedBox(height: context.fit(14)),
                _aiVoiceBanner(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _errorBanner(String message) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.dangerBg.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppColors.dangerText.withValues(alpha: 0.25),
          ),
        ),
        child: Row(
          children: [
            const Icon(Icons.cloud_off_rounded,
                size: 18, color: AppColors.dangerText),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: context.fit(12.5),
                  fontWeight: FontWeight.w600,
                  color: AppColors.dangerText,
                ),
              ),
            ),
            TextButton(
              onPressed: _load,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.dangerText,
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      );

  Widget _quickActionsGrid(List<_LeaderAction> actions) {
    return ResponsiveGrid(
      minTile: 150,
      minColumns: 2,
      maxColumns: 2,
      children: [
        for (final a in actions)
          _Card(
            onTap: a.onTap,
            padding: EdgeInsets.symmetric(
              horizontal: 10,
              vertical: context.fit(18),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: Column(
                    children: [
                      Container(
                        padding: EdgeInsets.all(context.fit(12)),
                        decoration: BoxDecoration(
                          color: a.color.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          a.icon,
                          color: a.color,
                          size: context.fit(26),
                        ),
                      ),
                      SizedBox(height: context.fit(12)),
                      Text(
                        a.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: context.fit(16.5),
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        a.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: context.fit(12.5),
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (a.badgeCount > 0)
                  Positioned(
                    top: -8,
                    right: -2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: a.color,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        a.badgeCount > 99 ? '99+' : '${a.badgeCount}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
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

  Widget _todayOverview(LeaderTodayOverview overview) {
    Widget stat(String value, String label, Color color) => Expanded(
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: context.fit(24),
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: context.fit(12.5),
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        );

    final divider = SizedBox(
      height: context.fit(46),
      child: const VerticalDivider(width: 1, color: AppColors.border),
    );

    return _Card(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                Icons.monitor_heart_outlined,
                size: context.fit(22),
                color: AppColors.blue,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "Today's Overview",
                  style: TextStyle(
                    fontSize: context.fit(16.5),
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 12,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _displayDate(overview.date),
                      style: TextStyle(
                        fontSize: context.fit(12),
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: AppColors.border),
          ),
          Row(
            children: [
              stat('${overview.visitsCount}', 'VISITS', AppColors.blue),
              divider,
              stat(
                '${overview.ordersCount}',
                'ORDERS',
                const Color(0xFFF59E0B),
              ),
              divider,
              stat(
                formatInr(overview.collectionAmount, decimals: false),
                'COLLECTION',
                AppColors.green,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _aiVoiceBanner() {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _openVoiceOrder,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome,
                            size: 13,
                            color: Color(0xFF0284C7),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'AI VOICE ORDERING',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                              color: Color(0xFF0284C7),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Order Fast with AI Voice Ordering',
                      style: TextStyle(
                        fontSize: context.fit(15.5),
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tap to speak & book orders via OrderBox',
                      style: TextStyle(
                        fontSize: context.fit(12.5),
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0F172A), Color(0xFF1E3A8A)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.mic_rounded, color: Color(0xFF38BDF8), size: 26),
                    SizedBox(height: 3),
                    Text(
                      'ORDERBOX',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocationBanner extends StatelessWidget {
  final bool dismissed;
  final VoidCallback onEnable;
  final VoidCallback onDismiss;

  const _LocationBanner({
    required this.dismissed,
    required this.onEnable,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    if (dismissed) return const SizedBox.shrink();
    return ValueListenableBuilder<TrackState>(
      valueListenable: LocationTracker.state,
      builder: (context, st, _) {
        if (st == TrackState.on) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: const BoxDecoration(
            color: Color(0xFFFEF7E6),
            border: Border(
              bottom: BorderSide(color: Color(0xFFF3E2B8)),
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.location_off_outlined,
                size: 18,
                color: Color(0xFF9A6B16),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Turn on location',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF78520F),
                  ),
                ),
              ),
              SizedBox(
                height: 32,
                child: FilledButton(
                  onPressed: onEnable,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.blue,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'Enable',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: onDismiss,
                child: const Padding(
                  padding: EdgeInsets.all(6),
                  child: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: Color(0xFF9A6B16),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LeaderAction {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final int badgeCount;
  final VoidCallback onTap;

  const _LeaderAction({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    this.badgeCount = 0,
    required this.onTap,
  });
}

class _Card extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  const _Card({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(16));
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
