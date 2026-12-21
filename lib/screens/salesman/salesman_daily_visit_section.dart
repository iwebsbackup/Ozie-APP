import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../widgets/app_widgets.dart';
import 'salesman_models.dart';

/// Daily Visit dashboard, Assigned Tasks, and Record New Visit section
/// shown inside DSR -> Daily Visit.
class SalesmanDailyVisitSection extends StatefulWidget {
  final int todayVisitsCount;
  final double todayCollection;
  final List<DsrAssignedTask> tasks;
  final List<DsrVisitEntry> visits;
  final List<SalesmanAddress> assignedShops;
  final ValueChanged<DsrVisitEntry> onLogVisit;
  final void Function(int taskId, String newStatus)? onUpdateTaskStatus;
  final VoidCallback? onAssignTask;

  const SalesmanDailyVisitSection({
    super.key,
    required this.todayVisitsCount,
    required this.todayCollection,
    required this.tasks,
    required this.visits,
    required this.assignedShops,
    required this.onLogVisit,
    this.onUpdateTaskStatus,
    this.onAssignTask,
  });

  @override
  State<SalesmanDailyVisitSection> createState() =>
      _SalesmanDailyVisitSectionState();
}

class _SalesmanDailyVisitSectionState extends State<SalesmanDailyVisitSection> {
  // ── Filter Tasks state ──
  bool _filtersExpanded = false;
  String _draftDate = 'Today';
  String _draftStatus = 'All Status';
  String _draftPriority = 'All Priority';

  String _appliedDate = 'Today';
  String _appliedStatus = 'All Status';
  String _appliedPriority = 'All Priority';

  // ── Record New Visit state ──
  String _visitPurpose = 'relation'; // relation | order | payment
  String _shopType = 'existing';
  final _retailerSearchCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _remarksCtrl = TextEditingController();
  SalesmanAddress? _selectedRetailer;
  bool _showRetailerSuggestions = false;

  String _paymentMode = 'Select Mode';
  String? _selectedInvoice;
  String _photoPath = '';

  final ImagePicker _picker = ImagePicker();

  @override
  void dispose() {
    _retailerSearchCtrl.dispose();
    _amountCtrl.dispose();
    _remarksCtrl.dispose();
    super.dispose();
  }

  List<String> get _dateOptions {
    final now = DateTime.now();
    return [
      'Today',
      'All Dates',
      for (var i = 1; i <= 7; i++)
        _formatShortDate(now.subtract(Duration(days: i))),
    ];
  }

  static String _formatShortDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}';
  }

  static String _formatTime(DateTime dt) {
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final suffix = dt.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $suffix';
  }

  static String _formatCollection(double amount) {
    final hasDecimals = (amount - amount.truncateToDouble()).abs() > 0.001;
    return formatInr(amount, decimals: hasDecimals);
  }

  bool get _hasActiveFilters =>
      _appliedDate != 'Today' ||
      _appliedStatus != 'All Status' ||
      _appliedPriority != 'All Priority';

  List<DsrAssignedTask> get _filteredTasks {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return widget.tasks.where((t) {
      if (_appliedStatus != 'All Status' &&
          t.status.toLowerCase() != _appliedStatus.toLowerCase()) {
        return false;
      }
      if (_appliedPriority != 'All Priority' &&
          t.priority.toLowerCase() != _appliedPriority.toLowerCase()) {
        return false;
      }
      if (_appliedDate != 'All Dates') {
        final d = t.dueDate;
        if (d == null) return false;
        final day = DateTime(d.year, d.month, d.day);
        if (_appliedDate == 'Today') {
          if (day != today) return false;
        } else if (_formatShortDate(day) != _appliedDate) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  void _applyFilters() {
    setState(() {
      _appliedDate = _draftDate;
      _appliedStatus = _draftStatus;
      _appliedPriority = _draftPriority;
    });
  }

  void _resetFilters() {
    setState(() {
      _draftDate = 'Today';
      _draftStatus = 'All Status';
      _draftPriority = 'All Priority';
      _appliedDate = 'Today';
      _appliedStatus = 'All Status';
      _appliedPriority = 'All Priority';
    });
  }

  List<SalesmanAddress> get _matchingRetailers {
    final q = _retailerSearchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return widget.assignedShops.take(6).toList();
    return widget.assignedShops
        .where((s) {
          return s.shopName.toLowerCase().contains(q) ||
              s.ownerName.toLowerCase().contains(q) ||
              s.contactNumber.toLowerCase().contains(q) ||
              '${s.retailerId}'.contains(q);
        })
        .take(8)
        .toList();
  }

  Future<void> _pickPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading:
                    const Icon(Icons.camera_alt_outlined, color: AppColors.blue),
                title: const Text('Take Photo with Camera'),
                onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined,
                    color: AppColors.green),
                title: const Text('Choose from Gallery'),
                onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null || !mounted) return;
    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1600,
      );
      if (file != null && mounted) {
        setState(() => _photoPath = file.path);
      }
    } catch (_) {
      if (mounted) {
        showStatus(context, 'Could not capture photo proof.', error: true);
      }
    }
  }

  void _saveVisit() {
    FocusScope.of(context).unfocus();
    final shopName = _selectedRetailer?.shopName.isNotEmpty == true
        ? _selectedRetailer!.shopName
        : _retailerSearchCtrl.text.trim();
    if (shopName.isEmpty) {
      showStatus(context, 'Please search or enter a retailer.', error: true);
      return;
    }

    double amount = 0;
    if (_visitPurpose == 'payment') {
      if (_paymentMode == 'Select Mode') {
        showStatus(context, 'Please select a payment mode.', error: true);
        return;
      }
      amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
      if (amount <= 0) {
        showStatus(context, 'Please enter a valid collected amount.',
            error: true);
        return;
      }
    }

    final remarks = _remarksCtrl.text.trim();
    if (remarks.isEmpty) {
      showStatus(context, 'Please enter visit remarks.', error: true);
      return;
    }

    final entry = DsrVisitEntry(
      retailerId: _selectedRetailer?.retailerId,
      shopName: shopName,
      purpose: _visitPurpose,
      shopType: _visitPurpose == 'order' ? _shopType : 'existing',
      paymentMode: _visitPurpose == 'payment' ? _paymentMode : '',
      collectionAmount: amount,
      invoiceNumber: _selectedInvoice ?? '',
      photoPath: _photoPath,
      remarks: remarks,
      visitedAt: DateTime.now(),
    );

    widget.onLogVisit(entry);
    setState(() {
      _retailerSearchCtrl.clear();
      _amountCtrl.clear();
      _remarksCtrl.clear();
      _selectedRetailer = null;
      _showRetailerSuggestions = false;
      _paymentMode = 'Select Mode';
      _selectedInvoice = null;
      _photoPath = '';
    });
    showStatus(context, 'Visit data saved for $shopName.');
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredTasks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _statsRow(context),
        const SizedBox(height: 14),
        _assignedTasksCard(context, filtered),
        const SizedBox(height: 14),
        _recordNewVisitCard(context),
        if (widget.visits.isNotEmpty) ...[
          const SizedBox(height: 14),
          _recordedVisitsCard(context),
        ],
      ],
    );
  }

  // ───────────── Summary Cards ─────────────

  Widget _statsRow(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _SummaryStatCard(
            icon: Icons.alt_route_rounded,
            value: '${widget.todayVisitsCount}',
            label: "TODAY'S VISITS",
            accent: AppColors.blue,
            bg: const Color(0xFFF4F8FF),
            borderColor: const Color(0xFFC7DBFF),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _SummaryStatCard(
            icon: Icons.account_balance_wallet_outlined,
            value: _formatCollection(widget.todayCollection),
            label: "TODAY'S COLLECTION",
            accent: const Color(0xFF059669),
            bg: const Color(0xFFF0FDF6),
            borderColor: const Color(0xFFA7F3D0),
          ),
        ),
      ],
    );
  }

  // ───────────── Assigned Tasks Card ─────────────

  Widget _assignedTasksCard(
    BuildContext context,
    List<DsrAssignedTask> filtered,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                const Icon(
                  Icons.format_list_bulleted_rounded,
                  color: AppColors.blue,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Assigned Tasks',
                    style: TextStyle(
                      fontSize: context.fit(17),
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEDD5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${filtered.length} FOUND',
                    style: TextStyle(
                      fontSize: context.fit(11.5),
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                      color: const Color(0xFFEA580C),
                    ),
                  ),
                ),
                if (widget.onAssignTask != null) ...[
                  const SizedBox(width: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: widget.onAssignTask,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.blue.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.add_rounded,
                              size: 14, color: AppColors.blue),
                          const SizedBox(width: 3),
                          Text(
                            'Assign',
                            style: TextStyle(
                              fontSize: context.fit(11.5),
                              fontWeight: FontWeight.w700,
                              color: AppColors.blue,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _filterTasksBox(context),
                const SizedBox(height: 18),
                if (filtered.isEmpty)
                  _emptyTasks(context)
                else
                  for (var i = 0; i < filtered.length; i++) ...[
                    _taskTile(filtered[i]),
                    if (i < filtered.length - 1) const SizedBox(height: 10),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterTasksBox(BuildContext context) {
    final dates = _dateOptions;
    final dateValue = dates.contains(_draftDate) ? _draftDate : dates.first;

    return Material(
      color: const Color(0xFFF8FAFC),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFDCE6F7)),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _filtersExpanded = !_filtersExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(11),
                      gradient: const LinearGradient(
                        colors: [Color(0xFF2563EB), Color(0xFF0D9488)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: const Icon(
                      Icons.filter_alt_outlined,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Filter Tasks',
                              style: TextStyle(
                                fontSize: context.fit(14.5),
                                fontWeight: FontWeight.w700,
                                color: AppColors.text,
                              ),
                            ),
                            if (_hasActiveFilters) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.blue.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Text(
                                  'Active',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.blue,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Tap to filter by date, status or priority',
                          style: TextStyle(
                            fontSize: context.fit(12),
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _filtersExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppColors.blue,
                    size: 24,
                  ),
                ],
              ),
            ),
          ),
          if (_filtersExpanded) ...[
            const Divider(height: 1, color: AppColors.border),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _filterDropdown(
                    icon: Icons.calendar_today_outlined,
                    label: 'DATE',
                    value: dateValue,
                    items: dates,
                    onChanged: (v) {
                      if (v != null) setState(() => _draftDate = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  _filterDropdown(
                    icon: Icons.flag_outlined,
                    label: 'STATUS',
                    value: _draftStatus,
                    items: const ['All Status', 'Pending', 'Completed'],
                    onChanged: (v) {
                      if (v != null) setState(() => _draftStatus = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  _filterDropdown(
                    icon: Icons.schedule_outlined,
                    label: 'PRIORITY',
                    value: _draftPriority,
                    items: const ['All Priority', 'High', 'Medium', 'Low'],
                    onChanged: (v) {
                      if (v != null) setState(() => _draftPriority = v);
                    },
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: _applyFilters,
                          borderRadius: BorderRadius.circular(10),
                          child: Ink(
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              gradient: const LinearGradient(
                                colors: [Color(0xFF2563EB), Color(0xFF10B981)],
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.filter_alt_outlined,
                                    color: Colors.white, size: 17),
                                SizedBox(width: 6),
                                Text(
                                  'Apply',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        height: 40,
                        child: OutlinedButton.icon(
                          onPressed: _resetFilters,
                          icon: const Icon(Icons.refresh_rounded, size: 17),
                          label: const Text(
                            'Reset',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: AppColors.card,
                            foregroundColor: AppColors.text,
                            side: const BorderSide(color: AppColors.border),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _filterDropdown({
    required IconData icon,
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 13, color: AppColors.muted),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: value,
          isExpanded: true,
          items: items
              .map(
                (s) => DropdownMenuItem<String>(
                  value: s,
                  child: Text(
                    s,
                    style: const TextStyle(fontSize: 14, color: AppColors.text),
                  ),
                ),
              )
              .toList(),
          onChanged: onChanged,
          decoration: InputDecoration(
            filled: true,
            fillColor: AppColors.card,
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.blue, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  Widget _emptyTasks(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      child: Column(
        children: [
          const Icon(
            Icons.image_outlined,
            size: 48,
            color: Color(0xFF9CA3AF),
          ),
          const SizedBox(height: 10),
          Text(
            'No tasks found with the selected filters.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: context.fit(13.5),
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _taskTile(DsrAssignedTask task) {
    final (pBg, pFg) = switch (task.priority.toLowerCase()) {
      'high' => (AppColors.dangerBg, AppColors.dangerText),
      'low' => (AppColors.successBg, AppColors.successText),
      _ => (const Color(0xFFFEF3C7), const Color(0xFF92400E)),
    };
    final isDone = task.status.toLowerCase() == 'completed';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.inputBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  task.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: pBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  task.priority.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: pFg,
                  ),
                ),
              ),
            ],
          ),
          if (task.shopName.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              task.shopName,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.blue,
              ),
            ),
          ],
          if (task.address.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              task.address,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
          if (task.notes.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              task.notes,
              style: const TextStyle(fontSize: 12, color: AppColors.text),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              if (task.dueDate != null)
                Row(
                  children: [
                    const Icon(Icons.calendar_today_outlined,
                        size: 13, color: AppColors.muted),
                    const SizedBox(width: 4),
                    Text(
                      _formatShortDate(task.dueDate!),
                      style:
                          const TextStyle(fontSize: 11.5, color: AppColors.muted),
                    ),
                  ],
                ),
              const Spacer(),
              if (widget.onUpdateTaskStatus != null)
                TextButton(
                  onPressed: () => widget.onUpdateTaskStatus!(
                    task.id,
                    isDone ? 'pending' : 'completed',
                  ),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor:
                        isDone ? AppColors.muted : AppColors.successText,
                  ),
                  child: Text(isDone ? 'Reopen' : 'Mark Complete'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ───────────── Record New Visit Card ─────────────

  Widget _recordNewVisitCard(BuildContext context) {
    final matches = _matchingRetailers;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                const Icon(
                  Icons.assignment_outlined,
                  color: AppColors.blue,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Record New Visit',
                    style: TextStyle(
                      fontSize: context.fit(17),
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _requiredLabel('1. VISIT PURPOSE'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _PurposeTile(
                      label: 'RELATION',
                      icon: Icons.person_outline_rounded,
                      selected: _visitPurpose == 'relation',
                      onTap: () => setState(() => _visitPurpose = 'relation'),
                    ),
                    const SizedBox(width: 8),
                    _PurposeTile(
                      label: 'ORDER',
                      icon: Icons.add_shopping_cart_rounded,
                      selected: _visitPurpose == 'order',
                      onTap: () => setState(() => _visitPurpose = 'order'),
                    ),
                    const SizedBox(width: 8),
                    _PurposeTile(
                      label: 'PAYMENT',
                      icon: Icons.receipt_long_outlined,
                      selected: _visitPurpose == 'payment',
                      onTap: () => setState(() => _visitPurpose = 'payment'),
                    ),
                  ],
                ),
                if (_visitPurpose == 'order') ...[
                  const SizedBox(height: 16),
                  _requiredLabel('2. SHOP TYPE'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      SizedBox(
                        width: 132,
                        child: _ShopTypeTile(
                          label: 'EXISTING',
                          icon: Icons.storefront_outlined,
                          selected: _shopType == 'existing',
                          onTap: () => setState(() => _shopType = 'existing'),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                _requiredLabel('SEARCH RETAILER'),
                const SizedBox(height: 8),
                TextField(
                  controller: _retailerSearchCtrl,
                  onTap: () => setState(() => _showRetailerSuggestions = true),
                  onChanged: (v) {
                    setState(() {
                      _showRetailerSuggestions = true;
                      if (_selectedRetailer != null &&
                          _selectedRetailer!.shopName != v.trim()) {
                        _selectedRetailer = null;
                        _selectedInvoice = null;
                      }
                    });
                  },
                  style: const TextStyle(fontSize: 14, color: AppColors.text),
                  decoration: InputDecoration(
                    hintText: 'Search ID, Shop Name, or Name...',
                    hintStyle:
                        const TextStyle(fontSize: 13, color: AppColors.muted),
                    filled: true,
                    fillColor: AppColors.inputBg,
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded,
                        size: 20, color: AppColors.muted),
                    suffixIcon: _retailerSearchCtrl.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              setState(() {
                                _retailerSearchCtrl.clear();
                                _selectedRetailer = null;
                                _selectedInvoice = null;
                                _showRetailerSuggestions = false;
                              });
                            },
                          ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide:
                          const BorderSide(color: AppColors.blue, width: 1.5),
                    ),
                  ),
                ),
                if (_showRetailerSuggestions && matches.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 190),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: matches.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: AppColors.border),
                      itemBuilder: (_, i) {
                        final s = matches[i];
                        final name = s.shopName.isNotEmpty
                            ? s.shopName
                            : 'Retailer #${s.retailerId}';
                        return InkWell(
                          onTap: () {
                            setState(() {
                              _selectedRetailer = s;
                              _retailerSearchCtrl.text = name;
                              _showRetailerSuggestions = false;
                              _selectedInvoice = null;
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color:
                                        AppColors.blue.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '#${s.retailerId}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.blue,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.text,
                                        ),
                                      ),
                                      if (s.ownerName.isNotEmpty ||
                                          s.city.isNotEmpty)
                                        Text(
                                          [s.ownerName, s.city]
                                              .where((e) => e.isNotEmpty)
                                              .join(' • '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
                if (_visitPurpose == 'payment') ...[
                  const SizedBox(height: 14),
                  _paymentBox(),
                ],
                const SizedBox(height: 16),
                const Text(
                  'PHOTO PROOF (OPTIONAL)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 8),
                _photoProofPicker(),
                const SizedBox(height: 16),
                _requiredLabel('REMARKS'),
                const SizedBox(height: 8),
                TextField(
                  controller: _remarksCtrl,
                  minLines: 3,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  style: const TextStyle(fontSize: 14, color: AppColors.text),
                  decoration: InputDecoration(
                    hintText: 'Visit notes...',
                    hintStyle:
                        const TextStyle(fontSize: 13, color: AppColors.muted),
                    filled: true,
                    fillColor: AppColors.inputBg,
                    contentPadding: const EdgeInsets.all(12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide:
                          const BorderSide(color: AppColors.blue, width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _saveVisit,
                    borderRadius: BorderRadius.circular(12),
                    child: Ink(
                      height: 48,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: const LinearGradient(
                          colors: [Color(0xFF2563EB), Color(0xFF10B981)],
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.cloud_upload_outlined,
                              color: Colors.white, size: 20),
                          SizedBox(width: 8),
                          Text(
                            'Save Visit Data',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _paymentBox() {
    final hasRetailer =
        _selectedRetailer != null || _retailerSearchCtrl.text.trim().isNotEmpty;
    final invoicePlaceholder = hasRetailer
        ? '-- No Pending Invoices --'
        : '-- Search and Select Retailer First --';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFA7F3D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _requiredLabel('PAYMENT MODE', color: const Color(0xFF047857)),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            initialValue: _paymentMode,
            isExpanded: true,
            items: const [
              'Select Mode',
              'Cash',
              'Cheque',
              'Online / UPI',
            ]
                .map(
                  (m) => DropdownMenuItem<String>(
                    value: m,
                    child: Text(
                      m,
                      style: TextStyle(
                        fontSize: 14,
                        color: m == 'Select Mode'
                            ? AppColors.muted
                            : AppColors.text,
                      ),
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _paymentMode = v);
            },
            decoration: _paymentInputDecoration(),
          ),
          const SizedBox(height: 12),
          _requiredLabel('AMOUNT COLLECTED', color: const Color(0xFF047857)),
          const SizedBox(height: 6),
          TextField(
            controller: _amountCtrl,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 14, color: AppColors.text),
            decoration: _paymentInputDecoration(
              hint: '0.00',
              prefixText: '₹ ',
            ),
          ),
          const SizedBox(height: 12),
          _requiredLabel('SELECT PENDING INVOICE',
              color: const Color(0xFF047857)),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            initialValue: _selectedInvoice ?? invoicePlaceholder,
            isExpanded: true,
            items: [
              DropdownMenuItem<String>(
                value: invoicePlaceholder,
                child: Text(
                  invoicePlaceholder,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
                ),
              ),
            ],
            onChanged: hasRetailer
                ? (v) => setState(() => _selectedInvoice = v)
                : null,
            decoration: _paymentInputDecoration(),
          ),
        ],
      ),
    );
  }

  InputDecoration _paymentInputDecoration({String? hint, String? prefixText}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 14, color: AppColors.muted),
      prefixText: prefixText,
      prefixStyle: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: Color(0xFF059669),
      ),
      filled: true,
      fillColor: AppColors.card,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFA7F3D0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFA7F3D0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF059669), width: 1.5),
      ),
    );
  }

  Widget _photoProofPicker() {
    if (_photoPath.isNotEmpty) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F8FF),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF93C5FD)),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.file(
                File(_photoPath),
                width: 52,
                height: 52,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 52,
                  height: 52,
                  color: AppColors.inputBg,
                  child: const Icon(Icons.image_outlined,
                      color: AppColors.blue),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Photo attached',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  Text(
                    _photoPath.split(Platform.pathSeparator).last,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(fontSize: 11.5, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Retake',
              icon: const Icon(Icons.camera_alt_outlined, color: AppColors.blue),
              onPressed: _pickPhoto,
            ),
            IconButton(
              tooltip: 'Remove',
              icon: const Icon(Icons.close_rounded, color: AppColors.dangerText),
              onPressed: () => setState(() => _photoPath = ''),
            ),
          ],
        ),
      );
    }

    return CustomPaint(
      painter: _DashedBorderPainter(
        color: const Color(0xFF93C5FD),
        radius: 12,
      ),
      child: Material(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: _pickPhoto,
          borderRadius: BorderRadius.circular(12),
          child: const SizedBox(
            height: 60,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.camera_alt_outlined,
                    color: AppColors.blue, size: 20),
                SizedBox(width: 8),
                Text(
                  'Tap to Capture',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.blue,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _requiredLabel(String text, {Color color = AppColors.muted}) {
    return RichText(
      text: TextSpan(
        text: '$text ',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
          color: color,
        ),
        children: const [
          TextSpan(
            text: '*',
            style: TextStyle(
              color: Color(0xFFEF4444),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // ───────────── Recorded Visits History Card ─────────────

  Widget _recordedVisitsCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                const Icon(
                  Icons.store_mall_directory_outlined,
                  color: AppColors.blue,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Today's Recorded Visits",
                    style: TextStyle(
                      fontSize: context.fit(16),
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ),
                Text(
                  '${widget.visits.length} logged',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                for (var i = 0; i < widget.visits.length; i++) ...[
                  _visitTile(widget.visits[i]),
                  if (i < widget.visits.length - 1) const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _visitTile(DsrVisitEntry v) {
    final purposeLabel = switch (v.purpose) {
      'relation' => 'Relation',
      'order' => 'Order',
      'payment' => 'Payment',
      'collection' => 'Payment',
      _ => v.purpose.toUpperCase(),
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.inputBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.blue.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.check_circle_outline_rounded,
              color: AppColors.blue,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  v.shopName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    purposeLabel,
                    if (v.paymentMode.isNotEmpty) v.paymentMode,
                    _formatTime(v.visitedAt),
                  ].join(' • '),
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                if (v.remarks.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    v.remarks,
                    style: const TextStyle(fontSize: 12, color: AppColors.text),
                  ),
                ],
              ],
            ),
          ),
          if (v.collectionAmount > 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.successBg,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _formatCollection(v.collectionAmount),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.successText,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryStatCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color accent;
  final Color bg;
  final Color borderColor;

  const _SummaryStatCard({
    required this.icon,
    required this.value,
    required this.label,
    required this.accent,
    required this.bg,
    required this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: accent, size: context.fit(24)),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: context.fit(24),
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: context.fit(10.5),
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _PurposeTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _PurposeTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.blue : AppColors.text;
    return Expanded(
      child: Material(
        color: selected ? const Color(0xFFF0F7FF) : AppColors.inputBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? AppColors.blue : AppColors.border,
            width: selected ? 1.8 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: selected ? AppColors.blue : AppColors.muted,
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ShopTypeTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ShopTypeTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.blue : AppColors.text;
    return Material(
      color: selected ? const Color(0xFFF0F7FF) : AppColors.inputBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? AppColors.blue : AppColors.border,
          width: selected ? 1.8 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: fg),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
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

class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedBorderPainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    const dashWidth = 6.0;
    const dashSpace = 4.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dashWidth).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
