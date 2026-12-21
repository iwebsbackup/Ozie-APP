import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../core/api_client.dart';
import '../../../widgets/app_widgets.dart';
import '../core/distributor_cart_models.dart' show formatRupees;
import '../distributor_widgets.dart';
import 'manage_models.dart';
import 'manage_service.dart';
import 'manage_widgets.dart';

// Palette shared with the other manage screens.
const _blue = Color(0xFF2F6BFF);
const _blueTint = Color(0xFFE6EEFF);
const _green = Color(0xFF1CB87A);
const _greenTint = Color(0xFFE3F8EF);
const _redTint = Color(0xFFFFE8E9);
const _amber = Color(0xFFB45309);
const _amberTint = Color(0xFFFFF1DC);
const _orange = Color(0xFFF59E0B); // pending card edge
const _violet = Color(0xFF6D4AFF);
const _violetTint = Color(0xFFEEE9FF);

const _label =
    TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.muted);

const _shadow = [
  BoxShadow(color: Color(0x0F1E2A3B), blurRadius: 14, offset: Offset(0, 4)),
];

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "2026-07-15 16:12:33" -> "15 Jul 2026, 4:12 PM"
String _dateTime(String raw) {
  final d = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
  if (d == null) return shortDate(raw);
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final ap = d.hour >= 12 ? 'PM' : 'AM';
  final mm = d.minute.toString().padLeft(2, '0');
  return '${d.day} ${_months[d.month - 1]} ${d.year}, $h12:$mm $ap';
}

/// Distributor -> Manage Payments. Data from v1/distributor/payments.
/// Two views like the website: Collection Logs (DSR) and Invoices.
/// Invoices: collect a full or partial payment (reconcile) from the sheet.
class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key});

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  late final PagedLoader<DsrItem> _dsrLoader;
  late final PagedLoader<InvoiceItem> _invLoader;
  int _tab = 0; // 0 = DSR, 1 = Invoices
  bool _invStarted = false;

  String _search = '';
  // DSR filters: draft (dropdowns) vs applied (sent to API)
  String _modeSel = '';
  String _statusSel = '';
  String _mode = '';
  String _dsrStatus = '';
  // Invoice filter
  String _invStatus = '';

  InvoicePage? _first; // summary for the 3 cards (latest page 1)

  bool _searching = false;
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _dsrLoader = PagedLoader<DsrItem>(_fetchDsr)..reload();
    _invLoader = PagedLoader<InvoiceItem>(_fetchInv);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _dsrLoader.dispose();
    _invLoader.dispose();
    super.dispose();
  }

  Future<PageResult<DsrItem>> _fetchDsr(int page) async {
    final r = await DistributorManageService.getDsr(
        page: page,
        search: _search,
        mode: _mode,
        collectionStatus: _dsrStatus);
    if (page == 1) _first = r;
    return PageResult(r.dsr, r.dsrPage);
  }

  Future<PageResult<InvoiceItem>> _fetchInv(int page) async {
    final r = await DistributorManageService.getInvoices(
        page: page, status: _invStatus, search: _search);
    if (page == 1) _first = r;
    return PageResult(r.items, r.page);
  }

  void _onSearchChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      _search = v.trim();
      _dsrLoader.reload();
      if (_invStarted) _invLoader.reload();
    });
  }

  void _toggleSearch() {
    setState(() => _searching = !_searching);
    if (!_searching && (_search.isNotEmpty || _searchCtrl.text.isNotEmpty)) {
      _debounce?.cancel();
      _searchCtrl.clear();
      _search = '';
      _dsrLoader.reload();
      if (_invStarted) _invLoader.reload();
    }
  }

  void _setTab(int t) {
    if (t == _tab) return;
    setState(() => _tab = t);
    if (t == 1 && !_invStarted) {
      _invStarted = true;
      _invLoader.reload();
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
                decoration: InputDecoration(
                  hintText: _tab == 0
                      ? 'Search Shop, Salesman, Amount'
                      : 'Invoice, retailer, mobile',
                  hintStyle:
                      const TextStyle(fontSize: 15, color: AppColors.muted),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              )
            : const Text('Payments',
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

  Color _statusColor(InvoiceItem i) {
    if (i.isOverdue) return AppColors.dangerText;
    return switch (i.paymentStatus.toLowerCase()) {
      'paid' => AppColors.successText,
      'cancelled' => AppColors.muted,
      _ => kAmber,
    };
  }

  Future<void> _openInvoice(InvoiceItem i) async {
    final changed = await showManageSheet<bool>(
      context,
      title: i.invoiceNumber.isEmpty ? 'Invoice' : i.invoiceNumber,
      child: _InvoiceSheet(invoice: i, statusColor: _statusColor(i)),
    );
    if (changed == true) {
      _invLoader.reload(silent: true);
      _dsrLoader.reload(silent: true);
    }
  }

  void _openDsr(DsrItem d) {
    showManageSheet<void>(
      context,
      title: d.shopName.isEmpty ? 'Collection' : d.shopName,
      child: _DsrSheet(d),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: _appBar(),
      body: _tab == 0
          ? AnimatedBuilder(
              animation: _dsrLoader,
              builder: (context, _) => PagedListView<DsrItem>(
                loader: _dsrLoader,
                emptyText: 'No collection logs found.',
                emptyIcon: Icons.account_balance_wallet_outlined,
                header: _header(),
                itemBuilder: (_, d) => _DsrTile(d, onTap: () => _openDsr(d)),
              ),
            )
          : AnimatedBuilder(
              animation: _invLoader,
              builder: (context, _) => PagedListView<InvoiceItem>(
                loader: _invLoader,
                emptyText: 'No invoices found.',
                emptyIcon: Icons.receipt_long_outlined,
                header: _header(),
                itemBuilder: (_, i) => _InvoiceTile(i,
                    color: _statusColor(i), onTap: () => _openInvoice(i)),
              ),
            ),
    );
  }

  Widget _header() {
    final s = _first;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _cards(s),
        const SizedBox(height: 16),
        _tabs(),
        const SizedBox(height: 14),
        if (_tab == 0)
          _dsrFilters()
        else ...[
          if (s != null && s.collections.isNotEmpty) ...[
            _recent(s.collections),
            const SizedBox(height: 14),
          ],
          FilterRow(
            options: const [
              MapEntry('All', ''),
              MapEntry('Pending', 'pending'),
              MapEntry('Due', 'due'),
              MapEntry('Paid', 'paid'),
              MapEntry('Cancelled', 'cancelled'),
            ],
            value: _invStatus,
            onChanged: (v) {
              setState(() => _invStatus = v);
              _invLoader.reload();
            },
          ),
        ],
      ]),
    );
  }

  // ───────────── 3 summary cards ─────────────

  Widget _cards(InvoicePage? s) {
    String v(double? n) => n == null ? '-' : formatRupees(n);
    return Column(children: [
      _SummaryCard(
        label: 'TOTAL FIELD COLLECTIONS',
        value: v(s?.fieldCollectionTotal),
        valueColor: AppColors.text,
        labelColor: AppColors.muted,
        note: s == null ? null : '${s.fieldCollectionCount} collections',
      ),
      const SizedBox(height: 12),
      _SummaryCard(
        label: 'PENDING INVOICE OUTSTANDINGS',
        value: v(s?.outstandingTotal),
        valueColor: const Color(0xFFD97706),
        labelColor: const Color(0xFFD97706),
        edge: _orange,
        note: s == null ? null : '${s.pendingCount} pending invoices',
      ),
      const SizedBox(height: 12),
      _SummaryCard(
        label: 'TOTAL RECONCILED PAYMENTS',
        value: v(s?.paidTotal),
        valueColor: AppColors.successText,
        labelColor: AppColors.successText,
        edge: _green,
      ),
    ]);
  }

  // ───────────── tabs ─────────────

  Widget _tabs() {
    Widget t(int i, IconData icon, String text) {
      final sel = _tab == i;
      return Expanded(
        child: InkWell(
          onTap: () => _setTab(i),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 13),
            decoration: BoxDecoration(
              border: Border(
                  bottom: BorderSide(
                      color: sel ? _blue : Colors.transparent, width: 2.5)),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 18, color: sel ? _blue : AppColors.muted),
              const SizedBox(width: 6),
              Flexible(
                child: Text(text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: sel ? _blue : AppColors.muted)),
              ),
            ]),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(children: [
        t(0, Icons.alt_route_rounded, 'Collection Logs (DSR)'),
        t(1, Icons.receipt_long_outlined, 'Invoices'),
      ]),
    );
  }

  // ───────────── DSR filter panel ─────────────

  InputDecoration _dropDec() {
    OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c, width: w));
    return InputDecoration(
      isDense: true,
      filled: true,
      fillColor: AppColors.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: b(AppColors.border),
      enabledBorder: b(AppColors.border),
      focusedBorder: b(_blue, 1.5),
    );
  }

  Widget _dsrFilters() {
    const dropStyle = TextStyle(
        fontSize: 14.5, fontWeight: FontWeight.w600, color: AppColors.text);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: _shadow,
      ),
      child: Column(children: [
        DropdownButtonFormField<String>(
          initialValue: _modeSel,
          isExpanded: true,
          style: dropStyle,
          decoration: _dropDec(),
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          items: const [
            DropdownMenuItem(value: '', child: Text('All Payment Modes')),
            DropdownMenuItem(value: 'cash', child: Text('Cash')),
            DropdownMenuItem(value: 'cheque', child: Text('Cheque')),
          ],
          onChanged: (v) => setState(() => _modeSel = v ?? ''),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _statusSel,
          isExpanded: true,
          style: dropStyle,
          decoration: _dropDec(),
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          items: const [
            DropdownMenuItem(
                value: '', child: Text('All Statuses (Paid / Pending)')),
            DropdownMenuItem(value: 'paid', child: Text('Paid')),
            DropdownMenuItem(value: 'pending', child: Text('Pending')),
            DropdownMenuItem(value: 'unlinked', child: Text('Unlinked')),
          ],
          onChanged: (v) => setState(() => _statusSel = v ?? ''),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: Material(
            color: Colors.transparent,
            child: Ink(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                    colors: [Color(0xFF1A6FD4), Color(0xFF1CB87A)]),
                borderRadius: BorderRadius.circular(12),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  FocusScope.of(context).unfocus();
                  _mode = _modeSel;
                  _dsrStatus = _statusSel;
                  _dsrLoader.reload();
                },
                child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.filter_alt_outlined,
                          size: 19, color: Colors.white),
                      SizedBox(width: 8),
                      Text('Apply Filter',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: Colors.white)),
                    ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _recent(List<Collection> list) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
          boxShadow: _shadow,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                  color: _greenTint, borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.south_west_rounded,
                  size: 19, color: _green),
            ),
            const SizedBox(width: 10),
            const Text('Recent reconciled payments',
                style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                    color: AppColors.text)),
          ]),
          const SizedBox(height: 10),
          for (var k = 0; k < list.take(4).length; k++) ...[
            if (k > 0) const Divider(height: 1, color: AppColors.border),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            list[k].invoiceNumber.isEmpty
                                ? 'Payment'
                                : list[k].invoiceNumber,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text)),
                        const SizedBox(height: 2),
                        Text(
                            [
                              if (list[k].mode.isNotEmpty) list[k].mode,
                              shortDate(list[k].date),
                            ].where((e) => e.isNotEmpty).join('  ·  '),
                            style: const TextStyle(
                                fontSize: 12.5, color: AppColors.muted)),
                      ]),
                ),
                Text('+ ${formatRupees(list[k].amount)}',
                    style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.successText)),
              ]),
            ),
          ],
        ]),
      );
}

/// Website-style summary card: optional coloured left edge, caps label, big value.
class _SummaryCard extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final Color labelColor;
  final Color? edge;
  final String? note;
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.valueColor,
    required this.labelColor,
    this.edge,
    this.note,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: edge ?? AppColors.border,
        borderRadius: BorderRadius.circular(18),
        boxShadow: _shadow,
      ),
      padding: EdgeInsets.only(left: edge == null ? 0 : 5),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: edge == null
              ? BorderRadius.circular(18)
              : const BorderRadius.horizontal(
                  left: Radius.circular(14), right: Radius.circular(18)),
          border: edge == null ? Border.all(color: AppColors.border) : null,
        ),
        child: Row(children: [
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                          color: labelColor)),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(value,
                        style: TextStyle(
                            fontSize: 28,
                            height: 1.05,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            color: valueColor)),
                  ),
                ]),
          ),
          if (note != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                  color: AppColors.bg, borderRadius: BorderRadius.circular(20)),
              child: Text(note!,
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted)),
            ),
        ]),
      ),
    );
  }
}

// ───────────── DSR collection log tile + sheet ─────────────

class _DsrTile extends StatelessWidget {
  final DsrItem d;
  final VoidCallback onTap;
  const _DsrTile(this.d, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cheque = d.mode.toLowerCase() == 'cheque';
    final icon = cheque ? Icons.receipt_long_outlined : Icons.payments_outlined;
    final c = cheque ? _violet : _green;
    final tint = cheque ? _violetTint : _greenTint;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
            boxShadow: _shadow,
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                          color: tint,
                          borderRadius: BorderRadius.circular(13)),
                      child: Icon(icon, color: c, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(d.shopName.isEmpty ? 'Collection' : d.shopName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                    color: AppColors.text)),
                            const SizedBox(height: 2),
                            Text(
                                [
                                  if (d.salesmanName.isNotEmpty) d.salesmanName,
                                  _dateTime(d.visitDate),
                                ].where((e) => e.isNotEmpty).join('  ·  '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12.5, color: AppColors.muted)),
                          ]),
                    ),
                    const SizedBox(width: 8),
                    Text(formatRupees(d.amount),
                        style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.successText)),
                  ]),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    if (d.modeLabel.isNotEmpty)
                      _pill(d.modeLabel, c, tint),
                    if (d.isLinked && d.invoiceNumber.isNotEmpty)
                      _pill(
                          d.isPaid
                              ? '${d.invoiceNumber} · Paid'
                              : '${d.invoiceNumber} · Pending',
                          d.isPaid ? AppColors.successText : _amber,
                          d.isPaid ? _greenTint : _amberTint)
                    else if (!d.isLinked)
                      _pill('Unlinked', AppColors.muted, AppColors.bg),
                    if (d.hasReceipt)
                      _pill('Receipt', _blue, _blueTint,
                          icon: Icons.attach_file_rounded),
                  ]),
                  if (d.comments.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(d.comments,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13, color: AppColors.muted)),
                    ),
                ]),
          ),
        ),
      ),
    );
  }

  Widget _pill(String t, Color c, Color bg, {IconData? icon}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: c),
            const SizedBox(width: 3),
          ],
          Text(t,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: c)),
        ]),
      );
}

class _DsrSheet extends StatelessWidget {
  final DsrItem d;
  const _DsrSheet(this.d);

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: _greenTint, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Amount collected',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.successText)),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(formatRupees(d.amount),
                style: const TextStyle(
                    fontSize: 32,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    color: AppColors.successText)),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        decoration: BoxDecoration(
          color: AppColors.inputBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(children: [
          InfoRow('Shop', d.shopName),
          InfoRow('Salesman', d.salesmanName),
          InfoRow('Date', _dateTime(d.visitDate)),
          InfoRow('Payment mode', d.modeLabel),
          InfoRow('Invoice', d.invoiceNumber.isEmpty ? '' : d.invoiceNumber),
          InfoRow(
              'Invoice status',
              d.invoiceStatus.isEmpty
                  ? (d.isLinked ? '' : 'Unlinked')
                  : d.invoiceStatus.substring(0, 1).toUpperCase() +
                      d.invoiceStatus.substring(1)),
          InfoRow('Receipt', d.hasReceipt ? 'Attached' : ''),
          InfoRow('Comments', d.comments),
        ]),
      ),
    ]);
  }
}

/// Paid share of the invoice as a thin bar.
class _PaidBar extends StatelessWidget {
  final double paid;
  final double total;
  final Color color;
  const _PaidBar(this.paid, this.total, this.color);

  @override
  Widget build(BuildContext context) {
    final f = total <= 0 ? 0.0 : (paid / total).clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: LinearProgressIndicator(
        value: f,
        minHeight: 7,
        backgroundColor: AppColors.border,
        valueColor: AlwaysStoppedAnimation<Color>(color),
      ),
    );
  }
}

class _InvoiceTile extends StatelessWidget {
  final InvoiceItem i;
  final Color color;
  final VoidCallback onTap;
  const _InvoiceTile(this.i, {required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final name = i.retailer;
    final sub = [i.retailerCity, if (i.paymentMethod.isNotEmpty) i.paymentMethod]
        .where((e) => e.isNotEmpty)
        .join('  ·  ');
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
            boxShadow: _shadow,
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: _blueTint,
                          borderRadius: BorderRadius.circular(13)),
                      child: Text(
                          name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
                          style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: _blue)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name.isEmpty ? 'Retailer' : name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                    color: AppColors.text)),
                            const SizedBox(height: 2),
                            Text(
                                i.invoiceNumber.isEmpty
                                    ? 'Invoice #${i.id}'
                                    : i.invoiceNumber,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: _blue)),
                            if (sub.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(sub,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.muted)),
                              ),
                          ]),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(label: i.label, color: color),
                  ]),
                  const SizedBox(height: 14),
                  _PaidBar(i.paidAmount, i.subtotal, AppColors.successText),
                  const SizedBox(height: 12),
                  Row(children: [
                    _amt('Total', formatRupees(i.subtotal), AppColors.text,
                        AppColors.bg),
                    const SizedBox(width: 8),
                    _amt('Paid', formatRupees(i.paidAmount),
                        AppColors.successText, _greenTint),
                    const SizedBox(width: 8),
                    _amt(
                        'Due',
                        formatRupees(i.dueAmount),
                        i.dueAmount > 0 ? AppColors.dangerText : AppColors.text,
                        i.dueAmount > 0 ? _redTint : AppColors.bg),
                  ]),
                  if (i.dueDate.isNotEmpty && i.dueAmount > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Row(children: [
                        Icon(
                            i.isOverdue
                                ? Icons.warning_amber_rounded
                                : Icons.event_outlined,
                            size: 16,
                            color: i.isOverdue
                                ? AppColors.dangerText
                                : AppColors.muted),
                        const SizedBox(width: 6),
                        Text(
                            i.isOverdue
                                ? 'Overdue since ${shortDate(i.dueDate)}'
                                : 'Due on ${shortDate(i.dueDate)}',
                            style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: i.isOverdue
                                    ? AppColors.dangerText
                                    : AppColors.muted)),
                        const Spacer(),
                        if (i.canCollect)
                          const Text('Collect',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: _blue)),
                        if (i.canCollect)
                          const Icon(Icons.chevron_right_rounded,
                              size: 18, color: _blue),
                      ]),
                    ),
                ]),
          ),
        ),
      ),
    );
  }

  Widget _amt(String k, String v, Color c, Color bg) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
              color: bg, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k,
                style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(v,
                  style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: c)),
            ),
          ]),
        ),
      );
}

const _modes = ['Cash', 'Cheque', 'UPI', 'Bank Transfer', 'NEFT', 'RTGS', 'IMPS'];

/// Invoice details + "Collect payment" (reconcile). Pops `true` when a
/// payment was recorded.
class _InvoiceSheet extends StatefulWidget {
  final InvoiceItem invoice;
  final Color statusColor;
  const _InvoiceSheet({required this.invoice, required this.statusColor});

  @override
  State<_InvoiceSheet> createState() => _InvoiceSheetState();
}

class _InvoiceSheetState extends State<_InvoiceSheet> {
  final _amount = TextEditingController();
  bool _collecting = false;
  bool _full = true;
  String _mode = 'Cash';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final i = widget.invoice;
    double amount = 0;
    if (!_full) {
      amount = double.tryParse(_amount.text.trim()) ?? 0;
      if (amount <= 0 || amount > i.dueAmount + 0.001) {
        setState(() => _error =
            'Enter an amount above 0 and up to ${formatRupees(i.dueAmount)}.');
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await DistributorManageService.reconcile(
          invoiceId: i.id, full: _full, amount: amount, mode: _mode);
      if (!mounted) return;
      showStatus(context, 'Payment recorded.');
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not record payment.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.invoice;
    final hasDue = i.dueAmount > 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // Hero: amount due + paid bar
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: hasDue ? _redTint : _greenTint,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(hasDue ? 'Amount due' : 'Fully paid',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: hasDue
                        ? AppColors.dangerText
                        : AppColors.successText)),
            const Spacer(),
            StatusPill(label: i.label, color: widget.statusColor),
          ]),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(formatRupees(hasDue ? i.dueAmount : i.subtotal),
                style: TextStyle(
                    fontSize: 32,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    color: hasDue
                        ? AppColors.dangerText
                        : AppColors.successText)),
          ),
          const SizedBox(height: 12),
          _PaidBar(i.paidAmount, i.subtotal, AppColors.successText),
          const SizedBox(height: 8),
          Row(children: [
            Text('Paid ${formatRupees(i.paidAmount)}',
                style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.successText)),
            const Spacer(),
            Text('Total ${formatRupees(i.subtotal)}',
                style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text)),
          ]),
        ]),
      ),
      const SizedBox(height: 14),
      _group('Retailer', [
        InfoRow('Name', i.retailer),
        InfoRow('Code', i.retailerCode),
        InfoRow('Mobile', i.retailerMobile),
        InfoRow('City', i.retailerCity),
      ]),
      _group('Invoice', [
        InfoRow('Invoice date', shortDate(i.invoiceDate)),
        InfoRow('Due date', shortDate(i.dueDate),
            color: i.isOverdue ? AppColors.dangerText : null),
        InfoRow('Payment mode', i.paymentMethod),
        InfoRow('Order', i.orderId > 0 ? '#${i.orderId}' : ''),
      ]),
      if (i.canCollect) ...[
        const SizedBox(height: 4),
        if (!_collecting)
          PrimaryBtn('Collect payment',
              onPressed: () => setState(() => _collecting = true))
        else
          _collectForm(i),
      ],
    ]);
  }

  Widget _group(String title, List<Widget> rows) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: AppColors.inputBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title.toUpperCase(),
            style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: AppColors.muted)),
        const SizedBox(height: 4),
        ...rows,
      ]),
    );
  }

  Widget _collectForm(InvoiceItem i) {
    OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c, width: w));
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _blueTint.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _blue.withValues(alpha: 0.25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Collect payment',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
                color: AppColors.text)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
              child: _opt('Full  ${formatRupees(i.dueAmount)}', _full,
                  () => setState(() => _full = true))),
          const SizedBox(width: 8),
          Expanded(
              child:
                  _opt('Partial', !_full, () => setState(() => _full = false))),
        ]),
        if (!_full) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.text),
            decoration: InputDecoration(
              labelText: 'Amount',
              prefixText: '₹ ',
              labelStyle: _label,
              isDense: true,
              filled: true,
              fillColor: AppColors.card,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              border: b(AppColors.border),
              enabledBorder: b(AppColors.border),
              focusedBorder: b(_blue, 1.5),
            ),
          ),
        ],
        const SizedBox(height: 14),
        const Text('Payment mode', style: _label),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final m in _modes)
            ChoiceChip(
              label: Text(m),
              selected: _mode == m,
              showCheckmark: false,
              onSelected: _busy ? null : (_) => setState(() => _mode = m),
              selectedColor: _blue,
              backgroundColor: AppColors.card,
              side: BorderSide(color: _mode == m ? _blue : AppColors.border),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11)),
              labelStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _mode == m ? Colors.white : AppColors.text),
            ),
        ]),
        if (_error != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: _redTint, borderRadius: BorderRadius.circular(10)),
            child: Text(_error!,
                style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.dangerText)),
          ),
        const SizedBox(height: 14),
        PrimaryBtn('Confirm payment', busy: _busy, onPressed: _submit),
      ]),
    );
  }

  Widget _opt(String t, bool sel, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _busy ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: sel ? _blue : AppColors.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: sel ? _blue : AppColors.border),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(t,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: sel ? Colors.white : AppColors.text)),
          ),
        ),
      );
}