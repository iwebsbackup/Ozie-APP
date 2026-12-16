import 'package:material_ui/material_ui.dart';

import '../../../core/api_client.dart';
import '../../../core/debug_log.dart';
import '../../../widgets/app_widgets.dart';
import '../distributor_widgets.dart';
import 'manage_widgets.dart';

const _schemeTypes = <String>[
  'DISCOUNT',
  'FREE',
  'CREDIT',
  'FLAT',
  'LIFTING_DISCOUNT',
  'LIFTING_FREE',
];

const _paperSchemeTypes = <String>['PURCHASE_BASED'];

class _ManageScheme {
  final int id;
  final String kind;
  final String title;
  final String type;
  final String status;
  final String category;
  final String productName;
  final int productId;
  final int minQty;
  final double minAmount;
  final double discount;
  final int freeQty;
  final int creditDays;
  final String giftName;
  final double giftValue;
  final String startDate;
  final String endDate;

  const _ManageScheme({
    required this.id,
    required this.kind,
    required this.title,
    required this.type,
    required this.status,
    required this.category,
    required this.productName,
    required this.productId,
    required this.minQty,
    required this.minAmount,
    required this.discount,
    required this.freeQty,
    required this.creditDays,
    required this.giftName,
    required this.giftValue,
    required this.startDate,
    required this.endDate,
  });

  bool get isPaper => kind == 'paper';
  bool get isActive => status.toLowerCase() == 'active';

  factory _ManageScheme.fromJson(Map<String, dynamic> json) {
    final kindText = [
      json['scheme_kind'],
      json['scheme_source'],
      json['origin_type'],
      json['table'],
    ].whereType<Object>().join(' ').toLowerCase();
    final paper =
        json['is_paper_scheme'] == true ||
        kindText.contains('paper') ||
        kindText.contains('paper_schemes');
    final type = _string(
      json['scheme_type'],
      paper ? 'PURCHASE_BASED' : 'DISCOUNT',
    ).toUpperCase();

    return _ManageScheme(
      id: _integer(json['id'] ?? json['scheme_id']),
      kind: paper ? 'paper' : 'standard',
      title: _string(json['scheme_title'] ?? json['title'], 'Untitled scheme'),
      type: type,
      status: _string(json['status'], 'active'),
      category: _string(json['category'], 'ALL'),
      productName: _string(json['product_name'], 'All Products'),
      productId: _integer(json['product_id']),
      minQty: _integer(json['min_qty'] ?? json['min_quantity']),
      minAmount: _decimal(json['min_amount']),
      discount: _decimal(json['discount'] ?? json['discount_percent']),
      freeQty: _integer(json['free_qty']),
      creditDays: _integer(json['credit_days']),
      giftName: _string(json['gift_name']),
      giftValue: _decimal(json['gift_value']),
      startDate: _string(json['start_date']),
      endDate: _string(json['end_date']),
    );
  }
}

String _string(dynamic value, [String fallback = '']) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}

int _integer(dynamic value) => int.tryParse('$value') ?? 0;
double _decimal(dynamic value) => double.tryParse('$value') ?? 0;

class _ManageSchemesApi {
  static final ApiClient _api = ApiClient.instance;

  static Map<String, dynamic> _data(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    throw ApiException('Unexpected schemes response.');
  }

  static List<Map<String, dynamic>> _records(dynamic value, {String? kind}) {
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is Map)
          <String, dynamic>{
            ...Map<String, dynamic>.from(item),
            'scheme_kind': ?kind,
          },
    ];
  }

  static Future<List<_ManageScheme>> list() async {
    final response = await _api.get('v1/distributor/schemes');
    final data = _data(response);
    var records = _records(data['schemes'] ?? data['items'] ?? data['offers']);
    if (records.isEmpty) {
      records = [
        ..._records(data['standard_schemes'], kind: 'standard'),
        ..._records(data['paper_schemes'], kind: 'paper'),
      ];
    }
    DebugLog.log(
      'schemes list loaded: count=${records.length} keys=${data.keys.join(",")}',
      tag: 'APP',
    );
    return records.map(_ManageScheme.fromJson).toList();
  }

  static Future<void> mutate(String action, Map<String, dynamic> values) async {
    DebugLog.log('schemes mutate action=$action id=${values['id'] ?? values['scheme_id']}', tag: 'APP');
    await _api.post(
      'v1/distributor/schemes',
      body: {'action': action, ...values},
    );
  }
}

class ManageSchemesScreen extends StatefulWidget {
  const ManageSchemesScreen({super.key});

  @override
  State<ManageSchemesScreen> createState() => _ManageSchemesScreenState();
}

class _ManageSchemesScreenState extends State<ManageSchemesScreen> {
  List<_ManageScheme> _schemes = const [];
  bool _loading = true;
  String? _error;
  String _filter = 'all';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final schemes = await _ManageSchemesApi.list();
      if (!mounted) return;
      setState(() {
        _schemes = schemes;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      DebugLog.warn('schemes load ApiException: ${e.message}', tag: 'APP');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (e, st) {
      DebugLog.error('schemes load', e, st);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load schemes.';
      });
    }
  }

  List<_ManageScheme> get _visibleSchemes => _schemes.where((scheme) {
    if (_filter == 'standard') return !scheme.isPaper;
    if (_filter == 'paper') return scheme.isPaper;
    return true;
  }).toList();

  void _message(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          backgroundColor: error ? AppColors.dangerText : null,
        ),
      );
  }

  Future<void> _edit([_ManageScheme? scheme]) async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _SchemeEditor(scheme: scheme),
    );
    if (values == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await _ManageSchemesApi.mutate(scheme == null ? 'create' : 'update', {
        if (scheme != null) ...{'id': scheme.id, 'scheme_id': scheme.id},
        ...values,
      });
      _message(scheme == null ? 'Scheme created.' : 'Scheme updated.');
      await _load(silent: true);
    } on ApiException catch (e) {
      DebugLog.warn('schemes save ApiException: ${e.message}', tag: 'APP');
      _message(e.message, error: true);
    } catch (e, st) {
      DebugLog.error('schemes save', e, st);
      _message('Could not save scheme.', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggle(_ManageScheme scheme) async {
    final status = scheme.isActive ? 'inactive' : 'active';
    try {
      await _ManageSchemesApi.mutate('toggle_status', {
        'id': scheme.id,
        'scheme_id': scheme.id,
        'scheme_kind': scheme.kind,
        'status': status,
      });
      _message(
        status == 'active' ? 'Scheme activated.' : 'Scheme deactivated.',
      );
      await _load(silent: true);
    } on ApiException catch (e) {
      DebugLog.warn('schemes toggle ApiException: ${e.message}', tag: 'APP');
      _message(e.message, error: true);
    } catch (e, st) {
      DebugLog.error('schemes toggle', e, st);
      _message('Could not update scheme status.', error: true);
    }
  }

  Future<void> _delete(_ManageScheme scheme) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete scheme?'),
        content: Text('“${scheme.title}” will be deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _ManageSchemesApi.mutate('delete', {
        'id': scheme.id,
        'scheme_id': scheme.id,
        'scheme_kind': scheme.kind,
      });
      _message('Scheme deleted.');
      await _load(silent: true);
    } on ApiException catch (e) {
      DebugLog.warn('schemes delete ApiException: ${e.message}', tag: 'APP');
      _message(e.message, error: true);
    } catch (e, st) {
      DebugLog.error('schemes delete', e, st);
      _message('Could not delete scheme.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final schemes = _visibleSchemes;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: manageAppBar(context, 'Manage Schemes'),
      body: RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            FilterRow(
              options: const [
                MapEntry('All', 'all'),
                MapEntry('Standard', 'standard'),
                MapEntry('Paper', 'paper'),
              ],
              value: _filter,
              onChanged: (value) => setState(() => _filter = value),
            ),
            const SizedBox(height: 14),
            if (_loading && _schemes.isEmpty)
              const SizedBox(
                height: 220,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null && _schemes.isEmpty)
              ErrorView(message: _error!, onRetry: _load)
            else if (schemes.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 72),
                child: Column(
                  children: [
                    Icon(
                      Icons.local_offer_outlined,
                      size: 44,
                      color: AppColors.muted,
                    ),
                    SizedBox(height: 10),
                    Text(
                      'No schemes found.',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ],
                ),
              )
            else
              for (final scheme in schemes) ...[
                _schemeCard(scheme),
                const SizedBox(height: 10),
              ],
            if (_saving)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }

  Widget _schemeCard(_ManageScheme scheme) {
    final statusColor = scheme.isActive
        ? AppColors.successText
        : AppColors.muted;
    final benefit = scheme.isPaper
        ? '${scheme.giftName.isEmpty ? 'Gift' : scheme.giftName} • Min ${scheme.minQty} qty'
        : switch (scheme.type) {
            'FREE' ||
            'LIFTING_FREE' => '${scheme.freeQty} free • Min ${scheme.minQty}',
            'CREDIT' =>
              '${scheme.creditDays} days credit • Min ${scheme.minQty}',
            'FLAT' => '₹${scheme.discount} off • Min ${scheme.minQty}',
            _ => '${scheme.discount}% off • Min ${scheme.minQty}',
          };

    return ManageCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  scheme.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (action) {
                  if (action == 'edit') _edit(scheme);
                  if (action == 'toggle') _toggle(scheme);
                  if (action == 'delete') _delete(scheme);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(
                    value: 'toggle',
                    child: Text(scheme.isActive ? 'Deactivate' : 'Activate'),
                  ),
                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              _tag(scheme.isPaper ? 'Paper' : 'Standard', AppColors.blue),
              _tag(scheme.type, AppColors.muted),
              _tag(scheme.status.toUpperCase(), statusColor),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            scheme.productName,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            benefit,
            style: const TextStyle(fontSize: 13, color: AppColors.muted),
          ),
          const SizedBox(height: 4),
          Text(
            '${scheme.startDate.isEmpty ? '—' : scheme.startDate}  to  ${scheme.endDate.isEmpty ? '—' : scheme.endDate}',
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _tag(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    ),
  );
}

class _SchemeEditor extends StatefulWidget {
  final _ManageScheme? scheme;

  const _SchemeEditor({this.scheme});

  @override
  State<_SchemeEditor> createState() => _SchemeEditorState();
}

class _SchemeEditorState extends State<_SchemeEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _productId;
  late final TextEditingController _category;
  late final TextEditingController _minQty;
  late final TextEditingController _minAmount;
  late final TextEditingController _discount;
  late final TextEditingController _freeQty;
  late final TextEditingController _creditDays;
  late final TextEditingController _giftName;
  late final TextEditingController _giftValue;
  late final TextEditingController _startDate;
  late final TextEditingController _endDate;
  late String _kind;
  late String _type;

  @override
  void initState() {
    super.initState();
    final scheme = widget.scheme;
    _title = TextEditingController(text: scheme?.title ?? '');
    _productId = TextEditingController(
      text: scheme == null || scheme.productId == 0
          ? ''
          : '${scheme.productId}',
    );
    _category = TextEditingController(text: scheme?.category ?? 'ALL');
    _minQty = TextEditingController(
      text: scheme == null ? '0' : '${scheme.minQty}',
    );
    _minAmount = TextEditingController(
      text: scheme == null ? '0' : '${scheme.minAmount}',
    );
    _discount = TextEditingController(
      text: scheme == null ? '0' : '${scheme.discount}',
    );
    _freeQty = TextEditingController(
      text: scheme == null ? '0' : '${scheme.freeQty}',
    );
    _creditDays = TextEditingController(
      text: scheme == null ? '0' : '${scheme.creditDays}',
    );
    _giftName = TextEditingController(text: scheme?.giftName ?? '');
    _giftValue = TextEditingController(
      text: scheme == null ? '0' : '${scheme.giftValue}',
    );
    _startDate = TextEditingController(text: scheme?.startDate ?? '');
    _endDate = TextEditingController(text: scheme?.endDate ?? '');
    _kind = scheme?.kind ?? 'standard';
    _type = scheme?.type ?? 'DISCOUNT';
    if (_kind == 'paper' && !_paperSchemeTypes.contains(_type)) {
      _type = _paperSchemeTypes.first;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _productId.dispose();
    _category.dispose();
    _minQty.dispose();
    _minAmount.dispose();
    _discount.dispose();
    _freeQty.dispose();
    _creditDays.dispose();
    _giftName.dispose();
    _giftValue.dispose();
    _startDate.dispose();
    _endDate.dispose();
    super.dispose();
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    bool numeric = false,
    bool required = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
        validator: required
            ? (value) =>
                  value == null || value.trim().isEmpty ? 'Required' : null
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final types = _kind == 'paper' ? _paperSchemeTypes : _schemeTypes;
    if (!types.contains(_type)) _type = types.first;
    return AlertDialog(
      title: Text(widget.scheme == null ? 'Add Scheme' : 'Edit Scheme'),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _kind,
                  decoration: const InputDecoration(
                    labelText: 'Scheme category',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'standard',
                      child: Text('Standard'),
                    ),
                    DropdownMenuItem(value: 'paper', child: Text('Paper')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _kind = value;
                      _type = value == 'paper'
                          ? _paperSchemeTypes.first
                          : 'DISCOUNT';
                    });
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _type,
                  decoration: const InputDecoration(
                    labelText: 'Benefit type',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    for (final type in types)
                      DropdownMenuItem(value: type, child: Text(type)),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _type = value);
                  },
                ),
                const SizedBox(height: 12),
                _field('Scheme title', _title, required: true),
                _field(
                  'Product ID (blank = all products)',
                  _productId,
                  numeric: true,
                ),
                _field(
                  'Retailer category (ALL, A, B, C, D)',
                  _category,
                  required: true,
                ),
                _field('Minimum quantity', _minQty, numeric: true),
                if (_kind == 'standard') ...[
                  _field(
                    'Discount (%) / flat amount',
                    _discount,
                    numeric: true,
                  ),
                  _field('Free quantity', _freeQty, numeric: true),
                  _field('Credit days', _creditDays, numeric: true),
                ] else ...[
                  _field('Minimum amount', _minAmount, numeric: true),
                  _field('Gift name', _giftName),
                  _field('Gift value', _giftValue, numeric: true),
                ],
                _field('Start date (YYYY-MM-DD)', _startDate, required: true),
                _field('End date (YYYY-MM-DD)', _endDate, required: true),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(widget.scheme == null ? 'Create' : 'Save'),
        ),
      ],
    );
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final start = DateTime.tryParse(_startDate.text.trim());
    final end = DateTime.tryParse(_endDate.text.trim());
    if (start == null || end == null || end.isBefore(start)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter valid scheme dates.')),
      );
      return;
    }

    final values = <String, dynamic>{
      'scheme_kind': _kind,
      'scheme_title': _title.text.trim(),
      'scheme_type': _type,
      'product_id': int.tryParse(_productId.text.trim()) ?? 0,
      'category': _category.text.trim().toUpperCase(),
      'start_date': _startDate.text.trim(),
      'end_date': _endDate.text.trim(),
      'status': widget.scheme?.status ?? 'active',
    };
    if (_kind == 'paper') {
      values.addAll({
        'min_quantity': int.tryParse(_minQty.text.trim()) ?? 0,
        'min_amount': double.tryParse(_minAmount.text.trim()) ?? 0,
        'gift_name': _giftName.text.trim(),
        'gift_value': double.tryParse(_giftValue.text.trim()) ?? 0,
      });
    } else {
      values.addAll({
        'min_qty': int.tryParse(_minQty.text.trim()) ?? 0,
        'discount': double.tryParse(_discount.text.trim()) ?? 0,
        'free_qty': int.tryParse(_freeQty.text.trim()) ?? 0,
        'credit_days': int.tryParse(_creditDays.text.trim()) ?? 0,
      });
    }
    Navigator.pop(context, values);
  }
}
