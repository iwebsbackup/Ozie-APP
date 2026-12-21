import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/config.dart';
import '../../widgets/app_widgets.dart';
import 'manage/manage_models.dart';
import 'manage/manage_service.dart';

/// Distributor Broadcast Report (read-only).
/// API: GET v1/distributor/broadcast-notifications
/// Opened from Settings > Broadcast Report.
class DistributorBroadcastReportScreen extends StatefulWidget {
  const DistributorBroadcastReportScreen({super.key});

  @override
  State<DistributorBroadcastReportScreen> createState() =>
      _DistributorBroadcastReportScreenState();
}

class _DistributorBroadcastReportScreenState
    extends State<DistributorBroadcastReportScreen> {
  static const int _limit = 20;
  static const Color _accent = Color(0xFF0099FF);

  static const _modeOpts = {
    'all': 'All',
    'category': 'Category',
    'individual': 'Individual',
  };

  final _searchCtrl = TextEditingController();
  final _scroll = ScrollController();

  String _modeFilter = 'all';
  String _search = '';

  final List<BroadcastItem> _items = [];
  int _page = 1;
  int _totalPages = 1;
  int _total = 0;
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
    _searchCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ov = await DistributorManageService.getBroadcastOverview(
        page: 1,
        limit: _limit,
      );
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(ov.items);
        _page = ov.page;
        _totalPages = ov.totalPages;
        _total = ov.total;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load broadcast report.';
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _loading || _page >= _totalPages) return;
    setState(() => _loadingMore = true);
    try {
      final ov = await DistributorManageService.getBroadcastOverview(
        page: _page + 1,
        limit: _limit,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(ov.items);
        _page = ov.page;
        _totalPages = ov.totalPages;
        _total = ov.total;
        _loadingMore = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  List<BroadcastItem> get _filtered {
    final q = _search.trim().toLowerCase();
    return _items.where((b) {
      if (_modeFilter == 'category' && !b.isCategory) return false;
      if (_modeFilter == 'individual' && !b.isIndividual) return false;
      if (q.isEmpty) return true;
      final hay =
          '${b.title} ${b.body} ${b.targetCategories} ${b.locationAddress}'
              .toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  static String _fmtTime(String raw) {
    final d = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
    if (d == null) return raw.isEmpty ? '-' : raw;
    const m = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final ap = d.hour >= 12 ? 'PM' : 'AM';
    return '${d.day.toString().padLeft(2, '0')} ${m[d.month - 1]} ${d.year}, '
        '${h12.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} $ap';
  }

  static String _resolveMediaUrl(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';
    final lower = s.toLowerCase();
    if (lower.startsWith('http://') || lower.startsWith('https://')) return s;
    if (lower.startsWith('www.')) return 'https://$s';
    final base = Uri.tryParse(AppConfig.baseUrl);
    if (base == null || !base.hasAuthority) return s;
    final rel = s.startsWith('/') ? s.substring(1) : s;
    return '${base.scheme}://${base.authority}/$rel';
  }

  Future<void> _openLink(String rawUrl) async {
    final resolved = _resolveMediaUrl(rawUrl);
    if (resolved.isEmpty) return;
    final uri = Uri.tryParse(resolved);
    if (uri == null) return;
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        showStatus(context, 'Could not open link.', error: true);
      }
    } catch (_) {
      if (mounted) showStatus(context, 'Could not open link.', error: true);
    }
  }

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
        title: const Text(
          'Broadcast Report',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _search = v),
              textInputAction: TextInputAction.search,
              decoration:
                  inputDecoration(hint: 'Search title, message or category')
                      .copyWith(
                prefixIcon: const Icon(
                  Icons.search,
                  size: 20,
                  color: AppColors.muted,
                ),
                suffixIcon: _search.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(
                          Icons.clear,
                          size: 18,
                          color: AppColors.muted,
                        ),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _search = '');
                        },
                      ),
              ),
            ),
          ),
          _chipRow(),
          const SizedBox(height: 4),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _chipRow() {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final e in _modeOpts.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8, top: 2, bottom: 2),
              child: ChoiceChip(
                label: Text(e.value),
                selected: _modeFilter == e.key,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                labelStyle: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _modeFilter == e.key ? Colors.white : AppColors.text,
                ),
                selectedColor: _accent,
                backgroundColor: AppColors.card,
                side: BorderSide(
                  color: _modeFilter == e.key ? _accent : AppColors.border,
                ),
                onSelected: (_) {
                  if (_modeFilter != e.key) {
                    setState(() => _modeFilter = e.key);
                    if (_filtered.isEmpty && _page < _totalPages) {
                      _loadMore();
                    }
                  }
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
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.dangerText),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final visible = _filtered;
    final pad = EdgeInsets.fromLTRB(
      16,
      8,
      16,
      24 + MediaQuery.paddingOf(context).bottom,
    );

    return RefreshIndicator(
      onRefresh: _load,
      child: visible.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: pad,
              children: [
                _summaryCard(),
                const SizedBox(height: 60),
                const Icon(
                  Icons.campaign_outlined,
                  size: 56,
                  color: AppColors.muted,
                ),
                const SizedBox(height: 12),
                const Center(
                  child: Text(
                    'No broadcasts found',
                    style: TextStyle(color: AppColors.muted, fontSize: 15),
                  ),
                ),
              ],
            )
          : ListView.separated(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: pad,
              itemCount: visible.length + 1 + (_loadingMore ? 1 : 0),
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, idx) {
                if (idx == 0) return _summaryCard();
                final pos = idx - 1;
                if (pos >= visible.length) {
                  return const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                }
                return _card(visible[pos]);
              },
            ),
    );
  }

  Widget _stat(String value, String label, Color color) => Expanded(
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ],
        ),
      );

  Widget _summaryCard() {
    final totalCount = _total > 0 ? _total : _items.length;
    final recipients =
        _items.fold<int>(0, (sum, b) => sum + b.recipientCount);
    final categoryCount = _items.where((b) => b.isCategory).length;
    final individualCount = _items.where((b) => b.isIndividual).length;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          _stat('$totalCount', 'Broadcasts', AppColors.text),
          _stat('$recipients', 'Recipients', _accent),
          _stat('$categoryCount', 'Category', AppColors.successText),
          _stat('$individualCount', 'Individual', const Color(0xFF6D28D9)),
        ],
      ),
    );
  }

  Widget _card(BroadcastItem b) {
    final isCategory = b.isCategory;
    final audienceLabel = isCategory
        ? 'Cat ${b.targetCategories.isEmpty ? "ALL" : b.targetCategories}'
        : (b.isIndividual ? 'Individual' : 'Broadcast');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F1E2A3B),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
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
                  color: _accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.campaign_outlined,
                  color: _accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.title.isEmpty ? 'Broadcast' : b.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${b.recipientCount} recipient(s)',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  audienceLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _accent,
                  ),
                ),
              ),
            ],
          ),
          if (b.body.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              b.body,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.35,
                color: AppColors.text,
              ),
            ),
          ],
          if (b.photoUrl.isNotEmpty ||
              b.videoUrl.isNotEmpty ||
              b.url.isNotEmpty ||
              b.locationUrl.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (b.photoUrl.isNotEmpty)
                  _mediaChip(
                    Icons.image_outlined,
                    'Photo',
                    () => _openLink(b.photoUrl),
                  ),
                if (b.videoUrl.isNotEmpty)
                  _mediaChip(
                    Icons.videocam_outlined,
                    'Video',
                    () => _openLink(b.videoUrl),
                  ),
                if (b.url.isNotEmpty)
                  _mediaChip(
                    Icons.link_rounded,
                    'Link',
                    () => _openLink(b.url),
                  ),
                if (b.locationUrl.isNotEmpty)
                  _mediaChip(
                    Icons.location_on_outlined,
                    b.locationAddress.isNotEmpty
                        ? b.locationAddress
                        : 'Location',
                    () => _openLink(b.locationUrl),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.access_time_rounded,
                size: 13,
                color: AppColors.muted,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  _fmtTime(b.createdAt),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _mediaChip(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.inputBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: _accent),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                label,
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
      ),
    );
  }
}
