import 'package:material_ui/material_ui.dart';

import '../../../core/api_client.dart';
import '../../../widgets/app_widgets.dart';
import 'manage_models.dart';
import 'manage_service.dart';
import 'manage_widgets.dart';

/// Add a retailer under this distributor (POST v1/distributor/retailers).
/// Pops with `true` when created.
class RetailerAddScreen extends StatefulWidget {
  const RetailerAddScreen({super.key});

  @override
  State<RetailerAddScreen> createState() => _RetailerAddScreenState();
}

class _RetailerAddScreenState extends State<RetailerAddScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _shop = TextEditingController();
  final _mobile = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();
  final _pincode = TextEditingController();
  final _gst = TextEditingController();
  final _pan = TextEditingController();
  final _creditLimit = TextEditingController();
  final _creditDays = TextEditingController();
  final _discount = TextEditingController();

  String _category = 'D';
  String _status = 'active';
  int? _salesmanId;
  List<SalesmanItem> _salesmen = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadSalesmen();
  }

  @override
  void dispose() {
    for (final c in [
      _name, _shop, _mobile, _email, _password, _address, _city, _state,
      _pincode, _gst, _pan, _creditLimit, _creditDays, _discount,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadSalesmen() async {
    try {
      final r = await DistributorManageService.getSalesmen(
          limit: 100, status: 'active');
      if (mounted) setState(() => _salesmen = r.items);
    } catch (_) {
      // salesman is optional; dropdown just stays empty
    }
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) {
      showStatus(context, 'Please fix the highlighted fields.', error: true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await DistributorManageService.createRetailer(
        name: _name.text,
        shopName: _shop.text,
        mobile: _mobile.text,
        email: _email.text,
        password: _password.text,
        address: _address.text,
        city: _city.text,
        state: _state.text,
        pincode: _pincode.text,
        gst: _gst.text,
        pan: _pan.text,
        category: _category,
        status: _status,
        creditLimit: double.tryParse(_creditLimit.text.trim()) ?? 0,
        creditDuration: int.tryParse(_creditDays.text.trim()) ?? 0,
        discount: double.tryParse(_discount.text.trim()) ?? 0,
        salesmanId: _salesmanId,
      );
      if (!mounted) return;
      showStatus(context, 'Retailer created.');
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showStatus(context, 'Could not create retailer.', error: true);
    }
  }

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 6, 2, 10),
        child: Text(t,
            style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.text)),
      );

  Widget _drop<T>(String label, T value, List<DropdownMenuItem<T>> items,
      ValueChanged<T?> onChanged) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<T>(
        initialValue: value,
        items: items,
        onChanged: _busy ? null : onChanged,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(fontSize: 13, color: AppColors.muted),
          isDense: true,
          filled: true,
          fillColor: AppColors.inputBg,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.pagePad;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: manageAppBar(context, 'Add Retailer'),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.card,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, 12, pad, 12),
            child: PrimaryBtn('Create retailer', busy: _busy, onPressed: _submit),
          ),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(pad, 14, pad, 24),
          children: [
            _title('Login & contact'),
            FormBox('Owner name', _name,
                required: true, caps: TextCapitalization.words),
            FormBox('Shop name', _shop, caps: TextCapitalization.words),
            FormBox('Mobile', _mobile,
                required: true,
                type: TextInputType.phone,
                maxLen: 15,
                extra: (t) => RegExp(r'^[0-9+()\-]{8,20}$').hasMatch(t)
                    ? null
                    : 'Enter a valid mobile number'),
            FormBox('Email', _email,
                type: TextInputType.emailAddress,
                extra: (t) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)
                    ? null
                    : 'Enter a valid email'),
            FormBox('Password', _password,
                required: true,
                obscure: true,
                extra: (t) => t.length >= 6 ? null : 'Minimum 6 characters'),
            _title('Address'),
            FormBox('Address', _address,
                lines: 2, caps: TextCapitalization.sentences),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: FormBox('City', _city, caps: TextCapitalization.words)),
              const SizedBox(width: 10),
              Expanded(
                  child:
                      FormBox('State', _state, caps: TextCapitalization.words)),
            ]),
            FormBox('Pincode', _pincode,
                type: TextInputType.number, maxLen: 6),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: FormBox('GST', _gst,
                      caps: TextCapitalization.characters, maxLen: 15)),
              const SizedBox(width: 10),
              Expanded(
                  child: FormBox('PAN', _pan,
                      caps: TextCapitalization.characters, maxLen: 10)),
            ]),
            _title('Credit & category'),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: _drop<String>(
                'Category',
                _category,
                [
                  for (final c in ['A', 'B', 'C', 'D'])
                    DropdownMenuItem(value: c, child: Text(c)),
                ],
                (v) => setState(() => _category = v ?? 'D'),
              )),
              const SizedBox(width: 10),
              Expanded(
                  child: _drop<String>(
                'Status',
                _status,
                const [
                  DropdownMenuItem(value: 'active', child: Text('Active')),
                  DropdownMenuItem(value: 'inactive', child: Text('Inactive')),
                ],
                (v) => setState(() => _status = v ?? 'active'),
              )),
            ]),
            FormBox('Credit limit (₹)', _creditLimit,
                type: const TextInputType.numberWithOptions(decimal: true)),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: FormBox('Credit days', _creditDays,
                      type: TextInputType.number,
                      extra: (t) {
                        final n = int.tryParse(t);
                        return n == null || n < 0 || n > 365 ? '0 - 365' : null;
                      })),
              const SizedBox(width: 10),
              Expanded(
                  child: FormBox('Discount %', _discount,
                      type: const TextInputType.numberWithOptions(decimal: true),
                      extra: (t) {
                        final n = double.tryParse(t);
                        return n == null || n < 0 || n > 100 ? '0 - 100' : null;
                      })),
            ]),
            if (_salesmen.isNotEmpty)
              _drop<int?>(
                'Salesman (optional)',
                _salesmanId,
                [
                  const DropdownMenuItem<int?>(value: null, child: Text('None')),
                  for (final s in _salesmen)
                    DropdownMenuItem<int?>(
                        value: s.id,
                        child: Text(s.name, overflow: TextOverflow.ellipsis)),
                ],
                (v) => setState(() => _salesmanId = v),
              ),
          ],
        ),
      ),
    );
  }
}
