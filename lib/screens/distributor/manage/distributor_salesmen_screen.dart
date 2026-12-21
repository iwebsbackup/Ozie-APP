import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../widgets/app_widgets.dart';
import '../core/distributor_cart_models.dart' show formatRupees;
import '../distributor_widgets.dart';
import 'manage_models.dart';
import 'manage_service.dart';
import 'manage_stat_cards.dart';
import 'manage_widgets.dart';

/// Distributor -> Manage Salesman (view only, as on the website).
/// Data from v1/distributor/salesmen.
class DistributorSalesmenScreen extends StatefulWidget {
  const DistributorSalesmenScreen({super.key});

  @override
  State<DistributorSalesmenScreen> createState() =>
      _DistributorSalesmenScreenState();
}

class _DistributorSalesmenScreenState extends State<DistributorSalesmenScreen> {
  late final PagedLoader<SalesmanItem> _loader;
  String _search = '';
  String _status = '';
  SalesmanPage? _first; // whole-team totals from the latest page 1
  bool _searching = false;
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _loader = PagedLoader<SalesmanItem>(_fetch)..reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _loader.dispose();
    super.dispose();
  }

  Future<PageResult<SalesmanItem>> _fetch(int page) async {
    final r = await DistributorManageService.getSalesmen(
        page: page, search: _search, status: _status);
    if (page == 1) _first = r;
    return PageResult(r.items, r.page);
  }

  void _onSearchChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      _search = v.trim();
      _loader.reload();
    });
  }

  void _toggleSearch() {
    setState(() => _searching = !_searching);
    if (!_searching && (_search.isNotEmpty || _searchCtrl.text.isNotEmpty)) {
      _debounce?.cancel();
      _searchCtrl.clear();
      _search = '';
      _loader.reload();
    }
  }

  AppBar _appBar() => AppBar(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedChevronLeft,
              color: AppColors.text,
              strokeWidth: 1.5),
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
                  hintText: 'Name, mobile, email, ID',
                  hintStyle: TextStyle(fontSize: 15, color: AppColors.muted),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              )
            : const Text('Manage Salesmen',
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text)),
        actions: [
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search',
            icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded,
                color: AppColors.text),
            onPressed: _toggleSearch,
          ),
          const SizedBox(width: 4),
        ],
      );

  /// Whole-team numbers. Older API builds only send per-page counts, so on a
  /// single-page list fall back to those, otherwise show '-' (never wrong numbers).
  Widget _statCards() {
    final f = _first;
    int? total = f?.teamTotal, active = f?.active, inactive = f?.inactive;
    if (f != null && total == null && f.page.totalPages <= 1) {
      total = f.items.length;
      active = f.items.where((e) => e.isActive).length;
      inactive = total - active;
    }
    String v(int? n) => n == null ? '-' : '$n';
    return ManageStatCardsRow([
      ManageStatCard(
          label: 'TOTAL SALESMEN',
          value: v(total),
          color: const Color(0xFF2F6BFF),
          tint: const Color(0xFFE6EEFF),
          icon: Icons.work_outline_rounded),
      ManageStatCard(
          label: 'ACTIVE SALESMEN',
          value: v(active),
          color: const Color(0xFF1CB87A),
          tint: const Color(0xFFE3F8EF),
          icon: Icons.how_to_reg_outlined),
      ManageStatCard(
          label: 'INACTIVE SALESMEN',
          value: v(inactive),
          color: const Color(0xFFFF5A5F),
          tint: const Color(0xFFFFE8E9),
          icon: Icons.person_off_outlined),
    ]);
  }

  Future<void> _call(String mobile) async {
    final uri = Uri(scheme: 'tel', path: mobile);
    try {
      await launchUrl(uri);
    } catch (_) {
      if (mounted) showStatus(context, 'Could not open dialer.', error: true);
    }
  }

  void _open(SalesmanItem s) {
    showManageSheet<void>(
      context,
      title: s.name,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InfoRow('Salesman ID', s.code),
        InfoRow('Designation', s.postName),
        InfoRow('Mobile', s.mobile),
        InfoRow('Email', s.email),
        InfoRow('Location', s.place),
        InfoRow('Beat route', s.beatRoute),
        InfoRow('Route days', s.routeDays),
        InfoRow('App login', s.hasLoggedIn ? 'Logged in before' : 'Never logged in'),
        const Divider(height: 22, color: AppColors.border),
        InfoRow('Assigned retailers', '${s.assignedRetailers}'),
        InfoRow('Visits today', '${s.todayVisits}'),
        InfoRow('Collections today', formatRupees(s.todayCollections),
            color: AppColors.successText, bold: true),
        if (s.mobile.isNotEmpty) ...[
          const SizedBox(height: 14),
          PrimaryBtn('Call ${s.name}', onPressed: () => _call(s.mobile)),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: _appBar(),
      body: AnimatedBuilder(
        animation: _loader,
        builder: (context, _) => PagedListView<SalesmanItem>(
          loader: _loader,
          emptyText: 'No salesmen found.',
          emptyIcon: Icons.badge_outlined,
          header: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(children: [
              _statCards(),
              const SizedBox(height: 16),
              FilterRow(
                options: const [
                  MapEntry('All', ''),
                  MapEntry('Active', 'active'),
                  MapEntry('Inactive', 'inactive'),
                ],
                value: _status,
                onChanged: (v) {
                  setState(() => _status = v);
                  _loader.reload();
                },
              ),
            ]),
          ),
          itemBuilder: (_, s) => ManageCard(
            onTap: () => _open(s),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: const Color(0xFFE8F1FC),
                backgroundImage:
                    s.photoUrl.isNotEmpty ? NetworkImage(s.photoUrl) : null,
                child: s.photoUrl.isEmpty
                    ? Text(
                        s.name.isEmpty ? '?' : s.name.substring(0, 1).toUpperCase(),
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, color: AppColors.blue))
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Text(s.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text)),
                        ),
                        StatusPill(
                            label: s.isActive ? 'Active' : 'Inactive',
                            color: s.isActive ? AppColors.successText : kAmber),
                      ]),
                      const SizedBox(height: 3),
                      Text(
                          [s.mobile, s.place]
                              .where((e) => e.isNotEmpty)
                              .join('  ·  '),
                          style: const TextStyle(
                              fontSize: 12.5, color: AppColors.muted)),
                      const SizedBox(height: 8),
                      Text(
                          '${s.assignedRetailers} retailers  ·  ${s.todayVisits} visits today',
                          style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.text)),
                    ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
