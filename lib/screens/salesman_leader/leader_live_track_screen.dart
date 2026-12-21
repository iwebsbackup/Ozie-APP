import 'dart:async';

import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../distributor/core/distributor_models.dart';
import '../distributor/distributor_widgets.dart' show StatusPill;
import '../distributor/salesman_track_map_screen.dart';
import '../distributor/salesman_tracking_screen.dart'
    show statusColor, statusLabel;
import '../salesman/salesman_service.dart';
import 'salesman_leader_service.dart';

/// Live Track screen for Salesman Leader (shows Moving / Stopped / Offline
/// salesmen and opens day-wise route map on tap).
class LeaderLiveTrackScreen extends StatefulWidget {
  final SalesmanListResult? initialData;
  final Future<SalesmanListResult> Function()? loader;

  const LeaderLiveTrackScreen({
    super.key,
    this.initialData,
    this.loader,
  });

  @override
  State<LeaderLiveTrackScreen> createState() => _LeaderLiveTrackScreenState();
}

class _LeaderLiveTrackScreenState extends State<LeaderLiveTrackScreen> {
  SalesmanListResult? _data;
  bool _loading = true;
  String? _error;
  bool _onlineOnly = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.initialData != null) {
      _data = widget.initialData;
      _loading = false;
    } else {
      _load();
    }
    _timer =
        Timer.periodic(const Duration(seconds: 30), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = _data == null;
        _error = null;
      });
    }
    try {
      final res =
          await (widget.loader ?? SalesmanLeaderService.getLiveSalesmen)();
      if (!mounted) return;
      setState(() {
        _data = res;
        _error = null;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (SalesmanService.isFallbackServerError(e) && _data == null) {
        setState(() {
          _data = const SalesmanListResult(
            salesmen: [],
            moving: 0,
            stop: 0,
            offline: 0,
          );
          _error = null;
          _loading = false;
        });
        return;
      }
      if (!silent || _data == null) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      if (!silent || _data == null) {
        setState(() {
          _error = 'Could not load live tracking.';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final items = d == null
        ? const <SalesmanLive>[]
        : (_onlineOnly
            ? d.salesmen.where((x) => x.isOnline).toList()
            : d.salesmen);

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
          'Live Track',
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded, color: AppColors.text),
            onPressed: _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && d == null
              ? _ErrorState(message: _error!, onRetry: _load)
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
                      Row(
                        children: [
                          _CountCard(
                            label: 'Moving',
                            count: d?.moving ?? 0,
                            color: AppColors.successText,
                          ),
                          const SizedBox(width: 8),
                          _CountCard(
                            label: 'Stopped',
                            count: d?.stop ?? 0,
                            color: const Color(0xFFB45309),
                          ),
                          const SizedBox(width: 8),
                          _CountCard(
                            label: 'Offline',
                            count: d?.offline ?? 0,
                            color: AppColors.muted,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _FilterChip(
                            label: 'Online Only',
                            selected: _onlineOnly,
                            onTap: () => setState(() => _onlineOnly = true),
                          ),
                          const SizedBox(width: 8),
                          _FilterChip(
                            label: 'All Salesmen',
                            selected: !_onlineOnly,
                            onTap: () => setState(() => _onlineOnly = false),
                          ),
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
                          child: Column(
                            children: [
                              const Icon(Icons.location_off_outlined,
                                  size: 40, color: AppColors.muted),
                              const SizedBox(height: 10),
                              Text(
                                _onlineOnly
                                    ? 'No salesman online right now.'
                                    : 'No salesmen found in your team.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        for (final s in items) _SalesmanTrackTile(salesman: s),
                    ],
                  ),
                ),
    );
  }
}

class _CountCard extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _CountCard({
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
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

class _SalesmanTrackTile extends StatelessWidget {
  final SalesmanLive salesman;
  const _SalesmanTrackTile({required this.salesman});

  @override
  Widget build(BuildContext context) {
    final c = statusColor(salesman.status);
    final sub = [
      if (salesman.speed > 0) '${salesman.speed.toStringAsFixed(0)} km/h',
      if (salesman.lastActive.isNotEmpty) 'Active ${salesman.lastActive}',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => SalesmanTrackMapScreen(salesman: salesman),
          ),
        ),
        leading: CircleAvatar(
          backgroundColor: AppColors.blue.withValues(alpha: 0.1),
          child: Text(
            salesman.name.isEmpty ? '?' : salesman.name[0].toUpperCase(),
            style: const TextStyle(
              color: AppColors.blue,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        title: Text(
          salesman.name.isEmpty ? 'Salesman #${salesman.id}' : salesman.name,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        subtitle: sub.isEmpty
            ? null
            : Text(
                sub,
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatusPill(label: statusLabel(salesman.status), color: c),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded,
                size: 40, color: AppColors.muted),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.dangerText),
            ),
            const SizedBox(height: 14),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
