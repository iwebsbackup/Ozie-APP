import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../core/api_client.dart';
import '../core/debug_log.dart';
import '../core/live_refresh.dart';
import '../core/retailer_service.dart';
import '../core/voice_order_service.dart';
import '../widgets/ai_assistant_fab.dart';
import 'cart_screen.dart';
import 'distributor/distributor_cart_screen.dart';
import 'salesman/salesman_models.dart';
import 'tabs/catalog_tab.dart';

typedef SalesmanVoiceConfirmCallback = Future<SalesmanVoiceConfirmResult> Function({
  required int retailerId,
  required List<VoiceItem> items,
  required String paymentMethod,
  required String orderNotes,
  required String transcript,
  SalesmanAddress? retailer,
});

typedef RetailerVoiceConfirmCallback = Future<RetailerVoiceConfirmResult>
    Function(List<VoiceItem> items);

typedef DistributorVoiceConfirmCallback = Future<DistributorVoiceConfirmResult>
    Function(List<VoiceItem> items);

/// Bottom-nav mic -> "ORDERBOX by Ozie" (AI voice ordering agent).
///
/// Retailer API: v1/retailer/voice-order
/// Distributor API: v1/distributor/voice-order
/// Salesman API: v1/salesman/voice_order
///   speak / upload voice note -> process_audio
///   qty / product / promo     -> preview
///   Save to Cart / Place Order -> confirm
class OrderboxScreen extends StatefulWidget {
  final bool isSalesman;
  final bool isDistributor;
  final SalesmanAddress? initialRetailer;
  final SalesmanVoiceContext? initialContext;
  final VoiceDraft? initialDraft;
  final SalesmanVoiceConfirmCallback? onConfirmSalesmanOrder;
  final RetailerVoiceConfirmCallback? onConfirmRetailerOrder;
  final DistributorVoiceConfirmCallback? onConfirmDistributorOrder;
  final WidgetBuilder? cartScreenBuilder;
  final WidgetBuilder? distributorCartScreenBuilder;
  final Future<List<VoiceProduct>> Function(String query)? onSearchProducts;

  const OrderboxScreen({
    super.key,
    this.isSalesman = false,
    this.isDistributor = false,
    this.initialRetailer,
    this.initialContext,
    this.initialDraft,
    this.onConfirmSalesmanOrder,
    this.onConfirmRetailerOrder,
    this.onConfirmDistributorOrder,
    this.cartScreenBuilder,
    this.distributorCartScreenBuilder,
    this.onSearchProducts,
  });

  const OrderboxScreen.salesman({
    super.key,
    this.initialRetailer,
    this.initialContext,
    this.initialDraft,
    this.onConfirmSalesmanOrder,
    this.onSearchProducts,
  })  : isSalesman = true,
        isDistributor = false,
        onConfirmRetailerOrder = null,
        onConfirmDistributorOrder = null,
        cartScreenBuilder = null,
        distributorCartScreenBuilder = null;

  const OrderboxScreen.distributor({
    super.key,
    this.initialDraft,
    this.onConfirmDistributorOrder,
    this.distributorCartScreenBuilder,
    this.onSearchProducts,
  })  : isSalesman = false,
        isDistributor = true,
        initialRetailer = null,
        initialContext = null,
        onConfirmSalesmanOrder = null,
        onConfirmRetailerOrder = null,
        cartScreenBuilder = null;

  @override
  State<OrderboxScreen> createState() => _OrderboxScreenState();
}

class _OrderboxScreenState extends State<OrderboxScreen>
    with TickerProviderStateMixin {
  // Palette (cyber-navy).
  static const Color _bg1 = Color(0xFF020716);
  static const Color _bg2 = Color(0xFF050E28);
  static const Color _bg3 = Color(0xFF020612);
  static const Color _blue = Color(0xFF0088FF);
  static const Color _cyan = Color(0xFF00B0FF);
  static const Color _sky = Color(0xFF38BDF8);
  static const Color _navy = Color(0xFF0F172A);
  static const Color _slate = Color(0xFF94A3B8);
  static const Color _ocean = Color(0xFF0284C7);
  static const Color _teal = Color(0xFF0D9488);

  static const int _maxSeconds = 90;
  static const int _maxUploadBytes = 25 * 1024 * 1024;

  final AudioRecorder _rec = AudioRecorder();
  final TextEditingController _notesCtrl = TextEditingController();
  String _transcript = ''; // sent back to server on preview

  late final AnimationController _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600))
    ..repeat(reverse: true);
  late final AnimationController _spin = AnimationController(
      vsync: this, duration: const Duration(seconds: 6))
    ..repeat();
  late final AnimationController _wave = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat();

  Timer? _tick;
  Timer? _debounce;
  DateTime? _recStartedAt;
  Future<void>? _contextFuture;

  bool _recording = false;
  bool _processing = false;
  bool _busy = false; // preview / confirm in flight
  int _seconds = 0;

  final List<VoiceItem> _items = [];
  String _notes = '';
  double _total = 0;

  // Salesman mode state
  List<SalesmanAddress> _retailers = const [];
  SalesmanAddress? _selectedRetailer;
  List<String> _paymentMethods = const [
    'Credit',
    'Cash on Delivery',
    'Cash',
    'Online',
  ];
  String _selectedPaymentMethod = 'Credit';
  bool _loadingRetailers = false;
  bool _orderConfirmed = false;

  String get _voiceRoute {
    if (widget.isSalesman) return VoiceOrderService.salesmanPath;
    if (widget.isDistributor) return VoiceOrderService.distributorPath;
    return VoiceOrderService.retailerPath;
  }

  bool get _hasResult => _items.isNotEmpty;
  List<VoiceItem> get _lines =>
      _items.where((e) => e.isMatched && e.quantity > 0).toList();

  @override
  void initState() {
    super.initState();
    AiAssistantFab.setAssistantOpen(true); // hide AI FAB on this screen
    _selectedRetailer = widget.initialRetailer;
    if (widget.initialContext != null) {
      _applyContext(widget.initialContext!);
    } else if (widget.isSalesman) {
      _loadSalesmanContext();
    }
    if (widget.initialDraft != null) {
      _applyDraftValues(widget.initialDraft!);
    }
  }

  @override
  void dispose() {
    AiAssistantFab.setAssistantOpen(false);
    _tick?.cancel();
    _debounce?.cancel();
    _notesCtrl.dispose();
    _pulse.dispose();
    _spin.dispose();
    _wave.dispose();
    _rec.dispose();
    super.dispose();
  }

  void _applyContext(SalesmanVoiceContext ctx) {
    _retailers = ctx.retailers;
    if (_selectedRetailer != null) {
      final idx = _retailers.indexWhere(
        (r) => r.retailerId == _selectedRetailer!.retailerId,
      );
      if (idx >= 0) _selectedRetailer = _retailers[idx];
    }
    if (ctx.paymentMethods.isNotEmpty) {
      _paymentMethods = ctx.paymentMethods;
      if (!_paymentMethods.contains(_selectedPaymentMethod)) {
        _selectedPaymentMethod = _paymentMethods.first;
      }
    }
  }

  Future<void> _loadSalesmanContext() {
    if (_contextFuture != null) return _contextFuture!;
    setState(() => _loadingRetailers = true);
    final future = () async {
      try {
        final ctx = await VoiceOrderService.getSalesmanContext(
          retailerId: _selectedRetailer?.retailerId,
        );
        if (!mounted) return;
        setState(() {
          _applyContext(ctx);
          _loadingRetailers = false;
        });
      } catch (e, st) {
        DebugLog.error('salesman_voice_context', e, st);
        if (mounted) setState(() => _loadingRetailers = false);
      } finally {
        _contextFuture = null;
      }
    }();
    _contextFuture = future;
    return future;
  }

  /* ----------------------------- helpers ----------------------------- */

  void _toast(String msg, {bool error = false, Duration? duration}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        duration: duration ?? const Duration(seconds: 4),
        backgroundColor: error ? const Color(0xFF9F1239) : const Color(0xFF047857),
        behavior: SnackBarBehavior.floating,
      ));
  }

  String _mmss(int s) =>
      '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  /// ₹ with Indian digit grouping: ₹1,23,456.00
  String _inr(double v) {
    final neg = v < 0;
    final p = v.abs().toStringAsFixed(2).split('.');
    final n = p[0];
    String g;
    if (n.length <= 3) {
      g = n;
    } else {
      final last = n.substring(n.length - 3);
      var rest = n.substring(0, n.length - 3);
      final parts = <String>[];
      while (rest.length > 2) {
        parts.insert(0, rest.substring(rest.length - 2));
        rest = rest.substring(0, rest.length - 2);
      }
      if (rest.isNotEmpty) parts.insert(0, rest);
      g = '${parts.join(',')},$last';
    }
    return '${neg ? '-' : ''}₹$g.${p[1]}';
  }

  /* ----------------------------- recording ----------------------------- */

  Future<void> _startRecording() async {
    if (_processing || _recording) return;
    HapticFeedback.mediumImpact();
    try {
      if (!await _rec.hasPermission()) {
        _toast('Microphone permission is required. Please allow it in Settings.',
            error: true);
        return;
      }
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/orderbox_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
      _recStartedAt = DateTime.now();
      _seconds = 0;
      _tick?.cancel();
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _seconds++);
        if (_seconds >= _maxSeconds) _stopAndProcess();
      });
      setState(() => _recording = true);
    } catch (e, st) {
      DebugLog.error('voice_order_rec_start', e, st);
      _toast('Could not start recording.', error: true);
    }
  }

  Future<void> _cancelRecording() async {
    _tick?.cancel();
    try {
      await _rec.cancel();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _recording = false;
        _seconds = 0;
      });
    }
  }

  Future<void> _stopAndProcess() async {
    if (!_recording) return;
    _tick?.cancel();
    HapticFeedback.lightImpact();
    String? path;
    try {
      path = await _rec.stop();
    } catch (_) {}
    if (!mounted) return;
    final secs = _seconds;
    final elapsedMs = _recStartedAt == null
        ? secs * 1000
        : DateTime.now().difference(_recStartedAt!).inMilliseconds;
    _recStartedAt = null;
    setState(() {
      _recording = false;
      _seconds = 0;
    });
    if (path == null || elapsedMs < 350) {
      _toast("Didn't catch that. Please try again.", error: true);
      return;
    }
    final filePath = path;
    await _process(() async {
      final bytes = await File(filePath).readAsBytes();
      if (bytes.isEmpty) {
        throw ApiException("Didn't catch that. Please try again.");
      }
      if (bytes.length > 8 * 1024 * 1024) {
        throw ApiException('Recording is too long. Please keep the order shorter.');
      }
      return VoiceOrderService.processAudio(
        base64Encode(bytes),
        mime: 'audio/mp4',
        route: _voiceRoute,
        retailerId: _selectedRetailer?.retailerId,
      );
    });
    try {
      File(filePath).delete();
    } catch (_) {}
  }

  Future<void> _pickAudioFile() async {
    if (_processing || _recording) return;
    try {
      // file_picker v13: static pickFile(), bytes read lazily from PlatformFile.
      final f = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const [
          'opus', 'ogg', 'mp3', 'm4a', 'aac', 'wav', 'mp4', 'webm'
        ],
      );
      if (f == null) return;
      final size = await f.length() ?? 0;
      if (size > _maxUploadBytes) {
        _toast('File is larger than 25MB.', error: true);
        return;
      }
      final dot = f.name.lastIndexOf('.');
      final ext = dot >= 0 ? f.name.substring(dot + 1).toLowerCase() : '';
      const mimes = {
        'opus': 'audio/ogg',
        'ogg': 'audio/ogg',
        'mp3': 'audio/mp3',
        'wav': 'audio/wav',
        'webm': 'audio/webm',
      };
      final mime = mimes[ext] ?? 'audio/mp4'; // m4a / aac / mp4
      await _process(() async {
        final bytes = await f.readAsBytes();
        return VoiceOrderService.processAudio(
          base64Encode(bytes),
          mime: mime,
          route: _voiceRoute,
          retailerId: _selectedRetailer?.retailerId,
        );
      });
    } catch (e, st) {
      DebugLog.error('voice_order_pick_file', e, st);
      _toast('Could not open the file.', error: true);
    }
  }

  /// Runs an API job that returns a draft, with shared loading + error UI.
  Future<void> _process(Future<VoiceDraft> Function() job) async {
    if (!mounted) return;
    setState(() => _processing = true);
    try {
      _applyDraft(await job());
    } on ApiException catch (e) {
      _toast(e.message, error: true);
    } catch (e, st) {
      DebugLog.error('voice_order', e, st);
      _toast('Could not process the order. Please try again.', error: true);
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  /* ------------------------------- draft ------------------------------- */

  void _applyDraftValues(VoiceDraft d) {
    _items
      ..clear()
      ..addAll(d.items);
    _mergeDuplicates();
    _transcript = d.transcript;
    _notes = d.notes;
    _notesCtrl.text = d.notes;
    _total = _lines.fold<double>(0, (a, e) => a + e.quantity * e.price);

    if (widget.isSalesman) {
      if (d.paymentMethod.isNotEmpty) {
        final match = _paymentMethods.firstWhere(
          (m) => m.toLowerCase() == d.paymentMethod.trim().toLowerCase(),
          orElse: () => '',
        );
        if (match.isNotEmpty) _selectedPaymentMethod = match;
      }
      if (_selectedRetailer == null &&
          (d.retailerId > 0 || d.retailerName.trim().isNotEmpty)) {
        SalesmanAddress? matched;
        if (d.retailerId > 0) {
          for (final r in _retailers) {
            if (r.retailerId == d.retailerId) {
              matched = r;
              break;
            }
          }
        }
        if (matched == null && d.retailerName.trim().isNotEmpty) {
          final needle = d.retailerName.trim().toLowerCase();
          for (final r in _retailers) {
            if (r.shopName.toLowerCase().contains(needle) ||
                r.ownerName.toLowerCase().contains(needle)) {
              matched = r;
              break;
            }
          }
        }
        if (matched != null) {
          _selectedRetailer = matched;
        } else if (d.retailerId > 0) {
          _selectedRetailer = SalesmanAddress(
            retailerId: d.retailerId,
            shopName: d.retailerName.isNotEmpty
                ? d.retailerName
                : 'Retailer #${d.retailerId}',
            ownerName: '',
            contactNumber: '',
            fullAddress: '',
            areaLocality: '',
            city: '',
            state: '',
            pincode: '',
            latitude: 0,
            longitude: 0,
            outletType: '',
            finalStatus: '',
            tlReviewStatus: '',
          );
        }
      }
    }
  }

  void _applyDraft(VoiceDraft d) {
    if (!mounted) return;
    if (d.items.isEmpty) {
      if (widget.isSalesman) {
        setState(() => _applyDraftValues(d));
      }
      final msg = d.transcript.trim().isNotEmpty
          ? 'Heard: "${d.transcript.trim()}" — No matching products found.'
          : 'No products found in the order. Please try again.';
      _toast(msg, error: true);
      return;
    }
    setState(() => _applyDraftValues(d));
  }

  void _reset() {
    _debounce?.cancel();
    setState(() {
      _items.clear();
      _notes = '';
      _notesCtrl.clear();
      _total = 0;
      _transcript = '';
    });
  }

  /// Total = sum of qty x price of matched lines. No coupons / schemes.
  void _recalcTotal() {
    final t = _lines.fold<double>(0, (a, e) => a + e.quantity * e.price);
    if (!mounted) return;
    setState(() => _total = t);
  }

  /// Same product on more than one line -> one line, quantities added.
  /// Unmatched lines stay as they are.
  void _mergeDuplicates() {
    final first = <int, VoiceItem>{};
    final out = <VoiceItem>[];
    for (final it in _items) {
      if (!it.isMatched) {
        out.add(it);
        continue;
      }
      final keep = first[it.productId];
      if (keep == null) {
        first[it.productId] = it;
        out.add(it);
      } else {
        keep.quantity = (keep.quantity + it.quantity).clamp(1, 100000);
      }
    }
    _items
      ..clear()
      ..addAll(out);
  }

  void _changeQty(VoiceItem it, int delta) {
    final next = it.quantity + delta;
    if (next < 1 || next > 9999) return;
    HapticFeedback.selectionClick();
    setState(() => it.quantity = next);
    _recalcTotal();
  }

  void _remove(VoiceItem it) {
    setState(() => _items.remove(it));
    if (_items.isEmpty) {
      _reset();
    } else {
      _recalcTotal();
    }
  }

  Future<VoiceProduct?> _pickProduct() => showModalBottomSheet<VoiceProduct>(
        context: context,
        isScrollControlled: true,
        backgroundColor: _navy,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        builder: (_) => _ProductSearchSheet(
          route: _voiceRoute,
          retailerId: _selectedRetailer?.retailerId,
          onSearch: widget.onSearchProducts,
        ),
      );

  Future<SalesmanAddress?> _pickRetailer() async {
    if (_retailers.isEmpty) {
      await _loadSalesmanContext();
    }
    if (!mounted) return null;
    if (_retailers.isEmpty) {
      _toast('No assigned retailers found.', error: true);
      return null;
    }
    final picked = await showModalBottomSheet<SalesmanAddress>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _navy,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _SalesmanVoiceRetailerSheet(
        retailers: _retailers,
        selectedId: _selectedRetailer?.retailerId,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _selectedRetailer = picked);
    }
    return picked;
  }

  Future<void> _assign(VoiceItem it) async {
    final p = await _pickProduct();
    if (p == null || !mounted) return;
    setState(() {
      it.assign(p);
      _mergeDuplicates();
    });
    _recalcTotal();
  }

  Future<void> _addProduct() async {
    final p = await _pickProduct();
    if (p == null || !mounted) return;
    for (final e in _items) {
      if (e.productId == p.id) {
        _changeQty(e, 1);
        return;
      }
    }
    setState(() => _items.add(VoiceItem.fromProduct(p)));
    _recalcTotal();
  }

  /// Retailer / Distributor: saves lines to cart and opens CartScreen.
  /// Salesman: confirms / places retailer order.
  Future<void> _save() async {
    final lines = _lines;
    if (lines.isEmpty || _busy) return;
    if (widget.isSalesman) {
      await _saveSalesmanOrder(lines);
      return;
    }
    if (widget.isDistributor) {
      await _saveDistributorOrder(lines);
      return;
    }
    setState(() => _busy = true);
    try {
      final res = widget.onConfirmRetailerOrder != null
          ? await widget.onConfirmRetailerOrder!(lines)
          : await VoiceOrderService.confirmRetailerOrder(lines);
      if (!mounted) return;
      RetailerService.invalidateCatalogCache();
      CatalogTabState.cartCountNotifier.value =
          res.cartItemsCount > 0 ? res.cartItemsCount : lines.length;
      LiveRefresh.bump();
      setState(() {
        _busy = false;
        _orderConfirmed = true;
      });
      HapticFeedback.lightImpact();
      final msg =
          res.message.trim().isNotEmpty ? res.message.trim() : 'Added to Cart';
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder:
              widget.cartScreenBuilder ?? (_) => CartScreen(initialMessage: msg),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(e.message, error: true);
    } catch (e, st) {
      DebugLog.error('retailer_voice_confirm', e, st);
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('Could not add items to cart. Please try again.', error: true);
    }
  }

  Future<void> _saveDistributorOrder(List<VoiceItem> lines) async {
    setState(() => _busy = true);
    try {
      final res = widget.onConfirmDistributorOrder != null
          ? await widget.onConfirmDistributorOrder!(lines)
          : await VoiceOrderService.confirmDistributorOrder(
              lines,
              orderNotes: _notesCtrl.text.trim(),
              transcript: _transcript,
            );
      if (!mounted) return;
      LiveRefresh.bump();
      setState(() {
        _busy = false;
        _orderConfirmed = true;
      });
      HapticFeedback.lightImpact();
      if (res.isOrderPlaced) {
        final closeAfter = await _showDistributorSuccessDialog(res, lines.length);
        if (!mounted) return;
        if (closeAfter == true) {
          Navigator.of(context).pop(true);
        } else {
          _reset();
        }
        return;
      }
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: widget.distributorCartScreenBuilder ??
              (_) => const DistributorCartScreen(),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(e.message, error: true);
    } catch (e, st) {
      DebugLog.error('distributor_voice_confirm', e, st);
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('Could not process voice order. Please try again.', error: true);
    }
  }

  Future<bool?> _showDistributorSuccessDialog(
    DistributorVoiceConfirmResult res,
    int lineCount,
  ) {
    final displayTotal = res.totalAmount > 0 ? res.totalAmount : _total;
    final displayItems = res.itemsCount > 0 ? res.itemsCount : lineCount;

    Widget row(String label, String value, {bool highlight = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  color: highlight ? Colors.white : _slate,
                  fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: highlight ? 15 : 13,
                    fontWeight: FontWeight.w700,
                    color: highlight ? const Color(0xFF34D399) : Colors.white,
                  ),
                ),
              ),
            ],
          ),
        );

    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: _navy,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0x3338BDF8)),
        ),
        contentPadding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: const BoxDecoration(
                color: Color(0x2610B981),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: Color(0xFF34D399),
                size: 34,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Voice Order Placed!',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              res.message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _slate),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _bg1,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x2638BDF8)),
              ),
              child: Column(
                children: [
                  if (res.orderNumber.isNotEmpty)
                    row('Order No.', res.orderNumber),
                  row('Items', '$displayItems lines'),
                  if (res.status.isNotEmpty) row('Status', res.status),
                  const Divider(height: 16, color: Color(0x2638BDF8)),
                  row('Total Amount', _inr(displayTotal), highlight: true),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _sky,
                    side: const BorderSide(color: Color(0x6638BDF8)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('New Order'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Done',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _saveSalesmanOrder(List<VoiceItem> lines) async {
    var retailer = _selectedRetailer;
    if (retailer == null) {
      _toast('Please select a retailer first.', error: true);
      retailer = await _pickRetailer();
      if (retailer == null || !mounted) return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final confirmFn = widget.onConfirmSalesmanOrder;
      final res = confirmFn != null
          ? await confirmFn(
              retailerId: retailer.retailerId,
              items: lines,
              paymentMethod: _selectedPaymentMethod,
              orderNotes: _notesCtrl.text.trim(),
              transcript: _transcript,
              retailer: retailer,
            )
          : await VoiceOrderService.confirmSalesmanOrder(
              retailerId: retailer.retailerId,
              items: lines,
              paymentMethod: _selectedPaymentMethod,
              orderNotes: _notesCtrl.text.trim(),
              transcript: _transcript,
              retailer: retailer,
            );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _orderConfirmed = true;
      });
      HapticFeedback.lightImpact();
      if (res.isOrderPlaced) {
        final closeAfter = await _showSalesmanSuccessDialog(res, retailer, lines.length);
        if (!mounted) return;
        if (closeAfter == true) {
          Navigator.of(context).pop(true);
        } else {
          _reset();
        }
      } else {
        _toast(res.message, duration: const Duration(milliseconds: 2500));
        _reset();
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(e.message, error: true);
    } catch (e, st) {
      DebugLog.error('salesman_voice_confirm', e, st);
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('Could not confirm voice order. Please try again.', error: true);
    }
  }

  Future<bool?> _showSalesmanSuccessDialog(
    SalesmanVoiceConfirmResult res,
    SalesmanAddress retailer,
    int lineCount,
  ) {
    final displayRetailer = res.retailerName.isNotEmpty
        ? res.retailerName
        : (retailer.shopName.isNotEmpty
            ? retailer.shopName
            : (retailer.ownerName.isNotEmpty
                ? retailer.ownerName
                : 'Retailer #${retailer.retailerId}'));
    final displayTotal = res.totalAmount > 0 ? res.totalAmount : _total;
    final displayItems = res.itemsCount > 0 ? res.itemsCount : lineCount;
    final displayPayment = res.paymentMethod.isNotEmpty
        ? res.paymentMethod
        : _selectedPaymentMethod;

    Widget row(String label, String value, {bool highlight = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  color: highlight ? Colors.white : _slate,
                  fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: highlight ? 15 : 13,
                    fontWeight: FontWeight.w700,
                    color: highlight ? const Color(0xFF34D399) : Colors.white,
                  ),
                ),
              ),
            ],
          ),
        );

    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: _navy,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0x3338BDF8)),
        ),
        contentPadding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: const BoxDecoration(
                color: Color(0x2610B981),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: Color(0xFF34D399),
                size: 34,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Voice Order Placed!',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              res.message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _slate),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _bg1,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x2638BDF8)),
              ),
              child: Column(
                children: [
                  if (res.orderNumber.isNotEmpty)
                    row('Order No.', res.orderNumber),
                  row('Retailer', displayRetailer),
                  row('Items', '$displayItems lines'),
                  if (displayPayment.isNotEmpty) row('Payment', displayPayment),
                  if (res.status.isNotEmpty) row('Status', res.status),
                  const Divider(height: 16, color: Color(0x2638BDF8)),
                  row('Total Amount', _inr(displayTotal), highlight: true),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _sky,
                    side: const BorderSide(color: Color(0x6638BDF8)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('New Order'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Done',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _close() async {
    if (_recording) await _cancelRecording();
    if (mounted) Navigator.of(context).maybePop(_orderConfirmed);
  }

  /* -------------------------------- UI -------------------------------- */

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: PopScope(
        canPop: !_recording,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _cancelRecording();
        },
        child: Scaffold(
          backgroundColor: _bg1,
          resizeToAvoidBottomInset: true,
          body: Container(
            width: double.infinity,
            height: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [_bg1, _bg2, _bg3],
                stops: [0, 0.5, 1],
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  _header(),
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                          20, 20, 20, _hasResult ? 16 : 32),
                      children: [
                        _avatar(_hasResult ? 96 : 150),
                        const SizedBox(height: 16),
                        _speechPill(),
                        if (widget.isSalesman) ...[
                          const SizedBox(height: 16),
                          _salesmanRetailerCard(),
                        ],
                        const SizedBox(height: 14),
                        const Text(
                          'How can I help you today?',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 16,
                              color: Color(0xFFCBD5E1),
                              letterSpacing: 0.3),
                        ),
                        const SizedBox(height: 22),
                        _statusPill(),
                        const SizedBox(height: 22),
                        _micRow(),
                        const SizedBox(height: 14),
                        _tapAndTimer(),
                        const SizedBox(height: 18),
                        _uploadButton(),
                        if (_hasResult) ..._resultSection(),
                      ],
                    ),
                  ),
                  if (_hasResult) _bottomBar(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /* ----------------------------- header ----------------------------- */

  Widget _header() {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          color: const Color(0xD9020716), // rgba(2,7,22,.85)
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.smart_toy_rounded, color: _cyan, size: 30),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text.rich(
                          TextSpan(children: [
                            TextSpan(
                                text: 'ORDER',
                                style: TextStyle(color: Colors.white)),
                            TextSpan(
                                text: 'BOX', style: TextStyle(color: _blue)),
                          ]),
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.6,
                            height: 1.05,
                          ),
                        ),
                        const Text(
                          'by Ozie',
                          style: TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: _cyan,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _close,
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.only(top: 6),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Color(0x3300B0FF))),
                ),
                child: Text(
                  widget.isSalesman
                      ? '— AI VOICE ORDERING AGENT FOR SALESMEN —'
                      : (widget.isDistributor
                          ? '— AI VOICE ORDERING AGENT FOR DISTRIBUTORS —'
                          : '— AI VOICE ORDERING AGENT FOR RETAILERS —'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 9.5,
                    letterSpacing: 1.4,
                    color: _slate,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /* ----------------------------- avatar ----------------------------- */

  Widget _avatar(double size) {
    final outer = size + 26;
    return Center(
      child: AnimatedSize(
        duration: const Duration(milliseconds: 300),
        child: SizedBox(
          width: outer,
          height: outer,
          child: Stack(
            alignment: Alignment.center,
            children: [
              RotationTransition(
                turns: _spin,
                child: CustomPaint(
                  size: Size(outer, outer),
                  painter: _RingPainter(),
                ),
              ),
              AnimatedBuilder(
                animation: _pulse,
                builder: (_, child) => Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: Border.all(color: _cyan, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: _cyan.withValues(alpha: 0.35 + 0.45 * _pulse.value),
                        blurRadius: 18 + 22 * _pulse.value,
                      ),
                    ],
                  ),
                  child: child,
                ),
                child: Padding(
                  padding: EdgeInsets.all(size * 0.1),
                  child: ClipOval(child: _micImage(size * 0.8)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _micImage(double d) => Image.asset(
        'assets/images/Voicechat-icons.png',
        width: d,
        height: d,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) =>
            Icon(Icons.mic_rounded, color: _blue, size: d * 0.5),
      );

  Widget _speechPill() {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [
            BoxShadow(
                color: Color(0x4000B0FF), blurRadius: 24, offset: Offset(0, 6)),
          ],
        ),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Hi! I’m Ozie 👋',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF020617)),
            ),
            SizedBox(height: 2),
            Text(
              'Your Voice Agent',
              style: TextStyle(fontSize: 14, color: Color(0xFF334155)),
            ),
          ],
        ),
      ),
    );
  }

  /* ------------------------------ voice ------------------------------ */

  Widget _statusPill() {
    final String msg;
    if (_processing) {
      msg = 'Ozie is understanding your order…';
    } else if (_recording) {
      msg = 'Listening… tap the microphone again to stop';
    } else {
      msg = 'Tap the microphone and speak your order clearly (Hindi / Hinglish / English)';
    }
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xE60F172A),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0x2638BDF8)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _processing
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: _sky),
                  )
                : Icon(
                    _recording ? Icons.graphic_eq_rounded : Icons.mic_none_rounded,
                    size: 16,
                    color: _sky,
                  ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                msg,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: _slate, height: 1.35),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _eqBars({required bool mirror}) {
    return SizedBox(
      height: 52,
      child: AnimatedBuilder(
        animation: _wave,
        builder: (_, _) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: List.generate(4, (i) {
              final idx = mirror ? 3 - i : i;
              final phase = (_wave.value + idx * 0.18) % 1.0;
              final s = math.sin(phase * 2 * math.pi).abs();
              final amp = _recording ? 36.0 : 8.0;
              return Container(
                width: 4,
                height: 10 + amp * s,
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFA855F7), _cyan],
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }

  Widget _micRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _eqBars(mirror: false),
        const SizedBox(width: 20),
        GestureDetector(
          onTap: _processing
              ? null
              : (_recording ? _stopAndProcess : _startRecording),
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (_, child) => Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(
                  colors: [_blue, Color(0xFF0040B0)],
                ),
                border: Border.all(color: _sky, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: _sky.withValues(
                        alpha: (_recording ? 0.45 : 0.28) + 0.4 * _pulse.value),
                    blurRadius: 16 + 22 * _pulse.value,
                    spreadRadius: 1 + 3 * _pulse.value,
                  ),
                ],
              ),
              child: child,
            ),
            child: Center(
              child: _processing
                  ? const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.5, color: Colors.white),
                    )
                  : Icon(
                      _recording ? Icons.stop_rounded : Icons.mic_rounded,
                      color: Colors.white,
                      size: 38,
                    ),
            ),
          ),
        ),
        const SizedBox(width: 20),
        _eqBars(mirror: true),
      ],
    );
  }

  Widget _tapAndTimer() {
    return Column(
      children: [
        Text(
          _recording ? '👆 Tap to stop' : '👆 Tap to speak',
          style: const TextStyle(fontSize: 14, color: _slate),
        ),
        const SizedBox(height: 6),
        Text(
          '⏱️ ${_mmss(_seconds)}',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: _sky,
            letterSpacing: 1,
            shadows: [Shadow(color: _sky, blurRadius: 12)],
          ),
        ),
      ],
    );
  }

  Widget _uploadButton() {
    return Column(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: (_processing || _recording) ? null : _pickAudioFile,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0x1AFFFFFF),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0x33FFFFFF)),
              ),
              child: const Text(
                '☁️  Upload Voice Note',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'WhatsApp voice notes supported (.opus, .ogg, .mp3, max 25MB)',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: _slate),
        ),
      ],
    );
  }

  /* ------------------------------- result ------------------------------- */

  Widget _salesmanRetailerCard() {
    final r = _selectedRetailer;
    final title = r == null
        ? ''
        : (r.shopName.isNotEmpty
            ? r.shopName
            : (r.ownerName.isNotEmpty
                ? r.ownerName
                : 'Retailer #${r.retailerId}'));
    final sub = r == null
        ? ''
        : [
            if (r.ownerName.isNotEmpty && r.ownerName != title) r.ownerName,
            if (r.city.isNotEmpty) r.city,
            if (r.contactNumber.isNotEmpty) r.contactNumber,
          ].join(' · ');

    return Material(
      color: const Color(0xE60F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: r == null
              ? const Color(0x4038BDF8)
              : const Color(0x9938BDF8),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _busy || _processing ? null : _pickRetailer,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0x2600B0FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.storefront_rounded,
                  color: _sky,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r == null ? 'Retailer / Outlet' : title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      r == null
                          ? (_loadingRetailers
                              ? 'Loading assigned retailers...'
                              : 'Tap to select retailer or outlet')
                          : (sub.isNotEmpty ? sub : 'Assigned outlet'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: _slate,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                r == null ? 'Select' : 'Change',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: _sky,
                ),
              ),
              const SizedBox(width: 2),
              const Icon(Icons.chevron_right_rounded, size: 18, color: _sky),
            ],
          ),
        ),
      ),
    );
  }

  Widget _salesmanPaymentAndNotesCard() {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xE60F172A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x3338BDF8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.payments_outlined, size: 18, color: _cyan),
              SizedBox(width: 8),
              Text(
                'Payment & Notes',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _paymentMethods.map((method) {
              final selected = _selectedPaymentMethod == method;
              return Material(
                color: selected
                    ? const Color(0x3300B0FF)
                    : const Color(0xFF020716),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: selected ? _sky : const Color(0x3394A3B8),
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _selectedPaymentMethod = method),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (selected) ...[
                          const Icon(Icons.check_rounded, size: 14, color: _sky),
                          const SizedBox(width: 5),
                        ],
                        Text(
                          method,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w600,
                            color: selected ? _sky : const Color(0xFFCBD5E1),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notesCtrl,
            minLines: 2,
            maxLines: 3,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            cursorColor: _cyan,
            decoration: InputDecoration(
              hintText: 'Order notes or delivery remarks (optional)...',
              hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
              filled: true,
              fillColor: _bg1,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0x3338BDF8)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0x3338BDF8)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _sky),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _resultSection() {
    final unmatched = _items.where((e) => !e.isMatched).length;
    return [
      const SizedBox(height: 22),
      Row(
        children: [
          const Icon(Icons.shopping_cart_outlined, color: _cyan, size: 18),
          const SizedBox(width: 8),
          const Text('Your voice order',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800)),
          const Spacer(),
          TextButton(
            onPressed: _reset,
            child: const Text('Clear', style: TextStyle(color: _slate)),
          ),
        ],
      ),
      if (_transcript.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0x1A38BDF8),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0x3338BDF8)),
          ),
          child: Text(
            'Heard: "$_transcript"',
            style: const TextStyle(
              fontSize: 12,
              fontStyle: FontStyle.italic,
              color: Color(0xFFCBD5E1),
            ),
          ),
        ),
      if (_notes.isNotEmpty && !widget.isSalesman)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('Note: $_notes',
              style: const TextStyle(fontSize: 12, color: _slate)),
        ),
      if (unmatched > 0)
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0x26FF8A00),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0x66FF8A00)),
          ),
          child: Text(
            '$unmatched item${unmatched > 1 ? 's' : ''} could not be matched. Tap "Choose product" to fix.',
            style: const TextStyle(fontSize: 12.5, color: Color(0xFFFDBA74)),
          ),
        ),
      for (final it in _items) _lineCard(it),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _addProduct,
          icon: const Icon(Icons.add_rounded, color: _sky),
          label: const Text('Add product',
              style: TextStyle(color: _sky, fontWeight: FontWeight.w700)),
        ),
      ),
      if (widget.isSalesman) _salesmanPaymentAndNotesCard(),
    ];
  }

  Widget _thumb(VoiceItem it) {
    final url = it.imageUrl;
    final placeholder = Container(
      width: 60,
      height: 60,
      color: const Color(0xFFF1F5F9),
      child: const Icon(Icons.liquor_rounded, color: Color(0xFF94A3B8), size: 28),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: url.startsWith('http')
          ? Image.network(
              url,
              width: 60,
              height: 60,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => placeholder,
            )
          : placeholder,
    );
  }

  Widget _badge(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(t,
            style: const TextStyle(
                fontSize: 11,
                color: Color(0xFF475569),
                fontWeight: FontWeight.w600)),
      );

  Widget _lineCard(VoiceItem it) {
    final ok = it.isMatched;
    final badges = <String>[
      if (it.packingType.isNotEmpty) it.packingType,
      if (it.unitSize.isNotEmpty) it.unitSize,
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: ok ? null : Border.all(color: const Color(0xFFFF8A00), width: 1.5),
        boxShadow: const [
          BoxShadow(
              color: Color(0x40000000), blurRadius: 15, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _thumb(it),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      it.displayName.isEmpty ? 'Unknown item' : it.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A)),
                    ),
                    if (ok && it.spoken.isNotEmpty && it.spoken != it.name)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text('You said: ${it.spoken}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11.5,
                                fontStyle: FontStyle.italic,
                                color: Color(0xFF64748B))),
                      ),
                    if (!ok && it.spoken.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text('Couldn’t match "${it.spoken}"',
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFFB45309))),
                      ),
                    if (ok && badges.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [for (final b in badges) _badge(b)],
                        ),
                      ),
                  ],
                ),
              ),
              InkWell(
                onTap: () => _remove(it),
                borderRadius: BorderRadius.circular(20),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close_rounded,
                      size: 20, color: Color(0xFF94A3B8)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (!ok)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => _assign(it),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _ocean,
                  side: const BorderSide(color: _ocean),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Choose product'),
              ),
            )
          else
            Row(
              children: [
                _stepper(it),
                TextButton(
                  onPressed: () => _assign(it),
                  style: TextButton.styleFrom(
                      foregroundColor: _ocean,
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 8)),
                  child: const Text('Change', style: TextStyle(fontSize: 12)),
                ),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${_inr(it.price)} / case',
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: _teal)),
                    Text('Total ${_inr(it.quantity * it.price)}',
                        style: const TextStyle(
                            fontSize: 11.5, color: Color(0xFF64748B))),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _stepper(VoiceItem it) {
    Widget btn(IconData i, VoidCallback onTap) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(i, size: 18, color: _ocean),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _ocean, width: 1.4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(Icons.remove_rounded, () => _changeQty(it, -1)),
          SizedBox(
            width: 32,
            child: Text('${it.quantity}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A))),
          ),
          btn(Icons.add_rounded, () => _changeQty(it, 1)),
        ],
      ),
    );
  }

  /* ----------------------------- bottom bar ----------------------------- */

  Widget _bottomBar() {
    final count = _lines.length;
    final canSave = count > 0 && !_busy;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00020716), Color(0xFF020716)],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text('$count item${count == 1 ? '' : 's'} • Total',
                    style: const TextStyle(fontSize: 13, color: _slate),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
              Flexible(
                child: Text(_inr(_total),
                    style: const TextStyle(
                        fontSize: 20,
                        color: Colors.white,
                        fontWeight: FontWeight.w900),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: _gradBtn(
              widget.isSalesman ? 'Place Order' : 'Add to Cart',
              const [Color(0xFF059669), Color(0xFF047857)],
              canSave ? _save : null,
              glow: true,
              loading: _busy,
            ),
          ),
        ],
      ),
    );
  }

  Widget _gradBtn(String label, List<Color> colors, VoidCallback? onTap,
      {bool glow = false, bool loading = false}) {
    return Opacity(
      opacity: onTap == null && !loading ? 0.5 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: loading ? null : onTap,
          child: Ink(
            height: 50,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: LinearGradient(colors: colors),
              boxShadow: glow
                  ? const [
                      BoxShadow(color: Color(0x6600B0FF), blurRadius: 16),
                    ]
                  : null,
            ),
            child: Center(
              child: loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(label,
                            maxLines: 1,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w800)),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Thin rotating cyan ring around the avatar.
class _RingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(
        colors: [Color(0x0000B0FF), Color(0xFF38BDF8), Color(0x0000B0FF)],
        stops: [0.0, 0.5, 1.0],
      ).createShader(rect);
    canvas.drawArc(rect.deflate(1), 0, math.pi * 2, false, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Bottom sheet: catalog search via action=search_products.
class _ProductSearchSheet extends StatefulWidget {
  final String route;
  final int? retailerId;
  final Future<List<VoiceProduct>> Function(String query)? onSearch;

  const _ProductSearchSheet({
    required this.route,
    this.retailerId,
    this.onSearch,
  });

  @override
  State<_ProductSearchSheet> createState() => _ProductSearchSheetState();
}

class _ProductSearchSheetState extends State<_ProductSearchSheet> {
  final TextEditingController _q = TextEditingController();
  Timer? _debounce;
  List<VoiceProduct> _results = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(v));
  }

  Future<void> _search(String q) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final trimmed = q.trim();
      final r = widget.onSearch != null
          ? await widget.onSearch!(trimmed)
          : await VoiceOrderService.searchProducts(
              trimmed,
              route: widget.route,
              retailerId: widget.retailerId,
            );
      if (!mounted || q != _q.text) return; // stale response
      setState(() {
        _results = r;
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

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height * 0.75;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: h,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0x4D94A3B8),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _q,
                autofocus: true,
                onChanged: _onChanged,
                style: const TextStyle(color: Colors.white),
                cursorColor: const Color(0xFF00B0FF),
                decoration: InputDecoration(
                  hintText: 'Search products',
                  hintStyle: const TextStyle(color: Color(0xFF64748B)),
                  prefixIcon:
                      const Icon(Icons.search_rounded, color: Color(0xFF94A3B8)),
                  filled: true,
                  fillColor: const Color(0xFF020716),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0x6600B0FF)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0x6600B0FF)),
                  ),
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Text(_error!,
                              style: const TextStyle(color: Color(0xFF94A3B8))))
                      : _results.isEmpty
                          ? const Center(
                              child: Text('No products found',
                                  style: TextStyle(color: Color(0xFF94A3B8))))
                          : ListView.separated(
                              itemCount: _results.length,
                              separatorBuilder: (_, _) => const Divider(
                                  height: 1, color: Color(0x1FFFFFFF)),
                              itemBuilder: (_, i) {
                                final p = _results[i];
                                return ListTile(
                                  title: Text(p.name,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600)),
                                  subtitle: Text(
                                    [
                                      if (p.brand.isNotEmpty) p.brand,
                                      if (p.unitSize.isNotEmpty) p.unitSize,
                                    ].join(' • '),
                                    style: const TextStyle(
                                        color: Color(0xFF94A3B8)),
                                  ),
                                  trailing: Text(
                                    '₹${p.price.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                        color: Color(0xFF38BDF8),
                                        fontWeight: FontWeight.w700),
                                  ),
                                  onTap: () => Navigator.of(context).pop(p),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dark cyber-navy retailer picker sheet for Salesman Voice Order.
class _SalesmanVoiceRetailerSheet extends StatefulWidget {
  final List<SalesmanAddress> retailers;
  final int? selectedId;

  const _SalesmanVoiceRetailerSheet({
    required this.retailers,
    this.selectedId,
  });

  @override
  State<_SalesmanVoiceRetailerSheet> createState() =>
      _SalesmanVoiceRetailerSheetState();
}

class _SalesmanVoiceRetailerSheetState
    extends State<_SalesmanVoiceRetailerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.retailers
        : widget.retailers.where((r) {
            return r.shopName.toLowerCase().contains(q) ||
                r.ownerName.toLowerCase().contains(q) ||
                r.city.toLowerCase().contains(q) ||
                r.contactNumber.toLowerCase().contains(q) ||
                '${r.retailerId}'.contains(q);
          }).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0x4D94A3B8),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Select Retailer',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                style: const TextStyle(color: Colors.white),
                cursorColor: const Color(0xFF00B0FF),
                decoration: InputDecoration(
                  hintText: 'Search shop, owner, city or mobile...',
                  hintStyle: const TextStyle(color: Color(0xFF64748B)),
                  prefixIcon: const Icon(Icons.search_rounded,
                      color: Color(0xFF94A3B8)),
                  filled: true,
                  fillColor: const Color(0xFF020716),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0x6600B0FF)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0x6600B0FF)),
                  ),
                ),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Text(
                        'No matching retailers found.',
                        style: TextStyle(color: Color(0xFF94A3B8)),
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: Color(0x1FFFFFFF)),
                      itemBuilder: (_, i) {
                        final r = filtered[i];
                        final selected = r.retailerId == widget.selectedId;
                        final title = r.shopName.isNotEmpty
                            ? r.shopName
                            : (r.ownerName.isNotEmpty
                                ? r.ownerName
                                : 'Retailer #${r.retailerId}');
                        final sub = [
                          if (r.ownerName.isNotEmpty && r.ownerName != title)
                            r.ownerName,
                          if (r.city.isNotEmpty) r.city,
                          if (r.contactNumber.isNotEmpty) r.contactNumber,
                        ].join(' · ');
                        return ListTile(
                          onTap: () => Navigator.of(context).pop(r),
                          title: Text(
                            title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: sub.isEmpty
                              ? null
                              : Text(
                                  sub,
                                  style: const TextStyle(
                                      color: Color(0xFF94A3B8)),
                                ),
                          trailing: selected
                              ? const Icon(Icons.check_circle_rounded,
                                  color: Color(0xFF38BDF8))
                              : null,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}