import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../invoice_webview_screen.dart';
import 'manufacturer_returns_models.dart';
import 'manufacturer_service.dart';

typedef ManufacturerReturnsLoader = Future<List<ManufacturerApprovedReturn>>
    Function({required bool approved});
typedef ManufacturerReturnDetailLoader = Future<ManufacturerApprovedReturn>
    Function(int returnId);
typedef ManufacturerReturnDocumentLoader = Future<ManufacturerReturnDocument>
    Function(int returnId, {required String action});

class ManufacturerApprovedReturnsScreen extends StatefulWidget {
  final ManufacturerReturnsLoader? listLoader;
  final ManufacturerReturnDetailLoader? detailLoader;
  final ManufacturerReturnDocumentLoader? documentLoader;
  final bool initialShowApproved;

  const ManufacturerApprovedReturnsScreen({
    super.key,
    this.listLoader,
    this.detailLoader,
    this.documentLoader,
    this.initialShowApproved = true,
  });

  @override
  State<ManufacturerApprovedReturnsScreen> createState() =>
      _ManufacturerApprovedReturnsScreenState();
}

class _ManufacturerApprovedReturnsScreenState
    extends State<ManufacturerApprovedReturnsScreen> {
  final TextEditingController _searchController = TextEditingController();

  List<ManufacturerApprovedReturn> _inProgress = const [];
  List<ManufacturerApprovedReturn> _approved = const [];
  bool _loadingInProgress = true;
  bool _loadingApproved = true;
  String? _inProgressError;
  String? _approvedError;
  late bool _showApproved = widget.initialShowApproved;
  final Set<int> _loadingInvoiceIds = {};

  ManufacturerReturnsLoader get _listLoader =>
      widget.listLoader ?? ManufacturerService.getManufacturerReturns;
  ManufacturerReturnDetailLoader get _detailLoader =>
      widget.detailLoader ?? ManufacturerService.getApprovedReturnDetail;
  ManufacturerReturnDocumentLoader get _documentLoader =>
      widget.documentLoader ?? ManufacturerService.getApprovedReturnDocument;

  @override
  void initState() {
    super.initState();
    _loadTab(approved: false);
    _loadTab(approved: true);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadTab({required bool approved}) async {
    setState(() {
      if (approved) {
        _loadingApproved = true;
        _approvedError = null;
      } else {
        _loadingInProgress = true;
        _inProgressError = null;
      }
    });
    try {
      final records = await _listLoader(approved: approved);
      if (!mounted) return;
      setState(() {
        if (approved) {
          _approved = records;
          _loadingApproved = false;
        } else {
          _inProgress = records;
          _loadingInProgress = false;
        }
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        if (approved) {
          _approvedError = error.message;
          _loadingApproved = false;
        } else {
          _inProgressError = error.message;
          _loadingInProgress = false;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (approved) {
          _approvedError = 'Could not load approved returns.';
          _loadingApproved = false;
        } else {
          _inProgressError = 'Could not load in-progress returns.';
          _loadingInProgress = false;
        }
      });
    }
  }

  List<ManufacturerApprovedReturn> get _currentRecords {
    final records = _showApproved ? _approved : _inProgress;
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return records;
    return records.where((item) {
      final searchable = [
        item.invoiceNumber,
        item.recordTitle,
        item.displayTitle,
        item.retailerName,
        item.retailerRole,
        item.reason,
        item.status,
        item.description,
        item.settlement,
        for (final line in item.items) line.productName,
      ].join(' ').toLowerCase();
      return searchable.contains(query);
    }).toList();
  }

  bool get _isLoading => _showApproved ? _loadingApproved : _loadingInProgress;
  String? get _currentError =>
      _showApproved ? _approvedError : _inProgressError;

  Future<void> _openPhoto(ManufacturerApprovedReturn item) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ManufacturerReturnPhotoScreen(
          returnId: item.id,
          initialUrl: item.photoUrl,
          title: item.displayTitle,
          documentLoader: _documentLoader,
        ),
      ),
    );
  }

  Future<void> _openInvoice(ManufacturerApprovedReturn item) async {
    if (_loadingInvoiceIds.contains(item.id)) return;
    setState(() => _loadingInvoiceIds.add(item.id));
    try {
      await _openReturnInvoiceDocument(
        context,
        item: item,
        documentLoader: _documentLoader,
      );
    } finally {
      if (mounted) {
        setState(() => _loadingInvoiceIds.remove(item.id));
      }
    }
  }

  void _showUnavailableAction(String action) {
    showStatus(
      context,
      '$action is not available: the server action API was not provided.',
      error: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasQuery = _searchController.text.isNotEmpty;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F5F9),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: const Color(0xFFF4F5F9),
              padding: const EdgeInsets.fromLTRB(8, 6, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (Navigator.of(context).canPop())
                        IconButton(
                          tooltip: 'Back',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 18,
                            color: AppColors.text,
                          ),
                        )
                      else
                        const SizedBox(width: 8),
                      const Expanded(
                        child: Text.rich(
                          TextSpan(
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                            ),
                            children: [
                              TextSpan(text: 'Dashboard / Notification / '),
                              TextSpan(
                                text: 'Returns Hub',
                                style: TextStyle(
                                  color: AppColors.text,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(8, 4, 0, 10),
                    child: Text(
                      'Returns Hub',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search by ref no, status...',
                        hintStyle: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 14,
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: AppColors.text,
                          size: 20,
                        ),
                        suffixIcon: hasQuery
                            ? IconButton(
                                tooltip: 'Clear search',
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {});
                                },
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: AppColors.muted,
                                ),
                              )
                            : null,
                        filled: true,
                        fillColor: Colors.white,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: AppColors.blue,
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: _tabButton(
                            label: 'In Progress',
                            count: _inProgress.length,
                            loading: _loadingInProgress && _inProgress.isEmpty,
                            selected: !_showApproved,
                            onTap: () => setState(() => _showApproved = false),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _tabButton(
                            label: 'Approved',
                            count: _approved.length,
                            loading: _loadingApproved && _approved.isEmpty,
                            selected: _showApproved,
                            onTap: () => setState(() => _showApproved = true),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _returnsList()),
          ],
        ),
      ),
    );
  }

  Widget _tabButton({
    required String label,
    required int count,
    required bool loading,
    required bool selected,
    required VoidCallback onTap,
  }) =>
      Material(
        color: selected ? AppColors.blue : Colors.white,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: Container(
            height: 40,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: selected ? AppColors.blue : AppColors.border,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                loading ? label : '$label ($count)',
                maxLines: 1,
                style: TextStyle(
                  color: selected ? Colors.white : AppColors.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      );

  Widget _returnsList() {
    final records = _currentRecords;
    final hasLoadedEmpty = records.isEmpty;

    if (_isLoading && hasLoadedEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_currentError != null && hasLoadedEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 40,
                color: AppColors.muted,
              ),
              const SizedBox(height: 10),
              Text(
                _currentError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.dangerText),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => _loadTab(approved: _showApproved),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (records.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _loadTab(approved: _showApproved),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 96),
            const Icon(
              Icons.assignment_return_outlined,
              size: 48,
              color: AppColors.muted,
            ),
            const SizedBox(height: 12),
            Center(
              child: Text(
                _searchController.text.isEmpty
                    ? 'No ${_showApproved ? 'approved' : 'in-progress'} returns found.'
                    : 'No matching returns found.',
                style: const TextStyle(color: AppColors.muted),
              ),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _loadTab(approved: _showApproved),
      child: ListView.separated(
        key: ValueKey<bool>(_showApproved),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
        itemCount: records.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final item = records[index];
          return _ReturnCard(
            item: item,
            approved: _showApproved,
            invoiceLoading: _loadingInvoiceIds.contains(item.id),
            onTap: item.id <= 0
                ? null
                : () => _openDetail(item, approved: _showApproved),
            onPhotoTap: item.id > 0 || item.photoUrl.isNotEmpty
                ? () => _openPhoto(item)
                : null,
            onDocumentTap: item.id > 0 || item.documentUrl.isNotEmpty
                ? () => _openInvoice(item)
                : null,
            onRejectTap: () => _showUnavailableAction('Reject'),
            onApproveTap: () => _showUnavailableAction('Approve'),
            onSettlementTap: () => _showUnavailableAction('Settlement'),
          );
        },
      ),
    );
  }

  Future<void> _openDetail(
    ManufacturerApprovedReturn item, {
    required bool approved,
  }) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) => FractionallySizedBox(
          heightFactor: 0.9,
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            child: ManufacturerApprovedReturnDetailScreen(
              item: item,
              approved: approved,
              detailLoader: _detailLoader,
              documentLoader: _documentLoader,
            ),
          ),
        ),
      );
}

class _ReturnCard extends StatelessWidget {
  final ManufacturerApprovedReturn item;
  final bool approved;
  final bool invoiceLoading;
  final VoidCallback? onTap;
  final VoidCallback? onPhotoTap;
  final VoidCallback? onDocumentTap;
  final VoidCallback onRejectTap;
  final VoidCallback onApproveTap;
  final VoidCallback onSettlementTap;

  const _ReturnCard({
    required this.item,
    required this.approved,
    required this.invoiceLoading,
    required this.onTap,
    required this.onPhotoTap,
    required this.onDocumentTap,
    required this.onRejectTap,
    required this.onApproveTap,
    required this.onSettlementTap,
  });

  @override
  Widget build(BuildContext context) {
    final status = item.status.isEmpty
        ? (approved ? 'MANUFACTURER APPROVED' : 'DISTRIBUTOR APPROVED')
        : item.status;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Responsive Wrap pushes left/right on wide screens and wraps
              // cleanly with zero overlap or clipping on narrow phones.
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    _RequesterBadge(
                      role: item.retailerRole,
                      name: item.retailerName,
                      isDistributor: item.isDistributor,
                    ),
                    _StatusBadge(status: status),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                item.displayTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                ),
              ),
              if (item.createdAt.isNotEmpty) ...[
                const SizedBox(height: 5),
                Row(
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 13,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Req: ${item.createdAt}',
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
              ],
              const SizedBox(height: 10),
              _reasonBox(item),
              if (item.items.isNotEmpty) ...[
                const SizedBox(height: 10),
                _itemsBox(item),
              ],
              const SizedBox(height: 10),
              _attachmentButtonsRow(
                item: item,
                invoiceLoading: invoiceLoading,
                onPhotoTap: onPhotoTap,
                onDocumentTap: onDocumentTap,
              ),
              const SizedBox(height: 10),
              if (approved) ...[
                _settlementBanner(item),
                const SizedBox(height: 8),
                _processedOnRow(item),
              ] else ...[
                _settlementActionBanner(item, onTap: onSettlementTap),
                const SizedBox(height: 10),
                _decisionButtonsRow(
                  onRejectTap: onRejectTap,
                  onApproveTap: onApproveTap,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RequesterBadge extends StatelessWidget {
  final String role;
  final String name;
  final bool isDistributor;

  const _RequesterBadge({
    required this.role,
    required this.name,
    required this.isDistributor,
  });

  @override
  Widget build(BuildContext context) {
    final label = '${role.toUpperCase()}: ${name.isEmpty ? '—' : name}';
    if (isDistributor) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFF3E8FF),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: Color(0xFF7E22CE),
            letterSpacing: 0.2,
          ),
        ),
      );
    }
    return Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        color: AppColors.text,
        letterSpacing: 0.2,
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final upper = status.trim().toUpperCase();
    final isExactApproved = upper == 'APPROVED';
    if (isExactApproved) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              size: 13,
              color: Color(0xFF047857),
            ),
            SizedBox(width: 4),
            Text(
              'APPROVED',
              style: TextStyle(
                color: Color(0xFF047857),
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );
    }

    final isRejected = upper.contains('REJECT');
    final isMfgApproved =
        upper.contains('MANUFACTURER') && upper.contains('APPROV');
    final bg = isRejected
        ? const Color(0xFFFFEEF0)
        : isMfgApproved
            ? const Color(0xFFEAFBF3)
            : (upper.contains('APPROV') || upper.contains('COMPLETE'))
                ? const Color(0xFFFFF3E2)
                : const Color(0xFFEAF2FF);
    final fg = isRejected
        ? const Color(0xFFB34358)
        : isMfgApproved
            ? const Color(0xFF047857)
            : (upper.contains('APPROV') || upper.contains('COMPLETE'))
                ? const Color(0xFFB36B00)
                : AppColors.blue;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        upper,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: fg,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

Widget _reasonBox(ManufacturerApprovedReturn item) {
  final quoteParts = <String>[
    if (item.amount > 0) 'Credit Amount: Rs ${_formatPlainAmount(item.amount)}',
    if (item.description.isNotEmpty) item.description,
  ];
  final quoteText = quoteParts.join(' ');
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(11),
    decoration: BoxDecoration(
      color: const Color(0xFFF7F7FB),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: const Color(0xFFE8E8F0)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 15,
              color: Color(0xFFC83E5B),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                (item.reason.isEmpty ? 'RETURN REQUEST' : item.reason)
                    .toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFC83E5B),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ],
        ),
        if (quoteText.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            '"$quoteText"',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ],
    ),
  );
}

String _formatPlainAmount(double value) {
  final formatted = formatInr(value);
  return formatted.replaceFirst('₹', '').trim();
}

Widget _itemsBox(ManufacturerApprovedReturn item) {
  final value = item.computedTotalValue;
  return Container(
    padding: const EdgeInsets.all(11),
    decoration: BoxDecoration(
      color: const Color(0xFFF7F7FB),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: const Color(0xFFE8E8F0)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'RETURNED ITEMS',
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 8),
        for (var index = 0; index < item.items.length; index++) ...[
          if (index > 0) const SizedBox(height: 8),
          _returnItemLine(item.items[index]),
        ],
        const Divider(height: 18, color: Color(0xFFE3E5EC)),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Total Value',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.text,
                ),
              ),
            ),
            Text(
              formatInr(value),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

Widget _returnItemLine(ManufacturerApprovedReturnLine item) {
  final total = item.computedTotal;
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.productName.isEmpty ? 'Product' : item.productName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            if (item.unitPrice > 0) ...[
              const SizedBox(height: 2),
              Text(
                '${formatInr(item.unitPrice)} each',
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(width: 10),
      Text(
        '${item.quantity} x = ${formatInr(total)}',
        maxLines: 1,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.text,
        ),
      ),
    ],
  );
}

Widget _attachmentButtonsRow({
  required ManufacturerApprovedReturn item,
  required bool invoiceLoading,
  required VoidCallback? onPhotoTap,
  required VoidCallback? onDocumentTap,
}) =>
    Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: onPhotoTap,
            icon: const Icon(Icons.photo_camera_outlined, size: 17),
            label: const Text(
              'Photo',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.text,
              backgroundColor: Colors.white,
              side: const BorderSide(color: AppColors.border),
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              textStyle: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: invoiceLoading ? null : onDocumentTap,
            icon: invoiceLoading
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.description_outlined, size: 17),
            label: Text(
              invoiceLoading ? 'Loading...' : item.documentLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.text,
              backgroundColor: Colors.white,
              side: const BorderSide(color: AppColors.border),
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              textStyle: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );

Widget _settlementBanner(ManufacturerApprovedReturn item) {
  final isFresh = item.isFreshOrderSettlement;
  final bg = isFresh ? const Color(0xFFF3E8FC) : const Color(0xFFF8F9FC);
  final borderColor =
      isFresh ? const Color(0xFFE3CCF8) : const Color(0xFFE6E8EF);
  final accent = isFresh ? const Color(0xFF7541B9) : AppColors.text;
  final icon = isFresh
      ? Icons.inventory_2_outlined
      : Icons.account_balance_wallet_outlined;

  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: borderColor),
    ),
    child: Row(
      children: [
        Icon(icon, size: 16, color: accent),
        const SizedBox(width: 8),
        Text(
          'SETTLEMENT',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.3,
            color: accent,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            item.settlementLabel,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _settlementActionBanner(
  ManufacturerApprovedReturn item, {
  required VoidCallback onTap,
}) =>
    Material(
      color: const Color(0xFFF3E8FC),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE3CCF8)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.inventory_2_outlined,
                size: 16,
                color: Color(0xFF7541B9),
              ),
              const SizedBox(width: 8),
              const Text(
                'SETTLEMENT',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                  color: Color(0xFF7541B9),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.settlement.isEmpty
                      ? 'FRESH ORDER / RESEND'
                      : item.settlement.toUpperCase(),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF7541B9),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

Widget _processedOnRow(ManufacturerApprovedReturn item) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          const Text(
            'PROCESSED ON',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              item.processedAt.isEmpty ? 'N/A' : item.processedAt,
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
          ),
        ],
      ),
    );

Widget _decisionButtonsRow({
  required VoidCallback onRejectTap,
  required VoidCallback onApproveTap,
}) =>
    Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: onRejectTap,
            icon: const Icon(Icons.close_rounded, size: 17),
            label: const Text('REJECT'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFB34358),
              backgroundColor: const Color(0xFFFFEEF0),
              side: const BorderSide(color: Color(0xFFF6CCD4)),
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
            onPressed: onApproveTap,
            icon: const Icon(Icons.check_rounded, size: 17),
            label: const Text('APPROVE'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1CC57E),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ],
    );

Future<void> _openReturnInvoiceDocument(
  BuildContext context, {
  required ManufacturerApprovedReturn item,
  required ManufacturerReturnDocumentLoader documentLoader,
}) async {
  try {
    final doc = item.id > 0
        ? await documentLoader(item.id, action: 'invoice_file')
        : ManufacturerReturnDocument(
            url: item.documentUrl,
            mimeType: 'text/html',
            fileExtension: 'html',
          );
    if (!context.mounted) return;

    if (doc.isUrl) {
      final url = doc.url!;
      if (_looksLikeImageUrl(url)) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ManufacturerReturnPhotoScreen(
              returnId: item.id,
              initialUrl: url,
              title: item.documentLabel,
              documentLoader: documentLoader,
            ),
          ),
        );
      } else {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => InvoiceWebViewScreen(
              invoiceId: item.invoiceNumber.isEmpty
                  ? '${item.id}'
                  : item.invoiceNumber,
              url: url,
            ),
          ),
        );
      }
      return;
    }

    final bytes = doc.bytes;
    if (bytes == null || bytes.isEmpty) {
      showStatus(context, 'No document available for this return.', error: true);
      return;
    }

    if (doc.isImage) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => _MemoryImageViewerScreen(
            bytes: Uint8List.fromList(bytes),
            title: item.documentLabel,
          ),
        ),
      );
      return;
    }

    final ext = doc.fileExtension.isEmpty ? 'pdf' : doc.fileExtension;
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            Uint8List.fromList(bytes),
            mimeType: doc.mimeType,
            name: 'return-${item.isStockTransfer ? 'stn' : 'invoice'}-${item.id}.$ext',
          ),
        ],
        subject: item.invoiceNumber.isEmpty
            ? item.displayTitle
            : 'Invoice ${item.invoiceNumber}',
      ),
    );
  } on ApiException catch (error) {
    if (context.mounted) showStatus(context, error.message, error: true);
  } catch (error, stackTrace) {
    debugPrint('Return invoice download failed: $error\n$stackTrace');
    if (context.mounted) {
      showStatus(context, 'Could not open invoice document.', error: true);
    }
  }
}

bool _looksLikeImageUrl(String url) {
  final low = url.toLowerCase();
  return low.contains('.png') ||
      low.contains('.jpg') ||
      low.contains('.jpeg') ||
      low.contains('.webp') ||
      low.contains('.gif');
}

class ManufacturerApprovedReturnDetailScreen extends StatefulWidget {
  final ManufacturerApprovedReturn item;
  final bool approved;
  final ManufacturerReturnDetailLoader? detailLoader;
  final ManufacturerReturnDocumentLoader? documentLoader;

  const ManufacturerApprovedReturnDetailScreen({
    super.key,
    required this.item,
    this.approved = true,
    this.detailLoader,
    this.documentLoader,
  });

  @override
  State<ManufacturerApprovedReturnDetailScreen> createState() =>
      _ManufacturerApprovedReturnDetailScreenState();
}

class _ManufacturerApprovedReturnDetailScreenState
    extends State<ManufacturerApprovedReturnDetailScreen> {
  late ManufacturerApprovedReturn _item = widget.item;
  bool _refreshing = false;
  bool _downloadingInvoice = false;
  String? _error;

  ManufacturerReturnDetailLoader get _detailLoader =>
      widget.detailLoader ?? ManufacturerService.getApprovedReturnDetail;
  ManufacturerReturnDocumentLoader get _documentLoader =>
      widget.documentLoader ?? ManufacturerService.getApprovedReturnDocument;

  @override
  void initState() {
    super.initState();
    if (widget.item.id > 0) _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _refreshing = true;
      _error = null;
    });
    try {
      final detail = await _detailLoader(widget.item.id);
      if (!mounted) return;
      setState(() {
        _item = _item.mergeWithDetail(detail);
        _refreshing = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _refreshing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not refresh return details.';
        _refreshing = false;
      });
    }
  }

  Future<void> _openPhoto() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ManufacturerReturnPhotoScreen(
          returnId: _item.id,
          initialUrl: _item.photoUrl,
          title: _item.displayTitle,
          documentLoader: _documentLoader,
        ),
      ),
    );
  }

  Future<void> _openInvoice() async {
    if (_downloadingInvoice) return;
    setState(() => _downloadingInvoice = true);
    try {
      await _openReturnInvoiceDocument(
        context,
        item: _item,
        documentLoader: _documentLoader,
      );
    } finally {
      if (mounted) setState(() => _downloadingInvoice = false);
    }
  }

  void _showUnavailableAction(String action) {
    showStatus(
      context,
      '$action is not available: the server action API was not provided.',
      error: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = _item.status.isEmpty
        ? (widget.approved ? 'MANUFACTURER APPROVED' : 'DISTRIBUTOR APPROVED')
        : _item.status;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F5F9),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
            child: Column(
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD7DAE3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Return Details',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh',
                      onPressed: _refreshing ? null : _loadDetail,
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 22),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_refreshing)
            const LinearProgressIndicator(minHeight: 2)
          else
            const Divider(height: 1, color: AppColors.border),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              children: [
                if (_error != null) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFEEF0),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: Color(0xFFB34358),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFB34358),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _RequesterBadge(
                            role: _item.retailerRole,
                            name: _item.retailerName,
                            isDistributor: _item.isDistributor,
                          ),
                          _StatusBadge(status: status),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _item.displayTitle,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                      if (_item.createdAt.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(
                              Icons.calendar_today_outlined,
                              size: 13,
                              color: AppColors.muted,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Req: ${_item.createdAt}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      _reasonBox(_item),
                      if (_item.items.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _itemsBox(_item),
                      ],
                      const SizedBox(height: 12),
                      _attachmentButtonsRow(
                        item: _item,
                        invoiceLoading: _downloadingInvoice,
                        onPhotoTap: _item.id > 0 || _item.photoUrl.isNotEmpty
                            ? _openPhoto
                            : null,
                        onDocumentTap:
                            _item.id > 0 || _item.documentUrl.isNotEmpty
                                ? _openInvoice
                                : null,
                      ),
                      const SizedBox(height: 12),
                      if (widget.approved) ...[
                        _settlementBanner(_item),
                        const SizedBox(height: 10),
                        _processedOnRow(_item),
                      ] else ...[
                        _settlementActionBanner(
                          _item,
                          onTap: () => _showUnavailableAction('Settlement'),
                        ),
                        const SizedBox(height: 10),
                        _decisionButtonsRow(
                          onRejectTap: () => _showUnavailableAction('Reject'),
                          onApproveTap: () => _showUnavailableAction('Approve'),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MemoryImageViewerScreen extends StatelessWidget {
  final Uint8List bytes;
  final String title;

  const _MemoryImageViewerScreen({
    required this.bytes,
    required this.title,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          title: Text(title),
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
        ),
        body: Center(
          child: InteractiveViewer(
            minScale: 0.8,
            maxScale: 4,
            child: Image.memory(
              bytes,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Text(
                'The document image could not be displayed.',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ),
        ),
      );
}

class ManufacturerReturnPhotoScreen extends StatefulWidget {
  final int returnId;
  final String initialUrl;
  final String title;
  final ManufacturerReturnDocumentLoader? documentLoader;

  const ManufacturerReturnPhotoScreen({
    super.key,
    required this.returnId,
    this.initialUrl = '',
    this.title = 'Return photo',
    this.documentLoader,
  });

  @override
  State<ManufacturerReturnPhotoScreen> createState() =>
      _ManufacturerReturnPhotoScreenState();
}

class _ManufacturerReturnPhotoScreenState
    extends State<ManufacturerReturnPhotoScreen> {
  ManufacturerReturnDocument? _doc;
  String? _error;
  bool _loading = true;

  ManufacturerReturnDocumentLoader get _documentLoader =>
      widget.documentLoader ?? ManufacturerService.getApprovedReturnDocument;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (widget.returnId > 0) {
        final doc = await _documentLoader(widget.returnId, action: 'photo');
        if (!mounted) return;
        setState(() {
          _doc = doc;
          _loading = false;
        });
      } else if (widget.initialUrl.isNotEmpty) {
        setState(() {
          _doc = ManufacturerReturnDocument(
            url: widget.initialUrl,
            mimeType: 'image/*',
            fileExtension: 'jpg',
          );
          _loading = false;
        });
      } else {
        setState(() {
          _error = 'No return photo available.';
          _loading = false;
        });
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      if (widget.initialUrl.isNotEmpty) {
        setState(() {
          _doc = ManufacturerReturnDocument(
            url: widget.initialUrl,
            mimeType: 'image/*',
            fileExtension: 'jpg',
          );
          _loading = false;
        });
      } else {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load return photo.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(widget.title.isEmpty ? 'Return photo' : widget.title),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: _loading
            ? const CircularProgressIndicator(color: Colors.white)
            : _error != null || doc == null
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _error ?? 'No return photo available.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      FilledButton(
                        onPressed: _load,
                        child: const Text('Retry'),
                      ),
                    ],
                  )
                : InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 4,
                    child: doc.isUrl
                        ? Image.network(
                            doc.url!,
                            fit: BoxFit.contain,
                            loadingBuilder: (_, child, progress) =>
                                progress == null
                                    ? child
                                    : const CircularProgressIndicator(
                                        color: Colors.white,
                                      ),
                            errorBuilder: (_, _, _) => const Text(
                              'The return photo could not be displayed.',
                              style: TextStyle(color: Colors.white),
                            ),
                          )
                        : Image.memory(
                            Uint8List.fromList(doc.bytes ?? const []),
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => const Text(
                              'The return photo could not be displayed.',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                  ),
      ),
    );
  }
}
