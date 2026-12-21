import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import 'core/distributor_whatsapp_models.dart';
import 'service/distributor_service.dart';

/// Distributor WhatsApp Report (read-only).
/// API: GET v1/distributor/whatsapp-reports
/// Opened from Home quick action "WhatsApp" and Settings > Whatsapp Report.
class DistributorWhatsappReportScreen extends StatefulWidget {
  const DistributorWhatsappReportScreen({super.key});

  @override
  State<DistributorWhatsappReportScreen> createState() =>
      _DistributorWhatsappReportScreenState();
}

class _DistributorWhatsappReportScreenState
    extends State<DistributorWhatsappReportScreen> {
  static const int _limit = 15;
  static const Color _wa = Color(0xFF25D366);

  static const _statusOpts = {
    'all': 'All',
    'delivered': 'Delivered',
    'failed': 'Failed',
    'received': 'Received',
    'outbound': 'Sent',
  };
  static const _channelOpts = {
    'all': 'All channels',
    'campaign': 'Campaign',
    'chat': 'Chat',
    'voice': 'Voice',
  };
  static const _dateOpts = {
    'all': 'All time',
    'today': 'Today',
    '7days': 'Last 7 days',
    'this_month': 'This month',
  };

  final _searchCtrl = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  String _status = 'all';
  String _channel = 'all';
  String _date = 'all';

  final List<WaRecord> _items = [];
  WaSummary _summary = const WaSummary();
  int _page = 1;
  int _totalPages = 1;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<WaReportPage> _fetch(int page) => DistributorService.getWhatsappReport(
        statusFilter: _status,
        channelFilter: _channel,
        datePreset: _date,
        search: _searchCtrl.text.trim(),
        page: page,
        limit: _limit,
      );

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final p = await _fetch(1);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(p.records);
        _summary = p.summary;
        _page = p.page;
        _totalPages = p.totalPages;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _loading || _page >= _totalPages) return;
    setState(() => _loadingMore = true);
    try {
      final p = await _fetch(_page + 1);
      if (!mounted) return;
      setState(() {
        _items.addAll(p.records);
        _page = p.page;
        _totalPages = p.totalPages;
        _loadingMore = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      showStatus(context, e.message, error: true);
    }
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), _load);
  }

  // ───────────── helpers ─────────────

  static String _fmtTime(String raw) {
    final d = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
    if (d == null) return raw;
    const m = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final ap = d.hour >= 12 ? 'PM' : 'AM';
    return '${d.day.toString().padLeft(2, '0')} ${m[d.month - 1]} ${d.year}, '
        '${h12.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} $ap';
  }

  static (String, Color, Color) _statusStyle(WaRecord r) {
    switch (r.status) {
      case 'failed':
        return ('Failed', AppColors.dangerBg, AppColors.dangerText);
      case 'read':
        return ('Read', const Color(0xFFE0F2FE), const Color(0xFF0369A1));
      case 'delivered':
        return ('Delivered', AppColors.successBg, AppColors.successText);
      case 'inbound':
        return ('Received', const Color(0xFFEDE9FE), const Color(0xFF6D28D9));
      default:
        return ('Sent', AppColors.inputBg, AppColors.muted);
    }
  }

  static IconData _channelIcon(String c) => switch (c) {
        'campaign' => Icons.campaign_outlined,
        'voice' => Icons.mic_none_rounded,
        _ => Icons.chat_bubble_outline_rounded,
      };

  // ───────────── build ─────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        titleSpacing: 0,
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.text),
        title: const Text('WhatsApp Report',
            style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppColors.text)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: inputDecoration(hint: 'Search name, phone or message')
                  .copyWith(
                prefixIcon: const Icon(Icons.search,
                    size: 20, color: AppColors.muted),
              ),
            ),
          ),
          _chipRow(_statusOpts, _status, (v) {
            _status = v;
            _load();
          }),
          _chipRow(_channelOpts, _channel, (v) {
            _channel = v;
            _load();
          }),
          _chipRow(_dateOpts, _date, (v) {
            _date = v;
            _load();
          }),
          const SizedBox(height: 4),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _chipRow(
      Map<String, String> opts, String current, ValueChanged<String> onPick) {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final e in opts.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8, top: 2, bottom: 2),
              child: ChoiceChip(
                label: Text(e.value),
                selected: current == e.key,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                labelStyle: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: current == e.key ? Colors.white : AppColors.text,
                ),
                selectedColor: _wa,
                backgroundColor: AppColors.card,
                side: BorderSide(
                    color: current == e.key ? _wa : AppColors.border),
                onSelected: (_) {
                  if (current != e.key) onPick(e.key);
                },
              ),
            ),
        ],
      ),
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 40, color: AppColors.muted),
              const SizedBox(height: 12),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.dangerText)),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final pad = EdgeInsets.fromLTRB(
        16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom);
    return RefreshIndicator(
      onRefresh: _load,
      child: _items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: pad,
              children: [
                _summaryCard(),
                const SizedBox(height: 60),
                const Icon(Icons.chat_outlined,
                    size: 56, color: AppColors.muted),
                const SizedBox(height: 12),
                const Center(
                  child: Text('No messages found',
                      style: TextStyle(color: AppColors.muted, fontSize: 15)),
                ),
              ],
            )
          : ListView.separated(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: pad,
              itemCount: _items.length + 1 + (_loadingMore ? 1 : 0),
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, idx) {
                if (idx == 0) return _summaryCard();
                final pos = idx - 1;
                if (pos >= _items.length) {
                  return const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2)),
                  );
                }
                return _card(_items[pos]);
              },
            ),
    );
  }

  Widget _stat(String value, String label, Color color) => Expanded(
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  style: TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w800, color: color)),
            ),
            const SizedBox(height: 3),
            Text(label,
                style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          ],
        ),
      );

  Widget _summaryCard() {
    final s = _summary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          _stat('${s.totalSent}', 'Sent', AppColors.text),
          _stat('${s.delivered}', 'Delivered', AppColors.successText),
          _stat('${s.failed}', 'Failed', AppColors.dangerText),
          _stat('${s.inbound}', 'Received', const Color(0xFF6D28D9)),
          _stat('${s.deliveryRate.toStringAsFixed(s.deliveryRate % 1 == 0 ? 0 : 1)}%',
              'Rate', _wa),
        ],
      ),
    );
  }

  Widget _card(WaRecord r) {
    final (label, bg, fg) = _statusStyle(r);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0F1E2A3B), blurRadius: 10, offset: Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _wa.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(_channelIcon(r.channel), color: _wa, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.name.isEmpty ? 'Retailer' : r.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text)),
                    if (r.phone.isNotEmpty)
                      Text(r.phone,
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.muted)),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: bg, borderRadius: BorderRadius.circular(20)),
                child: Text(label,
                    style: TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(r.isInbound ? Icons.south_west : Icons.north_east,
                  size: 13, color: AppColors.muted),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  [r.channelName, r.subject]
                      .where((e) => e.isNotEmpty)
                      .join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted),
                ),
              ),
            ],
          ),
          if (r.content.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(r.content,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 13.5, height: 1.35, color: AppColors.text)),
          ],
          if (r.status == 'failed' && r.errorDesc.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(r.errorDesc,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12, color: AppColors.dangerText)),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.access_time_rounded,
                  size: 13, color: AppColors.muted),
              const SizedBox(width: 4),
              Expanded(
                child: Text(_fmtTime(r.timestamp),
                    style: const TextStyle(
                        fontSize: 11.5, color: AppColors.muted)),
              ),
              if (r.couponCode.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.inputBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(r.couponCode,
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w700)),
                ),
              if (r.hasMedia) ...[
                const SizedBox(width: 6),
                const Icon(Icons.image_outlined,
                    size: 15, color: AppColors.muted),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
