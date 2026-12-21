import 'package:material_ui/material_ui.dart';

import '../../../core/api_client.dart';
import '../../../widgets/app_widgets.dart';
import '../core/distributor_cart_models.dart' show formatRupees;
import 'manage_models.dart';
import 'manage_service.dart';
import 'manage_widgets.dart';

/// Distributor -> Manage Payments -> Create Invoice.
/// GET/POST v1/distributor/create_invoice. Pops with `true` when created.
class CreateInvoiceScreen extends StatefulWidget {
  const CreateInvoiceScreen({super.key});

  @override
  State<CreateInvoiceScreen> createState() => _CreateInvoiceScreenState();
}

/// One invoice line. Price is editable, defaults to the product price.
class _Line {
  final InvoiceProduct product;
  final TextEditingController qty = TextEditingController(text: '1');
  final TextEditingController price;
  _Line(this.product)
      : price = TextEditingController(text: _fmt(product.price));

  int get q => int.tryParse(qty.text.trim()) ?? 0;
  double get p => double.tryParse(price.text.trim()) ?? 0;
  double get total => q * p;

  void dispose() {
    qty.dispose();
    price.dispose();
  }
}

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class _CreateInvoiceScreenState extends State<CreateInvoiceScreen> {
  static const _methods = ['Credit', 'Cash', 'UPI', 'Bank Transfer', 'Cheque'];
  static const _statuses = {
    'pending': 'Pending',
    'paid': 'Paid',
    'due': 'Due',
    'partially paid': 'Partially paid',
  };

  final _form = GlobalKey<FormState>();
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();
  final _pincode = TextEditingController();
  final _contact = TextEditingController();

  InvoiceFormData? _data;
  String? _loadError;
  bool _loading = true;
  bool _busy = false;
  bool _showAddress = false;

  InvoiceRetailer? _retailer;
  final List<_Line> _lines = [];
  DateTime _invoiceDate = DateTime.now();
  DateTime? _dueDate;
  DateTime? _paymentDate;
  String _method = 'Credit';
  String _status = 'pending';

  bool get _isCredit => _method == 'Credit';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_address, _city, _state, _pincode, _contact]) {
      c.dispose();
    }
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final d = await DistributorManageService.getInvoiceForm();
      if (!mounted) return;
      setState(() {
        _data = d;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.message;
        _loading = false;
      });
    } catch (e) {
      debugManage(e);
      if (!mounted) return;
      setState(() {
        _loadError = 'Could not load invoice form.';
        _loading = false;
      });
    }
  }

  double get _subtotal => _lines.fold(0.0, (a, l) => a + l.total);

  // ───────────── pickers ─────────────

  Future<T?> _pick<T>({
    required String title,
    required List<T> all,
    required String Function(T) label,
    String Function(T)? sub,
    required bool Function(T, String) match,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        var q = '';
        return StatefulBuilder(builder: (ctx, setM) {
          final list =
              all.where((e) => q.isEmpty || match(e, q.toLowerCase())).toList();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.75,
                child: Column(children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(4)),
                  ),
                  const SizedBox(height: 14),
                  Text(title,
                      style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          color: AppColors.text)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: TextField(
                      autofocus: false,
                      onChanged: (v) => setM(() => q = v.trim()),
                      decoration: InputDecoration(
                        hintText: 'Search',
                        prefixIcon: const Icon(Icons.search_rounded),
                        isDense: true,
                        filled: true,
                        fillColor: AppColors.inputBg,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: AppColors.border)),
                        enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: AppColors.border)),
                      ),
                    ),
                  ),
                  Expanded(
                    child: list.isEmpty
                        ? const Center(
                            child: Text('Nothing found.',
                                style: TextStyle(color: AppColors.muted)))
                        : ListView.separated(
                            itemCount: list.length,
                            separatorBuilder: (_, _) => const Divider(
                                height: 1, color: AppColors.border),
                            itemBuilder: (_, i) {
                              final e = list[i];
                              final s = sub?.call(e) ?? '';
                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 18, vertical: 2),
                                title: Text(label(e),
                                    style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.text)),
                                subtitle: s.isEmpty
                                    ? null
                                    : Text(s,
                                        style: const TextStyle(
                                            fontSize: 13,
                                            color: AppColors.muted)),
                                onTap: () => Navigator.of(ctx).pop(e),
                              );
                            },
                          ),
                  ),
                ]),
              ),
            ),
          );
        });
      },
    );
  }

  Future<void> _pickRetailer() async {
    final d = _data;
    if (d == null) return;
    final r = await _pick<InvoiceRetailer>(
      title: 'Select retailer',
      all: d.retailers,
      label: (e) => e.title,
      sub: (e) => e.subtitle,
      match: (e, q) =>
          e.name.toLowerCase().contains(q) ||
          e.shopName.toLowerCase().contains(q) ||
          e.mobile.contains(q),
    );
    if (r == null || !mounted) return;
    setState(() {
      _retailer = r;
      _address.text = r.address;
      _city.text = r.city;
      _state.text = r.state;
      _pincode.text = r.pincode;
      _contact.text = r.mobile;
    });
  }

  Future<void> _addProduct() async {
    final d = _data;
    if (d == null) return;
    final used = _lines.map((l) => l.product.id).toSet();
    final p = await _pick<InvoiceProduct>(
      title: 'Add product',
      all: d.products.where((e) => !used.contains(e.id)).toList(),
      label: (e) => e.name,
      sub: (e) => formatRupees(e.price),
      match: (e, q) => e.name.toLowerCase().contains(q),
    );
    if (p == null || !mounted) return;
    setState(() => _lines.add(_Line(p)));
  }

  Future<DateTime?> _date(DateTime? initial, {DateTime? first}) =>
      showDatePicker(
        context: context,
        initialDate: initial ?? DateTime.now(),
        firstDate: first ?? DateTime(2020),
        lastDate: DateTime(2100),
      );

  // ───────────── submit ─────────────

  Future<void> _submit() async {
    final r = _retailer;
    if (r == null) {
      showStatus(context, 'Select a retailer.', error: true);
      return;
    }
    if (!(_form.currentState?.validate() ?? false)) {
      showStatus(context, 'Please fix the highlighted fields.', error: true);
      return;
    }
    final valid = _lines.where((l) => l.q > 0).toList();
    if (valid.isEmpty) {
      showStatus(context, 'Add at least one product with quantity.',
          error: true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final inv = await DistributorManageService.createInvoice(
        retailerId: r.retailerId,
        salesmanId: r.salesmanId,
        items: [
          for (final l in valid)
            {'product_id': l.product.id, 'quantity': l.q, 'price': l.p},
        ],
        invoiceDate: _ymd(_invoiceDate),
        dueDate: _dueDate == null ? '' : _ymd(_dueDate!),
        paymentDate: _paymentDate == null ? '' : _ymd(_paymentDate!),
        paymentMethod: _method,
        paymentStatus: _isCredit ? 'pending' : _status,
        billAddress: _address.text,
        billCity: _city.text,
        billState: _state.text,
        billPincode: _pincode.text,
        billContact: _contact.text,
      );
      if (!mounted) return;
      await showManageSheet<void>(
        context,
        title: 'Invoice created',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(
            child: Container(
              width: 60,
              height: 60,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: const BoxDecoration(
                  color: _greenTint, shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, size: 34, color: _green),
            ),
          ),
          InfoRow('Invoice no.', inv.invoiceNumber),
          InfoRow('Retailer', inv.retailerName),
          InfoRow('Payment', '${inv.paymentMethod} · ${inv.paymentStatus}'),
          InfoRow('Total', formatRupees(inv.subtotal),
              color: AppColors.successText, bold: true),
          const SizedBox(height: 14),
          PrimaryBtn('Done', onPressed: () => Navigator.of(context).pop()),
        ]),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showStatus(context, e.message, error: true);
    } catch (e) {
      debugManage(e);
      if (!mounted) return;
      setState(() => _busy = false);
      showStatus(context, 'Could not create invoice.', error: true);
    }
  }

  // ───────────── UI bits ─────────────

  static const _blue = Color(0xFF2F6BFF);
  static const _blueTint = Color(0xFFE6EEFF);
  static const _green = Color(0xFF1CB87A);
  static const _greenTint = Color(0xFFE3F8EF);
  static const _amber = Color(0xFFB45309);
  static const _amberTint = Color(0xFFFFF1DC);
  static const _violet = Color(0xFF6D4AFF);
  static const _violetTint = Color(0xFFEEE9FF);
  static const _teal = Color(0xFF0E8FA0);
  static const _tealTint = Color(0xFFDFF5F8);

  static const _label = TextStyle(
      fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.muted);
  static const _value = TextStyle(
      fontSize: 14.5, fontWeight: FontWeight.w600, color: AppColors.text);

  InputDecoration _dec(String label, {String? prefix, Widget? suffixIcon}) {
    OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c, width: w));
    return InputDecoration(
      labelText: label,
      prefixText: prefix,
      suffixIcon: suffixIcon,
      labelStyle: _label,
      floatingLabelStyle: const TextStyle(
          fontSize: 13, fontWeight: FontWeight.w700, color: _blue),
      isDense: true,
      filled: true,
      fillColor: AppColors.inputBg,
      counterText: '',
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: b(AppColors.border),
      enabledBorder: b(AppColors.border),
      focusedBorder: b(_blue, 1.5),
      errorBorder: b(AppColors.dangerText),
      focusedErrorBorder: b(AppColors.dangerText, 1.5),
    );
  }

  /// White rounded card with a coloured icon chip + title.
  Widget _section({
    required IconData icon,
    required Color color,
    required Color tint,
    required String title,
    String? subtitle,
    Widget? trailing,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0F1E2A3B), blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
                color: tint, borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, color: color, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          color: AppColors.text)),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Text(subtitle,
                          style: const TextStyle(
                              fontSize: 12.5, color: AppColors.muted)),
                    ),
                ]),
          ),
          ?trailing,
        ]),
        const SizedBox(height: 16),
        child,
      ]),
    );
  }

  Widget _chip(String text, {Color? color, Color? tint, IconData? icon}) {
    final c = color ?? AppColors.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
          color: tint ?? AppColors.bg, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: c),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(text,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: c)),
        ),
      ]),
    );
  }

  Widget _avatar(String name, {double size = 44}) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: _blueTint, borderRadius: BorderRadius.circular(size / 3)),
        child: Text(name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
            style: TextStyle(
                fontSize: size * 0.42,
                fontWeight: FontWeight.w800,
                color: _blue)),
      );

  Widget _retailerCard() {
    final r = _retailer;
    if (r == null) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _busy ? null : _pickRetailer,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
          decoration: BoxDecoration(
            color: _blueTint.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _blue.withValues(alpha: 0.35)),
          ),
          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.person_search_rounded, color: _blue, size: 22),
            SizedBox(width: 10),
            Text('Select retailer',
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w700, color: _blue)),
          ]),
        ),
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _busy ? null : _pickRetailer,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.inputBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(children: [
          _avatar(r.title),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text)),
                  if (r.subtitle.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(r.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13, color: AppColors.muted)),
                    ),
                  if (r.salesmanName.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: _chip(r.salesmanName,
                          icon: Icons.badge_outlined,
                          color: _green,
                          tint: _greenTint),
                    ),
                ]),
          ),
          const SizedBox(width: 8),
          const Text('Change',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700, color: _blue)),
        ]),
      ),
    );
  }

  Widget _dateTile(String label, String value,
      {required VoidCallback onTap, VoidCallback? onClear}) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _busy ? null : onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          decoration: BoxDecoration(
            color: AppColors.inputBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: _label),
                    const SizedBox(height: 3),
                    Text(value.isEmpty ? 'Not set' : value,
                        style: value.isEmpty
                            ? _value.copyWith(color: AppColors.muted)
                            : _value),
                  ]),
            ),
            if (onClear != null && value.isNotEmpty)
              InkWell(
                  onTap: onClear,
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.close_rounded,
                        size: 18, color: AppColors.muted),
                  ))
            else
              const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.calendar_month_outlined,
                    size: 19, color: AppColors.muted),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _choiceChips<T>({
    required List<MapEntry<String, T>> options,
    required T value,
    required ValueChanged<T> onChanged,
  }) {
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final o in options)
        ChoiceChip(
          label: Text(o.key),
          selected: o.value == value,
          showCheckmark: false,
          onSelected: _busy ? null : (_) => onChanged(o.value),
          selectedColor: _blue,
          backgroundColor: AppColors.inputBg,
          side: BorderSide(
              color: o.value == value ? _blue : AppColors.border),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          labelStyle: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: o.value == value ? Colors.white : AppColors.text),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        ),
    ]);
  }

  Widget _stepBtn(IconData icon, VoidCallback? onTap) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: SizedBox(
          width: 38,
          height: 46,
          child: Icon(icon, size: 20, color: _blue),
        ),
      );

  Widget _lineCard(int index, _Line l) {
    return Container(
      margin: EdgeInsets.only(bottom: index == _lines.length - 1 ? 0 : 12),
      decoration: BoxDecoration(
        color: AppColors.inputBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              margin: const EdgeInsets.only(top: 1),
              decoration: BoxDecoration(
                  color: _greenTint, borderRadius: BorderRadius.circular(7)),
              child: Text('${index + 1}',
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _green)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(l.product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14.5,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text)),
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Remove',
              icon: const Icon(Icons.delete_outline_rounded,
                  color: AppColors.dangerText, size: 21),
              onPressed: _busy
                  ? null
                  : () => setState(() => _lines.removeAt(index).dispose()),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // qty stepper
            Container(
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _stepBtn(Icons.remove_rounded, () {
                  final n = l.q - 1;
                  if (n >= 1) setState(() => l.qty.text = '$n');
                }),
                SizedBox(
                  width: 44,
                  child: TextFormField(
                    controller: l.qty,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    maxLength: 6,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text),
                    decoration: const InputDecoration(
                      isDense: true,
                      counterText: '',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      errorStyle: TextStyle(fontSize: 0, height: 0),
                      filled: false,
                      contentPadding: EdgeInsets.symmetric(vertical: 14),
                    ),
                    validator: (v) =>
                        (int.tryParse((v ?? '').trim()) ?? 0) < 1 ? '' : null,
                  ),
                ),
                _stepBtn(Icons.add_rounded,
                    () => setState(() => l.qty.text = '${l.q + 1}')),
              ]),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 48,
                child: TextFormField(
                  controller: l.price,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: _value,
                  decoration: _dec('Price', prefix: '₹ ').copyWith(
                    errorStyle: const TextStyle(fontSize: 0, height: 0),
                  ),
                  validator: (v) =>
                      (double.tryParse((v ?? '').trim()) ?? -1) < 0 ? '' : null,
                ),
              ),
            ),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            color: _greenTint,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(13)),
          ),
          child: Row(children: [
            const Text('Amount',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.successText)),
            const Spacer(),
            Text(formatRupees(l.total),
                style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.successText)),
          ]),
        ),
      ]),
    );
  }

  Widget _productsBody() {
    if (_lines.isEmpty) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _busy ? null : _addProduct,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 24),
          decoration: BoxDecoration(
            color: AppColors.inputBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: const Column(children: [
            Icon(Icons.inventory_2_outlined, size: 32, color: AppColors.muted),
            SizedBox(height: 8),
            Text('No products added',
                style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text)),
            SizedBox(height: 2),
            Text('Tap to add your first product',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
          ]),
        ),
      );
    }
    return Column(children: [
      for (var i = 0; i < _lines.length; i++) _lineCard(i, _lines[i]),
      const SizedBox(height: 12),
      SizedBox(
        width: double.infinity,
        height: 46,
        child: OutlinedButton.icon(
          onPressed: _busy ? null : _addProduct,
          icon: const Icon(Icons.add_rounded, size: 20),
          label: const Text('Add another product',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          style: OutlinedButton.styleFrom(
            foregroundColor: _blue,
            side: BorderSide(color: _blue.withValues(alpha: 0.4)),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ),
    ]);
  }

  Widget _addressBody() {
    final summary = [_address.text, _city.text, _state.text, _pincode.text]
        .where((e) => e.trim().isNotEmpty)
        .join(', ');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (!_showAddress)
        Text(
            summary.isEmpty
                ? 'Taken from the retailer profile.'
                : summary,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 13.5, height: 1.35, color: AppColors.muted))
      else ...[
        TextFormField(
          controller: _address,
          minLines: 2,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          style: _value,
          decoration: _dec('Address'),
        ),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: TextFormField(
                  controller: _city,
                  textCapitalization: TextCapitalization.words,
                  style: _value,
                  decoration: _dec('City'))),
          const SizedBox(width: 10),
          Expanded(
              child: TextFormField(
                  controller: _state,
                  textCapitalization: TextCapitalization.words,
                  style: _value,
                  decoration: _dec('State'))),
        ]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: TextFormField(
                  controller: _pincode,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  style: _value,
                  decoration: _dec('Pincode'))),
          const SizedBox(width: 10),
          Expanded(
              child: TextFormField(
                  controller: _contact,
                  keyboardType: TextInputType.phone,
                  maxLength: 15,
                  style: _value,
                  decoration: _dec('Contact'))),
        ]),
      ],
    ]);
  }

  Widget _bottomBar(double pad) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
              color: Color(0x1A1E2A3B), blurRadius: 18, offset: Offset(0, -4)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad + 2, 12, pad + 2, 12),
          child: Row(children: [
            Expanded(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        '${_lines.length} item${_lines.length == 1 ? '' : 's'}',
                        style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted)),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(formatRupees(_subtotal),
                          style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                              color: AppColors.text)),
                    ),
                  ]),
            ),
            const SizedBox(width: 12),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: _busy ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: _blue,
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                icon: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.4, color: Colors.white))
                    : const Icon(Icons.check_circle_outline_rounded, size: 21),
                label: const Text('Create invoice',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_loadError != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_rounded,
                size: 40, color: AppColors.muted),
            const SizedBox(height: 10),
            Text(_loadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: AppColors.muted)),
            const SizedBox(height: 14),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _blue),
                onPressed: _load,
                child: const Text('Retry')),
          ]),
        ),
      );
    } else {
      body = Form(
        key: _form,
        onChanged: () => setState(() {}),
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(pad, 14, pad, 24),
          children: [
            _section(
              icon: Icons.storefront_rounded,
              color: _blue,
              tint: _blueTint,
              title: 'Retailer',
              subtitle: 'Who is this invoice for?',
              child: _retailerCard(),
            ),
            _section(
              icon: Icons.shopping_basket_outlined,
              color: _green,
              tint: _greenTint,
              title: 'Products',
              subtitle: _lines.isEmpty
                  ? 'Add items to bill'
                  : '${_lines.length} added',
              trailing: _lines.isEmpty
                  ? null
                  : _chip(formatRupees(_subtotal),
                      color: _green, tint: _greenTint),
              child: _productsBody(),
            ),
            _section(
              icon: Icons.event_note_rounded,
              color: _amber,
              tint: _amberTint,
              title: 'Invoice dates',
              child: Row(children: [
                _dateTile('Invoice date', _ymd(_invoiceDate), onTap: () async {
                  final d = await _date(_invoiceDate);
                  if (d != null) setState(() => _invoiceDate = d);
                }),
                const SizedBox(width: 10),
                _dateTile('Due date', _dueDate == null ? '' : _ymd(_dueDate!),
                    onClear: () => setState(() => _dueDate = null),
                    onTap: () async {
                  final d = await _date(_dueDate ?? _invoiceDate,
                      first: _invoiceDate);
                  if (d != null) setState(() => _dueDate = d);
                }),
              ]),
            ),
            _section(
              icon: Icons.account_balance_wallet_outlined,
              color: _violet,
              tint: _violetTint,
              title: 'Payment',
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Method', style: _label),
                    const SizedBox(height: 8),
                    _choiceChips<String>(
                      options: [for (final m in _methods) MapEntry(m, m)],
                      value: _method,
                      onChanged: (v) => setState(() => _method = v),
                    ),
                    const SizedBox(height: 16),
                    if (_isCredit)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _amberTint,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.info_outline_rounded,
                                  size: 18, color: _amber),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                    'Credit invoices stay Pending until payment is collected.',
                                    style: TextStyle(
                                        fontSize: 13,
                                        height: 1.3,
                                        color: _amber,
                                        fontWeight: FontWeight.w600)),
                              ),
                            ]),
                      )
                    else ...[
                      const Text('Status', style: _label),
                      const SizedBox(height: 8),
                      _choiceChips<String>(
                        options: [
                          for (final e in _statuses.entries)
                            MapEntry(e.value, e.key)
                        ],
                        value: _status,
                        onChanged: (v) => setState(() => _status = v),
                      ),
                      if (_status == 'paid' || _status == 'partially paid') ...[
                        const SizedBox(height: 14),
                        Row(children: [
                          _dateTile('Payment date',
                              _paymentDate == null ? '' : _ymd(_paymentDate!),
                              onClear: () =>
                                  setState(() => _paymentDate = null),
                              onTap: () async {
                            final d = await _date(_paymentDate);
                            if (d != null) setState(() => _paymentDate = d);
                          }),
                        ]),
                      ],
                    ],
                  ]),
            ),
            _section(
              icon: Icons.location_on_outlined,
              color: _teal,
              tint: _tealTint,
              title: 'Billing address',
              trailing: TextButton(
                onPressed: () => setState(() => _showAddress = !_showAddress),
                child: Text(_showAddress ? 'Done' : 'Edit',
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w800)),
              ),
              child: _addressBody(),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: manageAppBar(context, 'Create Invoice'),
      bottomNavigationBar:
          (_loading || _loadError != null) ? null : _bottomBar(pad),
      body: body,
    );
  }
}