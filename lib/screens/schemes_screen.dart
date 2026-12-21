import 'dart:math' as math;

import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/retailer_service.dart';
import '../widgets/app_widgets.dart';
import 'catalog_screen.dart';

class SchemesScreen extends StatefulWidget {
  final bool embedded;
  final void Function({int? productId, String? productName})? onApply;
  final RetailerSchemesPage? initialData;
  const SchemesScreen({
    super.key,
    this.embedded = false,
    this.onApply,
    this.initialData,
  });

  @override
  State<SchemesScreen> createState() => _SchemesScreenState();
}

class _SchemesScreenState extends State<SchemesScreen> {
  static const double _colTypeW = 108;
  static const double _colOfferW = 156;
  static const double _colBenefitW = 118;
  static const double _colProductW = 142;
  static const double _colMinQtyW = 118;
  static const double _colExpiresW = 100;
  static const double _colActionW = 92;
  static const double _tableWidth = _colTypeW +
      _colOfferW +
      _colBenefitW +
      _colProductW +
      _colMinQtyW +
      _colExpiresW +
      _colActionW;

  static const List<(String, String)> _typeFilters = [
    ('ALL', 'All'),
    ('PAPER_SCHEME', 'Paper'),
    ('FREE', 'Free'),
    ('DISCOUNT', 'Discount'),
    ('CREDIT', 'Credit'),
    ('FLAT', 'Flat/Case'),
    ('LIFTING_DISCOUNT', 'Lifting Disc'),
    ('LIFTING_FREE', 'Lifting Free'),
  ];

  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _tableScrollCtrl = ScrollController();

  RetailerSchemesPage? _data;
  String? _error;
  bool _loading = true;
  String _selectedType = 'ALL';
  String _query = '';

  @override
  void initState() {
    super.initState();
    if (widget.initialData != null) {
      _data = widget.initialData;
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _tableScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final next = await RetailerService.getSchemes();
      if (!mounted) return;
      setState(() {
        _data = next;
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
        _error = 'Could not load active offers.';
        _loading = false;
      });
    }
  }

  void _apply(RetailerSchemeOffer offer) {
    final id = offer.productId;
    final name = offer.productName.trim();
    if (widget.onApply != null) {
      widget.onApply!(
        productId: (id != null && id > 0) ? id : null,
        productName: name.isEmpty || name.toLowerCase() == 'all products'
            ? null
            : name,
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CatalogScreen(
          highlightProductId: (id != null && id > 0) ? id : null,
          highlightProductName:
              name.isEmpty || name.toLowerCase() == 'all products' ? null : name,
        ),
      ),
    );
  }

  List<RetailerSchemeOffer> get _filteredOffers {
    final all = _data?.offers ?? const <RetailerSchemeOffer>[];
    final q = _query.trim().toLowerCase();
    return all.where((o) {
      if (_selectedType != 'ALL') {
        if (_selectedType == 'PAPER_SCHEME') {
          if (!o.isPaperScheme &&
              o.schemeType.toUpperCase() != 'PAPER_SCHEME') {
            return false;
          }
        } else if (o.schemeType.toUpperCase() != _selectedType) {
          return false;
        }
      }
      if (q.isNotEmpty) {
        final haystack = [
          o.schemeTitle,
          o.productName,
          o.brand,
          o.benefit,
          o.originType,
          o.schemeType,
        ].join(' ').toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final body = _buildBody(context);
    if (widget.embedded) return body;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Text('Schemes'),
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Back',
          icon: const HugeIcon(
            icon: HugeIcons.strokeRoundedChevronLeft,
            color: AppColors.text,
            strokeWidth: 1.5,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: body,
    );
  }

  Widget _buildBody(BuildContext context) {
    final pad = context.pagePad;
    final bottomPad = 24.0 + (widget.embedded ? kBottomNavSpace : 0.0);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(pad, 12, pad, bottomPad),
        children: [
          _breadcrumb(context),
          const SizedBox(height: 8),
          _header(context),
          const SizedBox(height: 14),
          _searchBar(),
          const SizedBox(height: 12),
          _filterChipsRow(),
          const SizedBox(height: 14),
          _tableCard(context),
        ],
      ),
    );
  }

  Widget _breadcrumb(BuildContext context) {
    return Row(
      children: [
        Text(
          'Dashboard',
          style: TextStyle(
            fontSize: context.fit(12.5),
            fontWeight: FontWeight.w500,
            color: AppColors.muted,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            '/',
            style: TextStyle(
              fontSize: context.fit(12.5),
              color: AppColors.muted,
            ),
          ),
        ),
        Text(
          'Active Offers',
          style: TextStyle(
            fontSize: context.fit(12.5),
            fontWeight: FontWeight.w600,
            color: AppColors.text,
          ),
        ),
      ],
    );
  }

  Widget _header(BuildContext context) {
    return Row(
      children: [
        _ScallopedPercentIcon(
          size: context.fit(22),
          color: AppColors.blue,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Active Offers & Schemes',
            style: TextStyle(
              fontSize: context.fit(19),
              fontWeight: FontWeight.w800,
              color: AppColors.text,
            ),
          ),
        ),
      ],
    );
  }

  Widget _searchBar() {
    return TextField(
      controller: _searchCtrl,
      onChanged: (v) => setState(() => _query = v),
      style: const TextStyle(fontSize: 14, color: AppColors.text),
      decoration: InputDecoration(
        hintText: 'Search product, offer, gift or brand...',
        hintStyle: const TextStyle(fontSize: 13.5, color: AppColors.muted),
        filled: true,
        fillColor: AppColors.card,
        isDense: true,
        prefixIcon: const Icon(
          Icons.search_rounded,
          size: 20,
          color: AppColors.muted,
        ),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () {
                  _searchCtrl.clear();
                  setState(() => _query = '');
                },
              ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.blue, width: 1.5),
        ),
      ),
    );
  }

  Widget _filterChipsRow() {
    return SizedBox(
      height: 36,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < _typeFilters.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Builder(
                builder: (_) {
                  final (key, label) = _typeFilters[i];
                  final selected = _selectedType == key;
                  return Material(
                    color: selected ? AppColors.blue : AppColors.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                        color: selected ? AppColors.blue : AppColors.border,
                      ),
                    ),
                    child: InkWell(
                      onTap: () => setState(() => _selectedType = key),
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 7),
                        child: Center(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: selected ? Colors.white : AppColors.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tableCard(BuildContext context) {
    final filtered = _filteredOffers;
    final hasAnyOffers = (_data?.offers ?? const []).isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A1E2A3B),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            child: Scrollbar(
              controller: _tableScrollCtrl,
              thumbVisibility: true,
              thickness: 4,
              radius: const Radius.circular(4),
              child: SingleChildScrollView(
                controller: _tableScrollCtrl,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: _tableWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _tableHeaderRow(),
                      if (_loading && _data == null)
                        const SizedBox(
                          height: 220,
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (_error != null && _data == null)
                        _tableErrorState()
                      else if (filtered.isEmpty)
                        _tableEmptyState(hasAnyOffers: hasAnyOffers)
                      else
                        for (var i = 0; i < filtered.length; i++) ...[
                          _offerTableRow(filtered[i]),
                          if (i < filtered.length - 1)
                            const Divider(height: 1, color: AppColors.border),
                        ],
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tableHeaderRow() {
    Widget cell(String text, double width, {Alignment align = Alignment.centerLeft}) {
      return SizedBox(
        width: width,
        child: Align(
          alignment: align,
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
              color: Color(0xFF64748B),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC),
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          cell('TYPE', _colTypeW - 14),
          cell('OFFER NAME', _colOfferW),
          cell('BENEFIT', _colBenefitW),
          cell('PRODUCT/BRAND', _colProductW),
          cell('MIN QTY / AMT', _colMinQtyW),
          cell('EXPIRES', _colExpiresW),
          cell('ACTION', _colActionW - 14, align: Alignment.center),
        ],
      ),
    );
  }

  Widget _tableEmptyState({required bool hasAnyOffers}) {
    return SizedBox(
      height: 240,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _ScallopedPercentIcon(
              size: 42,
              color: Color(0xFF9CA3AF),
            ),
            const SizedBox(height: 10),
            Text(
              hasAnyOffers
                  ? 'No offers match the selected filter.'
                  : 'No active offers currently',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tableErrorState() {
    return SizedBox(
      height: 220,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined,
                  size: 36, color: AppColors.muted),
              const SizedBox(height: 10),
              Text(
                _error ?? 'Could not load offers.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.dangerText,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _offerTableRow(RetailerSchemeOffer offer) {
    final title = offer.schemeTitle.trim().isEmpty
        ? offer.originType
        : offer.schemeTitle.trim();
    final rawType = offer.schemeType.trim().isEmpty
        ? offer.originType
        : offer.schemeType.trim();
    final typeLabel = switch (rawType.toUpperCase()) {
      'PAPER_SCHEME' => 'Paper',
      'FLAT' => 'Flat/Case',
      'LIFTING_DISCOUNT' => 'Lifting Disc',
      'LIFTING_FREE' => 'Lifting Free',
      'FREE' => 'Free',
      'DISCOUNT' => 'Discount',
      'CREDIT' => 'Credit',
      _ => rawType,
    };
    final days = offer.daysLeft;
    final daysText = days <= 0
        ? 'Ended'
        : days == 1
            ? '1 day left'
            : '$days days left';
    final minReq = offer.minRequirement.trim().isNotEmpty
        ? offer.minRequirement.trim()
        : '${offer.minQty} Cases';
    final productDisplay = offer.brand.trim().isNotEmpty
        ? '${offer.productName} (${offer.brand.trim()})'
        : offer.productName;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          SizedBox(
            width: _colTypeW - 14,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  typeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.blue,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: _colOfferW,
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
            ),
          ),
          SizedBox(
            width: _colBenefitW,
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                offer.benefit.isEmpty ? '-' : offer.benefit,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.successText,
                ),
              ),
            ),
          ),
          SizedBox(
            width: _colProductW,
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                productDisplay,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.text,
                ),
              ),
            ),
          ),
          SizedBox(
            width: _colMinQtyW,
            child: Text(
              minReq,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
          ),
          SizedBox(
            width: _colExpiresW,
            child: Text(
              daysText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: offer.isExpiringSoon
                    ? AppColors.dangerText
                    : AppColors.muted,
              ),
            ),
          ),
          SizedBox(
            width: _colActionW - 14,
            child: Center(
              child: FilledButton(
                onPressed: () => _apply(offer),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.blue,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'Apply',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Scalloped/rosette badge icon with a `%` symbol inside, matching the
/// Active Offers & Schemes header and empty-state icon.
class _ScallopedPercentIcon extends StatelessWidget {
  final double size;
  final Color color;

  const _ScallopedPercentIcon({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _ScallopedPercentPainter(color: color),
    );
  }
}

class _ScallopedPercentPainter extends CustomPainter {
  final Color color;
  const _ScallopedPercentPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final rOuter = size.width * 0.46;
    final rInner = size.width * 0.38;
    const lobes = 8;

    final path = Path();
    for (var i = 0; i < lobes * 2; i++) {
      final angle = (i * math.pi) / lobes - math.pi / 2;
      final r = i.isEven ? rOuter : rInner;
      final pt = Offset(c.dx + r * math.cos(angle), c.dy + r * math.sin(angle));
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.085
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, stroke);

    // Percent slash + two dots
    final d = size.width * 0.14;
    final sym = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.085
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(c.dx - d, c.dy + d), Offset(c.dx + d, c.dy - d), sym);

    final dot = Paint()..color = color;
    final dotR = size.width * 0.055;
    canvas.drawCircle(Offset(c.dx - d * 0.85, c.dy - d * 0.85), dotR, dot);
    canvas.drawCircle(Offset(c.dx + d * 0.85, c.dy + d * 0.85), dotR, dot);
  }

  @override
  bool shouldRepaint(covariant _ScallopedPercentPainter oldDelegate) =>
      oldDelegate.color != color;
}
