import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../core/api_client.dart';
import '../../../widgets/app_widgets.dart';
import '../core/distributor_cart_models.dart' show formatRupees;
import '../distributor_widgets.dart';
import 'manage_models.dart';
import 'manage_service.dart';
import 'manage_stat_cards.dart';
import 'manage_widgets.dart';
import 'retailer_add_screen.dart';
import 'retailer_form_history_screen.dart';

/// Distributor -> Manage Retailer. Data from v1/distributor/retailers.
/// Search, status filter, tap for details, add new retailer.
class RetailersScreen extends StatefulWidget {
  const RetailersScreen({super.key});

  @override
  State<RetailersScreen> createState() => _RetailersScreenState();
}

class _RetailersScreenState extends State<RetailersScreen> {
  late final PagedLoader<RetailerItem> _loader;
  String _search = '';
  String _status = '';
  RetailerPage? _first; // summary + permissions from the latest page 1
  bool _canAdd = true;
  bool _searching = false;
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _loader = PagedLoader<RetailerItem>(_fetch)..reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _loader.dispose();
    super.dispose();
  }

  Future<PageResult<RetailerItem>> _fetch(int page) async {
    final r = await DistributorManageService.getRetailers(
        page: page, search: _search, status: _status);
    if (page == 1) {
      _first = r;
      _canAdd = r.canAdd;
    }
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

  void _bulkOnboarding() => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
        const SnackBar(content: Text('Bulk Onboarding is coming soon.')));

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
                  hintText: 'Name, shop, mobile, code',
                  hintStyle: TextStyle(fontSize: 15, color: AppColors.muted),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              )
            : const Text('Manage Retailers',
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text)),
        actions: [
          IconButton(
            tooltip: 'Retailer Form History',
            icon: const Icon(Icons.history_rounded, color: AppColors.text),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                  builder: (_) => const RetailerFormHistoryScreen()),
            ),
          ),
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search',
            icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded,
                color: AppColors.text),
            onPressed: _toggleSearch,
          ),
          const SizedBox(width: 4),
        ],
      );

  Future<void> _add() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const RetailerAddScreen()),
    );
    if (created == true) _loader.reload();
  }

  void _openDetail(RetailerItem r) {
    showManageSheet<void>(
      context,
      title: r.title,
      child: _RetailerDetail(id: r.id, fallback: r),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: _appBar(),
      body: AnimatedBuilder(
        animation: _loader,
        builder: (context, _) => PagedListView<RetailerItem>(
          loader: _loader,
          emptyText: 'No retailers found.',
          emptyIcon: Icons.storefront_outlined,
          header: _header(),
          itemBuilder: (_, r) => _RetailerTile(r, onTap: () => _openDetail(r)),
        ),
      ),
    );
  }

  Widget _statCards(RetailerPage? s) {
    String v(int? n) => n == null ? '-' : '$n';
    return ManageStatCardsRow([
      ManageStatCard(
          label: 'TOTAL RETAILERS',
          value: v(s?.total),
          color: const Color(0xFF2F6BFF),
          tint: const Color(0xFFE6EEFF),
          icon: Icons.storefront_outlined),
      ManageStatCard(
          label: 'ACTIVE RETAILERS',
          value: v(s?.active),
          color: const Color(0xFF1CB87A),
          tint: const Color(0xFFE3F8EF),
          icon: Icons.how_to_reg_outlined),
      ManageStatCard(
          label: 'INACTIVE RETAILERS',
          value: v(s?.inactive),
          color: const Color(0xFFFF5A5F),
          tint: const Color(0xFFFFE8E9),
          icon: Icons.person_off_outlined),
    ]);
  }

  Widget _actionButtons() {
    const radius = BorderRadius.all(Radius.circular(14));
    Widget btn(
            {required Gradient gradient,
            required IconData icon,
            required String label,
            required VoidCallback onTap}) =>
        Expanded(
          child: Material(
            color: Colors.transparent,
            child: Ink(
              decoration: BoxDecoration(gradient: gradient, borderRadius: radius),
              child: InkWell(
                borderRadius: radius,
                onTap: onTap,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, color: Colors.white, size: 20),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white)),
                        ),
                      ]),
                ),
              ),
            ),
          ),
        );

    return Row(children: [
      btn(
        gradient: const LinearGradient(
            colors: [Color(0xFF8B5CF6), Color(0xFF7C4DFF)]),
        icon: Icons.description_outlined,
        label: 'Bulk Onboarding',
        onTap: _bulkOnboarding,
      ),
      if (_canAdd) ...[
        const SizedBox(width: 12),
        btn(
          gradient: const LinearGradient(
              colors: [Color(0xFF1A6FD4), Color(0xFF1CB87A)]),
          icon: Icons.add_rounded,
          label: 'Add Retailer',
          onTap: _add,
        ),
      ],
    ]);
  }

  Widget _header() {
    final s = _first;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(children: [
        _statCards(s),
        const SizedBox(height: 16),
        _actionButtons(),
        const SizedBox(height: 16),
        if (s != null) ...[
          StatRow([
            StatItem('Outstanding', formatRupees(s.currentBalance)),
            StatItem('Overdue', formatRupees(s.overdueAmount),
                color: s.overdueAmount > 0 ? AppColors.dangerText : null),
          ]),
          const SizedBox(height: 12),
        ],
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
    );
  }
}

class _RetailerTile extends StatelessWidget {
  final RetailerItem r;
  final VoidCallback onTap;
  const _RetailerTile(this.r, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ManageCard(
      onTap: onTap,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(
          radius: 22,
          backgroundColor: const Color(0xFFE8F1FC),
          backgroundImage:
              r.photoUrl.isNotEmpty ? NetworkImage(r.photoUrl) : null,
          child: r.photoUrl.isEmpty
              ? Text(
                  r.title.isEmpty ? '?' : r.title.substring(0, 1).toUpperCase(),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, color: AppColors.blue))
              : null,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(r.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text)),
              ),
              StatusPill(
                  label: r.isActive ? 'Active' : 'Inactive',
                  color: r.isActive ? AppColors.successText : kAmber),
            ]),
            if (r.shopName.isNotEmpty && r.name.isNotEmpty)
              Text(r.name,
                  style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
            const SizedBox(height: 4),
            Text(
                [r.mobile, r.place].where((e) => e.isNotEmpty).join('  ·  '),
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
            const SizedBox(height: 8),
            Row(children: [
              if (r.category.isNotEmpty) ...[
                _chip('Cat ${r.category}'),
                const SizedBox(width: 6),
              ],
              _chip('${r.totalOrders} orders'),
              const Spacer(),
              if (r.currentBalance > 0)
                Text('Due ${formatRupees(r.currentBalance)}',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: r.overdueAmount > 0
                            ? AppColors.dangerText
                            : AppColors.text)),
            ]),
          ]),
        ),
      ]),
    );
  }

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
}

/// Loads the full retailer record (GET retailers?retailer_id=) for the sheet.
class _RetailerDetail extends StatefulWidget {
  final int id;
  final RetailerItem fallback;
  const _RetailerDetail({required this.id, required this.fallback});

  @override
  State<_RetailerDetail> createState() => _RetailerDetailState();
}

class _RetailerDetailState extends State<_RetailerDetail> {
  RetailerItem? _r;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await DistributorManageService.getRetailer(widget.id);
      if (mounted) setState(() => _r = r);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load details.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _r ?? widget.fallback;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (_r == null && _error == null)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: LinearProgressIndicator(minHeight: 2),
        ),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(_error!,
              style: const TextStyle(color: AppColors.dangerText, fontSize: 12.5)),
        ),
      InfoRow('Owner', r.name),
      InfoRow('Retailer code', r.code),
      InfoRow('Mobile', r.mobile),
      InfoRow('Email', r.email),
      InfoRow('Address', [r.address, r.place, r.pincode]
          .where((e) => e.isNotEmpty)
          .join(', ')),
      InfoRow('GST', r.gst),
      InfoRow('PAN', r.pan),
      InfoRow('Salesman', r.salesmanName),
      InfoRow('Category', r.category),
      InfoRow('Registered', shortDate(r.dateReg)),
      const Divider(height: 22, color: AppColors.border),
      InfoRow('Credit limit', formatRupees(r.creditLimit)),
      InfoRow('Credit days', r.creditDuration.round().toString()),
      InfoRow('Discount', '${r.discount}%'),
      InfoRow('Outstanding', formatRupees(r.currentBalance)),
      InfoRow('Overdue', formatRupees(r.overdueAmount),
          color: r.overdueAmount > 0 ? AppColors.dangerText : null),
      const Divider(height: 22, color: AppColors.border),
      InfoRow('Total orders', '${r.totalOrders}'),
      InfoRow('Lifetime value', formatRupees(r.lifetimeOrderValue), bold: true),
      if (r.lastOrderDate.isNotEmpty)
        InfoRow('Last order',
            '${shortDate(r.lastOrderDate)} · ${formatRupees(r.lastOrderAmount)}'),
      InfoRow('Last status', r.lastOrderStatus),
    ]);
  }
}
