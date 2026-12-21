import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../distributor/manage/manage_models.dart';
import '../distributor/manage/manage_widgets.dart';
import 'salesman_leader_service.dart';

typedef LeaderSaveSalesmanFn = Future<String> Function({
  int? salesmanId,
  required String name,
  required String mobile,
  String email,
  String password,
  String address,
  String city,
  String state,
  String postName,
  String beatRouteCode,
  String routeDays,
  String status,
});

/// Opens the Create / Update Salesman modal sheet (`POST v1/leader/salesman`).
/// Returns `true` when the salesman was created or updated.
Future<bool> showLeaderSalesmanFormSheet(
  BuildContext context, {
  SalesmanItem? salesman,
  LeaderSaveSalesmanFn? onSave,
}) async {
  final isEdit = salesman != null && salesman.id > 0;
  final saved = await showManageSheet<bool>(
    context,
    title: isEdit ? 'Update Salesman' : 'Add Salesman',
    child: _LeaderSalesmanFormBody(
      salesman: salesman,
      onSave: onSave,
    ),
  );
  return saved == true;
}

class _LeaderSalesmanFormBody extends StatefulWidget {
  final SalesmanItem? salesman;
  final LeaderSaveSalesmanFn? onSave;

  const _LeaderSalesmanFormBody({
    this.salesman,
    this.onSave,
  });

  @override
  State<_LeaderSalesmanFormBody> createState() =>
      _LeaderSalesmanFormBodyState();
}

class _LeaderSalesmanFormBodyState extends State<_LeaderSalesmanFormBody> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl =
      TextEditingController(text: widget.salesman?.name ?? '');
  late final TextEditingController _mobileCtrl =
      TextEditingController(text: widget.salesman?.mobile ?? '');
  late final TextEditingController _emailCtrl =
      TextEditingController(text: widget.salesman?.email ?? '');
  final TextEditingController _passwordCtrl = TextEditingController();
  late final TextEditingController _addressCtrl =
      TextEditingController(text: widget.salesman?.address ?? '');
  late final TextEditingController _cityCtrl =
      TextEditingController(text: widget.salesman?.city ?? '');
  late final TextEditingController _stateCtrl =
      TextEditingController(text: widget.salesman?.state ?? '');
  late final TextEditingController _postCtrl =
      TextEditingController(text: widget.salesman?.postName ?? '');
  late final TextEditingController _beatCtrl =
      TextEditingController(text: widget.salesman?.beatRoute ?? '');
  late final TextEditingController _daysCtrl =
      TextEditingController(text: widget.salesman?.routeDays ?? '');

  late String _status =
      (widget.salesman?.status.toLowerCase() == 'inactive')
          ? 'inactive'
          : 'active';
  bool _obscurePassword = true;
  bool _submitting = false;

  bool get _isEdit => widget.salesman != null && widget.salesman!.id > 0;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _postCtrl.dispose();
    _beatCtrl.dispose();
    _daysCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      final msg = await (widget.onSave ?? SalesmanLeaderService.saveSalesman)(
        salesmanId: _isEdit ? widget.salesman!.id : null,
        name: _nameCtrl.text.trim(),
        mobile: _mobileCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
        address: _addressCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        state: _stateCtrl.text.trim(),
        postName: _postCtrl.text.trim(),
        beatRouteCode: _beatCtrl.text.trim(),
        routeDays: _daysCtrl.text.trim(),
        status: _status,
      );
      if (!mounted) return;
      showStatus(context, msg);
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showStatus(
        context,
        _isEdit
            ? 'Could not update salesman.'
            : 'Could not create salesman.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AppColors.muted,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('Full Name *'),
          TextFormField(
            controller: _nameCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: inputDecoration(hint: 'Enter salesman name'),
            validator: requiredValidator,
          ),
          const SizedBox(height: 12),
          _label('Mobile Number *'),
          TextFormField(
            controller: _mobileCtrl,
            keyboardType: TextInputType.phone,
            decoration: inputDecoration(hint: '10-digit mobile number'),
            validator: (v) {
              final s = (v ?? '').trim();
              if (!_isEdit && s.isEmpty) return 'Mobile number is required';
              if (s.isNotEmpty && s.replaceAll(RegExp(r'\D'), '').length < 10) {
                return 'Enter a valid mobile number';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          _label('Email'),
          TextFormField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: inputDecoration(hint: 'email@example.com (optional)'),
            validator: (v) {
              final s = (v ?? '').trim();
              if (s.isNotEmpty && !s.contains('@')) {
                return 'Enter a valid email address';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          _label(_isEdit ? 'New Password (optional)' : 'Password *'),
          TextFormField(
            controller: _passwordCtrl,
            obscureText: _obscurePassword,
            decoration: inputDecoration(
              hint: _isEdit
                  ? 'Leave blank to keep current password'
                  : 'Minimum 6 characters',
            ).copyWith(
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                  color: AppColors.muted,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
            validator: (v) {
              final s = v ?? '';
              if (!_isEdit && s.isEmpty) return 'Password is required';
              if (s.isNotEmpty && s.length < 6) {
                return 'Password must be at least 6 characters';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          _label('Status'),
          DropdownButtonFormField<String>(
            initialValue: _status,
            decoration: inputDecoration(),
            items: const [
              DropdownMenuItem(value: 'active', child: Text('Active')),
              DropdownMenuItem(value: 'inactive', child: Text('Inactive')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _status = v);
            },
          ),
          const SizedBox(height: 12),
          _label('Address'),
          TextFormField(
            controller: _addressCtrl,
            maxLines: 2,
            decoration: inputDecoration(hint: 'Street / locality (optional)'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label('City'),
                    TextFormField(
                      controller: _cityCtrl,
                      decoration: inputDecoration(hint: 'City'),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label('State'),
                    TextFormField(
                      controller: _stateCtrl,
                      decoration: inputDecoration(hint: 'State'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _label('Designation'),
          TextFormField(
            controller: _postCtrl,
            decoration: inputDecoration(hint: 'e.g. Sales Executive (optional)'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label('Beat Route Code'),
                    TextFormField(
                      controller: _beatCtrl,
                      decoration: inputDecoration(hint: 'e.g. RT-01'),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label('Route Days'),
                    TextFormField(
                      controller: _daysCtrl,
                      decoration: inputDecoration(hint: 'e.g. Mon, Wed'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              onPressed: _submitting ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.blue,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _submitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _isEdit ? 'Update Salesman' : 'Create Salesman',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
