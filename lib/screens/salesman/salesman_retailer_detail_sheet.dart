import 'package:material_ui/material_ui.dart';

import '../../widgets/app_widgets.dart';
import 'salesman_models.dart';

typedef SalesmanRetailerDetailLoader = Future<SalesmanPortfolioItem?> Function({
  required int retailerId,
  int formId,
});

/// Opens the full Retailer Info detail modal sheet.
/// If [detailLoader] is provided, refreshes details from `v1/salesman/retailer-info`
/// while immediately showing [item].
Future<void> showSalesmanRetailerDetailSheet(
  BuildContext context, {
  required SalesmanPortfolioItem item,
  VoidCallback? onCall,
  VoidCallback? onDirections,
  required VoidCallback onPlaceOrder,
  SalesmanRetailerDetailLoader? detailLoader,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => SalesmanRetailerDetailSheet(
      item: item,
      onCall: onCall,
      onDirections: onDirections,
      onPlaceOrder: onPlaceOrder,
      detailLoader: detailLoader,
    ),
  );
}

class SalesmanRetailerDetailSheet extends StatefulWidget {
  final SalesmanPortfolioItem item;
  final VoidCallback? onCall;
  final VoidCallback? onDirections;
  final VoidCallback onPlaceOrder;
  final SalesmanRetailerDetailLoader? detailLoader;

  const SalesmanRetailerDetailSheet({
    super.key,
    required this.item,
    required this.onCall,
    required this.onDirections,
    required this.onPlaceOrder,
    this.detailLoader,
  });

  @override
  State<SalesmanRetailerDetailSheet> createState() =>
      _SalesmanRetailerDetailSheetState();
}

class _SalesmanRetailerDetailSheetState
    extends State<SalesmanRetailerDetailSheet> {
  late SalesmanPortfolioItem _item = widget.item;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    if (widget.detailLoader != null &&
        (widget.item.retailerId > 0 || widget.item.formId > 0)) {
      _refreshDetail();
    }
  }

  Future<void> _refreshDetail() async {
    setState(() => _refreshing = true);
    try {
      final fresh = await widget.detailLoader!(
        retailerId: _item.retailerId,
        formId: _item.formId,
      );
      if (!mounted || fresh == null) return;
      setState(() => _item = fresh);
    } catch (_) {
      // Keep initial item visible when offline or endpoint omits single-item detail.
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  static String _val(String s) => s.trim().isNotEmpty ? s.trim() : 'N/A';

  static Color _statusFg(String raw) {
    final s = raw.trim().toLowerCase();
    return switch (s) {
      'active' || 'approved' => AppColors.successText,
      'rejected' || 'inactive' || 'blocked' => AppColors.dangerText,
      'reviewed' || 'under_review' || 'pending' => const Color(0xFFD97706),
      _ => AppColors.blue,
    };
  }

  static Color _statusBg(String raw) {
    final s = raw.trim().toLowerCase();
    return switch (s) {
      'active' || 'approved' => const Color(0xFFE6F7EE),
      'rejected' || 'inactive' || 'blocked' => const Color(0xFFFEECEC),
      'reviewed' || 'under_review' || 'pending' => const Color(0xFFFEF3E2),
      _ => const Color(0xFFEDF4FF),
    };
  }

  static String _upperStatus(String raw, {String fallback = 'PENDING'}) {
    final s = raw.trim();
    if (s.isEmpty) return fallback;
    return s.replaceAll('_', ' ').toUpperCase();
  }

  bool get _hasAccountMetrics =>
      _item.totalOrders > 0 ||
      _item.lifetimeOrderValue > 0 ||
      _item.dueAmount > 0 ||
      _item.creditLimit > 0 ||
      _item.gst.isNotEmpty ||
      _item.pan.isNotEmpty ||
      _item.retailerCode.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final avgScore = item.resolvedAverageScore;
    final statusText = item.statusLabel.toUpperCase();
    final gps = item.gpsDisplay;
    final monthlyCasesText = item.avgMonthlyPurchaseCases > 0
        ? '${item.avgMonthlyPurchaseCases} Cases'
        : (item.monthlyPurchase > 0
            ? formatInr(item.monthlyPurchase, decimals: false)
            : '0 Cases');
    final tlStatusText = _upperStatus(
      item.tlReviewStatus,
      fallback: 'PENDING',
    );
    final distStatusRaw = item.distributorStatus.isNotEmpty
        ? item.distributorStatus
        : item.effectiveStatus;
    final distStatusText = _upperStatus(
      distStatusRaw,
      fallback: item.hasLoggedIn ? 'ACTIVE' : 'PENDING',
    );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.84,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      builder: (_, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                const Icon(
                  Icons.storefront_outlined,
                  size: 20,
                  color: AppColors.blue,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.displayName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ),
                if (_refreshing)
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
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
              controller: controller,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      _badgePill(
                        label: statusText,
                        fg: _statusFg(item.effectiveStatus),
                        bg: _statusBg(item.effectiveStatus),
                      ),
                      const Spacer(),
                      if (avgScore > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEDF4FF),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                size: 16,
                                color: AppColors.blue,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${avgScore.toStringAsFixed(1)} / 5.0',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.blue,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _sectionHeading(Icons.description_outlined, 'Basic Details'),
                const SizedBox(height: 8),
                _fieldBox('LICENSE NAME', _val(item.displayLicenseName)),
                _fieldBox('LICENSE NUMBER', _val(item.licenseNumber)),
                _fieldBox('CONTACT', _val(item.mobile)),
                _fieldBox('ALT CONTACT', _val(item.alternateContact)),
                _fieldBox('OPERATOR NAME', _val(item.operatorName)),
                _fieldBox('OPERATOR NO.', _val(item.operatorNumber)),
                _fieldBox('AREA / TERRITORY', _val(item.displayAreaTerritory)),
                _fieldBox('OUTLET TYPE', _val(item.outletType)),
                _fieldBox('EXACT LOCATION', _val(item.displayAddress)),
                _fieldBox(
                  'GPS',
                  _val(gps),
                  valueColor: gps.isNotEmpty ? AppColors.blue : null,
                ),
                const SizedBox(height: 12),
                _sectionHeading(Icons.bar_chart_rounded, 'Business Info'),
                const SizedBox(height: 8),
                _fieldBox(
                  'AVG MTHLY PURCHASE',
                  monthlyCasesText,
                  valueColor: AppColors.blue,
                ),
                _fieldBox(
                  'AVG MTHLY OFFTAKE',
                  '${item.avgMonthlyOfftakeCases} Cases',
                ),
                _fieldBox(
                  'OUT OF STOCK FREQ.',
                  _val(item.outOfStockFrequency),
                ),
                _fieldBox('OUR BRAND AVAIL.', _val(item.ourBrandAvailability)),
                _fieldBox(
                  'MOST SELLING BRANDS',
                  item.mostSellingBrands.isNotEmpty
                      ? item.mostSellingBrands.join(', ')
                      : 'N/A',
                ),
                _fieldBox(
                  'CATEGORY PREFERENCE',
                  item.categoryPreference.isNotEmpty
                      ? item.categoryPreference.join(', ')
                      : _val(item.category),
                ),
                const SizedBox(height: 12),
                _sectionHeading(
                  Icons.analytics_outlined,
                  'Scoring Model (1-5)',
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.inputBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          _scoreTile('STOCK', item.stockHolding),
                          const SizedBox(width: 8),
                          _scoreTile('PURCHASE', item.purchasingCapacity),
                          const SizedBox(width: 8),
                          _scoreTile('PAYMENT', item.paymentBehavior),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _scoreTile('VISIBILITY', item.brandVisibility),
                          const SizedBox(width: 8),
                          _scoreTile('SUPPORT', item.brandSupport),
                          const SizedBox(width: 8),
                          const Expanded(child: SizedBox()),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _sectionHeading(Icons.history_rounded, 'Review Flow'),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'TEAM LEADER REVIEW',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.3,
                                    color: AppColors.muted,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  item.tlComments.isNotEmpty
                                      ? item.tlComments
                                      : 'No comments provided',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontStyle: item.tlComments.isEmpty
                                        ? FontStyle.italic
                                        : FontStyle.normal,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          _badgePill(
                            label: tlStatusText,
                            fg: _statusFg(item.tlReviewStatus),
                            bg: _statusBg(item.tlReviewStatus),
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Divider(height: 1, color: AppColors.border),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'DISTRIBUTOR REVIEW',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.3,
                                    color: AppColors.muted,
                                  ),
                                ),
                                if (item.distributorComments.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    item.distributorComments,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          _badgePill(
                            label: distStatusText,
                            fg: _statusFg(distStatusRaw),
                            bg: _statusBg(distStatusRaw),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (_hasAccountMetrics) ...[
                  const SizedBox(height: 16),
                  _sectionCard('Account & Orders', [
                    if (item.retailerCode.isNotEmpty)
                      _kv('Retailer Code', item.retailerCode),
                    if (item.email.isNotEmpty) _kv('Email', item.email),
                    if (item.gst.isNotEmpty) _kv('GST', item.gst),
                    if (item.pan.isNotEmpty) _kv('PAN', item.pan),
                    _kv('Total Orders', '${item.totalOrders}'),
                    _kv('Lifetime Sales', formatInr(item.lifetimeOrderValue)),
                    _kv('Due Balance', formatInr(item.dueAmount)),
                    if (item.overdueAmount > 0)
                      _kv('Overdue Amount', formatInr(item.overdueAmount)),
                    if (item.creditLimit > 0)
                      _kv('Credit Limit', formatInr(item.creditLimit)),
                    if (item.creditDuration > 0)
                      _kv('Credit Duration', '${item.creditDuration.toInt()} days'),
                    if (item.discount > 0)
                      _kv('Discount', '${item.discount.toStringAsFixed(1)}%'),
                    if (item.lastOrderDate.isNotEmpty)
                      _kv(
                        'Last Order',
                        '${formatDate(item.lastOrderDate)}'
                            '${item.lastOrderAmount > 0 ? ' · ${formatInr(item.lastOrderAmount)}' : ''}'
                            '${item.lastOrderStatus.isNotEmpty ? ' (${item.lastOrderStatus})' : ''}',
                      ),
                    if (item.lastVisitDate.isNotEmpty)
                      _kv('Last Visit', formatDate(item.lastVisitDate)),
                  ]),
                ],
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(16, 10, 16, 14 + bottom),
            decoration: const BoxDecoration(
              color: AppColors.card,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                if (widget.onCall != null) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: widget.onCall,
                      icon: const Icon(Icons.call, size: 18),
                      label: const Text('Call'),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (widget.onDirections != null) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: widget.onDirections,
                      icon: const Icon(Icons.directions, size: 18),
                      label: const Text('Navigate'),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: FilledButton.icon(
                    onPressed: widget.onPlaceOrder,
                    icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
                    label: const Text('Place Order'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeading(IconData icon, String title) => Row(
        children: [
          Icon(icon, size: 17, color: AppColors.blue),
          const SizedBox(width: 7),
          Text(
            title,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
        ],
      );

  Widget _badgePill({
    required String label,
    required Color fg,
    required Color bg,
  }) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: fg,
          ),
        ),
      );

  Widget _fieldBox(String label, String value, {Color? valueColor}) =>
      Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.35,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.35,
                color: valueColor ?? AppColors.text,
              ),
            ),
          ],
        ),
      );

  Widget _scoreTile(String label, int score) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                    color: AppColors.muted,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$score',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                ),
              ),
            ],
          ),
        ),
      );

  Widget _sectionCard(String title, List<Widget> rows) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.inputBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 8),
            ...rows,
          ],
        ),
      );

  Widget _kv(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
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
