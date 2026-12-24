import 'dart:io';

import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
// import 'package:mappls_gl/mappls_gl.dart'; // MAPPLS removed
import '../../core/map_stub.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/constants.dart';
import '../../core/models.dart';
import '../../core/onboarding_service.dart';
import '../../widgets/app_widgets.dart';
import '../test/location_picker_screen.dart';

/// Retailer Onboarding Form embedded inside DSR -> Retailer Form tab.
class SalesmanRetailerFormSection extends StatefulWidget {
  final Session session;
  final Future<void> Function(Map<String, dynamic> form) onSubmitForm;

  const SalesmanRetailerFormSection({
    super.key,
    required this.session,
    required this.onSubmitForm,
  });

  @override
  State<SalesmanRetailerFormSection> createState() =>
      _SalesmanRetailerFormSectionState();
}

class _SalesmanRetailerFormSectionState
    extends State<SalesmanRetailerFormSection> {
  final _formKey = GlobalKey<FormState>();

  // ── Basic Details ──
  late String _assignedSalesman = widget.session.user.displayName;
  final _licenseName = TextEditingController();
  final _licenseNo = TextEditingController();
  final _shopName = TextEditingController();
  final _contact = TextEditingController();
  final _email = TextEditingController();
  final _altContact = TextEditingController();
  final _opName = TextEditingController();
  final _opNumber = TextEditingController();
  final _areaTerritory = TextEditingController();
  String _outlet = kOutletTypes.first;

  final _contactFocus = FocusNode();
  final _licenseFocus = FocusNode();
  bool? _contactAvailable;
  bool? _licenseAvailable;
  bool _checkingContact = false;
  bool _checkingLicense = false;

  // ── Choose Shop Location ──
  String _locationMode = 'gps'; // gps | search
  final _addressSearchCtrl = TextEditingController();
  bool _searchingAddress = false;
  bool _fetchingLocation = false;

  final _building = TextEditingController();
  final _street = TextEditingController();
  final _landmark = TextEditingController();
  final _locality = TextEditingController();
  final _city = TextEditingController();
  String? _state;
  final _pincode = TextEditingController();
  final _country = TextEditingController(text: 'India');

  double _latitude = 0;
  double _longitude = 0;
  bool _confirmLocation = false;

  // ── Photo Documentation ──
  final ImagePicker _picker = ImagePicker();
  String? _licensePhotoPath;
  final List<String> _shopPhotoPaths = [];

  // ── Business Info ──
  final List<TextEditingController> _brandCtrls = [
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
  ];
  final List<String> _selectedCategories = [];
  final _purchaseCases = TextEditingController();

  static const List<String> _categoryOptions = [
    'Whisky',
    'Rum',
    'Vodka',
    'Gin',
    'Beer',
    'Wine',
    'Brandy',
    'RTD / Breezers',
    'Snacks & Mixers',
  ];

  // ── Scoring (1-5) ──
  final Map<String, int> _scores = {
    'stock_holding_capacity': 0,
    'purchasing_capacity': 0,
    'payment_behavior': 0,
    'our_brand_visibility': 0,
    'support_towards_brand': 0,
  };

  static const List<(String, String)> _scoreItems = [
    ('stock_holding_capacity', 'Stock Holding'),
    ('purchasing_capacity', 'Purchasing'),
    ('payment_behavior', 'Payment Behavior'),
    ('our_brand_visibility', 'Visibility'),
    ('support_towards_brand', 'Support'),
  ];

  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _contactFocus.addListener(() {
      if (!_contactFocus.hasFocus) _checkContact();
    });
    _licenseFocus.addListener(() {
      if (!_licenseFocus.hasFocus) _checkLicense();
    });
    for (final c in [
      _building,
      _street,
      _landmark,
      _locality,
      _city,
      _pincode,
      _country,
    ]) {
      c.addListener(_onAddressChanged);
    }
  }

  void _onAddressChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _licenseName.dispose();
    _licenseNo.dispose();
    _shopName.dispose();
    _contact.dispose();
    _email.dispose();
    _altContact.dispose();
    _opName.dispose();
    _opNumber.dispose();
    _areaTerritory.dispose();
    _addressSearchCtrl.dispose();
    _building.dispose();
    _street.dispose();
    _landmark.dispose();
    _locality.dispose();
    _city.dispose();
    _pincode.dispose();
    _country.dispose();
    _purchaseCases.dispose();
    for (final c in _brandCtrls) {
      c.dispose();
    }
    _contactFocus.dispose();
    _licenseFocus.dispose();
    super.dispose();
  }

  String _digits(String v) => v.replaceAll(RegExp(r'\D'), '');

  String? _clean(String? v) {
    final t = v?.trim() ?? '';
    return t.isEmpty ? null : t;
  }

  void _fill(TextEditingController c, String? v) {
    final t = _clean(v);
    if (t != null) c.text = t;
  }

  String get _compiledAddress {
    final parts = [
      _building.text.trim(),
      _street.text.trim(),
      _landmark.text.trim(),
      _locality.text.trim(),
      _city.text.trim(),
      if (_state != null && _state!.trim().isNotEmpty) _state!.trim(),
      _pincode.text.trim(),
      _country.text.trim(),
    ].where((p) => p.isNotEmpty).toList();
    if (parts.length <= 1 && parts.firstOrNull == 'India') {
      return '';
    }
    return parts.join(', ');
  }

  Future<void> _checkContact() async {
    final d = _digits(_contact.text);
    if (d.length != 10) {
      if (mounted) setState(() => _contactAvailable = null);
      return;
    }
    setState(() => _checkingContact = true);
    try {
      final r = await OnboardingService.checkDuplicate(contactNumber: d);
      if (!mounted) return;
      setState(() => _contactAvailable = r.contactAvailable);
    } on ApiException {
      // Server validates again on submit
    } finally {
      if (mounted) setState(() => _checkingContact = false);
    }
  }

  Future<void> _checkLicense() async {
    final v = _licenseNo.text.trim();
    if (v.isEmpty) {
      if (mounted) setState(() => _licenseAvailable = null);
      return;
    }
    setState(() => _checkingLicense = true);
    try {
      final r = await OnboardingService.checkDuplicate(licenseNumber: v);
      if (!mounted) return;
      setState(() => _licenseAvailable = r.licenseAvailable);
    } on ApiException {
      // Server validates again on submit
    } finally {
      if (mounted) setState(() => _checkingLicense = false);
    }
  }

  String? _matchState(String? area) {
    final a = _clean(area);
    if (a == null) return null;
    final lower = a.toLowerCase();
    for (final s in kIndianStates) {
      if (s.toLowerCase() == lower) return s;
    }
    const aliases = {
      'orissa': 'Odisha',
      'uttaranchal': 'Uttarakhand',
      'pondicherry': 'Puducherry',
      'jammu & kashmir': 'Jammu and Kashmir',
      'nct of delhi': 'Delhi',
      'new delhi': 'Delhi',
      'tamilnadu': 'Tamil Nadu',
      'telengana': 'Telangana',
    };
    final alias = aliases[lower];
    if (alias != null) return alias;
    for (final s in kIndianStates) {
      if (lower.contains(s.toLowerCase())) return s;
    }
    return null;
  }

  void _applyPlacemark(Placemark p) {
    _fill(_building, _clean(p.subThoroughfare) ?? p.name);
    _fill(_street, _clean(p.thoroughfare) ?? p.street);
    _fill(_locality, _clean(p.subLocality) ?? p.locality);
    _fill(_city, _clean(p.locality) ?? p.subAdministrativeArea);
    _fill(_pincode, p.postalCode);
    _fill(_country, _clean(p.country) ?? 'India');
    final matched = _matchState(p.administrativeArea);
    if (matched != null) _state = matched;
  }

  Future<void> _fetchLocation() async {
    if (_fetchingLocation) return;
    setState(() => _fetchingLocation = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) {
          showStatus(context, 'Location services are off. Please enable GPS.',
              error: true);
        }
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          showStatus(context,
              'Location permission denied. Allow it to fetch GPS coordinates.',
              error: true);
        }
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings:
            const LocationSettings(accuracy: LocationAccuracy.high),
      );
      if (!mounted) return;
      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
      });
      try {
        final placemarks = await Geocoding().placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        );
        if (!mounted) return;
        if (placemarks.isNotEmpty) {
          setState(() => _applyPlacemark(placemarks.first));
        }
      } catch (_) {
        // Coordinates captured even if reverse geocode fails
      }
      if (mounted) {
        showStatus(context, 'GPS coordinates captured. Please verify address.');
      }
    } catch (_) {
      if (mounted) {
        showStatus(context, 'Could not fetch current location.', error: true);
      }
    } finally {
      if (mounted) setState(() => _fetchingLocation = false);
    }
  }

  Future<void> _searchAddress() async {
    final query = _addressSearchCtrl.text.trim();
    if (query.isEmpty || _searchingAddress) return;
    FocusScope.of(context).unfocus();
    setState(() => _searchingAddress = true);
    try {
      final locs = await Geocoding().locationFromAddress(query);
      if (!mounted) return;
      if (locs.isEmpty) {
        showStatus(context, 'No matching location found.', error: true);
        return;
      }
      final first = locs.first;
      setState(() {
        _latitude = first.latitude;
        _longitude = first.longitude;
      });
      try {
        final placemarks = await Geocoding().placemarkFromCoordinates(
          first.latitude,
          first.longitude,
        );
        if (mounted && placemarks.isNotEmpty) {
          setState(() => _applyPlacemark(placemarks.first));
        }
      } catch (_) {}
      if (mounted) {
        showStatus(context, 'Address & GPS coordinates populated.');
      }
    } catch (_) {
      if (mounted) {
        showStatus(context, 'Could not search this address.', error: true);
      }
    } finally {
      if (mounted) setState(() => _searchingAddress = false);
    }
  }

  Future<void> _openMapPicker() async {
    final initial = (_latitude != 0 || _longitude != 0)
        ? LatLng(_latitude, _longitude)
        : null;
    final picked = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute<PickedLocation>(
        builder: (_) => LocationPickerScreen(initial: initial),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _latitude = picked.lat;
      _longitude = picked.lng;
    });
    try {
      final placemarks = await Geocoding().placemarkFromCoordinates(
        picked.lat,
        picked.lng,
      );
      if (mounted && placemarks.isNotEmpty) {
        setState(() => _applyPlacemark(placemarks.first));
      }
    } catch (_) {}
  }

  Future<void> _pickLicensePhoto(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1600,
      );
      if (file != null && mounted) {
        setState(() => _licensePhotoPath = file.path);
      }
    } catch (_) {
      if (mounted) {
        showStatus(context, 'Could not pick license photo.', error: true);
      }
    }
  }

  Future<void> _pickShopPhotos(ImageSource source) async {
    if (_shopPhotoPaths.length >= 5) {
      showStatus(context, 'Maximum 5 shop photos allowed.', error: true);
      return;
    }
    try {
      if (source == ImageSource.gallery) {
        final files = await _picker.pickMultiImage(
          imageQuality: 80,
          maxWidth: 1600,
        );
        if (files.isNotEmpty && mounted) {
          setState(() {
            for (final f in files) {
              if (_shopPhotoPaths.length >= 5) break;
              _shopPhotoPaths.add(f.path);
            }
          });
        }
      } else {
        final file = await _picker.pickImage(
          source: source,
          imageQuality: 80,
          maxWidth: 1600,
        );
        if (file != null && mounted) {
          setState(() => _shopPhotoPaths.add(file.path));
        }
      }
    } catch (_) {
      if (mounted) {
        showStatus(context, 'Could not pick shop photo.', error: true);
      }
    }
  }

  Future<void> _pickCategories() async {
    final chosen = List<String>.from(_selectedCategories);
    final result = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Category Preference'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final cat in _categoryOptions)
                  CheckboxListTile(
                    value: chosen.contains(cat),
                    title: Text(cat),
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (v) {
                      setDlgState(() {
                        if (v == true) {
                          chosen.add(cat);
                        } else {
                          chosen.remove(cat);
                        }
                      });
                    },
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(chosen),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _selectedCategories
          ..clear()
          ..addAll(result);
      });
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) {
      showStatus(context, 'Please fill all required fields.', error: true);
      return;
    }
    final brands = _brandCtrls
        .map((c) => c.text.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (brands.isEmpty) {
      showStatus(context, 'Enter at least one most selling brand.',
          error: true);
      return;
    }
    if (!_confirmLocation) {
      showStatus(
        context,
        'Please confirm that the address layout and GPS coordinates match.',
        error: true,
      );
      return;
    }
    if (_contactAvailable == false) {
      showStatus(context, 'This Contact Number is already registered.',
          error: true);
      return;
    }
    if (_licenseAvailable == false) {
      showStatus(context, 'This License Number is already registered.',
          error: true);
      return;
    }

    final form = <String, dynamic>{
      'salesman_id': widget.session.user.id,
      'salesman_name': _assignedSalesman,
      'license_retailer_name': _licenseName.text.trim(),
      'license_number': _licenseNo.text.trim(),
      'shop_name': _shopName.text.trim(),
      'contact_number': _digits(_contact.text),
      'alternate_contact_number': _digits(_altContact.text),
      'email': _email.text.trim(),
      'shop_operator_name': _opName.text.trim(),
      'shop_operator_number': _digits(_opNumber.text),
      'area_territory': _areaTerritory.text.trim(),
      'outlet_type': _outlet,
      'building_number': _building.text.trim(),
      'street_name': _street.text.trim(),
      'landmark': _landmark.text.trim(),
      'area_locality': _locality.text.trim(),
      'city': _city.text.trim(),
      'state': _state ?? '',
      'pincode': _pincode.text.trim(),
      'country':
          _country.text.trim().isEmpty ? 'India' : _country.text.trim(),
      'latitude': _latitude,
      'longitude': _longitude,
      'full_address': _compiledAddress,
      'confirm_location_chk': true,
      'license_photo_path': _licensePhotoPath,
      'shop_photo_paths': List<String>.from(_shopPhotoPaths),
      'most_selling_brands': brands,
      'category_preference': List<String>.from(_selectedCategories),
      'avg_monthly_purchase_cases':
          int.tryParse(_purchaseCases.text.trim()) ?? 0,
      ..._scores,
    };

    setState(() => _submitting = true);
    try {
      await widget.onSubmitForm(form);
    } on ApiException catch (e) {
      if (mounted) showStatus(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String? _req10(String? v) {
    if (v == null || v.trim().isEmpty) return 'This field is required';
    return _digits(v).length == 10 ? null : 'Must be exactly 10 digits';
  }

  String? _opt10(String? v) {
    final d = _digits(v ?? '');
    if (d.isEmpty) return null;
    return d.length == 10 ? null : 'Must be exactly 10 digits';
  }

  String? _emailValidator(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return null;
    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t);
    return ok ? null : 'Enter a valid email address';
  }

  String? _pinValidator(String? v) {
    final d = (v ?? '').trim();
    if (d.isEmpty) return 'This field is required';
    return RegExp(r'^[0-9]{6}$').hasMatch(d) ? null : 'Pincode must be 6 digits';
  }

  @override
  Widget build(BuildContext context) {
    final compiled = _compiledAddress;
    final salesmanItems = {
      widget.session.user.displayName,
    }.toList();

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.description_outlined,
                    color: AppColors.blue,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Retailer Onboarding Form',
                      style: TextStyle(
                        fontSize: context.fit(17),
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.border),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ───────── 1. Basic Details ─────────
                  _sectionHeader(Icons.storefront_outlined, 'Basic Details'),
                  const SizedBox(height: 12),
                  _fieldLabel('ASSIGN TO SALESMAN', requiredField: true),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: _assignedSalesman,
                    isExpanded: true,
                    items: salesmanItems
                        .map(
                          (s) => DropdownMenuItem<String>(
                            value: s,
                            child: Text(s,
                                style: const TextStyle(
                                    fontSize: 14, color: AppColors.text)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _assignedSalesman = v);
                    },
                    decoration: _inputDeco(),
                  ),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'LICENSE RETAILER NAME',
                    requiredField: true,
                    controller: _licenseName,
                    validator: requiredValidator,
                  ),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'LICENSE NUMBER',
                    requiredField: true,
                    controller: _licenseNo,
                    focusNode: _licenseFocus,
                    validator: requiredValidator,
                  ),
                  _availability(_licenseAvailable, _checkingLicense),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'SHOP NAME',
                    requiredField: true,
                    controller: _shopName,
                    validator: requiredValidator,
                  ),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'CONTACT NUMBER',
                    requiredField: true,
                    controller: _contact,
                    focusNode: _contactFocus,
                    keyboardType: TextInputType.phone,
                    validator: _req10,
                  ),
                  _availability(_contactAvailable, _checkingContact),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'EMAIL ADDRESS',
                    controller: _email,
                    hint: 'retailer@domain.com',
                    keyboardType: TextInputType.emailAddress,
                    validator: _emailValidator,
                  ),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'ALTERNATE CONTACT',
                    controller: _altContact,
                    keyboardType: TextInputType.phone,
                    validator: _opt10,
                  ),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'SHOP OPERATOR NAME',
                    controller: _opName,
                  ),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'SHOP OPERATOR CONTACT',
                    controller: _opNumber,
                    keyboardType: TextInputType.phone,
                    validator: _opt10,
                  ),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'AREA / TERRITORY',
                    controller: _areaTerritory,
                  ),
                  const SizedBox(height: 14),
                  _fieldLabel('OUTLET TYPE', requiredField: true),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: _outlet,
                    isExpanded: true,
                    items: kOutletTypes
                        .map(
                          (o) => DropdownMenuItem<String>(
                            value: o,
                            child: Text(o,
                                style: const TextStyle(
                                    fontSize: 14, color: AppColors.text)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _outlet = v);
                    },
                    decoration: _inputDeco(),
                  ),

                  const SizedBox(height: 22),

                  // ───────── 2. Choose Shop Location ─────────
                  _sectionHeader(
                      Icons.add_location_alt_outlined, 'Choose Shop Location'),
                  const SizedBox(height: 12),
                  _LocationModeCard(
                    title: 'USE CURRENT GPS LOCATION',
                    subtitle:
                        'Recommended: Use when physically at the shop outlet',
                    icon: Icons.my_location_rounded,
                    selected: _locationMode == 'gps',
                    onTap: () => setState(() => _locationMode = 'gps'),
                  ),
                  const SizedBox(height: 10),
                  _LocationModeCard(
                    title: 'SEARCH SHOP ADDRESS & FETCH GPS',
                    subtitle:
                        'Search any location, city, or marketplace across India',
                    icon: Icons.location_searching_rounded,
                    selected: _locationMode == 'search',
                    onTap: () => setState(() => _locationMode = 'search'),
                  ),
                  if (_locationMode == 'search') ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _addressSearchCtrl,
                            textInputAction: TextInputAction.search,
                            onSubmitted: (_) => _searchAddress(),
                            decoration: _inputDeco(
                                hint: 'Search market, street, city...'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 44,
                          child: FilledButton(
                            onPressed:
                                _searchingAddress ? null : _searchAddress,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.blue,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: _searchingAddress
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Search'),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(Icons.info_outline_rounded,
                              size: 18, color: AppColors.blue),
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              text: 'Validation Notice: ',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1E3A8A),
                              ),
                              children: [
                                TextSpan(
                                  text:
                                      'Make sure you are physically located at the shop outlet when clicking Get Coordinates to ensure correct tracking logs.',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w400,
                                    color: Color(0xFF1E40AF),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'HOUSE / SHOP NO.',
                    requiredField: true,
                    controller: _building,
                    validator: requiredValidator,
                  ),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'STREET / ROAD NAME',
                    requiredField: true,
                    controller: _street,
                    validator: requiredValidator,
                  ),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'LANDMARK',
                    controller: _landmark,
                    hint: 'e.g. Near Metro Station',
                  ),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'AREA / LOCALITY',
                    requiredField: true,
                    controller: _locality,
                    validator: requiredValidator,
                  ),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'CITY',
                    requiredField: true,
                    controller: _city,
                    validator: requiredValidator,
                  ),
                  const SizedBox(height: 14),
                  _fieldLabel('STATE', requiredField: true),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: _state,
                    isExpanded: true,
                    hint: const Text('Select State',
                        style: TextStyle(fontSize: 13, color: AppColors.muted)),
                    items: kIndianStates
                        .map(
                          (s) => DropdownMenuItem<String>(
                            value: s,
                            child: Text(s,
                                style: const TextStyle(
                                    fontSize: 14, color: AppColors.text)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _state = v),
                    validator: (v) =>
                        v == null ? 'Please select a state' : null,
                    decoration: _inputDeco(),
                  ),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'PINCODE',
                    requiredField: true,
                    controller: _pincode,
                    keyboardType: TextInputType.number,
                    validator: _pinValidator,
                  ),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'COUNTRY',
                    controller: _country,
                  ),
                  const SizedBox(height: 14),
                  _gradientActionButton(
                    icon: Icons.location_on_outlined,
                    label: _fetchingLocation
                        ? 'Fetching Location...'
                        : 'Use Current Location',
                    loading: _fetchingLocation,
                    onTap: _fetchingLocation ? null : _fetchLocation,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'MAP PREVIEW (DRAG MARKER TO SELECT/ADJUST LOCATION PRECISELY)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _openMapPicker,
                        icon: const Icon(Icons.map_outlined, size: 15),
                        label: const Text('Map Pin',
                            style: TextStyle(fontSize: 12)),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.blue,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.push_pin_rounded,
                                size: 14, color: Color(0xFFEF4444)),
                            SizedBox(width: 5),
                            Text(
                              'COMPILED FULL ADDRESS',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                                color: AppColors.blue,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          compiled.isEmpty
                              ? 'Pending address inputs...'
                              : compiled,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: compiled.isEmpty
                                ? AppColors.muted
                                : AppColors.text,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _coordTile(
                                'LATITUDE',
                                _latitude.toStringAsFixed(6),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _coordTile(
                                'LONGITUDE',
                                _longitude.toStringAsFixed(6),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEFCE8),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFDE047)),
                    ),
                    child: InkWell(
                      onTap: () => setState(
                          () => _confirmLocation = !_confirmLocation),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Checkbox(
                            value: _confirmLocation,
                            onChanged: (v) =>
                                setState(() => _confirmLocation = v ?? false),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(top: 4),
                              child: Text.rich(
                                TextSpan(
                                  text: 'Confirm Location: ',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF854D0E),
                                  ),
                                  children: [
                                    TextSpan(
                                      text:
                                          'I verify that the full address layout and GPS coordinates exactly match the actual retail shop location.',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w500,
                                        color: Color(0xFFA16207),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 22),

                  // ───────── 3. Photo Documentation ─────────
                  _sectionHeader(
                      Icons.photo_camera_outlined, 'Photo Documentation'),
                  const SizedBox(height: 12),
                  _fieldLabel('LICENSE PHOTO (OPTIONAL)'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _photoActionBtn(
                          icon: Icons.camera_alt_outlined,
                          label: 'Capture',
                          bg: AppColors.blue,
                          fg: Colors.white,
                          onTap: () => _pickLicensePhoto(ImageSource.camera),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _photoActionBtn(
                          icon: Icons.upload_rounded,
                          label: 'Choose File',
                          bg: const Color(0xFFEFF6FF),
                          fg: AppColors.blue,
                          border: const Color(0xFFBFDBFE),
                          onTap: () => _pickLicensePhoto(ImageSource.gallery),
                        ),
                      ),
                    ],
                  ),
                  if (_licensePhotoPath != null) ...[
                    const SizedBox(height: 10),
                    _photoChip(
                      path: _licensePhotoPath!,
                      onRemove: () => setState(() => _licensePhotoPath = null),
                    ),
                  ],
                  const SizedBox(height: 14),
                  _fieldLabel('SHOP PHOTOS (OPTIONAL)'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _photoActionBtn(
                          icon: Icons.camera_alt_outlined,
                          label: 'Capture',
                          bg: const Color(0xFF10B981),
                          fg: Colors.white,
                          onTap: () => _pickShopPhotos(ImageSource.camera),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _photoActionBtn(
                          icon: Icons.upload_rounded,
                          label: 'Choose Files',
                          bg: const Color(0xFFECFDF5),
                          fg: const Color(0xFF059669),
                          border: const Color(0xFFA7F3D0),
                          onTap: () => _pickShopPhotos(ImageSource.gallery),
                        ),
                      ),
                    ],
                  ),
                  if (_shopPhotoPaths.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < _shopPhotoPaths.length; i++)
                          _photoChip(
                            path: _shopPhotoPaths[i],
                            onRemove: () =>
                                setState(() => _shopPhotoPaths.removeAt(i)),
                          ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 22),

                  // ───────── 4. Business Info ─────────
                  _sectionHeader(Icons.bar_chart_rounded, 'Business Info'),
                  const SizedBox(height: 12),
                  _fieldLabel('MOST SELLING BRANDS', requiredField: true),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _brandCtrls.length; i++) ...[
                    TextFormField(
                      controller: _brandCtrls[i],
                      textCapitalization: TextCapitalization.words,
                      style:
                          const TextStyle(fontSize: 14, color: AppColors.text),
                      decoration: _inputDeco(hint: 'Brand ${i + 1}'),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () {
                        setState(
                            () => _brandCtrls.add(TextEditingController()));
                      },
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text(
                        'Add More',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.blue,
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _fieldLabel('CATEGORY PREFERENCE'),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: _pickCategories,
                    borderRadius: BorderRadius.circular(10),
                    child: InputDecorator(
                      decoration: _inputDeco().copyWith(
                        suffixIcon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: AppColors.muted,
                        ),
                      ),
                      child: Text(
                        _selectedCategories.isEmpty
                            ? 'Select categories'
                            : _selectedCategories.join(', '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          color: _selectedCategories.isEmpty
                              ? AppColors.muted
                              : AppColors.text,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _textField(
                    label: 'AVG MONTHLY PURCHASE (CASES)',
                    controller: _purchaseCases,
                    keyboardType: TextInputType.number,
                  ),

                  const SizedBox(height: 22),

                  // ───────── 5. Scoring (1-5) ─────────
                  _sectionHeader(Icons.star_outline_rounded, 'Scoring (1-5)'),
                  const SizedBox(height: 12),
                  for (final item in _scoreItems) ...[
                    Text(
                      item.$2,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (var score = 1; score <= 5; score++) ...[
                          _ScoreCircleButton(
                            number: score,
                            selected: _scores[item.$1] == score,
                            onTap: () =>
                                setState(() => _scores[item.$1] = score),
                          ),
                          if (score < 5) const SizedBox(width: 10),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],

                  const SizedBox(height: 8),
                  _gradientActionButton(
                    icon: Icons.send_rounded,
                    label: 'Submit Retailer Form',
                    loading: _submitting,
                    onTap: _submitting ? null : _submit,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(IconData icon, String title) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 19, color: AppColors.blue),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Divider(height: 1, color: AppColors.border),
      ],
    );
  }

  Widget _fieldLabel(String label, {bool requiredField = false}) {
    if (!requiredField) {
      return Text(
        label,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
          color: AppColors.muted,
        ),
      );
    }
    return RichText(
      text: TextSpan(
        text: '$label ',
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
          color: AppColors.muted,
        ),
        children: const [
          TextSpan(
            text: '*',
            style: TextStyle(
              color: Color(0xFFEF4444),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _textField({
    required String label,
    required TextEditingController controller,
    bool requiredField = false,
    String? hint,
    FocusNode? focusNode,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(label, requiredField: requiredField),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          focusNode: focusNode,
          keyboardType: keyboardType,
          textInputAction: TextInputAction.next,
          validator: validator,
          style: const TextStyle(fontSize: 14, color: AppColors.text),
          decoration: _inputDeco(hint: hint),
        ),
      ],
    );
  }

  InputDecoration _inputDeco({String? hint}) {
    OutlineInputBorder b(Color c, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 13, color: AppColors.muted),
      filled: true,
      fillColor: AppColors.inputBg,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: b(AppColors.border, 1),
      enabledBorder: b(AppColors.border, 1),
      focusedBorder: b(AppColors.blue, 1.5),
    );
  }

  Widget _availability(bool? ok, bool checking) {
    if (checking) {
      return const Padding(
        padding: EdgeInsets.only(top: 4),
        child: Text(
          'Checking availability...',
          style: TextStyle(fontSize: 11, color: AppColors.muted),
        ),
      );
    }
    if (ok == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        ok ? 'Available' : 'Already registered',
        style: TextStyle(
          fontSize: 11,
          color: ok ? AppColors.successText : AppColors.dangerText,
        ),
      ),
    );
  }

  Widget _coordTile(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFDBEAFE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
        ],
      ),
    );
  }

  Widget _photoActionBtn({
    required IconData icon,
    required String label,
    required Color bg,
    required Color fg,
    Color? border,
    required VoidCallback onTap,
  }) {
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: border != null ? BorderSide(color: border) : BorderSide.none,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: 44,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _photoChip({
    required String path,
    required VoidCallback onRemove,
  }) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.file(
            File(path),
            width: 68,
            height: 68,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              width: 68,
              height: 68,
              color: AppColors.inputBg,
              child: const Icon(Icons.image_outlined, color: AppColors.muted),
            ),
          ),
        ),
        Positioned(
          top: -6,
          right: -6,
          child: GestureDetector(
            onTap: onRemove,
            child: Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(
                color: AppColors.dangerText,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close_rounded,
                  size: 14, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }

  Widget _gradientActionButton({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    bool loading = false,
  }) {
    return Opacity(
      opacity: onTap == null && !loading ? 0.5 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: loading ? null : onTap,
          borderRadius: BorderRadius.circular(12),
          child: Ink(
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: const LinearGradient(
                colors: [Color(0xFF2563EB), Color(0xFF10B981)],
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (loading)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                else
                  Icon(icon, color: Colors.white, size: 19),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LocationModeCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _LocationModeCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.blue : AppColors.text;
    return Material(
      color: selected ? const Color(0xFFF0F7FF) : AppColors.inputBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? AppColors.blue : AppColors.border,
          width: selected ? 1.8 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Column(
            children: [
              Icon(icon, size: 22, color: selected ? AppColors.blue : AppColors.muted),
              const SizedBox(height: 6),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                  color: fg,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScoreCircleButton extends StatelessWidget {
  final int number;
  final bool selected;
  final VoidCallback onTap;

  const _ScoreCircleButton({
    required this.number,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.blue : const Color(0xFFF8FAFC),
      shape: CircleBorder(
        side: BorderSide(
          color: selected ? AppColors.blue : AppColors.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 38,
          height: 38,
          child: Center(
            child: Text(
              '$number',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : AppColors.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
