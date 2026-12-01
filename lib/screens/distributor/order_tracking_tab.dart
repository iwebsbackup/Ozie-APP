import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import 'core/distributor_fulfillment_models.dart';
import 'service/distributor_service.dart';
import 'distributor_widgets.dart';
import 'order_detail_screen.dart';

/// Distributor order lists backed by:
///   mode 'orders'   -> GET  v1/distributor/orders    (approved orders)
///   mode 'dispatch' -> GET  v1/distributor/dispatch  (paid + approved)
///                      POST v1/distributor/dispatch  (Dispatch button)
///
/// Dispatch tab chips: Pending / Dispatched / All. Search is orders-mode only
/// (the dispatch API has no search param).
class OrderTrackingTab extends StatefulWidget {
  /// Initial filter. Accepts old keys too: approved -> pending.
  final String initialTab;

  /// true -> no filter chips (Orders screen).
  final bool lockTab;

  /// 'orders' | 'dispatch'
  final String mode;

  const OrderTrackingTab({
    super.key,
    this.initialTab = 'pending',
    this.lockTab = false,
    this.mode = 'dispatch',
  });

  @override
  State<OrderTrackingTab> createState() => OrderTrackingTabState();
}

class OrderTrackingTabState extends State<OrderTrackingTab> {
  static const _limit = 15;

  final _search = TextEditingController();
  final _scroll = ScrollController();

  final List<FulfillOrder> _items = [];
  int _page = 1;
  int _total = 0;
  bool _hasNext = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  late String _tab;
  String _query = '';
  int _gen = 0;

  bool get _isOrders => widget.mode == 'orders';

  /// Maps legacy keys sent by Home (all | approved | dispatched).
  static String _norm(String t) => switch (t) {
        'approved' => 'pending',
        'pending' || 'dispatched' || 'all' => t,
        _ => 'pending',
      };

  @override
  void initState() {
    super.initState();
    _tab = _norm(widget.initialTab);
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Called by the shell (switch filter chip from Home cards).
  void setTab(String tab) {
    final t = _norm(tab);
    if (t == _tab) {
      _load(silent: true);
      return;
    }
    setState(() => _tab = t);
    _load();
  }

  /// Called by the shell when the tab is opened again.
  void refresh() => _load(silent: true);

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  Future<FulfillPage> _fetch(int page) => _isOrders
      ? DistributorService.getApprovedOrders(
          status: 'approved', page: page, limit: _limit, search: _query)
      : DistributorService.getDispatchOrders(
          status: _tab, page: page, limit: _limit);

  Future<void> _load({bool silent = false}) async {
    final gen = ++_gen;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final r = await _fetch(1);
      if (!mounted || gen != _gen) return;
      setState(() {
        _items
          ..clear()
          ..addAll(r.orders);
        _total = r.pagination.total;
        _page = 1;
        _hasNext = r.pagination.hasMore;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted || gen != _gen) return;
      if (silent && _items.isNotEmpty) return; // keep old data on silent fail
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasNext) return;
    final gen = _gen;
    setState(() => _loadingMore = true);
    try {
      final r = await _fetch(_page + 1);
      if (!mounted || gen != _gen) return;
      setState(() {
        final have = _items.map((e) => e.orderId).toSet();
        _items.addAll(r.orders.where((e) => !have.contains(e.orderId)));
        _page = _page + 1;
        _hasNext = r.pagination.hasMore;
        _loadingMore = false;
      });
    } on ApiException catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() => _loadingMore = false);
      showStatus(context, e.message, error: true);
    }
  }

  Future<void> _openDispatch(FulfillOrder o) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => _DispatchSheet(order: o),
    );
    if (done == true && mounted) {
      showStatus(context, 'Order ${o.title} marked as dispatched.');
      _load(silent: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      if (_isOrders)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: _SearchBox(
            controller: _search,
            hint: 'Invoice, retailer or city',
            onSearch: (q) {
              _query = q.trim();
              _load();
            },
          ),
        ),
      if (!_isOrders && !widget.lockTab) ...[
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _chip('pending', 'Pending'),
              _chip('dispatched', 'Dispatched'),
              _chip('all', 'All'),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
      Expanded(child: _body()),
    ]);
  }

  Widget _chip(String key, String label) {
    final sel = _tab == key;
    // Dispatch API returns no per-status counts; show total on active chip.
    final text = sel && !_loading ? '$label ($_total)' : label;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(text),
        selected: sel,
        showCheckmark: false,
        onSelected: (_) {
          if (sel) return;
          setState(() => _tab = key);
          _load();
        },
        selectedColor: AppColors.blue,
        backgroundColor: AppColors.card,
        side: BorderSide(color: sel ? AppColors.blue : AppColors.border),
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: sel ? Colors.white : AppColors.text,
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _items.isEmpty) {
      return ErrorView(message: _error!, onRetry: _load);
    }
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: _items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 80),
                EmptyView(
                    icon: Icons.local_shipping_outlined,
                    text: _isOrders
                        ? 'No approved orders found.'
                        : 'No orders to show.'),
              ],
            )
          : ListView.builder(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                  16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
              itemCount: _items.length + 1,
              itemBuilder: (_, i) {
                if (i == _items.length) {
                  return _loadingMore
                      ? const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(
                              child: SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2))),
                        )
                      : const SizedBox.shrink();
                }
                return _card(_items[i]);
              },
            ),
    );
  }

  Color _dispatchColor(FulfillOrder o) =>
      o.isDispatched ? AppColors.successText : kAmber;

  Widget _line(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          Icon(icon, size: 16, color: AppColors.muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ),
        ]),
      );

  Widget _card(FulfillOrder o) {
    final place = (o.city ?? '').isEmpty
        ? o.retailerName
        : '${o.retailerName} · ${o.city}';
    final paid = o.isPaid;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
              builder: (_) => OrderDetailScreen(id: o.orderId, isPo: false)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(o.title,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text)),
              ),
              StatusPill(
                  label: o.isDispatched ? 'Dispatched' : 'Pending',
                  color: _dispatchColor(o)),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              const Icon(Icons.storefront_outlined,
                  size: 16, color: AppColors.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(place,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(fontSize: 13, color: AppColors.text)),
              ),
            ]),
            if (o.isDispatched) ...[
              if (o.carrier != null || o.trackingNumber != null)
                _line(Icons.local_shipping_outlined,
                    [o.carrier, o.trackingNumber].whereType<String>().join(' · ')),
              if (o.warehouse != null)
                _line(Icons.warehouse_outlined, o.warehouse!),
              if (o.eta != null) _line(Icons.schedule, 'ETA ${o.eta}'),
            ],
            const SizedBox(height: 12),
            Row(children: [
              Text(formatInr(o.total),
                  style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.blue)),
              const Spacer(),
              StatusPill(
                  label: paid
                      ? 'Paid'
                      : (o.paymentStatus.isEmpty ? 'Unpaid' : o.paymentStatus),
                  color: paid ? AppColors.successText : kAmber),
            ]),
            const SizedBox(height: 8),
            Text(
              [
                if (o.createdAt != null) 'Ordered ${o.createdAt}',
                if (o.dispatchedAt != null) 'Dispatched ${o.dispatchedAt}',
              ].join('  ·  '),
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
            if (!_isOrders && o.canDispatch) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _openDispatch(o),
                  icon: const Icon(Icons.local_shipping_outlined, size: 18),
                  label: const Text('Dispatch'),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Plain search field (orders API supports `search` only, no date range).
class _SearchBox extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onSearch;
  const _SearchBox(
      {required this.controller, required this.hint, required this.onSearch});

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        textInputAction: TextInputAction.search,
        onSubmitted: onSearch,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(Icons.search, size: 20),
          suffixIcon: IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: () {
              controller.clear();
              onSearch('');
            },
          ),
          filled: true,
          fillColor: AppColors.inputBg,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.border),
          ),
        ),
      );
}

/// Dispatch form. Pops `true` after a successful POST v1/distributor/dispatch.
class _DispatchSheet extends StatefulWidget {
  final FulfillOrder order;
  const _DispatchSheet({required this.order});

  @override
  State<_DispatchSheet> createState() => _DispatchSheetState();
}

class _DispatchSheetState extends State<_DispatchSheet> {
  final _warehouse = TextEditingController();
  final _carrier = TextEditingController();
  final _tracking = TextEditingController();
  DateTime? _eta;
  bool _verified = false;
  PlatformFile? _manual;
  bool _busy = false;
  String? _error;
  Map<String, String> _fieldErrors = {};

  @override
  void initState() {
    super.initState();
    // Pre-fill from order if the server already has values.
    _warehouse.text = widget.order.warehouse ?? '';
    _carrier.text = widget.order.carrier ?? '';
  }

  @override
  void dispose() {
    _warehouse.dispose();
    _carrier.dispose();
    _tracking.dispose();
    super.dispose();
  }

  String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Future<void> _pickEta() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _eta ?? now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_eta ?? now),
    );
    if (!mounted) return;
    final t = time ?? const TimeOfDay(hour: 12, minute: 0);
    setState(() =>
        _eta = DateTime(date.year, date.month, date.day, t.hour, t.minute));
  }

  Future<void> _pickPdf() async {
    try {
      final f = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (f == null) return;
      final size = await f.length() ?? 0;
      if (size <= 0 || size > 10 * 1024 * 1024) {
        if (mounted) showStatus(context, 'PDF must be under 10 MB.', error: true);
        return;
      }
      setState(() => _manual = f);
    } catch (_) {
      if (mounted) showStatus(context, 'Could not open the file.', error: true);
    }
  }

  bool _validate() {
    final e = <String, String>{};
    if (_warehouse.text.trim().isEmpty) e['warehouse'] = 'Warehouse is required.';
    if (_carrier.text.trim().isEmpty) e['carrier'] = 'Carrier is required.';
    if (_tracking.text.trim().isEmpty) e['tracking_no'] = 'Tracking number is required.';
    if (_eta == null) e['eta'] = 'ETA is required.';
    if (_manual == null && !_verified) {
      e['invoice'] = 'Verify the saved invoice or upload a PDF.';
    }
    setState(() => _fieldErrors = e);
    return e.isEmpty;
  }

  Future<void> _submit() async {
    if (_busy || !_validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      List<int>? bytes;
      if (_manual != null) bytes = await _manual!.readAsBytes();
      await DistributorService.dispatchOrder(
        orderId: widget.order.orderId,
        warehouse: _warehouse.text,
        carrier: _carrier.text,
        trackingNo: _tracking.text,
        eta: _eta!,
        invoiceVerified: _verified,
        manualInvoice: bytes,
        manualInvoiceName: _manual?.name ?? 'invoice.pdf',
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
        final errs = e.errors;
        if (errs != null) {
          _fieldErrors = {
            for (final k in errs.keys) k: '${errs[k]}',
          };
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not read the selected file.';
      });
    }
  }

  InputDecoration _dec(String label, String key, {IconData? icon}) =>
      InputDecoration(
        labelText: label,
        errorText: _fieldErrors[key],
        prefixIcon: icon == null ? null : Icon(icon, size: 20),
        filled: true,
        fillColor: AppColors.inputBg,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return Padding(
      padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Dispatch ${o.title}',
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text)),
            const SizedBox(height: 2),
            Text('${o.retailerName}  ·  ${formatInr(o.total)}',
                style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 16),
            TextField(
              controller: _warehouse,
              textCapitalization: TextCapitalization.words,
              maxLength: 100,
              decoration: _dec('Warehouse', 'warehouse',
                  icon: Icons.warehouse_outlined),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: _carrier,
              textCapitalization: TextCapitalization.words,
              maxLength: 100,
              decoration: _dec('Carrier', 'carrier',
                  icon: Icons.local_shipping_outlined),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: _tracking,
              textCapitalization: TextCapitalization.characters,
              maxLength: 100,
              decoration: _dec('Tracking number', 'tracking_no',
                  icon: Icons.confirmation_number_outlined),
            ),
            const SizedBox(height: 4),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _pickEta,
              child: InputDecorator(
                decoration:
                    _dec('ETA', 'eta', icon: Icons.event_outlined),
                child: Text(_eta == null ? 'Select date & time' : _fmt(_eta!),
                    style: TextStyle(
                        color: _eta == null
                            ? AppColors.muted
                            : AppColors.text)),
              ),
            ),
            const SizedBox(height: 16),
            const Text('Invoice',
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text)),
            const SizedBox(height: 6),
            if (o.invoiceAvailable)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _verified,
                onChanged: _manual != null
                    ? null
                    : (v) => setState(() => _verified = v ?? false),
                title: const Text('I verified the saved invoice PDF',
                    style: TextStyle(fontSize: 13)),
                secondary: o.invoicePdfUrl == null
                    ? null
                    : TextButton(
                        onPressed: () =>
                            openUrlExternal(context, o.invoicePdfUrl!),
                        child: const Text('View')),
              )
            else
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text(
                    'Saved invoice PDF not available. Upload a manual invoice.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _pickPdf,
              icon: const Icon(Icons.upload_file, size: 18),
              label: Text(_manual == null
                  ? 'Upload manual invoice (PDF)'
                  : _manual!.name),
            ),
            if (_manual != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                    onPressed: () => setState(() => _manual = null),
                    child: const Text('Remove file')),
              ),
            if (_fieldErrors['invoice'] != null ||
                _fieldErrors['manual_invoice'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                    _fieldErrors['invoice'] ?? _fieldErrors['manual_invoice']!,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.dangerText)),
              ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!,
                  style: const TextStyle(
                      fontSize: 13, color: AppColors.dangerText)),
            ],
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Text('Mark dispatched'),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
