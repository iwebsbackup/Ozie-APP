import 'dart:async';

import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../distributor/core/distributor_cart_models.dart' show formatRupees;
import '../distributor/distributor_widgets.dart'
    show StatusPill, kAmber, openUrlExternal;
import '../distributor/manage/manage_widgets.dart';
import '../distributor/manage/retailer_form_models.dart';
import '../salesman/salesman_service.dart';
import 'salesman_leader_service.dart';

typedef LeaderFormsLoader = Future<RetailerFormPage> Function({
  int page,
  int limit,
  String search,
  String status,
});

/// Review Forms screen for Salesman Leader (`GET v1/team-leader/review-forms`).
class LeaderReviewFormsScreen extends StatefulWidget {
  final RetailerFormPage? initialPage;
  final LeaderFormsLoader? loader;

  const LeaderReviewFormsScreen({
    super.key,
    this.initialPage,
    this.loader,
  });

  @override
  State<LeaderReviewFormsScreen> createState() =>
      _LeaderReviewFormsScreenState();
}

class _LeaderReviewFormsScreenState extends State<LeaderReviewFormsScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  bool _searching = false;

  RetailerFormPage? _page;
  bool _loading = true;
  String? _error;
  String _status = 'all';

  @override
  void initState() {
    super.initState();
    if (widget.initialPage != null) {
      _page = widget.initialPage;
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = _page == null;
        _error = null;
      });
    }
    try {
      final res = await (widget.loader ?? SalesmanLeaderService.getReviewForms)(
        page: 1,
        limit: 50,
        search: _searchCtrl.text.trim(),
        status: _status == 'all' ? '' : _status,
      );
      if (!mounted) return;
      setState(() {
        _page = res;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (SalesmanService.isFallbackServerError(e)) {
        setState(() {
          _page = const RetailerFormPage();
          _loading = false;
          _error = null;
        });
        return;
      }
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load retailer forms.';
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _load());
  }

  void _toggleSearch() {
    final had = _searchCtrl.text.isNotEmpty;
    setState(() => _searching = !_searching);
    if (!_searching && had) {
      _debounce?.cancel();
      _searchCtrl.clear();
      _load();
    }
  }

  static String _effectiveStatus(RetailerForm f) =>
      (f.tlStatus.isNotEmpty ? f.tlStatus : f.finalStatus).toLowerCase().trim();

  static bool _isReviewed(RetailerForm f) {
    final s = _effectiveStatus(f);
    return s == 'reviewed' || s == 'approved' || s == 'rejected';
  }

  static bool _isPending(RetailerForm f) => !_isReviewed(f);

  static Color _statusColor(String s) {
    switch (s.toLowerCase().trim()) {
      case 'reviewed':
      case 'approved':
        return AppColors.successText;
      case 'rejected':
        return AppColors.dangerText;
      case 'draft':
        return AppColors.muted;
      case 'under_review':
        return AppColors.blue;
      case 'pending':
      default:
        return kAmber;
    }
  }

  static String _statusLabel(String s) {
    final t = s.replaceAll('_', ' ').trim();
    if (t.isEmpty) return 'Pending';
    return t[0].toUpperCase() + t.substring(1);
  }

  Future<void> _openFormDetail(RetailerForm form) async {
    final updated = await showManageSheet<bool>(
      context,
      title: form.title,
      child: _ReviewFormSheet(form: form),
    );
    if (updated == true && mounted) {
      _load(silent: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final forms = _page?.forms ?? const <RetailerForm>[];
    final filtered = switch (_status) {
      'reviewed' => forms.where(_isReviewed).toList(),
      'pending' => forms.where(_isPending).toList(),
      _ => forms,
    };

    final totalCount =
        (_page?.total ?? 0) > 0 ? _page!.total : forms.length;
    final reviewedCount =
        _page?.reviewedCount ?? forms.where(_isReviewed).length;
    final pendingCount =
        _page?.pendingCount ?? forms.where(_isPending).length;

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
                  hintText: 'Shop, owner, mobile, city',
                  hintStyle: TextStyle(fontSize: 15, color: AppColors.muted),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              )
            : const Text(
                'Review Forms',
                style: TextStyle(
                  fontSize: 21,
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
        ],
      ),
      body: _loading && _page == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _page == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_rounded,
                            size: 40, color: AppColors.muted),
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.dangerText),
                        ),
                        const SizedBox(height: 14),
                        FilledButton(
                            onPressed: _load, child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _load(silent: true),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      context.pagePad,
                      14,
                      context.pagePad,
                      24 + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      Row(
                        children: [
                          _SummaryBox(
                            label: 'All',
                            value: '$totalCount',
                            color: AppColors.blue,
                          ),
                          const SizedBox(width: 8),
                          _SummaryBox(
                            label: 'Reviewed',
                            value: '$reviewedCount',
                            color: AppColors.successText,
                          ),
                          const SizedBox(width: 8),
                          _SummaryBox(
                            label: 'Pending',
                            value: '$pendingCount',
                            color: kAmber,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final opt in const [
                              ('all', 'All', AppColors.blue),
                              ('reviewed', 'Reviewed', AppColors.successText),
                              ('pending', 'Pending', kAmber),
                            ]) ...[
                              _StatusChip(
                                label: opt.$2,
                                color: opt.$3,
                                selected: _status == opt.$1,
                                onTap: () {
                                  if (_status == opt.$1) return;
                                  setState(() => _status = opt.$1);
                                  _load();
                                },
                              ),
                              const SizedBox(width: 8),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (filtered.isEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 36),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: const Column(
                            children: [
                              Icon(Icons.assignment_turned_in_outlined,
                                  size: 40, color: AppColors.muted),
                              SizedBox(height: 10),
                              Text(
                                'No forms found for this filter.',
                                style: TextStyle(
                                    fontSize: 14.5, color: AppColors.muted),
                              ),
                            ],
                          ),
                        )
                      else
                        for (final f in filtered) ...[
                          _FormCard(
                            form: f,
                            statusColor: _statusColor(_effectiveStatus(f)),
                            statusLabel: _statusLabel(_effectiveStatus(f)),
                            onTap: () => _openFormDetail(f),
                          ),
                          const SizedBox(height: 12),
                        ],
                    ],
                  ),
                ),
    );
  }
}

class _SummaryBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _SummaryBox({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _StatusChip({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? color : color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? color : color.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: selected ? Colors.white : color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FormCard extends StatelessWidget {
  final RetailerForm form;
  final Color statusColor;
  final String statusLabel;
  final VoidCallback onTap;

  const _FormCard({
    required this.form,
    required this.statusColor,
    required this.statusLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ManageCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  form.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(label: statusLabel, color: statusColor),
            ],
          ),
          if (form.salesmanName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                'Submitted by ${form.salesmanName}',
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
            ),
          const SizedBox(height: 6),
          Text(
            [form.contact, form.place].where((e) => e.isNotEmpty).join(' · '),
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (form.outletType.isNotEmpty) _Badge(form.outletType),
              if (form.averageScore.isNotEmpty)
                _Badge('Score ${form.averageScore}'),
              if (form.tlCategory.isNotEmpty)
                _Badge('Cat ${form.tlCategory}'),
              if (form.tlCreditLimit > 0)
                _Badge('Credit ${formatRupees(form.tlCreditLimit)}'),
              if (form.createdAt.isNotEmpty)
                _Badge(formatDate(form.createdAt)),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: onTap,
              icon: const Icon(Icons.visibility_outlined, size: 16),
              label: const Text('View Details'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.blue,
                side: const BorderSide(color: AppColors.border),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;
  const _Badge(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: AppColors.muted,
        ),
      ),
    );
  }
}

class _ReviewFormSheet extends StatefulWidget {
  final RetailerForm form;
  const _ReviewFormSheet({required this.form});

  @override
  State<_ReviewFormSheet> createState() => _ReviewFormSheetState();
}

class _ReviewFormSheetState extends State<_ReviewFormSheet> {
  static const _handledKeys = {
    'id',
    'shop_name',
    'license_vendor_name',
    'license_retailer_name',
    'vendor_name',
    'license_number',
    'contact_number',
    'mobile',
    'alternate_contact_number',
    'email',
    'full_address',
    'exact_location',
    'city',
    'state',
    'pincode',
    'outlet_type',
    'gps_coordinates',
    'most_selling_brands',
    'category_preference',
    'avg_monthly_purchase_cases',
    'our_brand_availability',
    'out_of_stock_frequency',
    'stock_holding_capacity',
    'purchasing_capacity',
    'payment_behavior',
    'our_brand_visibility',
    'support_towards_brand',
    'total_score',
    'average_score',
    'tl_review_status',
    'review_status',
    'tl_category',
    'tl_suggested_credit_limit',
    'tl_suggested_credit_duration',
    'tl_comments',
    'tl_reviewed_at',
    'distributor_status',
    'distributor_final_category',
    'distributor_credit_limit',
    'distributor_credit_duration',
    'distributor_comments',
    'distributor_approved_at',
    'final_status',
    'status',
    'created_at',
    'submitted_at',
    'date_created',
    'salesman_name',
    'license_photo',
    'license_photo_url',
    'shop_photos',
    'shop_photo_urls',
  };

  late String _category =
      widget.form.tlCategory.isNotEmpty ? widget.form.tlCategory : 'B';
  late final TextEditingController _creditCtrl = TextEditingController(
    text: widget.form.tlCreditLimit > 0
        ? widget.form.tlCreditLimit.toStringAsFixed(0)
        : '',
  );
  late final TextEditingController _daysCtrl = TextEditingController(
    text: widget.form.tlCreditDays > 0 ? '${widget.form.tlCreditDays}' : '',
  );
  late final TextEditingController _commentsCtrl =
      TextEditingController(text: widget.form.tlComments);
  bool _submitting = false;

  @override
  void dispose() {
    _creditCtrl.dispose();
    _daysCtrl.dispose();
    _commentsCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(String decision) async {
    setState(() => _submitting = true);
    try {
      final msg = await SalesmanLeaderService.submitFormReview(
        formId: widget.form.id,
        status: decision,
        category: _category,
        creditLimit: double.tryParse(_creditCtrl.text.trim()),
        creditDays: int.tryParse(_daysCtrl.text.trim()),
        comments: _commentsCtrl.text.trim(),
      );
      if (!mounted) return;
      showStatus(context, msg);
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showStatus(context, 'Could not submit review.', error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _sectionHeading(String text) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
            color: AppColors.muted,
          ),
        ),
      );

  String _n(int v) => v > 0 ? '$v' : '';
  String _money(double v) => v > 0 ? formatRupees(v) : '';
  String _days(int v) => v > 0 ? '$v days' : '';

  String _keyLabel(String raw) => raw
      .split('_')
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');

  @override
  Widget build(BuildContext context) {
    final f = widget.form;
    final extraEntries = f.raw.entries.where((e) {
      if (_handledKeys.contains(e.key)) return false;
      final v = e.value;
      if (v == null || v is Map || v is List) return false;
      return '$v'.trim().isNotEmpty;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeading('SHOP & CONTACT DETAILS'),
        if (f.id > 0) InfoRow('Form ID', '#${f.id}'),
        InfoRow('Shop name', f.shopName),
        InfoRow('Owner / vendor', f.vendorName),
        InfoRow('License number', f.licenseNumber),
        InfoRow('Mobile', f.contact),
        InfoRow('Alternate mobile', f.altContact),
        InfoRow('Email', f.email),
        InfoRow('Outlet type', f.outletType),
        InfoRow('Address', f.address),
        InfoRow('City', f.city),
        InfoRow('State', f.state),
        InfoRow('Pincode', f.pincode),
        InfoRow('GPS coordinates', f.gps),
        InfoRow('Submitted by', f.salesmanName),
        InfoRow('Submitted at', f.createdAt),
        if (f.brands.isNotEmpty ||
            f.categories.isNotEmpty ||
            f.avgMonthlyCases > 0 ||
            f.ourBrandAvailability.isNotEmpty ||
            f.outOfStock.isNotEmpty) ...[
          _sectionHeading('BUSINESS & BRAND SURVEY'),
          InfoRow('Most selling brands', f.brands.join(', ')),
          InfoRow('Category preference', f.categories.join(', ')),
          InfoRow('Monthly purchase (cases)', _n(f.avgMonthlyCases)),
          InfoRow('Our brand availability', f.ourBrandAvailability),
          InfoRow('Out of stock frequency', f.outOfStock),
        ],
        if (f.stockHolding > 0 ||
            f.purchasing > 0 ||
            f.paymentBehavior > 0 ||
            f.visibility > 0 ||
            f.support > 0 ||
            f.totalScore > 0 ||
            f.averageScore.isNotEmpty) ...[
          _sectionHeading('EVALUATION SCORES'),
          InfoRow('Stock holding', _n(f.stockHolding)),
          InfoRow('Purchasing capacity', _n(f.purchasing)),
          InfoRow('Payment behavior', _n(f.paymentBehavior)),
          InfoRow('Brand visibility', _n(f.visibility)),
          InfoRow('Brand support', _n(f.support)),
          InfoRow('Total score', _n(f.totalScore)),
          InfoRow('Average score', f.averageScore, bold: true),
        ],
        if (f.tlStatus.isNotEmpty ||
            f.tlCategory.isNotEmpty ||
            f.tlCreditLimit > 0 ||
            f.tlCreditDays > 0 ||
            f.tlComments.isNotEmpty ||
            f.tlReviewedAt.isNotEmpty) ...[
          _sectionHeading('TEAM LEADER STATUS'),
          InfoRow(
            'TL review status',
            _LeaderReviewFormsScreenState._statusLabel(f.tlStatus),
            color: _LeaderReviewFormsScreenState._statusColor(f.tlStatus),
            bold: true,
          ),
          InfoRow('TL category', f.tlCategory),
          InfoRow('TL credit limit', _money(f.tlCreditLimit)),
          InfoRow('TL credit days', _days(f.tlCreditDays)),
          InfoRow('TL comments', f.tlComments),
          InfoRow('TL reviewed at', f.tlReviewedAt),
        ],
        if (f.distStatus.isNotEmpty ||
            f.distCategory.isNotEmpty ||
            f.distCreditLimit > 0 ||
            f.distCreditDays > 0 ||
            f.distComments.isNotEmpty ||
            f.distApprovedAt.isNotEmpty ||
            f.finalStatus.isNotEmpty) ...[
          _sectionHeading('DISTRIBUTOR & FINAL STATUS'),
          InfoRow('Distributor status', f.distStatus),
          InfoRow('Distributor category', f.distCategory),
          InfoRow('Distributor credit limit', _money(f.distCreditLimit)),
          InfoRow('Distributor credit days', _days(f.distCreditDays)),
          InfoRow('Distributor comments', f.distComments),
          InfoRow('Distributor approved at', f.distApprovedAt),
          InfoRow(
            'Final status',
            _LeaderReviewFormsScreenState._statusLabel(f.finalStatus),
            color: _LeaderReviewFormsScreenState._statusColor(f.finalStatus),
            bold: true,
          ),
        ],
        if (extraEntries.isNotEmpty) ...[
          _sectionHeading('ADDITIONAL DETAILS'),
          for (final e in extraEntries)
            InfoRow(_keyLabel(e.key), '${e.value}'.trim()),
        ],
        if (f.licensePhotoUrl.isNotEmpty || f.shopPhotoUrls.isNotEmpty) ...[
          _sectionHeading('PHOTOS'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (f.licensePhotoUrl.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => openUrlExternal(context, f.licensePhotoUrl),
                  icon: const Icon(Icons.badge_outlined, size: 16),
                  label: const Text('License photo'),
                ),
              for (var i = 0; i < f.shopPhotoUrls.length; i++)
                OutlinedButton.icon(
                  onPressed: () => openUrlExternal(context, f.shopPhotoUrls[i]),
                  icon: const Icon(Icons.photo_outlined, size: 16),
                  label: Text('Shop photo ${i + 1}'),
                ),
            ],
          ),
        ],
        const Divider(height: 24, color: AppColors.border),
        const Text(
          'TEAM LEADER REVIEW',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: ['A', 'B', 'C', 'D'].contains(_category)
              ? _category
              : 'B',
          decoration: inputDecoration(hint: 'Category'),
          items: const [
            DropdownMenuItem(value: 'A', child: Text('Category A')),
            DropdownMenuItem(value: 'B', child: Text('Category B')),
            DropdownMenuItem(value: 'C', child: Text('Category C')),
            DropdownMenuItem(value: 'D', child: Text('Category D')),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _category = v);
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _creditCtrl,
                keyboardType: TextInputType.number,
                decoration: inputDecoration(hint: 'Credit Limit (₹)'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _daysCtrl,
                keyboardType: TextInputType.number,
                decoration: inputDecoration(hint: 'Credit Days'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _commentsCtrl,
          maxLines: 2,
          decoration: inputDecoration(hint: 'Review comments...'),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _submitting ? null : () => _submit('rejected'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.dangerText,
                  side: const BorderSide(color: AppColors.dangerText),
                  minimumSize: const Size(0, 44),
                ),
                child: const Text('Reject'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: _submitting ? null : () => _submit('approved'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.green,
                  minimumSize: const Size(0, 44),
                ),
                child: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Approve'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
