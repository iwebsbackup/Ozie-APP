import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../distributor/distributor_widgets.dart' show StatusPill;
import '../distributor/manage/manage_models.dart';
import '../distributor/manage/manage_widgets.dart';
import 'salesman_leader_models.dart';
import 'salesman_leader_service.dart';

typedef LeaderReportDetailLoader = Future<LeaderSalesmanDetail> Function(
  int salesmanId, {
  String? dateFrom,
  String? dateTo,
});

String _fmtApiDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Team Leader Report screen powered by
/// `GET v1/team-leader/salesman-details&salesman_id=...&date_from=...&date_to=...`.
class LeaderReportScreen extends StatefulWidget {
  final int? initialSalesmanId;
  final String? initialDateFrom;
  final String? initialDateTo;
  final List<SalesmanItem>? initialSalesmen;
  final LeaderSalesmanDetail? initialDetail;
  final Future<SalesmanPage> Function()? salesmenLoader;
  final LeaderReportDetailLoader? detailLoader;
  final bool embedded;

  const LeaderReportScreen({
    super.key,
    this.initialSalesmanId,
    this.initialDateFrom,
    this.initialDateTo,
    this.initialSalesmen,
    this.initialDetail,
    this.salesmenLoader,
    this.detailLoader,
    this.embedded = false,
  });

  @override
  State<LeaderReportScreen> createState() => LeaderReportScreenState();
}

class LeaderReportScreenState extends State<LeaderReportScreen> {
  List<SalesmanItem> _salesmen = const [];
  int? _selectedSalesmanId;
  late String _dateFrom;
  late String _dateTo;

  LeaderSalesmanDetail? _detail;
  bool _loadingSalesmen = true;
  bool _loadingDetail = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _dateFrom = widget.initialDateFrom ??
        _fmtApiDate(DateTime(now.year, now.month, 1));
    _dateTo = widget.initialDateTo ??
        _fmtApiDate(DateTime(now.year, now.month + 1, 0));

    if (widget.initialSalesmen != null) {
      _salesmen = widget.initialSalesmen!;
      _loadingSalesmen = false;
      _selectedSalesmanId = widget.initialSalesmanId ??
          widget.initialDetail?.salesmanId ??
          (_salesmen.isNotEmpty ? _salesmen.first.id : null);
    }
    if (widget.initialDetail != null) {
      _detail = widget.initialDetail;
      _selectedSalesmanId ??= widget.initialDetail!.salesmanId > 0
          ? widget.initialDetail!.salesmanId
          : widget.initialDetail!.salesman.id;
      _loadingSalesmen = false;
    }

    if (widget.initialSalesmen == null) {
      _initLoad();
    } else if (widget.initialDetail == null && _selectedSalesmanId != null) {
      _loadDetail();
    }
  }

  Future<void> _initLoad() async {
    setState(() {
      _loadingSalesmen = true;
      _error = null;
    });
    try {
      final page = await (widget.salesmenLoader ??
          () => SalesmanLeaderService.getSalesmen(limit: 100))();
      if (!mounted) return;
      final list = page.items;
      int? picked = widget.initialSalesmanId ?? _selectedSalesmanId;
      if (picked == null || (list.isNotEmpty && !list.any((s) => s.id == picked))) {
        picked = list.isNotEmpty ? list.first.id : picked;
      }
      setState(() {
        _salesmen = list;
        _selectedSalesmanId = picked;
        _loadingSalesmen = false;
      });
      if (picked != null && picked > 0 && widget.initialDetail == null) {
        await _loadDetail();
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingSalesmen = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingSalesmen = false;
        _error = 'Could not load salesmen for report.';
      });
    }
  }

  Future<void> _loadDetail({bool silent = false}) async {
    final id = _selectedSalesmanId;
    if (id == null || id <= 0) return;
    if (!silent && mounted) {
      setState(() {
        _loadingDetail = true;
        _error = null;
      });
    }
    try {
      final res = await (widget.detailLoader ??
          SalesmanLeaderService.getSalesmanDetails)(
        id,
        dateFrom: _dateFrom,
        dateTo: _dateTo,
      );
      if (!mounted) return;
      setState(() {
        _detail = res;
        _loadingDetail = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingDetail = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingDetail = false;
        _error = 'Could not load salesman report.';
      });
    }
  }

  Future<void> refreshSilent() async {
    if (_salesmen.isEmpty) {
      await _initLoad();
    } else {
      await _loadDetail(silent: true);
    }
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final current = DateTime.tryParse(isFrom ? _dateFrom : _dateTo) ??
        DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null || !mounted) return;
    final formatted = _fmtApiDate(picked);
    setState(() {
      if (isFrom) {
        _dateFrom = formatted;
        final toDate = DateTime.tryParse(_dateTo);
        if (toDate != null && toDate.isBefore(picked)) {
          _dateTo = formatted;
        }
      } else {
        _dateTo = formatted;
        final fromDate = DateTime.tryParse(_dateFrom);
        if (fromDate != null && picked.isBefore(fromDate)) {
          _dateFrom = formatted;
        }
      }
    });
    await _loadDetail();
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    final bottomPad = 24 +
        (widget.embedded
            ? kBottomNavSpace
            : MediaQuery.paddingOf(context).bottom);

    Widget content;
    if (_loadingSalesmen && _detail == null) {
      content = const Center(child: CircularProgressIndicator());
    } else if (_error != null && _detail == null && _salesmen.isEmpty) {
      content = _ErrorBox(message: _error!, onRetry: _initLoad);
    } else if (_salesmen.isEmpty && _selectedSalesmanId == null) {
      content = RefreshIndicator(
        onRefresh: _initLoad,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(pad, 14, pad, bottomPad),
          children: [
            _emptyCard('No salesmen found to generate report.'),
          ],
        ),
      );
    } else {
      content = RefreshIndicator(
        onRefresh: refreshSilent,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(pad, 12, pad, bottomPad),
          children: [
            _filterCard(),
            const SizedBox(height: 12),
            if (_loadingDetail && _detail == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null && _detail == null)
              _ErrorBox(message: _error!, onRetry: _loadDetail)
            else if (_detail != null) ...[
              if (_loadingDetail) ...[
                const LinearProgressIndicator(minHeight: 2.5),
                const SizedBox(height: 10),
              ],
              if (_error != null) ...[
                _inlineErrorBanner(_error!),
                const SizedBox(height: 10),
              ],
              SalesmanApiReportView(detail: _detail!),
            ],
          ],
        ),
      );
    }

    if (widget.embedded) return content;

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
        title: const Text(
          'Report',
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
      ),
      body: content,
    );
  }

  Widget _filterCard() {
    final hasValidSelection =
        _salesmen.any((s) => s.id == _selectedSalesmanId);
    final dropdownValue = hasValidSelection ? _selectedSalesmanId : null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'REPORT FILTERS',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 10),
          if (_salesmen.isNotEmpty) ...[
            DropdownButtonFormField<int>(
              initialValue: dropdownValue,
              isExpanded: true,
              decoration: inputDecoration(hint: 'Select salesman').copyWith(
                labelText: 'Salesman',
                prefixIcon: const Icon(
                  Icons.person_outline_rounded,
                  size: 20,
                  color: AppColors.muted,
                ),
              ),
              items: _salesmen
                  .map(
                    (s) => DropdownMenuItem<int>(
                      value: s.id,
                      child: Text(
                        s.name.isEmpty
                            ? 'Salesman #${s.id}'
                            : (s.beatRoute.isNotEmpty
                                ? '${s.name} (${s.beatRoute})'
                                : s.name),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val == null || val == _selectedSalesmanId) return;
                setState(() => _selectedSalesmanId = val);
                _loadDetail();
              },
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: ReportDatePickChip(
                  label: 'Date From',
                  value: _dateFrom,
                  onTap: () => _pickDate(isFrom: true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ReportDatePickChip(
                  label: 'Date To',
                  value: _dateTo,
                  onTap: () => _pickDate(isFrom: false),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _inlineErrorBanner(String msg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.dangerBg.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppColors.dangerText.withValues(alpha: 0.25),
          ),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded,
                size: 18, color: AppColors.dangerText),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                msg,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.dangerText,
                ),
              ),
            ),
            TextButton(
              onPressed: _loadDetail,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
}

class ReportDatePickChip extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const ReportDatePickChip({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.inputBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            const Icon(Icons.calendar_today_outlined,
                size: 15, color: AppColors.blue),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Renders every section of `v1/team-leader/salesman-details` strictly
/// matching the API structure (`leader`, `profile`, `period`, `today`,
/// `retailers`, `distributors`, `visits`, `orders`, `retailer_forms`, `filters`).
class SalesmanApiReportView extends StatefulWidget {
  final LeaderSalesmanDetail detail;

  const SalesmanApiReportView({super.key, required this.detail});

  @override
  State<SalesmanApiReportView> createState() => _SalesmanApiReportViewState();
}

class _SalesmanApiReportViewState extends State<SalesmanApiReportView> {
  String _section = 'all';

  @override
  Widget build(BuildContext context) {
    final d = widget.detail;
    final p = d.profile;
    final s = d.salesman;
    final name = p.name.isNotEmpty
        ? p.name
        : (s.name.isNotEmpty ? s.name : 'Salesman #${d.salesmanId}');
    final status = p.status.isNotEmpty ? p.status : s.status;
    final photoUrl = p.photoUrl.isNotEmpty ? p.photoUrl : s.photoUrl;
    final city = p.city.isNotEmpty ? p.city : s.city;
    final state = p.state.isNotEmpty ? p.state : s.state;
    final beatRoute =
        p.beatRouteCode.isNotEmpty ? p.beatRouteCode : s.beatRoute;
    final email = p.email.isNotEmpty ? p.email : s.email;
    final mobile = p.mobile.isNotEmpty ? p.mobile : s.mobile;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _profileHeader(
          name: name,
          status: status,
          photoUrl: photoUrl,
          beatRoute: beatRoute,
          place: [city, state].where((e) => e.isNotEmpty).join(', '),
          email: email,
          mobile: mobile,
          detail: d,
        ),
        if (!d.leader.isEmpty) ...[
          const SizedBox(height: 12),
          _leaderCard(d.leader),
        ],
        const SizedBox(height: 12),
        _periodAndTodayCard(d),
        const SizedBox(height: 12),
        _apiCountsGrid(d),
        const SizedBox(height: 14),
        _sectionSelector(d),
        const SizedBox(height: 12),
        if (_section == 'all' || _section == 'profile') ...[
          _profileDetailsCard(d),
          const SizedBox(height: 12),
        ],
        if (_section == 'all' || _section == 'retailers') ...[
          _retailersSection(d.retailers),
          const SizedBox(height: 12),
        ],
        if (_section == 'all' || _section == 'distributors') ...[
          _distributorsSection(d.distributors),
          const SizedBox(height: 12),
        ],
        if (_section == 'all' || _section == 'visits') ...[
          _visitsSection(d.visits),
          const SizedBox(height: 12),
        ],
        if (_section == 'all' || _section == 'orders') ...[
          _ordersSection(d.orders),
          const SizedBox(height: 12),
        ],
        if (_section == 'all' || _section == 'retailer_forms') ...[
          _retailerFormsSection(d.retailerForms),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _profileHeader({
    required String name,
    required String status,
    required String photoUrl,
    required String beatRoute,
    required String place,
    required String email,
    required String mobile,
    required LeaderSalesmanDetail detail,
  }) {
    final active = status.toLowerCase() != 'inactive';
    final statusColor = active ? AppColors.successText : AppColors.muted;
    final statusLabel = status.isEmpty
        ? 'Active'
        : '${status[0].toUpperCase()}${status.substring(1)}';
    final initial = name.isEmpty ? '?' : name[0].toUpperCase();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipOval(
            child: Container(
              width: 54,
              height: 54,
              color: AppColors.green.withValues(alpha: 0.12),
              alignment: Alignment.center,
              child: photoUrl.isNotEmpty
                  ? Image.network(
                      photoUrl,
                      width: 54,
                      height: 54,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Text(
                        initial,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          color: AppColors.successText,
                        ),
                      ),
                    )
                  : Text(
                      initial,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: AppColors.successText,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: const TextStyle(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(label: statusLabel, color: statusColor),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    if (detail.salesmanId > 0) 'ID #${detail.salesmanId}',
                    if (detail.salesmanUserId > 0)
                      'User #${detail.salesmanUserId}',
                    if (beatRoute.isNotEmpty) beatRoute,
                  ].join(' · '),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.blue,
                  ),
                ),
                if (place.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    place,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                    ),
                  ),
                ],
                if (email.isNotEmpty || mobile.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    [email, mobile].where((e) => e.isNotEmpty).join(' · '),
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _leaderCard(LeaderInfo leader) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'LEADER',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 6),
          InfoRow('Name', leader.name),
          if (leader.id > 0) InfoRow('Leader ID', '#${leader.id}'),
          if (leader.userId > 0) InfoRow('User ID', '#${leader.userId}'),
          if (leader.region.isNotEmpty) InfoRow('Region', leader.region),
        ],
      ),
    );
  }

  Widget _periodAndTodayCard(LeaderSalesmanDetail d) {
    final periodText = d.period.isEmpty
        ? '-'
        : '${d.period.from} to ${d.period.to}';
    final todayDate = d.today.date.isNotEmpty ? d.today.date : '-';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'PERIOD & TODAY',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: AppColors.muted,
                  ),
                ),
              ),
              Text(
                periodText,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.blue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _MiniStatTile(
                label: 'Today Date',
                value: todayDate,
                color: AppColors.text,
              ),
              const SizedBox(width: 8),
              _MiniStatTile(
                label: 'Today Visits',
                value: '${d.today.visits}',
                color: const Color(0xFFF59E0B),
              ),
              const SizedBox(width: 8),
              _MiniStatTile(
                label: 'Today Collection',
                value: formatInr(d.today.collection, decimals: false),
                color: AppColors.successText,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _apiCountsGrid(LeaderSalesmanDetail d) {
    return Column(
      children: [
        Row(
          children: [
            _MiniStatTile(
              label: 'Retailers',
              value: '${d.retailers.count}',
              color: AppColors.blue,
            ),
            const SizedBox(width: 8),
            _MiniStatTile(
              label: 'Distributors',
              value: '${d.distributors.count}',
              color: const Color(0xFF06B6D4),
            ),
            const SizedBox(width: 8),
            _MiniStatTile(
              label: 'Visits',
              value: '${d.visits.items.length}',
              color: const Color(0xFFF59E0B),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _MiniStatTile(
              label: 'Orders Count',
              value: '${d.orders.count}',
              color: const Color(0xFF7C3AED),
            ),
            const SizedBox(width: 8),
            _MiniStatTile(
              label: 'Orders Amount',
              value: formatInr(d.orders.amount, decimals: false),
              color: AppColors.successText,
            ),
            const SizedBox(width: 8),
            _MiniStatTile(
              label: 'Forms (Pending)',
              value: '${d.retailerForms.total} (${d.retailerForms.pending})',
              color: const Color(0xFFEF4444),
            ),
          ],
        ),
      ],
    );
  }

  Widget _sectionSelector(LeaderSalesmanDetail d) {
    final options = [
      ('all', 'All'),
      ('profile', 'Profile'),
      ('retailers', 'Retailers (${d.retailers.count})'),
      ('distributors', 'Distributors (${d.distributors.count})'),
      ('visits', 'Visits (${d.visits.items.length})'),
      ('orders', 'Orders (${d.orders.items.length})'),
      ('retailer_forms', 'Retailer Forms (${d.retailerForms.total})'),
    ];
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final opt = options[i];
          final sel = _section == opt.$1;
          return InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => setState(() => _section = opt.$1),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: sel ? AppColors.blue : AppColors.card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: sel ? AppColors.blue : AppColors.border,
                ),
              ),
              child: Text(
                opt.$2,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: sel ? Colors.white : AppColors.text,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _profileDetailsCard(LeaderSalesmanDetail d) {
    final p = d.profile;
    final s = d.salesman;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'PROFILE',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 8),
          InfoRow('ID', '${p.id > 0 ? p.id : s.id}'),
          if (p.teamLeaderId > 0)
            InfoRow('Team Leader ID', '${p.teamLeaderId}'),
          if (p.userId > 0 || s.userId > 0)
            InfoRow('User ID', '${p.userId > 0 ? p.userId : s.userId}'),
          InfoRow('Salesman Code', p.salesmanid.isNotEmpty ? p.salesmanid : s.code),
          InfoRow('Beat Route Code',
              p.beatRouteCode.isNotEmpty ? p.beatRouteCode : s.beatRoute),
          InfoRow('Route Days', p.routeDays.isNotEmpty ? p.routeDays : s.routeDays),
          InfoRow('Post Name', p.postName.isNotEmpty ? p.postName : s.postName),
          InfoRow('Username', p.username),
          InfoRow('Email', p.email.isNotEmpty ? p.email : s.email),
          InfoRow('Mobile', p.mobile.isNotEmpty ? p.mobile : s.mobile),
          InfoRow('Address', p.address.isNotEmpty ? p.address : s.address),
          InfoRow('City', p.city.isNotEmpty ? p.city : s.city),
          InfoRow('State', p.state.isNotEmpty ? p.state : s.state),
          InfoRow('Pincode', d.pincode),
          InfoRow('DOB', p.dob),
          InfoRow('PAN', p.pan),
          InfoRow('GST', p.gst),
          InfoRow('CC', p.cc),
          InfoRow('DL', p.dl),
          InfoRow('Status', p.status.isNotEmpty ? p.status : s.status),
          InfoRow('Emp Status', p.empStatus),
          InfoRow('Details', p.details),
          InfoRow('Notice', p.notice),
          InfoRow('Date Reg', p.dateReg.isNotEmpty ? p.dateReg : d.createdAt),
          if (d.websiteSource.isNotEmpty)
            InfoRow('Source', d.websiteSource),
        ],
      ),
    );
  }

  Widget _retailersSection(SalesmanReportRetailers retailers) {
    return _SectionCard(
      title: 'RETAILERS',
      trailing: 'Count: ${retailers.count}',
      child: retailers.items.isEmpty
          ? const _EmptyNote('No retailers found.')
          : Column(
              children: [
                for (var i = 0; i < retailers.items.length; i++) ...[
                  if (i > 0) const Divider(height: 16, color: AppColors.border),
                  _RetailerRow(item: retailers.items[i]),
                ],
              ],
            ),
    );
  }

  Widget _distributorsSection(SalesmanReportDistributors distributors) {
    return _SectionCard(
      title: 'DISTRIBUTORS',
      trailing: 'Count: ${distributors.count}',
      child: distributors.items.isEmpty
          ? const _EmptyNote('No distributors found.')
          : Column(
              children: [
                for (var i = 0; i < distributors.items.length; i++) ...[
                  if (i > 0) const Divider(height: 16, color: AppColors.border),
                  _DistributorRow(item: distributors.items[i]),
                ],
              ],
            ),
    );
  }

  Widget _visitsSection(SalesmanReportVisits visits) {
    return _SectionCard(
      title: 'VISITS',
      trailing: 'Items: ${visits.items.length}',
      child: (visits.summary.isEmpty && visits.items.isEmpty)
          ? const _EmptyNote('No visits found for selected period.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (visits.summary.isNotEmpty) ...[
                  const Text(
                    'Summary',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final m in visits.summary)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _GenericMapCard(map: m),
                    ),
                  if (visits.items.isNotEmpty)
                    const Divider(height: 16, color: AppColors.border),
                ],
                for (var i = 0; i < visits.items.length; i++) ...[
                  if (i > 0) const Divider(height: 16, color: AppColors.border),
                  _GenericMapCard(map: visits.items[i]),
                ],
              ],
            ),
    );
  }

  Widget _ordersSection(SalesmanReportOrders orders) {
    return _SectionCard(
      title: 'ORDERS',
      trailing:
          'Count: ${orders.count} · ${formatInr(orders.amount, decimals: false)}',
      child: orders.items.isEmpty
          ? const _EmptyNote('No orders found for selected period.')
          : Column(
              children: [
                for (var i = 0; i < orders.items.length; i++) ...[
                  if (i > 0) const Divider(height: 16, color: AppColors.border),
                  _OrderRow(item: orders.items[i]),
                ],
              ],
            ),
    );
  }

  Widget _retailerFormsSection(SalesmanReportRetailerForms forms) {
    return _SectionCard(
      title: 'RETAILER FORMS',
      trailing: 'Total: ${forms.total} · Pending: ${forms.pending}',
      child: forms.items.isEmpty
          ? const _EmptyNote('No retailer forms found.')
          : Column(
              children: [
                for (var i = 0; i < forms.items.length; i++) ...[
                  if (i > 0) const Divider(height: 16, color: AppColors.border),
                  _RetailerFormRow(item: forms.items[i]),
                ],
              ],
            ),
    );
  }
}

class _MiniStatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MiniStatTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String trailing;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: AppColors.muted,
                  ),
                ),
              ),
              Text(
                trailing,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.blue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _EmptyNote extends StatelessWidget {
  final String text;
  const _EmptyNote(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 13, color: AppColors.muted),
      ),
    );
  }
}

class _RetailerRow extends StatelessWidget {
  final SalesmanReportRetailer item;
  const _RetailerRow({required this.item});

  Future<void> _call(BuildContext context, String mobile) async {
    final clean = mobile.trim();
    if (clean.isEmpty) return;
    try {
      await launchUrl(Uri(scheme: 'tel', path: clean));
    } catch (_) {
      if (context.mounted) {
        showStatus(context, 'Could not open dialer.', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = item.shopName.trim().isNotEmpty
        ? item.shopName.trim()
        : (item.name.isNotEmpty ? item.name : 'Retailer #${item.id}');
    final active = item.status.toLowerCase() == 'active';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                [
                  if (item.name.isNotEmpty) item.name,
                  if (item.mobile.isNotEmpty) item.mobile,
                ].join(' · '),
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  _SmallTag('ID #${item.id}'),
                  if (item.userId > 0) _SmallTag('User #${item.userId}'),
                  if (item.category.isNotEmpty)
                    _SmallTag('Cat ${item.category}'),
                  if (item.distributorId > 0)
                    _SmallTag('Dist #${item.distributorId}'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (item.status.isNotEmpty)
              StatusPill(
                label: _titleCase(item.status),
                color: active ? AppColors.successText : AppColors.muted,
              ),
            if (item.mobile.isNotEmpty) ...[
              const SizedBox(height: 6),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _call(context, item.mobile),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.call_outlined,
                      size: 18, color: AppColors.blue),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _DistributorRow extends StatelessWidget {
  final SalesmanReportDistributor item;
  const _DistributorRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final active = item.status.toLowerCase() == 'active';
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.name.isEmpty ? 'Distributor #${item.id}' : item.name,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'ID #${item.id} · User #${item.userId}',
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ],
          ),
        ),
        if (item.status.isNotEmpty)
          StatusPill(
            label: _titleCase(item.status),
            color: active ? AppColors.successText : AppColors.muted,
          ),
      ],
    );
  }
}

class _OrderRow extends StatelessWidget {
  final SalesmanReportOrder item;
  const _OrderRow({required this.item});

  Color _invoiceColor(String s) {
    switch (s.toLowerCase()) {
      case 'approved':
        return AppColors.successText;
      case 'rejected':
      case 'cancelled':
        return AppColors.dangerText;
      default:
        return const Color(0xFFB45309);
    }
  }

  Color _paymentColor(String s) {
    switch (s.toLowerCase()) {
      case 'paid':
        return AppColors.successText;
      case 'unpaid':
        return AppColors.dangerText;
      default:
        return AppColors.blue;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Order #${item.id}',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'User #${item.userId} · ${item.createdAt}',
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (item.invoiceStatus.isNotEmpty)
                    StatusPill(
                      label: item.invoiceStatus,
                      color: _invoiceColor(item.invoiceStatus),
                    ),
                  if (item.paymentStatus.isNotEmpty)
                    StatusPill(
                      label: item.paymentStatus,
                      color: _paymentColor(item.paymentStatus),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          formatInr(item.total),
          style: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
            color: AppColors.text,
          ),
        ),
      ],
    );
  }
}

class _RetailerFormRow extends StatelessWidget {
  final SalesmanReportRetailerForm item;
  const _RetailerFormRow({required this.item});

  Color _statusColor(String s) {
    switch (s.toLowerCase()) {
      case 'approved':
        return AppColors.successText;
      case 'rejected':
        return AppColors.dangerText;
      case 'under_review':
        return const Color(0xFFB45309);
      default:
        return AppColors.muted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final shop = item.shopName.trim().isEmpty
        ? 'Form #${item.id}'
        : item.shopName.trim();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                shop,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Form #${item.id} · ${item.createdAt}',
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              if (item.averageScore.isNotEmpty) ...[
                const SizedBox(height: 4),
                _SmallTag('Score ${item.averageScore}'),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (item.finalStatus.isNotEmpty)
          StatusPill(
            label: _titleCase(item.finalStatus),
            color: _statusColor(item.finalStatus),
          ),
      ],
    );
  }
}

class _GenericMapCard extends StatelessWidget {
  final Map<String, dynamic> map;
  const _GenericMapCard({required this.map});

  @override
  Widget build(BuildContext context) {
    final entries = map.entries
        .where((e) => e.value != null && '${e.value}'.trim().isNotEmpty)
        .toList();
    if (entries.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final e in entries)
          InfoRow(_titleCase(e.key), '${e.value}'.trim()),
      ],
    );
  }
}

class _SmallTag extends StatelessWidget {
  final String text;
  const _SmallTag(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppColors.muted,
        ),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorBox({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded,
                size: 40, color: AppColors.muted),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.dangerText),
            ),
            const SizedBox(height: 14),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

Widget _emptyCard(String message) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 36),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          const Icon(Icons.assessment_outlined,
              size: 40, color: AppColors.muted),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14.5, color: AppColors.muted),
          ),
        ],
      ),
    );

String _titleCase(String raw) {
  return raw
      .split('_')
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}
