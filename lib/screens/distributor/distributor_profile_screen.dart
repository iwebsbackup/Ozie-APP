import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api_client.dart';
import '../../core/constants.dart';
import '../../widgets/app_widgets.dart';
import '../change_password_screen.dart';
import 'distributor_profile_widgets.dart';
import 'distributor_widgets.dart' show ErrorView;
import 'service/distributor_profile_service.dart';

/// Distributor profile: view, edit details, change photo.
/// Data from GET/POST v1/distributor/profile.
class DistributorProfileScreen extends StatefulWidget {
  const DistributorProfileScreen({super.key});

  @override
  State<DistributorProfileScreen> createState() =>
      _DistributorProfileScreenState();
}

class _DistributorProfileScreenState extends State<DistributorProfileScreen> {
  final _picker = ImagePicker();
  DistributorProfile? _p;
  String? _error;
  bool _loading = true;
  bool _editing = false;
  bool _saving = false;
  bool _uploading = false;

  final _name = TextEditingController();
  final _email = TextEditingController();
  final _mobile = TextEditingController();
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _pincode = TextEditingController();
  String _state = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_name, _email, _mobile, _address, _city, _pincode]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final p = await DistributorProfileService.get();
      if (!mounted) return;
      setState(() {
        _p = p;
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
        _error = 'Could not load profile.';
        _loading = false;
      });
    }
  }

  void _startEdit() {
    final p = _p!;
    _name.text = p.name;
    _email.text = p.email ?? '';
    _mobile.text = p.mobile ?? '';
    _address.text = p.address ?? '';
    _city.text = p.city ?? '';
    _pincode.text = p.pincode ?? '';
    _state = p.state ?? '';
    setState(() => _editing = true);
  }

  Future<void> _save() async {
    final p = _p!;
    final name = _name.text.trim();
    final email = _email.text.trim();
    final mobile = _mobile.text.trim();
    final pin = _pincode.text.trim();
    String? err;
    if (name.isEmpty || name.length > 100) {
      err = 'Enter your name (max 100 characters).';
    } else if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      err = 'Enter a valid email address.';
    } else if (!RegExp(r'^[0-9+()\-\s]{7,20}$').hasMatch(mobile)) {
      err = 'Enter a valid mobile number.';
    } else if (pin.isNotEmpty && !RegExp(r'^[0-9A-Za-z -]{3,12}$').hasMatch(pin)) {
      err = 'Enter a valid pincode.';
    }
    if (err != null) {
      showStatus(context, err, error: true);
      return;
    }

    // send only what changed
    String? ch(String now, String? old) => now == (old ?? '') ? null : now;
    final nName = ch(name, p.name);
    final nEmail = ch(email, p.email);
    final nMobile = ch(mobile, p.mobile);
    final nAddress = ch(_address.text.trim(), p.address);
    final nCity = ch(_city.text.trim(), p.city);
    final nState = ch(_state, p.state);
    final nPin = ch(pin, p.pincode);
    if ([nName, nEmail, nMobile, nAddress, nCity, nState, nPin]
        .every((e) => e == null)) {
      setState(() => _editing = false);
      return;
    }

    setState(() => _saving = true);
    try {
      final np = await DistributorProfileService.update(
        name: nName,
        email: nEmail,
        mobile: nMobile,
        address: nAddress,
        city: nCity,
        state: nState,
        pincode: nPin,
      );
      if (!mounted) return;
      setState(() {
        _p = np;
        _editing = false;
      });
      showStatus(context, 'Profile updated successfully.');
    } on ApiException catch (e) {
      if (!mounted) return;
      showStatus(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _pickPhoto() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take photo'),
            onTap: () {
              Navigator.pop(ctx);
              _upload(ImageSource.camera);
            },
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () {
              Navigator.pop(ctx);
              _upload(ImageSource.gallery);
            },
          ),
        ]),
      ),
    );
  }

  Future<void> _upload(ImageSource src) async {
    try {
      final x = await _picker.pickImage(
          source: src, maxWidth: 1024, imageQuality: 80);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (!mounted) return;
      setState(() => _uploading = true);
      final np = await DistributorProfileService.uploadPhoto(bytes);
      if (!mounted) return;
      setState(() => _p = np);
      showStatus(context, 'Profile photo updated.');
    } on ApiException catch (e) {
      if (!mounted) return;
      showStatus(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showStatus(context, 'Could not update photo.', error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  // ───────────── build ─────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(_editing ? 'Edit Profile' : 'Profile'),
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        actions: [
          if (_p != null && !_editing)
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: _startEdit,
            ),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final p = _p;
    if (p == null) {
      return ErrorView(
          message: _error ?? 'Could not load profile.', onRetry: _load);
    }
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(context.pagePad, 4, context.pagePad, 24),
        children: [
          _header(p),
          const SizedBox(height: 16),
          if (_editing) ..._editForm() else ..._details(p),
        ],
      ),
    );
  }

  Widget _header(DistributorProfile p) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.green, AppColors.blue],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.blue.withValues(alpha: 0.25),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(children: [
          Stack(children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(
                  color: Colors.white, shape: BoxShape.circle),
              child: ProfileAvatar(
                  name: p.displayName, photoUrl: p.photoUrl, radius: 44),
            ),
            if (_uploading)
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                      color: Color(0x66000000), shape: BoxShape.circle),
                  child: Center(
                      child: SizedBox(
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(
                              strokeWidth: 3, color: Colors.white))),
                ),
              ),
            Positioned(
              right: 0,
              bottom: 0,
              child: Material(
                color: Colors.white,
                shape: const CircleBorder(),
                elevation: 2,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _uploading ? null : _pickPhoto,
                  child: const Padding(
                    padding: EdgeInsets.all(7),
                    child: Icon(Icons.photo_camera_rounded,
                        size: 18, color: AppColors.blue),
                  ),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 14),
          Text(p.displayName,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: Colors.white)),
          if (p.email != null) ...[
            const SizedBox(height: 3),
            Text(p.email!,
                style: const TextStyle(fontSize: 13, color: Colors.white70)),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              _pill('Distributor',
                  bg: Colors.white.withValues(alpha: 0.22), fg: Colors.white),
              if (p.code != null)
                _pill(p.code!,
                    bg: Colors.white.withValues(alpha: 0.22),
                    fg: Colors.white,
                    icon: Icons.qr_code_2_rounded),
              if (p.isVerified == true)
                _pill('Verified',
                    bg: Colors.white,
                    fg: AppColors.successText,
                    icon: Icons.verified_rounded),
            ],
          ),
        ]),
      );

  Widget _pill(String text,
          {required Color bg, required Color fg, IconData? icon}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(text,
              style: TextStyle(
                  fontSize: 11.5, color: fg, fontWeight: FontWeight.w600)),
        ]),
      );

  List<Widget> _details(DistributorProfile p) {
    final addr = [p.address, p.city, p.state, p.pincode]
        .where((e) => e != null && e.isNotEmpty)
        .isNotEmpty;
    return [
      _card('Contact', Icons.contact_phone_outlined, AppColors.blue, [
        _row(Icons.badge_outlined, 'Name', p.displayName),
        _row(Icons.mail_outline_rounded, 'Email', p.email ?? '-',
            copy: p.email != null),
        _row(Icons.phone_outlined, 'Mobile', p.mobile ?? '-',
            copy: p.mobile != null, last: true),
      ]),
      const SizedBox(height: 16),
      _card('Business Address', Icons.storefront_outlined,
          const Color(0xFF0D9488), [
        _row(Icons.place_outlined, 'Address', addr ? (p.address ?? '-') : '-'),
        _row(Icons.location_city_outlined, 'City', p.city ?? '-'),
        _row(Icons.map_outlined, 'State', p.state ?? '-'),
        _row(Icons.pin_drop_outlined, 'Pincode', p.pincode ?? '-', last: true),
      ]),
      const SizedBox(height: 16),
      _card('Account', Icons.verified_user_outlined, const Color(0xFF7C3AED), [
        _row(Icons.qr_code_2_rounded, 'Distributor code', p.code ?? '-',
            copy: p.code != null),
        _row(Icons.toggle_on_outlined, 'Status', p.status ?? '-',
            chip: p.status != null),
        if (p.memberSince != null)
          _row(Icons.event_outlined, 'Member since', p.memberSince!, last: true),
      ]),
      const SizedBox(height: 16),
      Container(
        decoration: _deco,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.blue.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(Icons.lock_outline_rounded,
                color: AppColors.blue, size: 22),
          ),
          title: const Text('Change Password',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500)),
          trailing: const Icon(Icons.chevron_right_rounded,
              color: AppColors.muted, size: 24),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
                builder: (_) => const ChangePasswordScreen()),
          ),
        ),
      ),
    ];
  }

  List<Widget> _editForm() {
    final stateVal = kIndianStates.contains(_state) ? _state : null;
    return [
      _card('Contact', Icons.contact_phone_outlined, AppColors.blue, [
        const SizedBox(height: 4),
        LabeledField(
          label: 'Full Name',
          controller: _name,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Email',
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Mobile',
          controller: _mobile,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 6),
      ]),
      const SizedBox(height: 16),
      _card('Business Address', Icons.storefront_outlined,
          const Color(0xFF0D9488), [
        const SizedBox(height: 4),
        LabeledField(
          label: 'Address',
          controller: _address,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: LabeledField(
              label: 'City',
              controller: _city,
              textInputAction: TextInputAction.next,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: LabeledField(
              label: 'Pincode',
              controller: _pincode,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
            ),
          ),
        ]),
        const SizedBox(height: 14),
        LabeledDropdown(
          label: 'State',
          hint: _state.isEmpty ? 'Select state' : _state,
          items: kIndianStates,
          value: stateVal,
          onChanged: (v) => setState(() => _state = v ?? ''),
        ),
        const SizedBox(height: 6),
      ]),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(
          child: OutlinedButton(
            onPressed: _saving ? null : () => setState(() => _editing = false),
            style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44)),
            child: const Text('Cancel'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GradientButton(
            label: 'Save',
            loading: _saving,
            onPressed: _saving ? null : _save,
          ),
        ),
      ]),
    ];
  }

  BoxDecoration get _deco => BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      );

  Widget _card(String title, IconData icon, Color tint, List<Widget> rows) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        decoration: _deco,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 18, color: tint),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text)),
            ),
          ]),
          const SizedBox(height: 10),
          ...rows,
        ]),
      );

  Widget _row(IconData icon, String k, String v,
      {bool copy = false, bool chip = false, bool last = false}) {
    final active = v.toLowerCase() == 'active';
    final value = chip
        ? Align(
            alignment: Alignment.centerLeft,
            child: _pill(
              v,
              bg: active ? AppColors.successBg : const Color(0xFFEEF0F4),
              fg: active ? AppColors.successText : AppColors.muted,
            ),
          )
        : Text(v,
            style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
                color: AppColors.text));
    return Builder(
      builder: (context) => InkWell(
        onLongPress: copy
            ? () {
                Clipboard.setData(ClipboardData(text: v));
                showStatus(context, '$k copied.');
              }
            : null,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            border: last
                ? null
                : const Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 18, color: AppColors.muted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(k,
                        style: const TextStyle(
                            fontSize: 11.5, color: AppColors.muted)),
                    const SizedBox(height: 2),
                    value,
                  ]),
            ),
            if (copy)
              const Icon(Icons.copy_rounded, size: 15, color: AppColors.muted),
          ]),
        ),
      ),
    );
  }
}