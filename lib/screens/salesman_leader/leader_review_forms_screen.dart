import 'dart:async';

import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../distributor/core/distributor_cart_models.dart' show formatRupees;
import '../distributor/distributor_widgets.dart' show StatusPill, kAmber;
import '../distributor/manage/manage_widgets.dart';
import '../distributor/manage/retailer_form_models.dart';
import 'salesman_leader_service.dart';

typedef LeaderFormsLoader = Future<RetailerFormPage> Function({
  int page,
  int limit,
  String search,
  String status,
});

/// Review Forms screen for Salesman Leader (approve/reject retailer onboarding
/// forms submitted by salesmen).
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
  String _status = 'pending';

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
        limit: 25,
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
      if (e.statusCode == 404 || e.statusCode == 501) {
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

  static Color _statusColor(String s) {
    switch (s.toLowerCase()) {
      case 'approved':
        return AppColors.successText;
      case 'rejected':
        return AppColors.dangerText;
      case 'draft':
        return AppColors.muted;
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
    final filtered = _status == 'all'
        ? forms
        : forms.where((f) {
            final st = f.tlStatus.isNotEmpty ? f.tlStatus : f.finalStatus;
            return st.toLowerCase() == _status;
          }).toList();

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
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final opt in const [
                              ('pending', 'Pending'),
                              ('all', 'All'),
                              ('approved', 'Approved'),
                              ('rejected', 'Rejected'),
                            ]) ...[
                              _StatusChip(
                                label: opt.$2,
                                selected: _status == opt.$1,
                                onTap: () {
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
                            statusColor: _statusColor(
                              f.tlStatus.isNotEmpty
                                  ? f.tlStatus
                                  : f.finalStatus,
                            ),
                            statusLabel: _statusLabel(
                              f.tlStatus.isNotEmpty
                                  ? f.tlStatus
                                  : f.finalStatus,
                            ),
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

class _StatusChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _StatusChip({
    required this.label,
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
              if (form.tlCreditLimit > 0)
                _Badge('Credit ${formatRupees(form.tlCreditLimit)}'),
            ],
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

  @override
  Widget build(BuildContext context) {
    final f = widget.form;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InfoRow('Owner / vendor', f.vendorName),
        InfoRow('Mobile', f.contact),
        InfoRow('Outlet type', f.outletType),
        InfoRow('Address', f.address),
        InfoRow('City', f.city),
        InfoRow('State', f.state),
        InfoRow('Pincode', f.pincode),
        InfoRow('Submitted by', f.salesmanName),
        InfoRow('Average score', f.averageScore, bold: true),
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
