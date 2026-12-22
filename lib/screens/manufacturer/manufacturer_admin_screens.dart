import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../distributor/distributor_widgets.dart' show ErrorView, StatusPill;
import '../invoice_webview_screen.dart';
import 'manufacturer_admin_models.dart';
import 'manufacturer_service.dart';

const Color _cBlue = Color(0xFF1A6FD4);
const Color _cBlueBg = Color(0xFFEFF6FF);
const Color _cGreen = Color(0xFF10B981);
const Color _cGreenBg = Color(0xFFECFDF5);
const Color _cOrange = Color(0xFFF59E0B);
const Color _cOrangeBg = Color(0xFFFFFBEB);
const Color _cRed = Color(0xFFEF4444);
const Color _cRedBg = Color(0xFFFEF2F2);
const Color _cPurple = Color(0xFF7C3AED);
const Color _cPurpleBg = Color(0xFFF5F3FF);
const Color _cTeal = Color(0xFF0D9488);
const Color _cTealBg = Color(0xFFF0FDFA);

Color _statusTone(String status) {
  final s = status.toLowerCase();
  if (s.contains('solved') ||
      s.contains('resolved') ||
      s.contains('closed') ||
      s.contains('completed') ||
      s.contains('approved') ||
      s.contains('received') ||
      s.contains('active') ||
      s.contains('delivered')) {
    return _cGreen;
  }
  if (s.contains('reject') ||
      s.contains('cancel') ||
      s.contains('inactive') ||
      s.contains('fail') ||
      s.contains('overdue')) {
    return _cRed;
  }
  if (s.contains('pending') || s.contains('wait') || s.contains('review')) {
    return _cOrange;
  }
  if (s.contains('dispatch') || s.contains('transit') || s.contains('ship')) {
    return _cPurple;
  }
  return _cBlue;
}

Future<void> _openExternalUrl(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  try {
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      showStatus(context, 'Could not open link.', error: true);
    }
  } catch (_) {
    if (context.mounted) {
      showStatus(context, 'Could not open link.', error: true);
    }
  }
}

Widget _searchField({
  required TextEditingController controller,
  required String hint,
  required ValueChanged<String> onChanged,
  required VoidCallback onClear,
  ValueChanged<String>? onSubmitted,
}) =>
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        textInputAction: TextInputAction.search,
        style: const TextStyle(fontSize: 13.5, color: AppColors.text),
        decoration: InputDecoration(
          border: InputBorder.none,
          icon: const Icon(Icons.search_rounded, size: 19, color: AppColors.muted),
          hintText: hint,
          hintStyle: const TextStyle(fontSize: 13, color: AppColors.muted),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: onClear,
                ),
        ),
      ),
    );

Widget _summaryCard({
  required IconData icon,
  required Color color,
  required Color bg,
  required String label,
  required String value,
  bool selected = false,
  VoidCallback? onTap,
}) {
  final card = Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: selected ? color : AppColors.border,
        width: selected ? 1.5 : 1,
      ),
    ),
    child: Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
  if (onTap == null) return card;
  return InkWell(
    borderRadius: BorderRadius.circular(14),
    onTap: onTap,
    child: card,
  );
}

Widget _filterChips({
  required List<(String, String)> options,
  required String selected,
  required ValueChanged<String> onSelected,
  Color activeColor = _cBlue,
}) =>
    SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final opt = options[i];
          final isSel = opt.$1 == selected;
          return ChoiceChip(
            label: Text(opt.$2),
            selected: isSel,
            onSelected: (_) => onSelected(opt.$1),
            showCheckmark: false,
            backgroundColor: AppColors.card,
            selectedColor: activeColor.withValues(alpha: 0.14),
            side: BorderSide(
              color: isSel ? activeColor : AppColors.border,
            ),
            labelStyle: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: isSel ? activeColor : AppColors.text,
            ),
          );
        },
      ),
    );

Widget _detailRow(String label, String value) {
  if (value.trim().isEmpty) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 118,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _loadMoreFooter({
  required bool hasMore,
  required bool loadingMore,
  required VoidCallback onLoadMore,
}) {
  if (!hasMore) return const SizedBox(height: 16);
  return Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 20),
    child: Center(
      child: loadingMore
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            )
          : OutlinedButton(
              onPressed: onLoadMore,
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                side: const BorderSide(color: AppColors.border),
              ),
              child: const Text('Load more'),
            ),
    ),
  );
}

Widget _sheetShell({
  required BuildContext context,
  required String title,
  String? subtitle,
  Widget? trailing,
  required List<Widget> children,
}) {
  return SafeArea(
    child: DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (_, scrollController) => Container(
        decoration: const BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.text,
                          ),
                        ),
                        if (subtitle != null && subtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  ?trailing,
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.border),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
                children: children,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ───────────────── 1. Stock Transfer History ─────────────────

class ManufacturerStockTransferHistoryScreen extends StatefulWidget {
  final Future<ManufacturerTransferHistoryPage> Function({
    required int page,
    required int limit,
    required String search,
    required String status,
  })? pageLoader;
  final Future<ManufacturerTransferRecord?> Function(int transferId)?
      detailLoader;

  const ManufacturerStockTransferHistoryScreen({
    super.key,
    this.pageLoader,
    this.detailLoader,
  });

  @override
  State<ManufacturerStockTransferHistoryScreen> createState() =>
      _ManufacturerStockTransferHistoryScreenState();
}

class _ManufacturerStockTransferHistoryScreenState
    extends State<ManufacturerStockTransferHistoryScreen> {
  static const int _limit = 12;

  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  List<ManufacturerTransferRecord> _items = [];
  Map<String, dynamic> _summary = const {};
  ManufacturerPager _pager = const ManufacturerPager(limit: _limit);
  String _search = '';
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(page: 1);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({required int page, bool silent = false}) async {
    if (page == 1) {
      if (!silent) {
        setState(() {
          _loading = true;
          _error = null;
        });
      }
    } else {
      setState(() => _loadingMore = true);
    }

    try {
      final result = widget.pageLoader != null
          ? await widget.pageLoader!(
              page: page,
              limit: _limit,
              search: _search,
              status: '',
            )
          : await ManufacturerService.getStockTransferHistory(
              page: page,
              limit: _limit,
              search: _search,
              status: '',
            );
      if (!mounted) return;
      setState(() {
        if (page == 1) {
          _items = result.items;
          _summary = result.summary;
        } else {
          _items = [..._items, ...result.items];
        }
        _pager = result.pagination;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (page == 1) _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (page == 1) _error = 'Could not load stock transfer history.';
      });
    }
  }

  void _onSearch(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _search = value.trim();
      _load(page: 1);
    });
  }

  void _submitSearch() {
    _debounce?.cancel();
    _search = _searchCtrl.text.trim();
    _load(page: 1);
  }

  void _openDetail(ManufacturerTransferRecord record) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TransferDetailSheet(
        record: record,
        detailLoader: widget.detailLoader,
      ),
    );
  }

  Future<void> _openNote(ManufacturerTransferRecord record) async {
    final directUrl = (record.noteUrl ?? '').trim();
    if (directUrl.isNotEmpty) {
      await _launchNoteUrl(record, directUrl);
      return;
    }
    if (record.id > 0) {
      try {
        final fetched = widget.detailLoader != null
            ? await widget.detailLoader!(record.id)
            : await ManufacturerService.getStockTransferDetail(record.id);
        if (!mounted) return;
        if (fetched != null) {
          final fetchedUrl = (fetched.noteUrl ?? '').trim();
          if (fetchedUrl.isNotEmpty) {
            await _launchNoteUrl(fetched, fetchedUrl);
            return;
          }
          _showNoteSheet(fetched);
          return;
        }
      } catch (_) {
        // Fall back to formatted Transfer Note sheet with available data.
      }
    }
    if (!mounted) return;
    _showNoteSheet(record);
  }

  Future<void> _launchNoteUrl(
    ManufacturerTransferRecord record,
    String rawUrl,
  ) async {
    final url = resolveAppDocumentUrl(rawUrl);
    final uri = Uri.tryParse(url);
    if (url.isEmpty || uri == null || !uri.hasScheme) {
      _showNoteSheet(record);
      return;
    }
    final low = url.toLowerCase();
    if (low.endsWith('.pdf') || low.contains('.pdf?')) {
      try {
        final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (opened) return;
      } catch (_) {}
    }
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InvoiceWebViewScreen(
          invoiceId: record.displayNumber,
          url: url,
        ),
      ),
    );
  }

  void _showNoteSheet(ManufacturerTransferRecord record) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TransferNoteSheet(
        record: record,
        detailLoader: widget.detailLoader,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalTransfers = _pager.total > 0 ? _pager.total : _items.length;
    final totalUnits = _summary['total_units'] != null
        ? int.tryParse('${_summary['total_units']}') ?? 0
        : _items.fold<int>(0, (s, e) => s + e.totalUnits);
    final totalAmount = _summary['total_amount'] != null ||
            _summary['total_value'] != null
        ? double.tryParse(
                '${_summary['total_amount'] ?? _summary['total_value']}',
              ) ??
            0
        : _items.fold<double>(0, (s, e) => s + e.totalAmount);

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Stock Transfer History',
          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.text),
        ),
      ),
      body: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _items.isEmpty
              ? ErrorView(message: _error!, onRetry: () => _load(page: 1))
              : RefreshIndicator(
                  onRefresh: () => _load(page: 1, silent: true),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      context.pagePad,
                      8,
                      context.pagePad,
                      24 + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      ResponsiveGrid(
                        minTile: 135,
                        minColumns: 2,
                        maxColumns: 3,
                        spacing: 10,
                        children: [
                          _summaryCard(
                            icon: Icons.swap_horiz_rounded,
                            color: _cPurple,
                            bg: _cPurpleBg,
                            label: 'Transfers',
                            value: '$totalTransfers',
                          ),
                          _summaryCard(
                            icon: Icons.inventory_2_outlined,
                            color: _cTeal,
                            bg: _cTealBg,
                            label: 'Total Units',
                            value: '$totalUnits',
                          ),
                          _summaryCard(
                            icon: Icons.currency_rupee_rounded,
                            color: _cBlue,
                            bg: _cBlueBg,
                            label: 'Transfer Value',
                            value: formatInr(totalAmount, decimals: false),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _searchField(
                              controller: _searchCtrl,
                              hint: 'Search transfer # or name...',
                              onChanged: _onSearch,
                              onSubmitted: (_) => _submitSearch(),
                              onClear: () {
                                _debounce?.cancel();
                                _searchCtrl.clear();
                                _search = '';
                                _load(page: 1);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 46,
                            child: FilledButton(
                              onPressed: _submitSearch,
                              style: FilledButton.styleFrom(
                                backgroundColor: _cBlue,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(11),
                                ),
                              ),
                              child: const Text(
                                'Go',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_loading) ...[
                        const SizedBox(height: 8),
                        const LinearProgressIndicator(minHeight: 2),
                      ],
                      const SizedBox(height: 12),
                      if (_items.isEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 48),
                          alignment: Alignment.center,
                          child: const Text(
                            'No stock transfer history found.',
                            style: TextStyle(
                              fontSize: 14,
                              color: AppColors.muted,
                            ),
                          ),
                        )
                      else ...[
                        for (final item in _items) ...[
                          _TransferHistoryCard(
                            record: item,
                            onViewItems: () => _openDetail(item),
                            onNote: () => _openNote(item),
                          ),
                          const SizedBox(height: 10),
                        ],
                        _loadMoreFooter(
                          hasMore: _pager.hasMore,
                          loadingMore: _loadingMore,
                          onLoadMore: () => _load(page: _pager.page + 1),
                        ),
                      ],
                    ],
                  ),
                ),
    );
  }
}

class _TransferHistoryCard extends StatelessWidget {
  final ManufacturerTransferRecord record;
  final VoidCallback onViewItems;
  final VoidCallback onNote;

  const _TransferHistoryCard({
    required this.record,
    required this.onViewItems,
    required this.onNote,
  });

  Widget _kvRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.5),
        child: Row(
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
            const Spacer(),
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final statusColor = _statusTone(record.status);
    final receivedText = record.receivedAt.isNotEmpty
        ? record.receivedAt
        : (record.extraFields['Received At'] ?? '');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.displayNumber.startsWith('#')
                          ? record.displayNumber
                          : '#${record.displayNumber}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text,
                      ),
                    ),
                    if (record.createdAt.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(
                            Icons.calendar_today_outlined,
                            size: 11.5,
                            color: AppColors.muted,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              record.createdAt,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (record.status.isNotEmpty)
                StatusPill(label: record.status, color: statusColor),
            ],
          ),
          const SizedBox(height: 10),
          _kvRow('To Distributor', record.counterpartyName),
          if (record.totalItems > 0)
            _kvRow('Total Items', '${record.totalItems} Products'),
          if (record.totalUnits > 0)
            _kvRow('Total Quantity', '${record.totalUnits} Units'),
          if (receivedText.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: _cGreenBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _cGreen.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 14,
                    color: _cGreen,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Received: $receivedText',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _cGreen,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (record.remarks.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              record.remarks,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
          const SizedBox(height: 10),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text(
                'Total Amount',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const Spacer(),
              Text(
                formatInr(record.totalAmount),
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: _cBlue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onViewItems,
                  icon: const Icon(Icons.list_alt_rounded, size: 15),
                  label: const Text('View Items'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _cGreenBg,
                    foregroundColor: _cGreen,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                      side: BorderSide(color: _cGreen.withValues(alpha: 0.25)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onNote,
                  icon: const Icon(Icons.description_outlined, size: 15),
                  label: const Text('Note'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _cBlueBg,
                    foregroundColor: _cBlue,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                      side: BorderSide(color: _cBlue.withValues(alpha: 0.25)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TransferNoteSheet extends StatefulWidget {
  final ManufacturerTransferRecord record;
  final Future<ManufacturerTransferRecord?> Function(int transferId)?
      detailLoader;

  const _TransferNoteSheet({
    required this.record,
    this.detailLoader,
  });

  @override
  State<_TransferNoteSheet> createState() => _TransferNoteSheetState();
}

class _TransferNoteSheetState extends State<_TransferNoteSheet> {
  late ManufacturerTransferRecord _record = widget.record;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (_record.id > 0 && _record.items.isEmpty) {
      _loadDetail();
    }
  }

  Future<void> _loadDetail() async {
    setState(() => _loading = true);
    try {
      final fetched = widget.detailLoader != null
          ? await widget.detailLoader!(_record.id)
          : await ManufacturerService.getStockTransferDetail(_record.id);
      if (!mounted) return;
      if (fetched != null) setState(() => _record = fetched);
    } catch (_) {
      // Keep summary record.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _record;
    final receivedText = r.receivedAt.isNotEmpty
        ? r.receivedAt
        : (r.extraFields['Received At'] ?? '');

    return _sheetShell(
      context: context,
      title: 'Stock Transfer Note',
      subtitle: r.displayNumber.startsWith('#')
          ? r.displayNumber
          : '#${r.displayNumber}',
      trailing: r.status.isNotEmpty
          ? StatusPill(label: r.status, color: _statusTone(r.status))
          : null,
      children: [
        if (_loading) ...[
          const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 12),
        ],
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              _detailRow('Transfer #', r.displayNumber),
              _detailRow('Date', r.createdAt),
              _detailRow(
                'From',
                r.manufacturerName.isNotEmpty ? r.manufacturerName : r.fromName,
              ),
              _detailRow('To Distributor', r.counterpartyName),
              _detailRow('Status', r.status),
              if (receivedText.isNotEmpty) _detailRow('Received At', receivedText),
              _detailRow('Remarks', r.remarks),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Items Summary (${r.items.length})',
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: 8),
        if (r.items.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.bg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              _loading
                  ? 'Loading transfer note items...'
                  : 'No line items returned for this note.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                for (var idx = 0; idx < r.items.length; idx++) ...[
                  Padding(
                    padding: const EdgeInsets.all(11),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.items[idx].productName.isNotEmpty
                                    ? r.items[idx].productName
                                    : 'Product #${r.items[idx].productId}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text,
                                ),
                              ),
                              if (r.items[idx].productCode.isNotEmpty)
                                Text(
                                  r.items[idx].productCode,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Text(
                          '${r.items[idx].quantity} pcs',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          formatInr(r.items[idx].lineTotal),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (idx < r.items.length - 1)
                    const Divider(height: 1, color: AppColors.border),
                ],
              ],
            ),
          ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _cBlueBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _cBlue.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'TOTAL QUANTITY',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted,
                    ),
                  ),
                  Text(
                    '${r.totalUnits} Units',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'TOTAL AMOUNT',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted,
                    ),
                  ),
                  Text(
                    formatInr(r.totalAmount),
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: _cBlue,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if ((r.noteUrl ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () {
                final url = resolveAppDocumentUrl(r.noteUrl!);
                final uri = Uri.tryParse(url);
                if (uri != null && uri.hasScheme) {
                  _openExternalUrl(context, url);
                }
              },
              icon: const Icon(Icons.open_in_new_rounded, size: 17),
              label: const Text('Open Full Note / PDF'),
              style: FilledButton.styleFrom(
                backgroundColor: _cBlue,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TransferDetailSheet extends StatefulWidget {
  final ManufacturerTransferRecord record;
  final Future<ManufacturerTransferRecord?> Function(int transferId)?
      detailLoader;

  const _TransferDetailSheet({
    required this.record,
    this.detailLoader,
  });

  @override
  State<_TransferDetailSheet> createState() => _TransferDetailSheetState();
}

class _TransferDetailSheetState extends State<_TransferDetailSheet> {
  late ManufacturerTransferRecord _record = widget.record;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (_record.id > 0 && (_record.items.isEmpty || widget.detailLoader != null)) {
      _loadDetail();
    }
  }

  Future<void> _loadDetail() async {
    setState(() => _loading = true);
    try {
      final fetched = widget.detailLoader != null
          ? await widget.detailLoader!(_record.id)
          : await ManufacturerService.getStockTransferDetail(_record.id);
      if (!mounted) return;
      if (fetched != null) setState(() => _record = fetched);
    } catch (_) {
      // Keep summary record details already available from list response.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _record;
    return _sheetShell(
      context: context,
      title: r.displayNumber,
      subtitle: r.createdAt.isNotEmpty ? r.createdAt : 'Stock Transfer Details',
      trailing: r.status.isNotEmpty
          ? StatusPill(label: r.status, color: _statusTone(r.status))
          : null,
      children: [
        if (_loading) ...[
          const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 12),
        ],
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              _detailRow('Distributor', r.counterpartyName),
              _detailRow('From', r.manufacturerName.isNotEmpty ? r.manufacturerName : r.fromName),
              _detailRow('To', r.toName),
              _detailRow('Status', r.status),
              _detailRow('Total Items', r.totalItems > 0 ? '${r.totalItems}' : ''),
              _detailRow('Total Units', r.totalUnits > 0 ? '${r.totalUnits}' : ''),
              _detailRow(
                'Total Value',
                r.totalAmount > 0 ? formatInr(r.totalAmount) : '',
              ),
              _detailRow('Remarks', r.remarks),
              for (final e in r.extraFields.entries)
                _detailRow(e.key, e.value),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Transferred Items (${r.items.length})',
          style: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: 10),
        if (r.items.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
            decoration: BoxDecoration(
              color: AppColors.bg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _loading
                  ? 'Loading transferred items...'
                  : 'No line item details available for this transfer.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
          )
        else
          for (final line in r.items) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _cBlueBg,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: line.imageUrl != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(9),
                            child: Image.network(
                              line.imageUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.inventory_2_outlined,
                                size: 19,
                                color: _cBlue,
                              ),
                            ),
                          )
                        : const Icon(
                            Icons.inventory_2_outlined,
                            size: 19,
                            color: _cBlue,
                          ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          line.productName.isNotEmpty
                              ? line.productName
                              : 'Product #${line.productId}',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (line.productCode.isNotEmpty) line.productCode,
                            if (line.brand.isNotEmpty) line.brand,
                            'Qty: ${line.quantity}',
                            if (line.unitPrice > 0)
                              formatInr(line.unitPrice, decimals: false),
                          ].join(' · '),
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (line.lineTotal > 0)
                    Text(
                      formatInr(line.lineTotal, decimals: false),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }
}

// ───────────────── 2. Support Tickets ─────────────────

class ManufacturerSupportTicketsScreen extends StatefulWidget {
  final Future<ManufacturerSupportTicketsPage> Function({
    required int page,
    required int limit,
    required String search,
    required String status,
  })? pageLoader;
  final Future<String> Function({
    required int ticketId,
    required String status,
    required String solutionComment,
  })? statusUpdater;

  const ManufacturerSupportTicketsScreen({
    super.key,
    this.pageLoader,
    this.statusUpdater,
  });

  @override
  State<ManufacturerSupportTicketsScreen> createState() =>
      _ManufacturerSupportTicketsScreenState();
}

class _ManufacturerSupportTicketsScreenState
    extends State<ManufacturerSupportTicketsScreen> {
  static const int _limit = 20;
  static const List<(String, String)> _statuses = [
    ('', 'All'),
    ('open', 'Open'),
    ('pending', 'Pending'),
    ('solved', 'Solved'),
  ];

  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  List<ManufacturerSupportTicket> _tickets = [];
  ManufacturerSupportSummary _summary = const ManufacturerSupportSummary();
  ManufacturerPager _pager = const ManufacturerPager(limit: _limit);
  bool _canUpdateStatus = true;
  String _search = '';
  String _status = '';
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(page: 1);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({required int page, bool silent = false}) async {
    if (page == 1) {
      if (!silent) {
        setState(() {
          _loading = true;
          _error = null;
        });
      }
    } else {
      setState(() => _loadingMore = true);
    }

    try {
      final res = widget.pageLoader != null
          ? await widget.pageLoader!(
              page: page,
              limit: _limit,
              search: _search,
              status: _status,
            )
          : await ManufacturerService.getSupportTickets(
              page: page,
              limit: _limit,
              search: _search,
              status: _status,
            );
      if (!mounted) return;
      setState(() {
        if (page == 1) {
          _tickets = res.tickets;
          _summary = res.summary;
          _canUpdateStatus = res.canUpdateStatus;
        } else {
          _tickets = [..._tickets, ...res.tickets];
        }
        _pager = res.pagination;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (page == 1) _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (page == 1) _error = 'Could not load support tickets.';
      });
    }
  }

  void _onSearch(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _search = value.trim();
      _load(page: 1);
    });
  }

  Future<void> _openTicket(ManufacturerSupportTicket ticket) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SupportTicketDetailSheet(
        ticket: ticket,
        canUpdateStatus: _canUpdateStatus,
        statusUpdater: widget.statusUpdater,
      ),
    );
    if (changed == true) _load(page: 1, silent: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Support Tickets',
          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.text),
        ),
      ),
      body: _loading && _tickets.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _tickets.isEmpty
              ? ErrorView(message: _error!, onRetry: () => _load(page: 1))
              : RefreshIndicator(
                  onRefresh: () => _load(page: 1, silent: true),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      context.pagePad,
                      8,
                      context.pagePad,
                      24 + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      ResponsiveGrid(
                        minTile: 140,
                        minColumns: 2,
                        maxColumns: 4,
                        spacing: 10,
                        children: [
                          _summaryCard(
                            icon: Icons.support_agent_rounded,
                            color: _cBlue,
                            bg: _cBlueBg,
                            label: 'Total',
                            value: '${_summary.total}',
                          ),
                          _summaryCard(
                            icon: Icons.mark_email_unread_outlined,
                            color: _cRed,
                            bg: _cRedBg,
                            label: 'Open',
                            value: '${_summary.open}',
                          ),
                          _summaryCard(
                            icon: Icons.schedule_rounded,
                            color: _cOrange,
                            bg: _cOrangeBg,
                            label: 'Pending',
                            value: '${_summary.pending}',
                          ),
                          _summaryCard(
                            icon: Icons.check_circle_outline_rounded,
                            color: _cGreen,
                            bg: _cGreenBg,
                            label: 'Solved',
                            value: '${_summary.solved}',
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _searchField(
                        controller: _searchCtrl,
                        hint: 'Search ticket #, subject, type...',
                        onChanged: _onSearch,
                        onClear: () {
                          _searchCtrl.clear();
                          _search = '';
                          _load(page: 1);
                        },
                      ),
                      const SizedBox(height: 10),
                      _filterChips(
                        options: _statuses,
                        selected: _status,
                        activeColor: _cBlue,
                        onSelected: (v) {
                          if (v == _status) return;
                          setState(() => _status = v);
                          _load(page: 1);
                        },
                      ),
                      if (_loading) ...[
                        const SizedBox(height: 8),
                        const LinearProgressIndicator(minHeight: 2),
                      ],
                      const SizedBox(height: 12),
                      if (_tickets.isEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 48),
                          alignment: Alignment.center,
                          child: const Text(
                            'No support tickets found.',
                            style: TextStyle(
                              fontSize: 14,
                              color: AppColors.muted,
                            ),
                          ),
                        )
                      else ...[
                        for (final t in _tickets) ...[
                          InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _openTicket(t),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.card,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        t.displayNumber,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: _cBlue,
                                        ),
                                      ),
                                      if (t.ticketType.isNotEmpty) ...[
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            t.ticketType,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: AppColors.muted,
                                            ),
                                          ),
                                        ),
                                      ] else
                                        const Spacer(),
                                      StatusPill(
                                        label: t.status,
                                        color: _statusTone(t.status),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    t.subject.isNotEmpty
                                        ? t.subject
                                        : 'Support Request',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.text,
                                    ),
                                  ),
                                  if (t.description.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      t.description,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          [
                                            if (t.userName.isNotEmpty)
                                              t.userName,
                                            if (t.userType.isNotEmpty)
                                              t.userType,
                                          ].join(' · '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ),
                                      if (t.createdAt.isNotEmpty)
                                        Text(
                                          t.createdAt,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        _loadMoreFooter(
                          hasMore: _pager.hasMore,
                          loadingMore: _loadingMore,
                          onLoadMore: () => _load(page: _pager.page + 1),
                        ),
                      ],
                    ],
                  ),
                ),
    );
  }
}

class _SupportTicketDetailSheet extends StatefulWidget {
  final ManufacturerSupportTicket ticket;
  final bool canUpdateStatus;
  final Future<String> Function({
    required int ticketId,
    required String status,
    required String solutionComment,
  })? statusUpdater;

  const _SupportTicketDetailSheet({
    required this.ticket,
    required this.canUpdateStatus,
    this.statusUpdater,
  });

  @override
  State<_SupportTicketDetailSheet> createState() =>
      _SupportTicketDetailSheetState();
}

class _SupportTicketDetailSheetState extends State<_SupportTicketDetailSheet> {
  late String _status = const ['Open', 'Pending', 'Solved'].firstWhere(
    (s) => s.toLowerCase() == widget.ticket.status.toLowerCase(),
    orElse: () => 'Open',
  );
  late final TextEditingController _commentCtrl =
      TextEditingController(text: widget.ticket.solutionComment);
  bool _saving = false;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final msg = widget.statusUpdater != null
          ? await widget.statusUpdater!(
              ticketId: widget.ticket.id,
              status: _status,
              solutionComment: _commentCtrl.text.trim(),
            )
          : await ManufacturerService.updateSupportTicketStatus(
              ticketId: widget.ticket.id,
              status: _status,
              solutionComment: _commentCtrl.text.trim(),
            );
      if (!mounted) return;
      showStatus(context, msg);
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showStatus(context, 'Failed to update ticket status.', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.ticket;
    return _sheetShell(
      context: context,
      title: t.displayNumber,
      subtitle: t.ticketType.isNotEmpty ? t.ticketType : 'Support Ticket',
      trailing: StatusPill(label: t.status, color: _statusTone(t.status)),
      children: [
        Text(
          t.subject.isNotEmpty ? t.subject : 'Support Request',
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: 8),
        if (t.description.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.bg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              t.description,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppColors.text,
              ),
            ),
          ),
        const SizedBox(height: 12),
        _detailRow('Raised By', [t.userName, t.userType].where((e) => e.isNotEmpty).join(' · ')),
        _detailRow('Mobile', t.userMobile),
        _detailRow('Email', t.userEmail),
        _detailRow('Order #', t.orderId),
        _detailRow('Priority', t.priority),
        _detailRow('Created At', t.createdAt),
        _detailRow('Solved By', t.solvedBy),
        _detailRow('Solved At', t.solvedAt),
        _detailRow('Rating', t.satisfactionRating),
        if (t.attachmentUrl != null) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _openExternalUrl(context, t.attachmentUrl!),
            icon: const Icon(Icons.attach_file_rounded, size: 17),
            label: const Text('View Attachment'),
          ),
        ],
        if (t.solutionAttachmentUrl != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _openExternalUrl(context, t.solutionAttachmentUrl!),
            icon: const Icon(Icons.description_outlined, size: 17),
            label: const Text('View Solution Attachment'),
          ),
        ],
        if (widget.canUpdateStatus && t.id > 0) ...[
          const SizedBox(height: 16),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 14),
          const Text(
            'Update Status',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final s in const ['Open', 'Pending', 'Solved'])
                ChoiceChip(
                  label: Text(s),
                  selected: _status == s,
                  onSelected: (_) => setState(() => _status = s),
                  selectedColor: _statusTone(s).withValues(alpha: 0.15),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _status == s ? _statusTone(s) : AppColors.text,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _commentCtrl,
            maxLines: 3,
            decoration: inputDecoration(hint: 'Add solution comment / remarks...'),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: _cBlue,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Save Update',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ),
        ],
      ],
    );
  }
}

// ───────────────── 3. Manage Retailers / Salesman / Distributor ─────────────────

class ManufacturerDirectoryScreen extends StatefulWidget {
  final ManufacturerDirectoryType type;
  final Future<ManufacturerDirectoryPage> Function({
    required int page,
    required int limit,
    required String search,
    required String status,
  })? pageLoader;
  final Future<ManufacturerDirectoryItem?> Function(int id)? detailLoader;
  final Future<String> Function(Map<String, dynamic> fields)? onCreate;
  final Future<String> Function(int id, Map<String, dynamic> fields)? onUpdate;
  final Future<String> Function(int id)? onDelete;

  const ManufacturerDirectoryScreen({
    super.key,
    required this.type,
    this.pageLoader,
    this.detailLoader,
    this.onCreate,
    this.onUpdate,
    this.onDelete,
  });

  @override
  State<ManufacturerDirectoryScreen> createState() =>
      _ManufacturerDirectoryScreenState();
}

class _ManufacturerDirectoryScreenState
    extends State<ManufacturerDirectoryScreen> {
  static const int _limit = 20;
  static const int _fallbackLimit = 100;
  static const int _maxFallbackPages = 10;
  static const List<(String, String)> _statuses = [
    ('', 'All'),
    ('active', 'Active'),
    ('inactive', 'Inactive'),
  ];
  static const List<String> _retailerCategories = ['ALL', 'A', 'B', 'C', 'D'];

  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  List<ManufacturerDirectoryItem> _items = [];
  ManufacturerDirectorySummary _summary = const ManufacturerDirectorySummary();
  ManufacturerDirectoryPermissions _permissions =
      const ManufacturerDirectoryPermissions();
  ManufacturerPager _pager = const ManufacturerPager(limit: _limit);
  String _search = '';
  String _status = '';
  String _category = 'ALL';
  bool _loading = true;
  bool _loadingMore = false;
  bool _usingClientFilter = false;
  String? _error;

  bool get _isPortalTableType =>
      widget.type == ManufacturerDirectoryType.salesman ||
      widget.type == ManufacturerDirectoryType.distributor;

  @override
  void initState() {
    super.initState();
    _load(page: 1);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<ManufacturerDirectoryPage> _fetchPage({
    required int page,
    required int limit,
    required String search,
    required String status,
    required String category,
  }) {
    if (widget.pageLoader != null) {
      return widget.pageLoader!(
        page: page,
        limit: limit,
        search: search,
        status: status,
      );
    }
    return ManufacturerService.getAdminDirectory(
      widget.type,
      page: page,
      limit: limit,
      search: search,
      status: status,
      category: category == 'ALL' ? '' : category,
    );
  }

  /// Fallback used when the server computes Active/Inactive summary counts
  /// from `login_history` (`has_logged_in`), yet filters `?status=inactive`
  /// on `r.status` (returning 0 rows while summary says 15 inactive).
  Future<ManufacturerDirectoryPage> _loadClientFiltered() async {
    final collected = <ManufacturerDirectoryItem>[];
    ManufacturerDirectorySummary? fetchedSummary;
    ManufacturerDirectoryPermissions? fetchedPerms;
    var currentPage = 1;
    var hasMore = true;

    while (hasMore && currentPage <= _maxFallbackPages) {
      final pageRes = await _fetchPage(
        page: currentPage,
        limit: _fallbackLimit,
        search: _search,
        status: '',
        category: _category,
      );
      fetchedSummary ??= pageRes.summary;
      fetchedPerms ??= pageRes.permissions;
      if (pageRes.items.isEmpty) break;
      collected.addAll(pageRes.items);
      hasMore = pageRes.pagination.hasMore;
      currentPage++;
    }

    final filtered = collected
        .where(
          (item) =>
              (item.matchesStatusFilter(_status) ||
                  (_status == 'inactive' && !item.isActive)) &&
              item.matchesCategoryFilter(_category) &&
              item.matchesSearch(_search),
        )
        .toList();

    final clientActive = collected.where((e) => e.isLoginActive && e.isActive).length;
    final clientInactive =
        collected.where((e) => !e.isLoginActive || !e.isActive).length;
    final serverHasMismatch = fetchedSummary == null ||
        fetchedSummary.total <= 0 ||
        (_isPortalTableType &&
            _status == 'inactive' &&
            fetchedSummary.inactive == 0 &&
            clientInactive > 0);
    final summary = serverHasMismatch
        ? ManufacturerDirectorySummary(
            total: collected.length,
            active: clientActive,
            inactive: clientInactive,
          )
        : fetchedSummary;

    return ManufacturerDirectoryPage(
      items: filtered,
      summary: summary,
      pagination: ManufacturerPager(
        page: 1,
        limit: filtered.isNotEmpty ? filtered.length : _limit,
        total: filtered.length,
        totalPages: 1,
        hasMore: false,
      ),
      permissions: fetchedPerms ?? _permissions,
    );
  }

  bool _shouldKeepPreviousSummary(ManufacturerDirectorySummary next) {
    final hasFilter =
        _status.isNotEmpty || _search.isNotEmpty || _category != 'ALL';
    if (!hasFilter || _summary.total <= 0) return false;
    return next.total == 0 && next.active == 0 && next.inactive == 0;
  }

  Future<void> _load({required int page, bool silent = false}) async {
    if (page == 1) {
      if (!silent) {
        setState(() {
          _loading = true;
          _error = null;
        });
      }
      _usingClientFilter = false;
    } else {
      if (_usingClientFilter) return;
      setState(() => _loadingMore = true);
    }

    try {
      var res = await _fetchPage(
        page: page,
        limit: _limit,
        search: _search,
        status: _status,
        category: _category,
      );

      if (page == 1) {
        final effectiveSummary =
            _shouldKeepPreviousSummary(res.summary) ? _summary : res.summary;
        final expectedCount = switch (_status) {
          'active' => effectiveSummary.active,
          'inactive' => effectiveSummary.inactive,
          _ => effectiveSummary.total,
        };
        final mismatchEmpty = _status.isNotEmpty &&
            res.items.isEmpty &&
            (expectedCount > 0 ||
                (_isPortalTableType &&
                    _status == 'inactive' &&
                    effectiveSummary.total > 0)) &&
            _search.isEmpty &&
            _category == 'ALL';
        final serverIgnoredStatus = _status.isNotEmpty &&
            res.items.any((item) => !item.matchesStatusFilter(_status));
        final serverIgnoredCategory = _category != 'ALL' &&
            res.items.any((item) => !item.matchesCategoryFilter(_category));

        if (mismatchEmpty) {
          final fallback = await _loadClientFiltered();
          final mergedSummary = fallback.summary.inactive > effectiveSummary.inactive &&
                  _status == 'inactive'
              ? fallback.summary
              : (effectiveSummary.total > fallback.summary.total
                  ? effectiveSummary
                  : fallback.summary);
          res = ManufacturerDirectoryPage(
            items: fallback.items,
            summary: mergedSummary,
            pagination: fallback.pagination,
            permissions: fallback.permissions,
          );
          _usingClientFilter = true;
        } else if (serverIgnoredStatus || serverIgnoredCategory) {
          final filtered = res.items
              .where(
                (item) =>
                    item.matchesStatusFilter(_status) &&
                    item.matchesCategoryFilter(_category),
              )
              .toList();
          res = ManufacturerDirectoryPage(
            items: filtered,
            summary: effectiveSummary,
            pagination: ManufacturerPager(
              page: res.pagination.page,
              limit: res.pagination.limit,
              total: filtered.length,
              totalPages: 1,
              hasMore: false,
            ),
            permissions: res.permissions,
          );
          _usingClientFilter = true;
        }
      }

      if (!mounted) return;
      setState(() {
        if (page == 1) {
          _items = res.items;
          if (!_shouldKeepPreviousSummary(res.summary)) {
            _summary = res.summary;
          }
          _permissions = res.permissions;
        } else {
          final existing = _items;
          final additions = _status.isNotEmpty || _category != 'ALL'
              ? res.items
                  .where(
                    (item) =>
                        item.matchesStatusFilter(_status) &&
                        item.matchesCategoryFilter(_category),
                  )
                  .toList()
              : res.items;
          _items = [...existing, ...additions];
        }
        _pager = res.pagination;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (page == 1) _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (page == 1) {
          _error = 'Could not load ${widget.type.title.toLowerCase()}.';
        }
      });
    }
  }

  void _onSearchChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _search = value.trim();
      _load(page: 1);
    });
  }

  void _submitSearch() {
    _debounce?.cancel();
    _search = _searchCtrl.text.trim();
    _load(page: 1);
  }

  void _selectStatus(String nextStatus) {
    if (nextStatus == _status) return;
    setState(() => _status = nextStatus);
    _load(page: 1);
  }

  Future<void> _openFilterSheet() async {
    var tempStatus = _status;
    var tempCategory = _category;
    final applied = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
            decoration: const BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      'Filter ${widget.type.singular}s',
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => setSheetState(() {
                        tempStatus = '';
                        tempCategory = 'ALL';
                      }),
                      child: const Text('Reset'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'Login Status',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final opt in _statuses)
                      ChoiceChip(
                        label: Text(opt.$2),
                        selected: tempStatus == opt.$1,
                        showCheckmark: false,
                        selectedColor: widget.type.color.withValues(alpha: 0.14),
                        side: BorderSide(
                          color: tempStatus == opt.$1
                              ? widget.type.color
                              : AppColors.border,
                        ),
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: tempStatus == opt.$1
                              ? widget.type.color
                              : AppColors.text,
                        ),
                        onSelected: (_) =>
                            setSheetState(() => tempStatus = opt.$1),
                      ),
                  ],
                ),
                if (widget.type.supportsCategoryFilter) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Category',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final cat in _retailerCategories)
                        ChoiceChip(
                          label: Text(cat == 'ALL' ? 'All Categories' : 'CAT $cat'),
                          selected: tempCategory == cat,
                          showCheckmark: false,
                          selectedColor:
                              widget.type.color.withValues(alpha: 0.14),
                          side: BorderSide(
                            color: tempCategory == cat
                                ? widget.type.color
                                : AppColors.border,
                          ),
                          labelStyle: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: tempCategory == cat
                                ? widget.type.color
                                : AppColors.text,
                          ),
                          onSelected: (_) =>
                              setSheetState(() => tempCategory = cat),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.of(sheetCtx).pop(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: _cBlue,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    child: const Text(
                      'Apply Filters',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (applied == true) {
      setState(() {
        _status = tempStatus;
        _category = tempCategory;
      });
      _load(page: 1);
    }
  }

  void _openBulkOnboarding() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _BulkOnboardingSheet(type: widget.type),
    );
  }

  Future<void> _openForm({ManufacturerDirectoryItem? item}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DirectoryFormSheet(
        type: widget.type,
        existing: item,
        onCreate: widget.onCreate,
        onUpdate: widget.onUpdate,
      ),
    );
    if (saved == true) _load(page: 1, silent: true);
  }

  Future<void> _confirmDelete(ManufacturerDirectoryItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Delete ${widget.type.singular}?'),
        content: Text(
          'Are you sure you want to delete "${item.displayTitle}"? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _cRed),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final msg = widget.onDelete != null
          ? await widget.onDelete!(item.id)
          : await ManufacturerService.deleteAdminDirectoryItem(
              widget.type,
              item.id,
            );
      if (!mounted) return;
      showStatus(context, msg);
      _load(page: 1, silent: true);
    } on ApiException catch (e) {
      if (!mounted) return;
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showStatus(
        context,
        'Could not delete ${widget.type.singular.toLowerCase()}.',
        error: true,
      );
    }
  }

  Future<void> _callItem(ManufacturerDirectoryItem item) async {
    if (item.canDial) {
      await _openExternalUrl(context, 'tel:${item.mobile.trim()}');
      return;
    }
    if (item.id > 0) {
      try {
        final fetched = widget.detailLoader != null
            ? await widget.detailLoader!(item.id)
            : await ManufacturerService.getAdminDirectoryDetail(
                widget.type,
                item.id,
              );
        if (!mounted) return;
        if (fetched != null && fetched.canDial) {
          await _openExternalUrl(context, 'tel:${fetched.mobile.trim()}');
          return;
        }
      } catch (_) {
        // Fall through to unavailable status message.
      }
    }
    if (!mounted) return;
    showStatus(context, 'Mobile number is not available to call.', error: true);
  }

  void _openSalesmanDsr(ManufacturerDirectoryItem item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SalesmanDsrSheet(
        item: item,
        detailLoader: widget.detailLoader,
      ),
    );
  }

  void _openDetail(ManufacturerDirectoryItem item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DirectoryDetailSheet(
        type: widget.type,
        item: item,
        permissions: _permissions,
        detailLoader: widget.detailLoader,
        onEdit: () {
          Navigator.of(context).pop();
          _openForm(item: item);
        },
        onDelete: () {
          Navigator.of(context).pop();
          _confirmDelete(item);
        },
      ),
    );
  }

  Widget _actionHeaderButtons(ManufacturerDirectoryType t) {
    const radius = BorderRadius.all(Radius.circular(11));
    Widget btn({
      required Color color,
      required IconData icon,
      required String label,
      required VoidCallback onTap,
    }) =>
        Expanded(
          child: Material(
            color: color,
            borderRadius: radius,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 11,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 17, color: Colors.white),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    return Row(
      children: [
        btn(
          color: _cPurple,
          icon: Icons.upload_file_outlined,
          label: 'Bulk Onboarding',
          onTap: _openBulkOnboarding,
        ),
        if (_permissions.canAdd) ...[
          const SizedBox(width: 10),
          btn(
            color: _cBlue,
            icon: Icons.add_rounded,
            label: t.addLabel,
            onTap: () => _openForm(),
          ),
        ],
      ],
    );
  }

  Widget _searchActionRow(ManufacturerDirectoryType t) {
    final hasExtraFilter = _category != 'ALL';
    return Row(
      children: [
        Expanded(
          child: _searchField(
            controller: _searchCtrl,
            hint: t.searchHint,
            onChanged: _onSearchChanged,
            onSubmitted: (_) => _submitSearch(),
            onClear: () {
              _debounce?.cancel();
              _searchCtrl.clear();
              _search = '';
              _load(page: 1);
            },
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 46,
          child: FilledButton(
            onPressed: _submitSearch,
            style: FilledButton.styleFrom(
              backgroundColor: _cBlue,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
            child: const Text(
              'Go',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Stack(
          clipBehavior: Clip.none,
          children: [
            SizedBox(
              width: 46,
              height: 46,
              child: OutlinedButton(
                onPressed: _openFilterSheet,
                style: OutlinedButton.styleFrom(
                  backgroundColor: AppColors.card,
                  padding: EdgeInsets.zero,
                  side: BorderSide(
                    color: hasExtraFilter ? _cBlue : AppColors.border,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                child: Icon(
                  Icons.filter_alt_outlined,
                  size: 20,
                  color: hasExtraFilter ? _cBlue : AppColors.text,
                ),
              ),
            ),
            if (hasExtraFilter)
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: _cBlue,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildPortalLayout(
    BuildContext context,
    ManufacturerDirectoryType t,
    int totalCount,
  ) {
    final isSalesman = t == ManufacturerDirectoryType.salesman;
    final appBarTitle = isSalesman ? 'Manage Salesmen' : 'Manage Distributor';
    final breadcrumbLabel =
        isSalesman ? 'Manage Salesman' : 'Manage Distributor';
    final sectionTitle = isSalesman ? 'Salesforce' : 'Manage Distributor';
    final sectionIcon =
        isSalesman ? Icons.work_outline_rounded : Icons.storefront_outlined;
    final totalLabel = isSalesman ? 'TOTAL SALESMEN' : 'TOTAL DISTRIBUTORS';
    final activeLabel = isSalesman ? 'ACTIVE SALESMEN' : 'ACTIVE DISTRIBUTORS';
    final inactiveLabel =
        isSalesman ? 'INACTIVE SALESMEN' : 'INACTIVE DISTRIBUTORS';
    final entityHeader = isSalesman ? 'SALESMAN' : 'DISTRIBUTOR';

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: AppColors.border),
        ),
        title: Text(
          appBarTitle,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
      ),
      body: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _items.isEmpty
              ? ErrorView(message: _error!, onRetry: () => _load(page: 1))
              : RefreshIndicator(
                  onRefresh: () => _load(page: 1, silent: true),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      context.pagePad,
                      12,
                      context.pagePad,
                      24 + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      // Breadcrumb: Dashboard / Manage Salesman|Distributor
                      Row(
                        children: [
                          const Text(
                            'Dashboard',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.muted,
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              '/',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                          ),
                          Flexible(
                            child: Text(
                              breadcrumbLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.text,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // Section Heading: Salesforce / Manage Distributor
                      Row(
                        children: [
                          Icon(
                            sectionIcon,
                            size: 20,
                            color: const Color(0xFF2563EB),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              sectionTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 17.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.text,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      // 3 KPI Summary Cards (left colored border style)
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final compact = constraints.maxWidth < 560;
                          return Row(
                            children: [
                              Expanded(
                                child: _PortalKpiCard(
                                  label: totalLabel,
                                  value: '$totalCount',
                                  accent: const Color(0xFF2563EB),
                                  iconBg: const Color(0xFFEFF6FF),
                                  icon: sectionIcon,
                                  valueColor: const Color(0xFF0F172A),
                                  selected: _status.isEmpty,
                                  compact: compact,
                                  onTap: () => _selectStatus(''),
                                ),
                              ),
                              SizedBox(width: compact ? 8 : 12),
                              Expanded(
                                child: _PortalKpiCard(
                                  label: activeLabel,
                                  value: '${_summary.active}',
                                  accent: const Color(0xFF10B981),
                                  iconBg: const Color(0xFFECFDF5),
                                  icon: Icons.how_to_reg_outlined,
                                  valueColor: const Color(0xFF10B981),
                                  selected: _status == 'active',
                                  compact: compact,
                                  onTap: () => _selectStatus('active'),
                                ),
                              ),
                              SizedBox(width: compact ? 8 : 12),
                              Expanded(
                                child: _PortalKpiCard(
                                  label: inactiveLabel,
                                  value: '${_summary.inactive}',
                                  accent: const Color(0xFFEF4444),
                                  iconBg: const Color(0xFFFEF2F2),
                                  icon: Icons.person_off_outlined,
                                  valueColor: const Color(0xFFEF4444),
                                  selected: _status == 'inactive',
                                  compact: compact,
                                  onTap: () => _selectStatus('inactive'),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 14),
                      // Search box
                      _searchField(
                        controller: _searchCtrl,
                        hint: 'Search by name or mobile number...',
                        onChanged: _onSearchChanged,
                        onSubmitted: (_) => _submitSearch(),
                        onClear: () {
                          _debounce?.cancel();
                          _searchCtrl.clear();
                          _search = '';
                          _load(page: 1);
                        },
                      ),
                      if (_loading) ...[
                        const SizedBox(height: 8),
                        const LinearProgressIndicator(minHeight: 2),
                      ],
                      const SizedBox(height: 12),
                      // Table Card
                      _PortalDirectoryCard(
                        entityHeader: entityHeader,
                        isSalesman: isSalesman,
                        emptyText: _status == 'inactive'
                            ? 'No inactive ${t.singular.toLowerCase()}s found.'
                            : _status == 'active'
                                ? 'No active ${t.singular.toLowerCase()}s found.'
                                : 'No ${t.singular.toLowerCase()} records found.',
                        emptySubtitle: _status == 'inactive' &&
                                _search.isEmpty &&
                                totalCount > 0 &&
                                _summary.inactive == 0
                            ? 'All $totalCount ${t.singular.toLowerCase()}${totalCount == 1 ? '' : 's'} are currently active.'
                            : null,
                        onClearFilter: (_status.isNotEmpty || _search.isNotEmpty)
                            ? () {
                                _debounce?.cancel();
                                _searchCtrl.clear();
                                _search = '';
                                setState(() => _status = '');
                                _load(page: 1);
                              }
                            : null,
                        items: _items,
                        permissions: _permissions,
                        onView: _openDetail,
                        onCall: _callItem,
                        onDsr: _openSalesmanDsr,
                        onEdit: (item) => _openForm(item: item),
                        onDelete: _confirmDelete,
                      ),
                      if (_items.isNotEmpty)
                        _loadMoreFooter(
                          hasMore: _pager.hasMore && !_usingClientFilter,
                          loadingMore: _loadingMore,
                          onLoadMore: () => _load(page: _pager.page + 1),
                        ),
                    ],
                  ),
                ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.type;
    final totalCount = _summary.total > 0 ? _summary.total : _pager.total;
    if (_isPortalTableType) {
      return _buildPortalLayout(context, t, totalCount);
    }
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          t.title,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
      ),
      body: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _items.isEmpty
              ? ErrorView(message: _error!, onRetry: () => _load(page: 1))
              : RefreshIndicator(
                  onRefresh: () => _load(page: 1, silent: true),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      context.pagePad,
                      8,
                      context.pagePad,
                      24 + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      _actionHeaderButtons(t),
                      const SizedBox(height: 12),
                      ResponsiveGrid(
                        minTile: 100,
                        minColumns: 3,
                        maxColumns: 3,
                        spacing: 10,
                        children: [
                          _summaryCard(
                            icon: t.icon,
                            color: t.color,
                            bg: t.bgColor,
                            label: 'Total',
                            value: '$totalCount',
                            selected: _status.isEmpty,
                            onTap: () => _selectStatus(''),
                          ),
                          _summaryCard(
                            icon: Icons.check_circle_outline_rounded,
                            color: _cGreen,
                            bg: _cGreenBg,
                            label: 'Active',
                            value: '${_summary.active}',
                            selected: _status == 'active',
                            onTap: () => _selectStatus('active'),
                          ),
                          _summaryCard(
                            icon: Icons.pause_circle_outline_rounded,
                            color: _cRed,
                            bg: _cRedBg,
                            label: 'Inactive',
                            value: '${_summary.inactive}',
                            selected: _status == 'inactive',
                            onTap: () => _selectStatus('inactive'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _searchActionRow(t),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _filterChips(
                              options: _statuses,
                              selected: _status,
                              activeColor: t.color,
                              onSelected: _selectStatus,
                            ),
                          ),
                          if (_category != 'ALL') ...[
                            const SizedBox(width: 8),
                            InputChip(
                              label: Text('CAT $_category'),
                              deleteIcon: const Icon(Icons.close_rounded, size: 15),
                              onDeleted: () {
                                setState(() => _category = 'ALL');
                                _load(page: 1);
                              },
                              backgroundColor: _cTealBg,
                              side: BorderSide(
                                color: _cTeal.withValues(alpha: 0.4),
                              ),
                              labelStyle: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _cTeal,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (_loading) ...[
                        const SizedBox(height: 8),
                        const LinearProgressIndicator(minHeight: 2),
                      ],
                      const SizedBox(height: 12),
                      if (_items.isEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 48),
                          alignment: Alignment.center,
                          child: Text(
                            'No ${t.singular.toLowerCase()} records found.',
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppColors.muted,
                            ),
                          ),
                        )
                      else ...[
                        for (final item in _items) ...[
                          _DirectoryCard(
                            type: t,
                            item: item,
                            permissions: _permissions,
                            onView: () => _openDetail(item),
                            onEdit: () => _openForm(item: item),
                            onDelete: () => _confirmDelete(item),
                          ),
                          const SizedBox(height: 10),
                        ],
                        _loadMoreFooter(
                          hasMore: _pager.hasMore && !_usingClientFilter,
                          loadingMore: _loadingMore,
                          onLoadMore: () => _load(page: _pager.page + 1),
                        ),
                      ],
                    ],
                  ),
                ),
    );
  }
}

class _PortalKpiCard extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;
  final Color iconBg;
  final IconData icon;
  final Color valueColor;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  const _PortalKpiCard({
    required this.label,
    required this.value,
    required this.accent,
    required this.iconBg,
    required this.icon,
    required this.valueColor,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? accent : AppColors.border,
              width: selected ? 1.4 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 9 : 14,
                vertical: compact ? 10 : 14,
              ),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: accent, width: compact ? 3.5 : 4),
                ),
              ),
              child: compact
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  value,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w800,
                                    color: valueColor,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: iconBg,
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Icon(icon, size: 14, color: accent),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            label,
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF64748B),
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF64748B),
                                  letterSpacing: 0.4,
                                ),
                              ),
                              const SizedBox(height: 6),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  value,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800,
                                    color: valueColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: iconBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(icon, size: 21, color: accent),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PortalAvatar extends StatelessWidget {
  final String? photoUrl;
  final double size;

  const _PortalAvatar({required this.photoUrl, this.size = 34});

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: Color(0xFFEFF6FF),
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.person_outline_rounded,
        size: size * 0.54,
        color: const Color(0xFF3B82F6),
      ),
    );
    if (photoUrl == null || photoUrl!.isEmpty) return fallback;
    return ClipOval(
      child: Image.network(
        photoUrl!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

class _PortalLoginPill extends StatelessWidget {
  final bool active;

  const _PortalLoginPill({required this.active});

  @override
  Widget build(BuildContext context) {
    final fg = active ? const Color(0xFF059669) : const Color(0xFFDC2626);
    final bg = active ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2);
    final border = active ? const Color(0xFFA7F3D0) : const Color(0xFFFECACA);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            active ? Icons.check_rounded : Icons.close_rounded,
            size: 12,
            color: fg,
          ),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              active ? 'ACTIVE' : 'INACTIVE',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: fg,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PortalActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color fg;
  final Color bg;
  final Color border;
  final VoidCallback onTap;

  const _PortalActionPill({
    required this.icon,
    required this.label,
    required this.fg,
    required this.bg,
    required this.border,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12.5, color: fg),
              const SizedBox(width: 3.5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PortalDirectoryCard extends StatelessWidget {
  final String entityHeader;
  final bool isSalesman;
  final String emptyText;
  final String? emptySubtitle;
  final VoidCallback? onClearFilter;
  final List<ManufacturerDirectoryItem> items;
  final ManufacturerDirectoryPermissions permissions;
  final ValueChanged<ManufacturerDirectoryItem> onView;
  final ValueChanged<ManufacturerDirectoryItem> onCall;
  final ValueChanged<ManufacturerDirectoryItem> onDsr;
  final ValueChanged<ManufacturerDirectoryItem> onEdit;
  final ValueChanged<ManufacturerDirectoryItem> onDelete;

  const _PortalDirectoryCard({
    required this.entityHeader,
    required this.isSalesman,
    required this.emptyText,
    this.emptySubtitle,
    this.onClearFilter,
    required this.items,
    required this.permissions,
    required this.onView,
    required this.onCall,
    required this.onDsr,
    required this.onEdit,
    required this.onDelete,
  });

  Widget _headerCell(IconData icon, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: const Color(0xFF64748B)),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Color(0xFF64748B),
                letterSpacing: 0.45,
              ),
            ),
          ),
        ],
      );

  Widget _actionButtons(ManufacturerDirectoryItem item) => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          _PortalActionPill(
            icon: Icons.phone_outlined,
            label: 'Call',
            fg: const Color(0xFF059669),
            bg: const Color(0xFFECFDF5),
            border: const Color(0xFFD1FAE5),
            onTap: () => onCall(item),
          ),
          if (isSalesman)
            _PortalActionPill(
              icon: Icons.description_outlined,
              label: 'DSR',
              fg: const Color(0xFF2563EB),
              bg: const Color(0xFFEFF6FF),
              border: const Color(0xFFBFDBFE),
              onTap: () => onDsr(item),
            ),
          if (permissions.canEdit)
            _PortalActionPill(
              icon: Icons.edit_outlined,
              label: 'Edit',
              fg: const Color(0xFF475569),
              bg: const Color(0xFFF1F5F9),
              border: const Color(0xFFE2E8F0),
              onTap: () => onEdit(item),
            ),
          if (permissions.canDelete)
            _PortalActionPill(
              icon: Icons.delete_outline_rounded,
              label: 'Del',
              fg: const Color(0xFFDC2626),
              bg: const Color(0xFFFEF2F2),
              border: const Color(0xFFFECACA),
              onTap: () => onDelete(item),
            ),
        ],
      );

  Widget _infoItem(IconData icon, String value) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: const Color(0xFF64748B)),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF334155),
              ),
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: items.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 40,
                  horizontal: 16,
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        emptyText,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text,
                        ),
                      ),
                      if (emptySubtitle != null && emptySubtitle!.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          emptySubtitle!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                      if (onClearFilter != null) ...[
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: onClearFilter,
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            side: const BorderSide(color: AppColors.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: const Text(
                            'Show All',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 720;
                  if (wide) {
                    return Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: const BoxDecoration(
                            color: Color(0xFFF8FAFC),
                            border: Border(
                              bottom: BorderSide(color: AppColors.border),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 20,
                                child: _headerCell(
                                  Icons.person_outline_rounded,
                                  entityHeader,
                                ),
                              ),
                              Expanded(
                                flex: 18,
                                child: _headerCell(
                                  Icons.mail_outline_rounded,
                                  'EMAIL',
                                ),
                              ),
                              Expanded(
                                flex: 13,
                                child: _headerCell(
                                  Icons.phone_outlined,
                                  'MOBILE',
                                ),
                              ),
                              Expanded(
                                flex: 12,
                                child: _headerCell(
                                  Icons.location_on_outlined,
                                  'LOCATION',
                                ),
                              ),
                              Expanded(
                                flex: 16,
                                child: _headerCell(
                                  Icons.sync_alt_rounded,
                                  'LOGIN STATUS',
                                ),
                              ),
                              Expanded(
                                flex: isSalesman ? 25 : 20,
                                child: _headerCell(
                                  Icons.settings_outlined,
                                  'ACTIONS',
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (var idx = 0; idx < items.length; idx++) ...[
                          if (idx > 0)
                            const Divider(height: 1, color: Color(0xFFF1F5F9)),
                          InkWell(
                            onTap: () => onView(items[idx]),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 20,
                                    child: Row(
                                      children: [
                                        _PortalAvatar(
                                          photoUrl: items[idx].photoUrl,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            items[idx].displayTitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    flex: 18,
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: Text(
                                        items[idx].email,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: Color(0xFF475569),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 13,
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: Text(
                                        items[idx].mobile,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: Color(0xFF334155),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 12,
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: Text(
                                        items[idx].locationText.isNotEmpty
                                            ? items[idx].locationText
                                            : 'N/A',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: Color(0xFF334155),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 16,
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: _PortalLoginPill(
                                        active: items[idx].isLoginActive,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: isSalesman ? 25 : 20,
                                    child: _actionButtons(items[idx]),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  }

                  // Mobile responsive table-card layout
                  return Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: const BoxDecoration(
                          color: Color(0xFFF8FAFC),
                          border: Border(
                            bottom: BorderSide(color: AppColors.border),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _headerCell(
                                Icons.person_outline_rounded,
                                entityHeader,
                              ),
                            ),
                            _headerCell(
                              Icons.sync_alt_rounded,
                              'LOGIN STATUS',
                            ),
                          ],
                        ),
                      ),
                      for (var idx = 0; idx < items.length; idx++) ...[
                        if (idx > 0)
                          const Divider(height: 1, color: Color(0xFFF1F5F9)),
                        InkWell(
                          onTap: () => onView(items[idx]),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    _PortalAvatar(
                                      photoUrl: items[idx].photoUrl,
                                      size: 36,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        items[idx].displayTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF0F172A),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _PortalLoginPill(
                                      active: items[idx].isLoginActive,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                if (items[idx].email.isNotEmpty) ...[
                                  _infoItem(
                                    Icons.mail_outline_rounded,
                                    items[idx].email,
                                  ),
                                  const SizedBox(height: 5),
                                ],
                                Row(
                                  children: [
                                    Expanded(
                                      child: _infoItem(
                                        Icons.phone_outlined,
                                        items[idx].mobile.isNotEmpty
                                            ? items[idx].mobile
                                            : '—',
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: _infoItem(
                                        Icons.location_on_outlined,
                                        items[idx].locationText.isNotEmpty
                                            ? items[idx].locationText
                                            : 'N/A',
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                _actionButtons(items[idx]),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
      ),
    );
  }
}

class _SalesmanDsrSheet extends StatefulWidget {
  final ManufacturerDirectoryItem item;
  final Future<ManufacturerDirectoryItem?> Function(int id)? detailLoader;

  const _SalesmanDsrSheet({
    required this.item,
    this.detailLoader,
  });

  @override
  State<_SalesmanDsrSheet> createState() => _SalesmanDsrSheetState();
}

class _SalesmanDsrSheetState extends State<_SalesmanDsrSheet> {
  late ManufacturerDirectoryItem _item = widget.item;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (_item.id > 0) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final fetched = widget.detailLoader != null
          ? await widget.detailLoader!(_item.id)
          : await ManufacturerService.getAdminDirectoryDetail(
              ManufacturerDirectoryType.salesman,
              _item.id,
            );
      if (!mounted) return;
      if (fetched != null) setState(() => _item = fetched);
    } catch (_) {
      // Keep existing summary fields if detail request fails.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = _item;
    return _sheetShell(
      context: context,
      title: '${i.displayTitle} — DSR',
      subtitle: 'Daily Sales Report & activity summary',
      trailing: _PortalLoginPill(active: i.isLoginActive),
      children: [
        if (_loading) ...[
          const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 12),
        ],
        ResponsiveGrid(
          minTile: 130,
          minColumns: 2,
          maxColumns: 3,
          spacing: 10,
          children: [
            _summaryCard(
              icon: Icons.directions_walk_rounded,
              color: const Color(0xFF2563EB),
              bg: const Color(0xFFEFF6FF),
              label: 'Visits',
              value: '${i.visits}',
            ),
            _summaryCard(
              icon: Icons.shopping_bag_outlined,
              color: _cPurple,
              bg: _cPurpleBg,
              label: 'Orders',
              value: '${i.totalOrders}',
            ),
            _summaryCard(
              icon: Icons.currency_rupee_rounded,
              color: _cGreen,
              bg: _cGreenBg,
              label: 'Order Value',
              value: formatInr(i.orderValue, decimals: false),
            ),
            _summaryCard(
              icon: Icons.storefront_outlined,
              color: _cTeal,
              bg: _cTealBg,
              label: 'Retailers',
              value: '${i.retailersCount}',
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'SALESMAN DETAILS',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.muted,
                  letterSpacing: 0.35,
                ),
              ),
              const SizedBox(height: 6),
              _detailRow('Name', i.displayTitle),
              _detailRow('Mobile', i.mobile.isNotEmpty ? i.mobile : '—'),
              _detailRow('Email', i.email.isNotEmpty ? i.email : '—'),
              _detailRow(
                'Location',
                i.locationText.isNotEmpty ? i.locationText : 'N/A',
              ),
              _detailRow('Territory', i.territory),
              _detailRow('Region', i.region),
              _detailRow('Beat Route', i.beatRoute),
              _detailRow('Route Days', i.routeDays),
              _detailRow(
                'Target',
                i.targetAmount > 0 ? formatInr(i.targetAmount) : '',
              ),
              _detailRow(
                'Collection',
                i.collectionAmount > 0 ? formatInr(i.collectionAmount) : '',
              ),
              _detailRow('Last Login', i.lastLoginDisplay),
            ],
          ),
        ),
      ],
    );
  }
}

class _DirectoryCard extends StatelessWidget {
  final ManufacturerDirectoryType type;
  final ManufacturerDirectoryItem item;
  final ManufacturerDirectoryPermissions permissions;
  final VoidCallback onView;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _DirectoryCard({
    required this.type,
    required this.item,
    required this.permissions,
    required this.onView,
    required this.onEdit,
    required this.onDelete,
  });

  List<(String, String, Color?)> _detailCells() {
    final code = item.code.isNotEmpty ? item.code : '—';
    final mobile = item.mobile.isNotEmpty ? item.mobile : '—';
    if (type == ManufacturerDirectoryType.retailer) {
      return [
        ('Code', code, _cPurple),
        ('Mobile', mobile, null),
        (
          'Credit Limit',
          formatInr(item.creditLimit),
          _cGreen,
        ),
        (
          'Discount',
          '${item.discount.toStringAsFixed(2)}%',
          _cBlue,
        ),
      ];
    }
    if (type == ManufacturerDirectoryType.distributor) {
      return [
        ('Code', code, _cPurple),
        ('Mobile', mobile, null),
        (
          'Credit Limit',
          formatInr(item.creditLimit),
          _cGreen,
        ),
        (
          'Discount',
          '${item.discount.toStringAsFixed(2)}%',
          _cBlue,
        ),
      ];
    }
    // Salesman
    return [
      ('Code', code, _cPurple),
      ('Mobile', mobile, null),
      (
        'Email',
        item.email.isNotEmpty ? item.email : (item.postName.isNotEmpty ? item.postName : '—'),
        null,
      ),
      (
        'Visits',
        '${item.visits}',
        _cBlue,
      ),
    ];
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required Color fg,
    required Color bg,
    required Color border,
    required VoidCallback onTap,
  }) =>
      Material(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: fg),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final initials = item.displayTitle
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    final cells = _detailCells();
    final loginActive = item.isLoginActive;

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onView,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: type.bgColor,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: item.photoUrl != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: Image.network(
                            item.photoUrl!,
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Text(
                              initials.isNotEmpty ? initials : '?',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: type.color,
                              ),
                            ),
                          ),
                        )
                      : Text(
                          initials.isNotEmpty ? initials : '?',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: type.color,
                          ),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (item.ownerSubtitle.isNotEmpty)
                            Text(
                              item.ownerSubtitle,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.muted,
                              ),
                            ),
                          if (item.categoryBadge.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: _cTealBg,
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: _cTeal.withValues(alpha: 0.28),
                                ),
                              ),
                              child: Text(
                                item.categoryBadge,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: _cTeal,
                                ),
                              ),
                            ),
                          if (item.postName.isNotEmpty &&
                              type == ManufacturerDirectoryType.salesman)
                            Text(
                              item.postName,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.muted,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(
                  label: item.loginStatusLabel,
                  color: loginActive ? _cGreen : _cRed,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: _cell(cells[0].$1, cells[0].$2, cells[0].$3)),
                      const SizedBox(width: 10),
                      Expanded(child: _cell(cells[1].$1, cells[1].$2, cells[1].$3)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: _cell(cells[2].$1, cells[2].$2, cells[2].$3)),
                      const SizedBox(width: 10),
                      Expanded(child: _cell(cells[3].$1, cells[3].$2, cells[3].$3)),
                    ],
                  ),
                ],
              ),
            ),
            if (item.locationText.isNotEmpty ||
                item.totalOrders > 0 ||
                item.orderValue > 0 ||
                item.currentBalance > 0 ||
                item.retailersCount > 0 ||
                item.salesmenCount > 0) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 5,
                children: [
                  if (item.locationText.isNotEmpty) _statTag(item.locationText),
                  if (item.retailersCount > 0)
                    _statTag('${item.retailersCount} retailers'),
                  if (item.salesmenCount > 0)
                    _statTag('${item.salesmenCount} salesmen'),
                  if (item.totalOrders > 0)
                    _statTag('${item.totalOrders} orders'),
                  if (item.orderValue > 0)
                    _statTag(formatInr(item.orderValue, decimals: false)),
                  if (item.currentBalance > 0)
                    _statTag(
                      'Bal ${formatInr(item.currentBalance, decimals: false)}',
                      color: _cRed,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            const Divider(height: 1, color: AppColors.border),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (permissions.canView)
                  _actionButton(
                    icon: Icons.visibility_outlined,
                    label: 'View',
                    fg: _cBlue,
                    bg: _cBlueBg,
                    border: _cBlue.withValues(alpha: 0.25),
                    onTap: onView,
                  ),
                if (permissions.canEdit) ...[
                  const SizedBox(width: 8),
                  _actionButton(
                    icon: Icons.edit_outlined,
                    label: 'Edit',
                    fg: AppColors.text,
                    bg: AppColors.card,
                    border: AppColors.border,
                    onTap: onEdit,
                  ),
                ],
                if (permissions.canDelete) ...[
                  const SizedBox(width: 8),
                  _actionButton(
                    icon: Icons.delete_outline_rounded,
                    label: 'Del',
                    fg: _cRed,
                    bg: _cRedBg,
                    border: _cRed.withValues(alpha: 0.25),
                    onTap: onDelete,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell(String label, String value, Color? valueColor) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: valueColor ?? AppColors.text,
            ),
          ),
        ],
      );

  Widget _statTag(String text, {Color color = AppColors.text}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      );
}

class _DirectoryDetailSheet extends StatefulWidget {
  final ManufacturerDirectoryType type;
  final ManufacturerDirectoryItem item;
  final ManufacturerDirectoryPermissions permissions;
  final Future<ManufacturerDirectoryItem?> Function(int id)? detailLoader;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _DirectoryDetailSheet({
    required this.type,
    required this.item,
    this.permissions = const ManufacturerDirectoryPermissions(),
    this.detailLoader,
    this.onEdit,
    this.onDelete,
  });

  @override
  State<_DirectoryDetailSheet> createState() => _DirectoryDetailSheetState();
}

class _DirectoryDetailSheetState extends State<_DirectoryDetailSheet> {
  late ManufacturerDirectoryItem _item = widget.item;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (_item.id > 0) {
      _loadDetail();
    }
  }

  Future<void> _loadDetail() async {
    setState(() => _loading = true);
    try {
      final fetched = widget.detailLoader != null
          ? await widget.detailLoader!(_item.id)
          : await ManufacturerService.getAdminDirectoryDetail(
              widget.type,
              _item.id,
            );
      if (!mounted) return;
      if (fetched != null) setState(() => _item = fetched);
    } catch (_) {
      // Keep list data when detail endpoint is unavailable.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _section(String title, List<Widget> rows) {
    final visible = rows.where((w) => w is! SizedBox).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.muted,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 6),
            ...rows,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i = _item;
    final t = widget.type;
    final isParty = t == ManufacturerDirectoryType.retailer ||
        t == ManufacturerDirectoryType.distributor;
    final fullAddr = [i.address, i.city, i.state, i.pincode]
        .where((e) => e.isNotEmpty)
        .join(', ');
    final handledKeys = const {
      'Distributor',
      'Salesman',
      'Team Leader',
      'Territory',
      'Region',
      'Locality',
      'Beats',
      'Beat Route',
      'Route Days',
      'Retailers',
      'Mapped Retailers',
      'Assigned Retailers',
      'Salesmen',
      'Target',
      'Collection',
      'Credit Days',
      'Last Order',
      'Last Order Status',
    };

    return _sheetShell(
      context: context,
      title: i.displayTitle,
      subtitle: [
        t.singular,
        if (i.code.isNotEmpty) i.code,
      ].join(' · '),
      trailing: StatusPill(
        label: i.loginStatusLabel,
        color: i.isLoginActive ? _cGreen : _cRed,
      ),
      children: [
        if (_loading) ...[
          const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 12),
        ],
        if (i.canDial || i.email.isNotEmpty) ...[
          Row(
            children: [
              if (i.canDial)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        _openExternalUrl(context, 'tel:${i.mobile}'),
                    icon: const Icon(Icons.call_outlined, size: 17),
                    label: const Text('Call'),
                  ),
                ),
              if (i.canDial && i.email.isNotEmpty) const SizedBox(width: 10),
              if (i.email.isNotEmpty)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        _openExternalUrl(context, 'mailto:${i.email}'),
                    icon: const Icon(Icons.email_outlined, size: 17),
                    label: const Text('Email'),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        _section(
          'PROFILE & CONTACT',
          [
            _detailRow('Name', i.name),
            _detailRow(
              t == ManufacturerDirectoryType.distributor
                  ? 'Company Name'
                  : 'Shop / Business',
              i.shopName,
            ),
            _detailRow('Code', i.code),
            _detailRow('Designation', i.postName),
            _detailRow('Category', i.categoryBadge),
            _detailRow('Login Status', i.loginStatusLabel),
            _detailRow('Account Status', i.isActive ? 'Active' : 'Inactive'),
            _detailRow('Mobile', i.mobile),
            _detailRow('Email', i.email),
            _detailRow('Address', fullAddr),
            _detailRow('GST', i.gst),
            _detailRow('PAN', i.pan),
          ],
        ),
        _section(
          'ASSIGNMENT & TERRITORY',
          [
            _detailRow('Distributor', i.distributorName),
            _detailRow('Salesman', i.salesmanName),
            _detailRow('Team Leader', i.leaderName),
            _detailRow('Territory', i.territory),
            _detailRow('Region', i.region),
            _detailRow('Locality', i.areaLocality),
            _detailRow('Beat Route', i.beatRoute),
            _detailRow('Route Days', i.routeDays),
            _detailRow(
              t == ManufacturerDirectoryType.salesman
                  ? 'Assigned Retailers'
                  : 'Mapped Retailers',
              i.retailersCount > 0 ? '${i.retailersCount}' : '',
            ),
            _detailRow(
              'Salesmen',
              i.salesmenCount > 0 ? '${i.salesmenCount}' : '',
            ),
          ],
        ),
        _section(
          isParty ? 'CREDIT & ORDERS' : 'PERFORMANCE & ACTIVITY',
          [
            if (isParty) ...[
              _detailRow('Credit Limit', formatInr(i.creditLimit)),
              _detailRow(
                'Credit Days',
                i.creditDuration > 0 ? '${i.creditDuration} days' : '',
              ),
              _detailRow('Discount', '${i.discount.toStringAsFixed(2)}%'),
              _detailRow(
                'Balance',
                i.currentBalance > 0 ? formatInr(i.currentBalance) : '',
              ),
              _detailRow(
                'Overdue',
                i.overdueAmount > 0 ? formatInr(i.overdueAmount) : '',
              ),
            ],
            _detailRow(
              'Total Orders',
              i.totalOrders > 0 ? '${i.totalOrders}' : '',
            ),
            _detailRow(
              'Order Value',
              i.orderValue > 0 ? formatInr(i.orderValue) : '',
            ),
            if (i.lastOrderDate.isNotEmpty)
              _detailRow(
                'Last Order',
                [
                  i.lastOrderDate,
                  if (i.lastOrderAmount > 0) formatInr(i.lastOrderAmount),
                  if (i.lastOrderStatus.isNotEmpty) i.lastOrderStatus,
                ].join(' · '),
              ),
            if (t == ManufacturerDirectoryType.salesman || i.visits > 0)
              _detailRow('Visits', '${i.visits}'),
            _detailRow(
              'Target',
              i.targetAmount > 0 ? formatInr(i.targetAmount) : '',
            ),
            _detailRow(
              'Collection',
              i.collectionAmount > 0 ? formatInr(i.collectionAmount) : '',
            ),
          ],
        ),
        _section(
          'ACCOUNT TIMELINE',
          [
            _detailRow('Registered', i.dateReg),
            _detailRow('Last Login', i.lastLoginDisplay),
            for (final e in i.extraDetails.entries)
              if (!handledKeys.contains(e.key)) _detailRow(e.key, e.value),
          ],
        ),
        if (widget.permissions.canEdit || widget.permissions.canDelete) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              if (widget.permissions.canEdit && widget.onEdit != null)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: widget.onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    label: const Text('Edit'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              if (widget.permissions.canEdit &&
                  widget.permissions.canDelete &&
                  widget.onEdit != null &&
                  widget.onDelete != null)
                const SizedBox(width: 10),
              if (widget.permissions.canDelete && widget.onDelete != null)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: widget.onDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 17),
                    label: const Text('Delete'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _cRed,
                      side: BorderSide(color: _cRed.withValues(alpha: 0.4)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _DirectoryFormSheet extends StatefulWidget {
  final ManufacturerDirectoryType type;
  final ManufacturerDirectoryItem? existing;
  final Future<String> Function(Map<String, dynamic> fields)? onCreate;
  final Future<String> Function(int id, Map<String, dynamic> fields)? onUpdate;

  const _DirectoryFormSheet({
    required this.type,
    this.existing,
    this.onCreate,
    this.onUpdate,
  });

  @override
  State<_DirectoryFormSheet> createState() => _DirectoryFormSheetState();
}

class _DirectoryFormSheetState extends State<_DirectoryFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _nameCtrl =
      TextEditingController(text: widget.existing?.name ?? '');
  late final _shopCtrl =
      TextEditingController(text: widget.existing?.shopName ?? '');
  late final _codeCtrl =
      TextEditingController(text: widget.existing?.code ?? '');
  late final _mobileCtrl = TextEditingController(
    text: (widget.existing?.mobile ?? '').contains('*')
        ? ''
        : (widget.existing?.mobile ?? ''),
  );
  late final _emailCtrl =
      TextEditingController(text: widget.existing?.email ?? '');
  final _passwordCtrl = TextEditingController();
  late final _creditLimitCtrl = TextEditingController(
    text: widget.existing != null
        ? widget.existing!.creditLimit.toStringAsFixed(2)
        : '0',
  );
  late final _creditDaysCtrl = TextEditingController(
    text: widget.existing != null && widget.existing!.creditDuration > 0
        ? '${widget.existing!.creditDuration}'
        : '0',
  );
  late final _discountCtrl = TextEditingController(
    text: widget.existing != null
        ? widget.existing!.discount.toStringAsFixed(2)
        : '0',
  );
  late final _addressCtrl =
      TextEditingController(text: widget.existing?.address ?? '');
  late final _cityCtrl =
      TextEditingController(text: widget.existing?.city ?? '');
  late final _stateCtrl =
      TextEditingController(text: widget.existing?.state ?? '');
  late final _pincodeCtrl =
      TextEditingController(text: widget.existing?.pincode ?? '');
  late final _gstCtrl =
      TextEditingController(text: widget.existing?.gst ?? '');
  late final _panCtrl =
      TextEditingController(text: widget.existing?.pan ?? '');
  late final _territoryCtrl =
      TextEditingController(text: widget.existing?.territory ?? '');
  late final _postNameCtrl =
      TextEditingController(text: widget.existing?.postName ?? '');
  late String _category = () {
    final c = (widget.existing?.category ?? '')
        .toUpperCase()
        .replaceFirst('CAT ', '')
        .trim();
    return const ['A', 'B', 'C', 'D'].contains(c) ? c : 'D';
  }();
  late String _status =
      (widget.existing == null || widget.existing!.isActive)
          ? 'active'
          : 'inactive';
  bool _saving = false;

  bool get _isEdit => widget.existing != null;
  bool get _isParty =>
      widget.type == ManufacturerDirectoryType.retailer ||
      widget.type == ManufacturerDirectoryType.distributor;

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _shopCtrl,
      _codeCtrl,
      _mobileCtrl,
      _emailCtrl,
      _passwordCtrl,
      _creditLimitCtrl,
      _creditDaysCtrl,
      _discountCtrl,
      _addressCtrl,
      _cityCtrl,
      _stateCtrl,
      _pincodeCtrl,
      _gstCtrl,
      _panCtrl,
      _territoryCtrl,
      _postNameCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field(
    String label,
    TextEditingController ctrl, {
    TextInputType? keyboardType,
    bool requiredField = false,
    bool obscure = false,
    String? hint,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 5),
            TextFormField(
              controller: ctrl,
              keyboardType: keyboardType,
              obscureText: obscure,
              decoration: inputDecoration(hint: hint ?? label),
              validator: requiredField
                  ? (v) => (v == null || v.trim().isEmpty)
                      ? '$label is required'
                      : null
                  : null,
            ),
          ],
        ),
      );

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final t = widget.type;
    final fields = <String, dynamic>{
      'name': _nameCtrl.text.trim(),
      if (_isParty)
        (t == ManufacturerDirectoryType.distributor
            ? 'company_name'
            : 'shop_name'): _shopCtrl.text.trim().isNotEmpty
            ? _shopCtrl.text.trim()
            : _nameCtrl.text.trim(),
      if (_codeCtrl.text.trim().isNotEmpty) ...{
        'code': _codeCtrl.text.trim(),
        if (t == ManufacturerDirectoryType.retailer)
          'retailer_code': _codeCtrl.text.trim(),
        if (t == ManufacturerDirectoryType.distributor)
          'distributor_code': _codeCtrl.text.trim(),
        if (t == ManufacturerDirectoryType.salesman)
          'salesman_code': _codeCtrl.text.trim(),
      },
      if (_mobileCtrl.text.trim().isNotEmpty) 'mobile': _mobileCtrl.text.trim(),
      'email': _emailCtrl.text.trim(),
      if (_passwordCtrl.text.isNotEmpty) 'password': _passwordCtrl.text,
      'status': _status,
      'address': _addressCtrl.text.trim(),
      'city': _cityCtrl.text.trim(),
      'state': _stateCtrl.text.trim(),
      'pincode': _pincodeCtrl.text.trim(),
      if (_isParty) ...{
        'category': _category,
        'credit_limit': double.tryParse(_creditLimitCtrl.text.trim()) ?? 0,
        'credit_duration': int.tryParse(_creditDaysCtrl.text.trim()) ?? 0,
        'discount': double.tryParse(_discountCtrl.text.trim()) ?? 0,
        'gst': _gstCtrl.text.trim().toUpperCase(),
        'pan': _panCtrl.text.trim().toUpperCase(),
      } else ...{
        if (_postNameCtrl.text.trim().isNotEmpty)
          'post_name': _postNameCtrl.text.trim(),
        if (_territoryCtrl.text.trim().isNotEmpty)
          'territory': _territoryCtrl.text.trim(),
      },
    };

    try {
      final msg = _isEdit
          ? (widget.onUpdate != null
              ? await widget.onUpdate!(widget.existing!.id, fields)
              : await ManufacturerService.updateAdminDirectoryItem(
                  t,
                  widget.existing!.id,
                  fields,
                ))
          : (widget.onCreate != null
              ? await widget.onCreate!(fields)
              : await ManufacturerService.createAdminDirectoryItem(t, fields));
      if (!mounted) return;
      showStatus(context, msg);
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showStatus(
        context,
        'Could not save ${t.singular.toLowerCase()}.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.type;
    return _sheetShell(
      context: context,
      title: _isEdit ? 'Edit ${t.singular}' : t.addLabel,
      subtitle: _isEdit
          ? widget.existing!.displayTitle
          : 'Enter details according to website fields',
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _field('Name *', _nameCtrl, requiredField: true),
              if (_isParty)
                _field(
                  t == ManufacturerDirectoryType.distributor
                      ? 'Company Name'
                      : 'Shop / Business Name',
                  _shopCtrl,
                ),
              _field('${t.singular} Code', _codeCtrl),
              _field(
                _isEdit ? 'Mobile' : 'Mobile *',
                _mobileCtrl,
                keyboardType: TextInputType.phone,
                requiredField: !_isEdit,
                hint: _isEdit && (widget.existing?.mobile ?? '').contains('*')
                    ? 'Leave blank to keep existing (${widget.existing!.mobile})'
                    : '10-digit mobile number',
              ),
              _field(
                'Email',
                _emailCtrl,
                keyboardType: TextInputType.emailAddress,
              ),
              _field(
                _isEdit ? 'New Password (optional)' : 'Password *',
                _passwordCtrl,
                obscure: true,
                requiredField: !_isEdit,
                hint: _isEdit ? 'Leave blank to keep current password' : 'Min 6 characters',
              ),
              if (_isParty) ...[
                const Text(
                  'Category',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final c in const ['A', 'B', 'C', 'D'])
                      ChoiceChip(
                        label: Text('CAT $c'),
                        selected: _category == c,
                        showCheckmark: false,
                        selectedColor: _cTealBg,
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: _category == c ? _cTeal : AppColors.text,
                        ),
                        onSelected: (_) => setState(() => _category = c),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _field(
                        'Credit Limit (₹)',
                        _creditLimitCtrl,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _field(
                        'Discount (%)',
                        _discountCtrl,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                  ],
                ),
                _field(
                  'Credit Duration (Days)',
                  _creditDaysCtrl,
                  keyboardType: TextInputType.number,
                ),
                Row(
                  children: [
                    Expanded(child: _field('GST Number', _gstCtrl)),
                    const SizedBox(width: 10),
                    Expanded(child: _field('PAN Number', _panCtrl)),
                  ],
                ),
              ] else ...[
                _field('Designation / Post', _postNameCtrl),
                _field('Territory', _territoryCtrl),
              ],
              const Text(
                'Account Status',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final s in const [('active', 'Active'), ('inactive', 'Inactive')])
                    ChoiceChip(
                      label: Text(s.$2),
                      selected: _status == s.$1,
                      showCheckmark: false,
                      selectedColor:
                          (s.$1 == 'active' ? _cGreen : _cRed)
                              .withValues(alpha: 0.14),
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _status == s.$1
                            ? (s.$1 == 'active' ? _cGreen : _cRed)
                            : AppColors.text,
                      ),
                      onSelected: (_) => setState(() => _status = s.$1),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _field('Address', _addressCtrl),
              Row(
                children: [
                  Expanded(child: _field('City', _cityCtrl)),
                  const SizedBox(width: 10),
                  Expanded(child: _field('State', _stateCtrl)),
                ],
              ),
              _field(
                'Pincode',
                _pincodeCtrl,
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: _cBlue,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _isEdit ? 'Save Changes' : t.addLabel,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BulkOnboardingSheet extends StatelessWidget {
  final ManufacturerDirectoryType type;

  const _BulkOnboardingSheet({required this.type});

  @override
  Widget build(BuildContext context) {
    final columns = switch (type) {
      ManufacturerDirectoryType.retailer => const [
          'name',
          'shop_name',
          'retailer_code',
          'mobile',
          'email',
          'category (A/B/C/D)',
          'credit_limit',
          'credit_duration',
          'discount',
          'address / city / state / pincode',
          'gst / pan',
        ],
      ManufacturerDirectoryType.distributor => const [
          'name',
          'company_name',
          'distributor_code',
          'mobile',
          'email',
          'category',
          'credit_limit',
          'credit_duration',
          'discount',
          'address / city / state / pincode',
          'gst / pan',
        ],
      ManufacturerDirectoryType.salesman => const [
          'name',
          'salesman_code',
          'mobile',
          'email',
          'post_name',
          'territory',
          'address / city / state / pincode',
        ],
    };

    return _sheetShell(
      context: context,
      title: 'Bulk Onboarding',
      subtitle: 'Import multiple ${type.singular.toLowerCase()} records',
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _cPurpleBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _cPurple.withValues(alpha: 0.25)),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, color: _cPurple, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Bulk CSV / Excel upload is available on the web portal. Mobile bulk upload API is not enabled yet.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: AppColors.text,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Expected Columns',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final col in columns)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  col,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            style: FilledButton.styleFrom(
              backgroundColor: _cPurple,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
            child: const Text(
              'Got it',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}
