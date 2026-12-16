import 'dart:async';

import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api_client.dart';
import '../../../widgets/app_widgets.dart';
import '../../../widgets/pagination_bar.dart';
import '../core/distributor_cart_models.dart' show formatRupees;
import '../distributor_widgets.dart';
import 'manage_service.dart';
import 'manage_widgets.dart';
import 'pending_payments_models.dart';

const _blue = Color(0xFF2F6BFF);
const _blueTint = Color(0xFFE6EEFF);
const _greenTint = Color(0xFFE3F8EF);
const _redTint = Color(0xFFFFE8E9);
const _orange = Color(0xFFF59E0B);

const _shadow = [
  BoxShadow(color: Color(0x0F1E2A3B), blurRadius: 14, offset: Offset(0, 4)),
];

const _collectModes = [
  'Cash',
  'Cheque',
  'UPI',
  'Bank Transfer',
  'NEFT',
  'RTGS',
  'IMPS',
];

/// Distributor -> Pending Payments.
/// API: GET v1/distributor/pending-payments.
class DistributorPendingPaymentsScreen extends StatefulWidget {
  const DistributorPendingPaymentsScreen({super.key});

  @override
  State<DistributorPendingPaymentsScreen> createState() =>
      _DistributorPendingPaymentsScreenState();
}

class _DistributorPendingPaymentsScreenState
    extends State<DistributorPendingPaymentsScreen> {
  static const int _limit = 15;

  final _searchCtrl = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;
  bool _searching = false;

  List<DistributorPendingPaymentItem> _items = [];
  double _totalAmount = 0;
  int _totalCount = 0;
  int _overdueCount = 0;
  double _overdueAmount = 0;
  int _page = 1;
  int _totalPages = 1;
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
      final r = await DistributorManageService.getPendingPayments(
        page: page,
        limit: _limit,
        search: _searchCtrl.text,
      );
      if (!mounted) return;
      setState(() {
        _items = r.items;
        _totalAmount = r.totalAmount;
        _totalCount = r.totalCount;
        _overdueCount = r.overdueCount;
        _overdueAmount = r.overdueAmount;
        _page = r.page;
        _totalPages = r.totalPages;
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
      if (_items.isNotEmpty) {
        showStatus(context, e.message, error: true);
      }
    } catch (_) {
      if (!mounted) return;
      const msg = 'Could not load pending payments.';
      setState(() {
        _error = msg;
        _loading = false;
      });
      if (_items.isNotEmpty) {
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

  Future<void> _openDetail(DistributorPendingPaymentItem item) async {
    final changed = await showManageSheet<bool>(
      context,
      title: item.title,
      child: _PendingPaymentSheet(item: item),
    );
    if (changed == true && mounted) {
      _load(_page, silent: true);
    }
  }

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
            strokeWidth: 1.5,
          ),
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
                  hintText: 'Invoice, retailer, mobile, city',
                  hintStyle: TextStyle(fontSize: 15, color: AppColors.muted),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              )
            : const Text(
                'Pending Payments',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
        actions: [
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search',
            icon: Icon(
              _searching ? Icons.close_rounded : Icons.search_rounded,
              color: AppColors.text,
            ),
            onPressed: _toggleSearch,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _body(),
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
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off, size: 40, color: AppColors.muted),
            const SizedBox(height: 12),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.dangerText),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => _load(_page),
              child: const Text('Retry'),
            ),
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
          pad,
          12,
          pad,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          _summaryCard(),
          const SizedBox(height: 14),
          if (_items.isEmpty) ...[
            const SizedBox(height: 60),
            const Icon(
              Icons.account_balance_wallet_outlined,
              size: 56,
              color: AppColors.muted,
            ),
            const SizedBox(height: 12),
            const Center(
              child: Text(
                'No pending payments found.',
                style: TextStyle(color: AppColors.muted, fontSize: 15),
              ),
            ),
          ] else
            for (final item in _items) ...[
              _PendingTile(item, onTap: () => _openDetail(item)),
              const SizedBox(height: 12),
            ],
          if (_totalPages > 1)
            PaginationBar(
              currentPage: _page,
              totalPages: _totalPages,
              totalItems: _totalCount,
              limit: _limit,
              itemLabel: 'payments',
              onPage: _load,
            ),
        ],
      ),
    );
  }

  Widget _summaryCard() {
    return Container(
      decoration: BoxDecoration(
        color: _orange,
        borderRadius: BorderRadius.circular(18),
        boxShadow: _shadow,
      ),
      padding: const EdgeInsets.only(left: 5),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
        decoration: const BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.horizontal(
            left: Radius.circular(14),
            right: Radius.circular(18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TOTAL PENDING OUTSTANDING',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: Color(0xFFD97706),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$_totalCount pending',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                formatRupees(_totalAmount),
                style: const TextStyle(
                  fontSize: 28,
                  height: 1.05,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: Color(0xFFD97706),
                ),
              ),
            ),
            if (_overdueCount > 0 || _overdueAmount > 0) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _redTint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  [
                    if (_overdueCount > 0) '$_overdueCount overdue',
                    if (_overdueAmount > 0) formatRupees(_overdueAmount),
                  ].join('  ·  '),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.dangerText,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PaidBar extends StatelessWidget {
  final double paid;
  final double total;
  const _PaidBar(this.paid, this.total);

  @override
  Widget build(BuildContext context) {
    final f = total <= 0 ? 0.0 : (paid / total).clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: LinearProgressIndicator(
        value: f,
        minHeight: 7,
        backgroundColor: AppColors.border,
        valueColor: const AlwaysStoppedAnimation<Color>(AppColors.successText),
      ),
    );
  }
}

class _PendingTile extends StatelessWidget {
  final DistributorPendingPaymentItem item;
  final VoidCallback onTap;
  const _PendingTile(this.item, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final statusColor =
        item.isOverdue ? AppColors.dangerText : kAmber;
    final sub = [
      item.retailerCity,
      if (item.paymentMethod.isNotEmpty) item.paymentMethod,
    ].where((e) => e.isNotEmpty).join('  ·  ');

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
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Text(
                      item.retailer.isEmpty
                          ? '?'
                          : item.retailer.substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _blue,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.retailer,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _blue,
                          ),
                        ),
                        if (sub.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusPill(label: item.statusLabel, color: statusColor),
                ]),
                if (item.totalAmount > 0) ...[
                  const SizedBox(height: 14),
                  _PaidBar(item.paidAmount, item.totalAmount),
                ],
                const SizedBox(height: 12),
                Row(children: [
                  if (item.totalAmount > 0) ...[
                    _amt(
                      'Total',
                      formatRupees(item.totalAmount),
                      AppColors.text,
                      AppColors.bg,
                    ),
                    const SizedBox(width: 8),
                    _amt(
                      'Paid',
                      formatRupees(item.paidAmount),
                      AppColors.successText,
                      _greenTint,
                    ),
                    const SizedBox(width: 8),
                  ],
                  _amt(
                    'Due',
                    formatRupees(item.dueAmount),
                    AppColors.dangerText,
                    _redTint,
                  ),
                ]),
                if (item.dueDate.isNotEmpty || item.canCollect)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Row(children: [
                      if (item.dueDate.isNotEmpty) ...[
                        Icon(
                          item.isOverdue
                              ? Icons.warning_amber_rounded
                              : Icons.event_outlined,
                          size: 16,
                          color: item.isOverdue
                              ? AppColors.dangerText
                              : AppColors.muted,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          item.isOverdue
                              ? 'Overdue since ${shortDate(item.dueDate)}'
                              : 'Due on ${shortDate(item.dueDate)}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: item.isOverdue
                                ? AppColors.dangerText
                                : AppColors.muted,
                          ),
                        ),
                      ],
                      const Spacer(),
                      Text(
                        item.canCollect ? 'Collect' : 'Details',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _blue,
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: _blue,
                      ),
                    ]),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _amt(String k, String v, Color c, Color bg) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                k,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  v,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: c,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

class _PendingPaymentSheet extends StatefulWidget {
  final DistributorPendingPaymentItem item;
  const _PendingPaymentSheet({required this.item});

  @override
  State<_PendingPaymentSheet> createState() => _PendingPaymentSheetState();
}

class _PendingPaymentSheetState extends State<_PendingPaymentSheet> {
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
    final item = widget.item;
    double amount = 0;
    if (!_full) {
      amount = double.tryParse(_amount.text.trim()) ?? 0;
      if (amount <= 0 || amount > item.dueAmount + 0.001) {
        setState(() => _error =
            'Enter an amount above 0 and up to ${formatRupees(item.dueAmount)}.');
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await DistributorManageService.reconcile(
        invoiceId: item.id,
        full: _full,
        amount: amount,
        mode: _mode,
      );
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
    final item = widget.item;
    final statusColor = item.isOverdue ? AppColors.dangerText : kAmber;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _redTint,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Text(
              'Amount due',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.dangerText,
              ),
            ),
            const Spacer(),
            StatusPill(label: item.statusLabel, color: statusColor),
          ]),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatRupees(item.dueAmount),
              style: const TextStyle(
                fontSize: 32,
                height: 1.1,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
                color: AppColors.dangerText,
              ),
            ),
          ),
          if (item.totalAmount > 0) ...[
            const SizedBox(height: 12),
            _PaidBar(item.paidAmount, item.totalAmount),
            const SizedBox(height: 8),
            Row(children: [
              Text(
                'Paid ${formatRupees(item.paidAmount)}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.successText,
                ),
              ),
              const Spacer(),
              Text(
                'Total ${formatRupees(item.totalAmount)}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
            ]),
          ],
        ]),
      ),
      const SizedBox(height: 14),
      _group('Retailer', [
        InfoRow('Name', item.retailer),
        InfoRow('Code', item.retailerCode),
        InfoRow('Mobile', item.retailerMobile),
        InfoRow('City', item.retailerCity),
      ]),
      _group('Invoice', [
        InfoRow('Invoice date', shortDate(item.invoiceDate)),
        InfoRow(
          'Due date',
          shortDate(item.dueDate),
          color: item.isOverdue ? AppColors.dangerText : null,
        ),
        InfoRow('Payment mode', item.paymentMethod),
        InfoRow('Order', item.orderId > 0 ? '#${item.orderId}' : ''),
      ]),
      if (item.invoicePdfUrl.isNotEmpty) ...[
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => openUrlExternal(context, item.invoicePdfUrl),
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
            label: const Text('View Invoice PDF'),
          ),
        ),
        const SizedBox(height: 10),
      ],
      if (item.canCollect) ...[
        if (!_collecting)
          PrimaryBtn(
            'Collect payment',
            onPressed: () => setState(() => _collecting = true),
          )
        else
          _collectForm(item),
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
        Text(
          title.toUpperCase(),
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 4),
        ...rows,
      ]),
    );
  }

  Widget _collectForm(DistributorPendingPaymentItem item) {
    OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c, width: w),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _blueTint.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _blue.withValues(alpha: 0.25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text(
          'Collect payment',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: _opt(
              'Full  ${formatRupees(item.dueAmount)}',
              _full,
              () => setState(() => _full = true),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _opt(
              'Partial',
              !_full,
              () => setState(() => _full = false),
            ),
          ),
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
              color: AppColors.text,
            ),
            decoration: InputDecoration(
              labelText: 'Amount',
              prefixText: '₹ ',
              labelStyle: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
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
        const Text(
          'Payment mode',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final m in _collectModes)
            ChoiceChip(
              label: Text(m),
              selected: _mode == m,
              showCheckmark: false,
              onSelected: _busy ? null : (_) => setState(() => _mode = m),
              selectedColor: _blue,
              backgroundColor: AppColors.card,
              side: BorderSide(color: _mode == m ? _blue : AppColors.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
              labelStyle: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _mode == m ? Colors.white : AppColors.text,
              ),
            ),
        ]),
        if (_error != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _redTint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              _error!,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.dangerText,
              ),
            ),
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
            child: Text(
              t,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: sel ? Colors.white : AppColors.text,
              ),
            ),
          ),
        ),
      );
}
