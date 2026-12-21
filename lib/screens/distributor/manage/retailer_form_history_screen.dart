import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../core/api_client.dart';
import '../../../widgets/app_widgets.dart';
import '../../../widgets/pagination_bar.dart';
import '../core/distributor_cart_models.dart' show formatRupees;
import '../distributor_widgets.dart';
import 'manage_widgets.dart';
import 'retailer_form_models.dart';
import 'manage_service.dart';

/// Distributor -> Manage Users -> Retailer Form History.
/// API: GET v1/distributor/retailer-form-history (read-only).
/// 5 forms per page with numbered pager. Tap a form for full details.
class RetailerFormHistoryScreen extends StatefulWidget {
  const RetailerFormHistoryScreen({super.key});

  @override
  State<RetailerFormHistoryScreen> createState() =>
      _RetailerFormHistoryScreenState();
}

class _RetailerFormHistoryScreenState extends State<RetailerFormHistoryScreen> {
  static const int _limit = 5;

  final _searchCtrl = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;
  bool _searching = false;

  List<RetailerForm> _forms = [];
  int _page = 1;
  int _totalPages = 1;
  int _total = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(1);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load(int page, {bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final r = await DistributorManageService.getRetailerForms(
          page: page, limit: _limit, search: _searchCtrl.text);
      if (!mounted) return;
      setState(() {
        _forms = r.forms;
        _page = r.page;
        _totalPages = r.totalPages;
        _total = r.total;
        _loading = false;
        _error = null;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
      if (_forms.isNotEmpty) {
        showStatus(context, e.message, error: true);
      }
    } catch (_) {
      if (!mounted) return;
      const msg = 'Could not load retailer forms.';
      setState(() {
        _error = msg;
        _loading = false;
      });
      if (_forms.isNotEmpty) {
        showStatus(context, msg, error: true);
      }
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () => _load(1));
  }

  void _toggleSearch() {
    final had = _searchCtrl.text.isNotEmpty;
    setState(() => _searching = !_searching);
    if (!_searching && had) {
      _debounce?.cancel();
      _searchCtrl.clear();
      _load(1);
    }
  }

  // ───────────── helpers ─────────────

  static Color _statusColor(String s) {
    switch (s.toLowerCase()) {
      case 'approved':
        return AppColors.successText;
      case 'rejected':
        return AppColors.dangerText;
      case 'draft':
        return AppColors.muted;
      default:
        return kAmber; // pending / under_review / reviewed
    }
  }

  static String _statusLabel(String s) {
    final t = s.replaceAll('_', ' ').trim();
    if (t.isEmpty) return '-';
    return t[0].toUpperCase() + t.substring(1);
  }

  static String _dateTime(String raw) => raw.length >= 16 ? raw.substring(0, 16) : raw;

  void _openDetail(RetailerForm f) {
    showManageSheet<void>(context, title: f.title, child: _FormDetail(f));
  }

  // ───────────── build ─────────────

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
                  hintText: 'Shop, owner, mobile, city',
                  hintStyle: TextStyle(fontSize: 15, color: AppColors.muted),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              )
            : const Text('Retailer Form History',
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
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading && _forms.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _forms.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off, size: 40, color: AppColors.muted),
            const SizedBox(height: 12),
            Text(_error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.dangerText)),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => _load(_page), child: const Text('Retry')),
          ]),
        ),
      );
    }

    final pad = context.pagePad;
    return RefreshIndicator(
      onRefresh: () => _load(_page, silent: true),
      child: ListView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
            pad, 12, pad, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          _totalCard(),
          const SizedBox(height: 12),
          if (_forms.isEmpty) ...[
            const SizedBox(height: 60),
            const Icon(Icons.history_rounded, size: 56, color: AppColors.muted),
            const SizedBox(height: 12),
            const Center(
              child: Text('No retailer forms found.',
                  style: TextStyle(color: AppColors.muted, fontSize: 15)),
            ),
          ] else
            for (final f in _forms) ...[
              _formCard(f),
              const SizedBox(height: 12),
            ],
          if (_totalPages > 1)
            PaginationBar(
              currentPage: _page,
              totalPages: _totalPages,
              totalItems: _total,
              limit: _limit,
              itemLabel: 'forms',
              onPage: _load,
            ),
        ],
      ),
    );
  }

  Widget _totalCard() => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFE6EEFF),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.assignment_outlined,
                color: Color(0xFF2F6BFF), size: 22),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text('Total retailer forms',
                style: TextStyle(fontSize: 14, color: AppColors.muted)),
          ),
          Text('$_total',
              style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text)),
        ]),
      );

  Widget _chip(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
            color: AppColors.bg, borderRadius: BorderRadius.circular(8)),
        child: Text(t,
            style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.muted)),
      );

  Widget _formCard(RetailerForm f) {
    final cat = f.distCategory.isNotEmpty ? f.distCategory : f.tlCategory;
    final credit = f.distCreditLimit > 0 ? f.distCreditLimit : f.tlCreditLimit;
    return ManageCard(
      onTap: () => _openDetail(f),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(f.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text)),
          ),
          StatusPill(
              label: _statusLabel(f.finalStatus),
              color: _statusColor(f.finalStatus)),
        ]),
        if (f.shopName.isNotEmpty && f.vendorName.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(f.vendorName,
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
          ),
        const SizedBox(height: 6),
        Text([f.contact, f.place].where((e) => e.isNotEmpty).join('  ·  '),
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          if (cat.isNotEmpty) _chip('Cat $cat'),
          if (credit > 0) _chip('Credit ${formatRupees(credit)}'),
          _chip('Score ${f.averageScore.isEmpty ? '-' : f.averageScore}'),
          _chip('TL: ${_statusLabel(f.tlStatus)}'),
          _chip('Dist: ${_statusLabel(f.distStatus)}'),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          const Icon(Icons.access_time_rounded,
              size: 13, color: AppColors.muted),
          const SizedBox(width: 4),
          Text('Submitted ${_dateTime(f.createdAt)}',
              style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
        ]),
      ]),
    );
  }
}

/// Full form sheet. All data already comes with the list row.
class _FormDetail extends StatelessWidget {
  final RetailerForm f;
  const _FormDetail(this.f);

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(t,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
                color: AppColors.muted)),
      );

  String _money(double v) => v > 0 ? formatRupees(v) : '';
  String _days(int v) => v > 0 ? '$v days' : '';
  String _n(int v) => v > 0 ? '$v' : '';

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      InfoRow('Owner / vendor', f.vendorName),
      InfoRow('Mobile', f.contact),
      InfoRow('Alternate mobile', f.altContact),
      InfoRow('Email', f.email),
      InfoRow('License no.', f.licenseNumber),
      InfoRow('Outlet type', f.outletType),
      InfoRow('Address', f.address),
      InfoRow('City', f.city),
      InfoRow('State', f.state),
      InfoRow('Pincode', f.pincode),
      InfoRow('GPS', f.gps),
      InfoRow('Submitted by', f.salesmanName),
      InfoRow('Submitted', f.createdAt),
      const Divider(height: 22, color: AppColors.border),
      InfoRow('Top brands', f.brands.join(', ')),
      InfoRow('Categories', f.categories.join(', ')),
      InfoRow('Monthly purchase (cases)', _n(f.avgMonthlyCases)),
      InfoRow('Our brand available', f.ourBrandAvailability),
      InfoRow('Out of stock', f.outOfStock),
      _section('SCORES'),
      InfoRow('Stock holding', _n(f.stockHolding)),
      InfoRow('Purchasing', _n(f.purchasing)),
      InfoRow('Payment behaviour', _n(f.paymentBehavior)),
      InfoRow('Brand visibility', _n(f.visibility)),
      InfoRow('Brand support', _n(f.support)),
      InfoRow('Average score', f.averageScore, bold: true),
      _section('TEAM LEADER REVIEW'),
      InfoRow('Status', _FormStatus.label(f.tlStatus)),
      InfoRow('Category', f.tlCategory),
      InfoRow('Credit limit', _money(f.tlCreditLimit)),
      InfoRow('Credit days', _days(f.tlCreditDays)),
      InfoRow('Comments', f.tlComments),
      InfoRow('Reviewed', f.tlReviewedAt),
      _section('DISTRIBUTOR DECISION'),
      InfoRow('Status', _FormStatus.label(f.distStatus),
          color: _RetailerFormHistoryScreenState._statusColor(f.distStatus)),
      InfoRow('Final category', f.distCategory),
      InfoRow('Credit limit', _money(f.distCreditLimit)),
      InfoRow('Credit days', _days(f.distCreditDays)),
      InfoRow('Comments', f.distComments),
      InfoRow('Decided', f.distApprovedAt),
      const Divider(height: 22, color: AppColors.border),
      InfoRow('Final status', _FormStatus.label(f.finalStatus),
          bold: true,
          color: _RetailerFormHistoryScreenState._statusColor(f.finalStatus)),
      if (f.licensePhotoUrl.isNotEmpty || f.shopPhotoUrls.isNotEmpty) ...[
        _section('PHOTOS'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (f.licensePhotoUrl.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () => openUrlExternal(context, f.licensePhotoUrl),
              icon: const Icon(Icons.badge_outlined, size: 16),
              label: const Text('License photo'),
            ),
          for (var i = 0; i < f.shopPhotoUrls.length; i++)
            OutlinedButton.icon(
              onPressed: () => openUrlExternal(context, f.shopPhotoUrls[i]),
              icon: const Icon(Icons.photo_outlined, size: 16),
              label: Text('Shop photo ${i + 1}'),
            ),
        ]),
      ],
    ]);
  }
}

class _FormStatus {
  static String label(String s) =>
      _RetailerFormHistoryScreenState._statusLabel(s);
}
