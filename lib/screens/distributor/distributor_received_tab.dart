import 'dart:async';

import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/invoice_link.dart';
import '../invoice_view_screen.dart';
import 'core/distributor_received_models.dart';
import 'service/distributor_service.dart';

/// Standalone screen wrapper for [DistributorReceivedTab] when opened from Settings.
class DistributorReceivedScreen extends StatelessWidget {
  const DistributorReceivedScreen({super.key});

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
        title: const Text('Received History',
            style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppColors.text)),
      ),
      body: const DistributorReceivedTab(),
    );
  }
}

/// Distributor "Received History" tab. Search + infinite scroll, read-only.
/// API: GET v1/distributor/received-history. AppBar comes from the shell.
class DistributorReceivedTab extends StatefulWidget {
  const DistributorReceivedTab({super.key});

  @override
  State<DistributorReceivedTab> createState() => DistributorReceivedTabState();
}

class DistributorReceivedTabState extends State<DistributorReceivedTab> {
  static const int _limit = 15;
  static const Color _accent = Color(0xFF059669);

  final _searchCtrl = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  final List<DistReceivedOrder> _items = [];
  int _total = 0;
  int _page = 1;
  int _totalPages = 1;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<DistReceivedPage> _fetch(int page) =>
      DistributorService.getReceivedHistory(
        search: _searchCtrl.text.trim(),
        page: page,
        limit: _limit,
      );

  /// Public so the shell can refresh when tab is reopened.
  Future<void> load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final p = await _fetch(1);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(p.orders);
        _total = p.totalOrders;
        _page = p.page;
        _totalPages = p.totalPages;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _loading || _page >= _totalPages) return;
    setState(() => _loadingMore = true);
    try {
      final p = await _fetch(_page + 1);
      if (!mounted) return;
      setState(() {
        _items.addAll(p.orders);
        _page = p.page;
        _totalPages = p.totalPages;
        _loadingMore = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      showStatus(context, e.message, error: true);
    }
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), load);
  }

  void _openInvoice(DistReceivedOrder o) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InvoiceViewScreen(invoiceNumber: o.invoiceNumber),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: TextField(
            controller: _searchCtrl,
            onChanged: _onSearchChanged,
            textInputAction: TextInputAction.search,
            decoration: inputDecoration(hint: 'Search invoice, retailer or city')
                .copyWith(
              prefixIcon:
                  const Icon(Icons.search, size: 20, color: AppColors.muted),
            ),
          ),
        ),
        Expanded(child: _body()),
      ],
    );
  }

  Widget _body() {
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 40, color: AppColors.muted),
              const SizedBox(height: 12),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.dangerText)),
              const SizedBox(height: 16),
              FilledButton(onPressed: load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    // bottom 120: tab scrolls behind the glass bottom nav (extendBody)
    const pad = EdgeInsets.fromLTRB(16, 4, 16, 120);
    return RefreshIndicator(
      onRefresh: load,
      child: _items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: pad,
              children: const [
                SizedBox(height: 100),
                Icon(Icons.move_to_inbox_outlined,
                    size: 56, color: AppColors.muted),
                SizedBox(height: 12),
                Center(
                  child: Text('No received orders',
                      style: TextStyle(color: AppColors.muted, fontSize: 15)),
                ),
              ],
            )
          : ListView.separated(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: pad,
              itemCount: _items.length + 1 + (_loadingMore ? 1 : 0),
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, idx) {
                if (idx == 0) return _summary();
                final pos = idx - 1;
                if (pos >= _items.length) {
                  return const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2)),
                  );
                }
                return _card(_items[pos]);
              },
            ),
    );
  }

  Widget _summary() => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: _accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.move_to_inbox_outlined,
                  color: _accent, size: 22),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('Total received orders',
                  style: TextStyle(fontSize: 14, color: AppColors.muted)),
            ),
            Text('$_total',
                style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text)),
          ],
        ),
      );

  Widget _badge() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.successBg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded,
                size: 13, color: AppColors.successText),
            SizedBox(width: 4),
            Text('Received',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.successText)),
          ],
        ),
      );

  bool _has(String s) => s.isNotEmpty && s != 'N/A';

  Widget _step(IconData icon, String label, String date) => Expanded(
        child: Column(
          children: [
            Icon(icon,
                size: 18, color: date.isEmpty ? AppColors.border : _accent),
            const SizedBox(height: 4),
            Text(label,
                style: const TextStyle(fontSize: 10.5, color: AppColors.muted)),
            const SizedBox(height: 2),
            Text(date.isEmpty ? '-' : date,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text)),
          ],
        ),
      );

  Widget _timeline(DistReceivedOrder o) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.inputBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _step(Icons.shopping_bag_outlined, 'Ordered', o.orderDate),
            _step(Icons.local_shipping_outlined, 'Dispatched', o.dispatchedDate),
            _step(Icons.check_circle_outline, 'Received', o.receivedDate),
          ],
        ),
      );

  Widget _kv(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 14, color: AppColors.muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(text,
                  style:
                      const TextStyle(fontSize: 12, color: AppColors.muted)),
            ),
          ],
        ),
      );

  Widget _card(DistReceivedOrder o) {
    final t = o.tracking;
    final hasLogistics =
        _has(t.warehouse) || _has(t.carrier) || _has(t.trackingNo);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0F1E2A3B), blurRadius: 10, offset: Offset(0, 3)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: InkWell(
                          onTap: () => _openInvoice(o),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: InvoiceLink(
                              o.invoiceNumber,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _accent,
                                decoration: TextDecoration.underline,
                                decorationColor: _accent,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _badge(),
                  ],
                ),
                if (o.retailerName.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(o.retailerName,
                      style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text),
                      overflow: TextOverflow.ellipsis),
                ],
                if (_has(o.city)) ...[
                  const SizedBox(height: 4),
                  _kv(Icons.location_on_outlined, o.city),
                ],
                const SizedBox(height: 8),
                _timeline(o),
                if (hasLogistics) ...[
                  const SizedBox(height: 10),
                  if (_has(t.warehouse))
                    _kv(Icons.warehouse_outlined, 'Warehouse: ${t.warehouse}'),
                  if (_has(t.carrier))
                    _kv(Icons.local_shipping_outlined, 'Carrier: ${t.carrier}'),
                  if (_has(t.trackingNo))
                    _kv(Icons.qr_code_2_outlined, 'Tracking: ${t.trackingNo}'),
                ],
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: const BoxDecoration(
              color: Color(0xFFF1F8F5),
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Total',
                          style:
                              TextStyle(fontSize: 11, color: AppColors.muted)),
                      const SizedBox(height: 2),
                      Text(formatInr(o.totalAmount),
                          style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text)),
                    ],
                  ),
                ),
                if (_has(o.paymentMethod))
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(o.paymentMethod,
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
