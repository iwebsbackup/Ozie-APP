import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import 'core/distributor_fulfillment_models.dart';
import 'service/distributor_service.dart';
import 'distributor_widgets.dart';
import 'order_detail_screen.dart';

/// Distributor order lists backed by:
///   mode 'orders'   -> GET  v1/distributor/orders          (approved orders)
///   mode 'dispatch' -> GET  v1/distributor/dispatch-orders (ready / dispatched)
///                      POST v1/distributor/dispatch-orders (Dispatch button)
///
/// Dispatch tab filter: All / Dispatched / Pending. Search uses server `search`.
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

  /// Called by the shell top-bar search. Empty string clears search.
  void setQuery(String q) {
    final v = q.trim();
    if (v == _query) return;
    _query = v;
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
          status: _tab, page: page, limit: _limit, search: _query);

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
      if (!_isOrders && !widget.lockTab)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: _FilterBar(
            selected: _tab,
            count: _loading ? null : _total,
            onChanged: (k) {
              if (k == _tab) return;
              setState(() => _tab = k);
              _load();
            },
          ),
        ),
      Expanded(child: _body()),
    ]);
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
                        : (_query.isNotEmpty
                            ? 'No orders match "$_query".'
                            : switch (_tab) {
                                'pending' => 'No pending orders to dispatch.',
                                'dispatched' => 'No dispatched orders yet.',
                                _ => 'No orders to show.',
                              })),
              ],
            )
          : ListView.builder(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                  16,
                  4,
                  16,
                  (_isOrders ? 24 : 110) + MediaQuery.paddingOf(context).bottom),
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

  Widget _info(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Icon(icon, size: 15, color: AppColors.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12.5, color: AppColors.text)),
          ),
        ]),
      );

  Widget _card(FulfillOrder o) {
    final place = (o.city ?? '').isEmpty
        ? o.retailerName
        : '${o.retailerName} · ${o.city}';
    final paid = o.isPaid;
    final shipLine =
        [o.carrier, o.trackingNumber].whereType<String>().where((e) => e.isNotEmpty).join(' · ');
    final dates = [
      if (o.createdAt != null) 'Ordered ${o.createdAt}',
      if (o.dispatchedAt != null) 'Dispatched ${o.dispatchedAt}',
    ].join('  ·  ');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
              builder: (_) => OrderDetailScreen(id: o.orderId, isPo: false)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // header: order no + dispatch status
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Text(o.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text)),
              ),
              const SizedBox(width: 8),
              StatusPill(
                  label: o.isDispatched ? 'Dispatched' : 'Pending',
                  color: _dispatchColor(o)),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              const Icon(Icons.storefront_outlined,
                  size: 16, color: AppColors.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(place,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13, color: AppColors.muted)),
              ),
            ]),
            // shipment box (dispatched only)
            if (o.isDispatched &&
                (shipLine.isNotEmpty || o.warehouse != null || o.eta != null)) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.inputBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(children: [
                  if (shipLine.isNotEmpty)
                    _info(Icons.local_shipping_outlined, shipLine),
                  if (o.warehouse != null)
                    _info(Icons.warehouse_outlined, o.warehouse!),
                  if (o.eta != null) _info(Icons.schedule, 'ETA ${o.eta}'),
                ]),
              ),
            ],
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1, color: AppColors.border),
            ),
            // footer: amount + payment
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
            if (dates.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(dates,
                  style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            ],
            if (!_isOrders && o.canDispatch) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _openDispatch(o),
                  icon: const Icon(Icons.local_shipping_outlined, size: 18),
                  label: const Text('Dispatch'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Segmented filter: All | Dispatched | Pending (equal width).
class _FilterBar extends StatelessWidget {
  final String selected;
  final int? count;
  final ValueChanged<String> onChanged;
  const _FilterBar(
      {required this.selected, required this.count, required this.onChanged});

  static const _opts = [
    ('all', 'All'),
    ('dispatched', 'Dispatched'),
    ('pending', 'Pending'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.inputBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(children: [
        for (final (key, label) in _opts)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(key),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 9),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected == key ? AppColors.blue : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  selected == key && count != null ? '$label ($count)' : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected == key ? Colors.white : AppColors.text,
                  ),
                ),
              ),
            ),
          ),
      ]),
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