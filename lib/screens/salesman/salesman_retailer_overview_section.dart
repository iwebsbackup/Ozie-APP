import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/invoice_models.dart';
import '../../core/models.dart';
import '../../widgets/app_widgets.dart';
import '../distributor/distributor_widgets.dart' show StatusPill, kAmber;
import 'salesman_models.dart';
import 'salesman_service.dart';

typedef SalesmanRetailerOverviewLoader = Future<SalesmanRetailerOverviewData>
    Function({
  int? retailerId,
  bool selectFirstIfNull,
  String startDate,
  String endDate,
  String dateRange,
  String status,
  double? minAmount,
  double? maxAmount,
  List<DsrVisitEntry> sessionVisits,
});

/// Retailer Business Overview section rendered inside DSR -> Retailer Overview tab.
class SalesmanRetailerOverviewSection extends StatefulWidget {
  final Session session;
  final SalesmanRetailerOverviewLoader? loader;
  final SalesmanRetailerOverviewData? initialData;
  final List<DsrVisitEntry> visits;

  const SalesmanRetailerOverviewSection({
    super.key,
    required this.session,
    this.loader,
    this.initialData,
    this.visits = const [],
  });

  @override
  State<SalesmanRetailerOverviewSection> createState() =>
      _SalesmanRetailerOverviewSectionState();
}

class _SalesmanRetailerOverviewSectionState
    extends State<SalesmanRetailerOverviewSection> {
  static const List<String> _showOptions = [
    'Overview only',
    'Orders',
    'Invoices',
    'Pending / overdue payments',
    'Payment history',
    'My collections',
    'Visit history',
    'All records',
  ];

  static const List<String> _presetPills = [
    'All dates',
    'Today',
    'Last 7 days',
    'Last 30 days',
    'This month',
    'Last month',
  ];

  static const List<String> _dateRangeOptions = [
    'All dates',
    'Today',
    'Last 7 days',
    'Last 30 days',
    'Last month',
    'Custom range',
  ];

  SalesmanRetailerOverviewData? _data;
  int? _selectedRetailerId;
  bool _cleared = false;
  bool _loading = true;
  bool _filtersExpanded = false;
  String? _error;
  final Set<String> _expandedSections = <String>{};

  String _selectedShow = 'Overview only';

  // Applied filter state
  String _appliedPreset = 'All dates';
  String _appliedDateRange = 'All dates';
  DateTime? _appliedStartDate;
  DateTime? _appliedEndDate;

  // Draft filter state inside the expanded Filters panel
  String _draftPreset = 'All dates';
  String _draftDateRange = 'All dates';
  DateTime? _draftStartDate;
  DateTime? _draftEndDate;

  @override
  void initState() {
    super.initState();
    if (widget.initialData != null) {
      _data = widget.initialData;
      _selectedRetailerId = widget.initialData!.selectedRetailer?.retailerId;
      _loading = false;
    } else {
      _load();
    }
  }

  static String _ymd(DateTime? d) {
    if (d == null) return '';
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }

  static String _dmy(DateTime? d) {
    if (d == null) return 'dd-mm-yyyy';
    final day = d.day.toString().padLeft(2, '0');
    final m = d.month.toString().padLeft(2, '0');
    return '$day-$m-${d.year}';
  }

  static String _dateRangeSlug(String label) =>
      label.trim().toLowerCase().replaceAll(' ', '_');

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  ({DateTime? start, DateTime? end}) _datesForPreset(String preset) {
    final today = _dateOnly(DateTime.now());
    switch (preset) {
      case 'Today':
        return (start: today, end: today);
      case 'Last 7 days':
        return (start: today.subtract(const Duration(days: 6)), end: today);
      case 'Last 30 days':
        return (start: today.subtract(const Duration(days: 29)), end: today);
      case 'This month':
        return (start: DateTime(today.year, today.month, 1), end: today);
      case 'Last month':
        final firstOfThis = DateTime(today.year, today.month, 1);
        final lastOfPrev = firstOfThis.subtract(const Duration(days: 1));
        final firstOfPrev = DateTime(lastOfPrev.year, lastOfPrev.month, 1);
        return (start: firstOfPrev, end: lastOfPrev);
      case 'All dates':
      default:
        return (start: null, end: null);
    }
  }

  void _selectPresetPill(String preset) {
    final range = _datesForPreset(preset);
    setState(() {
      _draftPreset = preset;
      _draftDateRange =
          _dateRangeOptions.contains(preset) ? preset : 'Custom range';
      _draftStartDate = range.start;
      _draftEndDate = range.end;
    });
  }

  void _selectDateRangeOption(String option) {
    if (option == 'Custom range') {
      setState(() {
        _draftDateRange = 'Custom range';
        _draftPreset = 'Custom range';
      });
      return;
    }
    final range = _datesForPreset(option);
    setState(() {
      _draftDateRange = option;
      _draftPreset = option;
      _draftStartDate = range.start;
      _draftEndDate = range.end;
    });
  }

  String get _appliedPeriodLabel {
    if (_appliedPreset == 'Custom range' ||
        (_appliedStartDate != null &&
            _appliedEndDate != null &&
            _appliedPreset == 'All dates')) {
      if (_appliedStartDate != null || _appliedEndDate != null) {
        final s = _appliedStartDate != null ? _dmy(_appliedStartDate) : '...';
        final e = _appliedEndDate != null ? _dmy(_appliedEndDate) : '...';
        return '$s to $e';
      }
    }
    return _appliedPreset;
  }

  Future<void> _load({int? retailerId, bool selectFirstIfNull = true}) async {
    setState(() {
      _loading = true;
      _error = null;
      _expandedSections.clear();
    });
    try {
      final loader = widget.loader ?? SalesmanService.getRetailerOverview;
      final res = await loader(
        retailerId: retailerId,
        selectFirstIfNull: selectFirstIfNull,
        startDate: _ymd(_appliedStartDate),
        endDate: _ymd(_appliedEndDate),
        dateRange: _dateRangeSlug(_appliedPreset),
        status: '',
        minAmount: null,
        maxAmount: null,
        sessionVisits: widget.visits,
      );
      if (!mounted) return;
      setState(() {
        _data = res;
        _selectedRetailerId =
            selectFirstIfNull ? res.selectedRetailer?.retailerId : retailerId;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load retailer overview.';
      });
    }
  }

  Future<void> _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final initial = (isStart ? _draftStartDate : _draftEndDate) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _draftStartDate = picked;
      } else {
        _draftEndDate = picked;
      }
      _draftPreset = 'Custom range';
      _draftDateRange = 'Custom range';
    });
  }

  void _openSelectedRetailer() {
    final id = _selectedRetailerId;
    setState(() => _cleared = false);
    _load(retailerId: id, selectFirstIfNull: id == null);
  }

  void _clearSelection() {
    setState(() {
      _selectedRetailerId = null;
      _cleared = true;
      _filtersExpanded = false;
      _expandedSections.clear();
      _selectedShow = 'Overview only';
      _appliedPreset = 'All dates';
      _appliedDateRange = 'All dates';
      _appliedStartDate = null;
      _appliedEndDate = null;
      _draftPreset = 'All dates';
      _draftDateRange = 'All dates';
      _draftStartDate = null;
      _draftEndDate = null;
    });
  }

  void _toggleFilters() {
    setState(() {
      if (!_filtersExpanded) {
        _draftPreset = _appliedPreset;
        _draftDateRange = _appliedDateRange;
        _draftStartDate = _appliedStartDate;
        _draftEndDate = _appliedEndDate;
      }
      _filtersExpanded = !_filtersExpanded;
    });
  }

  void _applyFilters() {
    setState(() {
      _appliedPreset = _draftPreset;
      _appliedDateRange = _draftDateRange;
      _appliedStartDate = _draftStartDate;
      _appliedEndDate = _draftEndDate;
      _filtersExpanded = false;
    });
    if (!_cleared && _selectedRetailerId != null) {
      _load(retailerId: _selectedRetailerId, selectFirstIfNull: false);
    }
  }

  void _resetFilters() {
    setState(() {
      _draftPreset = 'All dates';
      _draftDateRange = 'All dates';
      _draftStartDate = null;
      _draftEndDate = null;
      _appliedPreset = 'All dates';
      _appliedDateRange = 'All dates';
      _appliedStartDate = null;
      _appliedEndDate = null;
    });
    if (!_cleared && _selectedRetailerId != null) {
      _load(retailerId: _selectedRetailerId, selectFirstIfNull: false);
    }
  }

  static String _retailerOptionLabel(SalesmanPortfolioItem r) {
    final parts = <String>[
      r.displayName,
      if (r.mobile.trim().isNotEmpty) r.mobile.trim(),
      if (r.city.trim().isNotEmpty) r.city.trim(),
      if (r.effectiveStatus.trim().isNotEmpty) r.statusLabel,
    ];
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final retailers = _data?.mappedRetailers ?? const <SalesmanPortfolioItem>[];
    final selected = _cleared ? null : _data?.selectedRetailer;

    if (_loading && _data == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null && _data == null) {
      return _card(
        child: Column(
          children: [
            const Icon(Icons.cloud_off_rounded, size: 40, color: AppColors.muted),
            const SizedBox(height: 10),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.dangerText),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => _load(retailerId: _selectedRetailerId),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _introCard(retailers.length),
        const SizedBox(height: 12),
        _selectorCard(retailers),
        if (_loading) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(minHeight: 3),
        ],
        if (selected != null) ...[
          const SizedBox(height: 12),
          _retailerHeroCard(_data!, selected),
          const SizedBox(height: 12),
          _metricCard(
            iconBg: const Color(0xFFEFF6FF),
            iconColor: AppColors.blue,
            icon: Icons.shopping_bag_outlined,
            title: 'Total orders',
            value: '${_data!.totalOrders}',
            subtitle:
                '${_data!.totalInvoices} ${_data!.totalInvoices == 1 ? 'invoice' : 'invoices'}',
          ),
          const SizedBox(height: 10),
          _metricCard(
            iconBg: const Color(0xFFF3E8FF),
            iconColor: const Color(0xFF7C3AED),
            icon: Icons.receipt_long_outlined,
            title: 'Total sales',
            value: formatInr(_data!.totalOrderValue),
            subtitle: 'All orders',
          ),
          const SizedBox(height: 10),
          _metricCard(
            iconBg: const Color(0xFFECFDF5),
            iconColor: const Color(0xFF10B981),
            icon: Icons.check_circle_outline_rounded,
            title: 'Total paid',
            value: formatInr(_data!.totalPaid),
            subtitle: 'Collected to date',
          ),
          const SizedBox(height: 10),
          _metricCard(
            iconBg: const Color(0xFFFEF2F2),
            iconColor: const Color(0xFFEF4444),
            icon: Icons.error_outline_rounded,
            title: 'Outstanding',
            value: formatInr(_data!.currentBalance),
            subtitle: '${_data!.resolvedPendingPaymentsCount} pending payment(s)',
          ),
          const SizedBox(height: 12),
          _creditCard(_data!),
          const SizedBox(height: 12),
          _showAndFiltersCard(),
          const SizedBox(height: 12),
          _periodSummaryCard(_data!),
          const SizedBox(height: 12),
          ..._buildRecordsArea(_data!),
          const SizedBox(height: 14),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Totals on this page are calculated from all matching records, not only the rows shown.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: AppColors.muted,
              ),
            ),
          ),
        ] else if (retailers.isEmpty) ...[
          const SizedBox(height: 12),
          _card(
            child: const Column(
              children: [
                Icon(Icons.store_mall_directory_outlined,
                    size: 40, color: AppColors.muted),
                SizedBox(height: 10),
                Text(
                  'No mapped active retailers found.',
                  style: TextStyle(fontSize: 14, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ] else ...[
          const SizedBox(height: 12),
          _card(
            child: const Text(
              'Select a mapped retailer above and tap "Open retailer" to view account, orders, invoices, pending payments and credit position.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, height: 1.4, color: AppColors.muted),
            ),
          ),
        ],
      ],
    );
  }

  Widget _introCard(int count) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'SALESMAN ESSENTIALS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
              color: AppColors.blue,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.storefront_outlined,
                  size: 20, color: AppColors.blue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Retailer Business Overview',
                  style: TextStyle(
                    fontSize: context.fit(18),
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Account, orders, invoices, pending payments and credit position for your mapped retailers. Use the filters to change the records by date, status and amount.',
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFEDF4FF),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$count mapped ${count == 1 ? 'retailer' : 'retailers'}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.blue,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _selectorCard(List<SalesmanPortfolioItem> retailers) {
    final validIds = retailers.map((r) => r.retailerId).toSet();
    final dropdownValue =
        _selectedRetailerId != null && validIds.contains(_selectedRetailerId)
            ? _selectedRetailerId
            : null;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'SELECT MAPPED RETAILER',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int?>(
            key: ValueKey<int?>(dropdownValue),
            initialValue: dropdownValue,
            isExpanded: true,
            decoration: inputDecoration(hint: '-- Select retailer --').copyWith(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            items: [
              const DropdownMenuItem<int?>(
                value: null,
                child: Text(
                  '-- Select retailer --',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: AppColors.muted),
                ),
              ),
              for (final r in retailers)
                DropdownMenuItem<int?>(
                  value: r.retailerId,
                  child: Text(
                    _retailerOptionLabel(r),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, color: AppColors.text),
                  ),
                ),
            ],
            onChanged: retailers.isEmpty
                ? null
                : (v) {
                    setState(() {
                      _selectedRetailerId = v;
                    });
                  },
          ),
          const SizedBox(height: 6),
          const Text(
            'Only mapped and active retailers are listed.',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: retailers.isEmpty ? null : _openSelectedRetailer,
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('Open retailer'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.blue,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _clearSelection,
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: const Text('Clear selection'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.text,
                  side: const BorderSide(color: AppColors.border),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _retailerHeroCard(
    SalesmanRetailerOverviewData data,
    SalesmanPortfolioItem r,
  ) {
    final accountId = r.accountId > 0 ? r.accountId : r.userId;
    final secondaryMeta = r.distributorName.trim().isNotEmpty
        ? r.distributorName.trim()
        : (r.displayLicenseName.isNotEmpty
            ? r.displayLicenseName
            : (r.place.isNotEmpty ? r.place : r.city));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1D4ED8), Color(0xFF2563EB)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'RETAILER',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: Color(0xFFDBEAFE),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            r.displayName,
            style: TextStyle(
              fontSize: context.fit(21),
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              if (r.retailerId > 0)
                _heroMeta(Icons.badge_outlined, 'Retailer ID ${r.retailerId}'),
              if (accountId > 0)
                _heroMeta(Icons.person_outline_rounded, 'Account $accountId'),
              if (r.mobile.trim().isNotEmpty)
                _heroMeta(Icons.call_outlined, r.mobile.trim()),
            ],
          ),
          if (secondaryMeta.isNotEmpty) ...[
            const SizedBox(height: 6),
            _heroMeta(Icons.storefront_outlined, secondaryMeta),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _heroAmountBox(
                  label: 'OUTSTANDING',
                  value: formatInr(data.currentBalance),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _heroAmountBox(
                  label: 'OVERDUE',
                  value: formatInr(data.overdueAmount),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroMeta(IconData icon, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: const Color(0xFFDBEAFE)),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      );

  Widget _heroAmountBox({required String label, required String value}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: Color(0xFFDBEAFE),
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 17.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _metricCard({
    required Color iconBg,
    required Color iconColor,
    required IconData icon,
    required String title,
    required String value,
    required String subtitle,
  }) {
    return _card(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 22, color: iconColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _creditCard(SalesmanRetailerOverviewData data) {
    final pct = data.resolvedCreditUtilisationPct;
    final barFactor = (pct / 100).clamp(0.0, 1.0);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
                    child: _statCell(
                      label: 'CREDIT LIMIT',
                      value: formatInr(data.creditLimit),
                    ),
                  ),
                ),
                const VerticalDivider(width: 1, color: AppColors.border),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 14, 14, 12),
                    child: _statCell(
                      label: 'AVAILABLE CREDIT',
                      value: formatInr(data.availableCredit),
                    ),
                  ),
                ),
              ],
            ),
          ),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 12, 14),
                    child: _statCell(
                      label: 'CREDIT DURATION',
                      value: '${data.resolvedCreditDurationDays} days',
                    ),
                  ),
                ),
                const VerticalDivider(width: 1, color: AppColors.border),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 14, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'UTILISATION',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            height: 7,
                            width: double.infinity,
                            color: const Color(0xFFE5E7EB),
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: barFactor,
                              child: Container(
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Color(0xFF22C55E),
                                      Color(0xFFEAB308),
                                      Color(0xFFEF4444),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${pct.toStringAsFixed(1)}%',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.text,
                          ),
                        ),
                      ],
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

  Widget _statCell({required String label, required String value}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
          ),
        ],
      );

  Widget _showAndFiltersCard() {
    final dropdownRangeValue = _dateRangeOptions.contains(_draftDateRange)
        ? _draftDateRange
        : 'Custom range';

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'SHOW',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            key: ValueKey<String>(_selectedShow),
            initialValue: _selectedShow,
            isExpanded: true,
            decoration: inputDecoration().copyWith(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            items: [
              for (final opt in _showOptions)
                DropdownMenuItem<String>(
                  value: opt,
                  child: Text(
                    opt,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppColors.text,
                    ),
                  ),
                ),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _selectedShow = v);
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Flexible(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.calendar_today_outlined,
                        size: 13.5,
                        color: AppColors.muted,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _appliedPeriodLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: _toggleFilters,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: _filtersExpanded ? AppColors.blue : AppColors.card,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color:
                          _filtersExpanded ? AppColors.blue : AppColors.border,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.filter_alt_outlined,
                        size: 16,
                        color:
                            _filtersExpanded ? Colors.white : AppColors.text,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Filters',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color:
                              _filtersExpanded ? Colors.white : AppColors.text,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        _filtersExpanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color:
                            _filtersExpanded ? Colors.white : AppColors.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_filtersExpanded) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1, color: AppColors.border),
            ),
            const Text(
              'Filters change the record lists and period totals below. Account totals above always show all time.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in _presetPills)
                  _presetPill(
                    label: preset,
                    selected: _draftPreset == preset,
                    onTap: () => _selectPresetPill(preset),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'DATE RANGE',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              key: ValueKey<String>(dropdownRangeValue),
              initialValue: dropdownRangeValue,
              isExpanded: true,
              decoration: inputDecoration().copyWith(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              items: [
                for (final opt in _dateRangeOptions)
                  DropdownMenuItem<String>(
                    value: opt,
                    child: Text(
                      opt,
                      style: const TextStyle(fontSize: 14, color: AppColors.text),
                    ),
                  ),
              ],
              onChanged: (v) {
                if (v != null) _selectDateRangeOption(v);
              },
            ),
            const SizedBox(height: 12),
            const Text(
              'FROM',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 6),
            _dateFieldTile(
              value: _dmy(_draftStartDate),
              isPlaceholder: _draftStartDate == null,
              onTap: () => _pickDate(isStart: true),
            ),
            const SizedBox(height: 12),
            const Text(
              'TO',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 6),
            _dateFieldTile(
              value: _dmy(_draftEndDate),
              isPlaceholder: _draftEndDate == null,
              onTap: () => _pickDate(isStart: false),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => setState(() => _filtersExpanded = false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.text,
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text('Close'),
                ),
                OutlinedButton(
                  onPressed: _resetFilters,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.text,
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text('Reset'),
                ),
                FilledButton.icon(
                  onPressed: _applyFilters,
                  icon: const Icon(Icons.filter_alt_outlined, size: 17),
                  label: const Text('Apply filters'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.blue,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _presetPill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? AppColors.blue : AppColors.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? AppColors.blue : AppColors.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : AppColors.text,
            ),
          ),
        ),
      );

  Widget _dateFieldTile({
    required String value,
    required bool isPlaceholder,
    required VoidCallback onTap,
  }) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: AppColors.inputBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
                    color: isPlaceholder ? AppColors.muted : AppColors.text,
                  ),
                ),
              ),
              const Icon(
                Icons.calendar_today_outlined,
                size: 16,
                color: AppColors.text,
              ),
            ],
          ),
        ),
      );

  Widget _periodSummaryCard(SalesmanRetailerOverviewData data) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _statCell(
                  label: 'ORDERS IN PERIOD',
                  value: '${data.resolvedPeriodOrdersCount}',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _statCell(
                  label: 'SALES',
                  value: formatInr(data.resolvedPeriodSalesAmount),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _statCell(
                  label: 'PAID',
                  value: formatInr(data.resolvedPeriodPaidAmount),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _statCell(
                  label: 'OUTSTANDING',
                  value: formatInr(data.resolvedPeriodOutstandingAmount),
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: AppColors.border),
          ),
          Text(
            'Period: $_appliedPeriodLabel',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildRecordsArea(SalesmanRetailerOverviewData data) {
    switch (_selectedShow) {
      case 'Orders':
        return [_ordersCard(data.orders)];
      case 'Invoices':
        return [_invoicesCard(data.invoices)];
      case 'Pending / overdue payments':
        return [_pendingPaymentsCard(data.pendingPayments)];
      case 'Payment history':
        return [_paymentHistoryCard(data.paymentHistory)];
      case 'My collections':
        return [_myCollectionsCard(data.myCollections)];
      case 'Visit history':
        return [_visitHistoryCard(data.visitHistory)];
      case 'All records':
        return [
          _ordersCard(data.orders),
          const SizedBox(height: 12),
          _invoicesCard(data.invoices),
          const SizedBox(height: 12),
          _pendingPaymentsCard(data.pendingPayments),
          const SizedBox(height: 12),
          _paymentHistoryCard(data.paymentHistory),
          const SizedBox(height: 12),
          _myCollectionsCard(data.myCollections),
          const SizedBox(height: 12),
          _visitHistoryCard(data.visitHistory),
        ];
      case 'Overview only':
      default:
        return [_overviewOnlyEmptyCard()];
    }
  }

  Widget _overviewOnlyEmptyCard() => _card(
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          child: Column(
            children: [
              Icon(
                Icons.view_agenda_outlined,
                size: 32,
                color: AppColors.muted,
              ),
              SizedBox(height: 10),
              Text(
                'Overview only',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Choose Orders, Invoices, Pending payments, Payment history, My collections, Visit history or All records to see transaction rows.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      );

  static const int _initialSectionRowLimit = 25;

  List<Widget> _buildExpandableRows<T>(
    String sectionKey,
    List<T> items,
    Widget Function(T item) buildTile,
  ) {
    if (items.isEmpty) return const [];
    final isExpanded = _expandedSections.contains(sectionKey);
    final visible =
        isExpanded ? items : items.take(_initialSectionRowLimit).toList();
    return [
      for (final item in visible) buildTile(item),
      if (items.length > _initialSectionRowLimit)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () {
              setState(() {
                if (isExpanded) {
                  _expandedSections.remove(sectionKey);
                } else {
                  _expandedSections.add(sectionKey);
                }
              });
            },
            icon: Icon(
              isExpanded
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
              size: 18,
            ),
            label: Text(
              isExpanded
                  ? 'Show first $_initialSectionRowLimit'
                  : 'Show all ${items.length} records',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
    ];
  }

  static Color _statusColor(String status) {
    final s = status.trim().toLowerCase();
    if (s.contains('paid') && !s.contains('partial') || s == 'collected') {
      return AppColors.successText;
    }
    if (s.contains('overdue') || s.contains('fail') || s.contains('cancel')) {
      return AppColors.dangerText;
    }
    if (s.contains('pending') ||
        s.contains('request') ||
        s.contains('partial')) {
      return kAmber;
    }
    return AppColors.blue;
  }

  Widget _ordersCard(List<SalesmanApprovedOrder> orders) => _listSectionCard(
        icon: Icons.receipt_long_outlined,
        title: 'Orders (${orders.length})',
        emptyText: 'No orders found for this retailer in the selected period.',
        children: _buildExpandableRows(
          'orders',
          orders,
          (o) => _recordTile(
            title: o.orderNumber.isNotEmpty
                ? o.orderNumber
                : 'Order #${o.orderId}',
            subtitle: (o.formattedDate ?? o.createdAt ?? '').trim(),
            amount: formatInr(o.total),
            status: o.orderStatus.isNotEmpty
                ? o.orderStatus
                : (o.paymentStatus.isNotEmpty ? o.paymentStatus : 'Pending'),
            statusColor: o.isPaid ? AppColors.successText : AppColors.blue,
          ),
        ),
      );

  Widget _invoicesCard(List<InvoiceListItem> invoices) => _listSectionCard(
        icon: Icons.description_outlined,
        title: 'Invoices (${invoices.length})',
        emptyText: 'No invoices found for this retailer in the selected period.',
        children: _buildExpandableRows(
          'invoices',
          invoices,
          (inv) => _recordTile(
            title: inv.invoiceNumber.isNotEmpty
                ? inv.invoiceNumber
                : 'Invoice #${inv.id}',
            subtitle: (inv.createdAt ?? '').trim(),
            amount: formatInr(inv.subtotal),
            status: inv.paymentStatus.isNotEmpty
                ? inv.paymentStatus
                : 'Pending',
            statusColor: _statusColor(
              inv.paymentStatus.isNotEmpty ? inv.paymentStatus : 'Pending',
            ),
          ),
        ),
      );

  Widget _pendingPaymentsCard(List<SalesmanCollectionItem> items) =>
      _listSectionCard(
        icon: Icons.credit_card_outlined,
        title: 'Pending / overdue payments (${items.length})',
        emptyText:
            'No pending or overdue payments for this retailer in the selected period.',
        children: _buildExpandableRows(
          'pending',
          items,
          (p) => _recordTile(
            title: p.displayTitle,
            subtitle: p.dueDate != null && p.dueDate!.isNotEmpty
                ? 'Due: ${p.dueDate}'
                : p.displayDate,
            amount: formatInr(p.dueAmount),
            status: p.resolvedStatusLabel,
            statusColor: p.isOverdue ? AppColors.dangerText : kAmber,
          ),
        ),
      );

  Widget _paymentHistoryCard(List<SalesmanCollectionPaymentRecord> items) =>
      _listSectionCard(
        icon: Icons.payments_outlined,
        title: 'Payment history (${items.length})',
        emptyText:
            'No payment history found for this retailer in the selected period.',
        children: _buildExpandableRows(
          'payments',
          items,
          (p) {
            final st = p.status.isNotEmpty ? p.status : 'Paid';
            return _recordTile(
              title: p.invoiceNumber.isNotEmpty
                  ? p.invoiceNumber
                  : (p.orderNumber.isNotEmpty
                      ? p.orderNumber
                      : (p.referenceNumber.isNotEmpty
                          ? p.referenceNumber
                          : 'Payment #${p.id}')),
              subtitle: [
                if (p.paymentDate.isNotEmpty) p.paymentDate,
                if (p.paymentMode.isNotEmpty) p.paymentMode,
              ].join(' · '),
              amount: formatInr(p.amount),
              status: st,
              statusColor: _statusColor(st),
            );
          },
        ),
      );

  Widget _myCollectionsCard(List<SalesmanCollectionItem> items) =>
      _listSectionCard(
        icon: Icons.account_balance_wallet_outlined,
        title: 'My collections (${items.length})',
        emptyText:
            'No collections recorded for this retailer in the selected period.',
        children: _buildExpandableRows(
          'collections',
          items,
          (c) => _recordTile(
            title: c.displayTitle,
            subtitle: [
              if ((c.paymentDate ?? c.displayDate).trim().isNotEmpty)
                (c.paymentDate ?? c.displayDate).trim(),
              if ((c.paymentMethod ?? '').trim().isNotEmpty)
                c.paymentMethod!.trim(),
            ].join(' · '),
            amount: formatInr(
              c.paidAmount > 0 ? c.paidAmount : c.totalAmount,
            ),
            status: c.resolvedStatusLabel,
            statusColor: c.isPaid ? AppColors.successText : AppColors.blue,
          ),
        ),
      );

  Widget _visitHistoryCard(List<SalesmanRetailerVisitRecord> items) =>
      _listSectionCard(
        icon: Icons.directions_walk_rounded,
        title: 'Visit history (${items.length})',
        emptyText:
            'No visit history found for this retailer in the selected period.',
        children: _buildExpandableRows(
          'visits',
          items,
          (v) => _recordTile(
            title: v.purposeLabel,
            subtitle: [
              if (v.visitedAt.isNotEmpty) v.visitedAt,
              if (v.remarks.isNotEmpty) v.remarks,
            ].join(' · '),
            amount: v.collectionAmount > 0
                ? formatInr(v.collectionAmount)
                : '-',
            status: v.shopType.isNotEmpty ? v.shopType : 'Logged',
            statusColor: AppColors.blue,
          ),
        ),
      );

  Widget _listSectionCard({
    required IconData icon,
    required String title,
    required String emptyText,
    required List<Widget> children,
  }) =>
      _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: AppColors.blue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (children.isEmpty)
              Text(
                emptyText,
                style: const TextStyle(fontSize: 13, color: AppColors.muted),
              )
            else
              ...children,
          ],
        ),
      );

  Widget _recordTile({
    required String title,
    required String subtitle,
    required String amount,
    required String status,
    required Color statusColor,
  }) =>
      Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  amount,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 4),
                StatusPill(label: status, color: statusColor),
              ],
            ),
          ],
        ),
      );

  Widget _card({required Widget child}) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: child,
      );
}
