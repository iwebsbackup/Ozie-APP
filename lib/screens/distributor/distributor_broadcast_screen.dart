import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api_client.dart';
import '../../widgets/app_widgets.dart';
import '../test/location_picker_screen.dart';
import 'distributor_whatsapp_report_screen.dart';
import 'manage/manage_models.dart';
import 'manage/manage_service.dart';

/// Distributor -> Broadcast notification composer.
/// Sends rich notifications (title, body, URL, photo, video, shared location)
/// to retailer categories (A, B, C, D / All) or searched individual retailers.
class DistributorBroadcastScreen extends StatefulWidget {
  const DistributorBroadcastScreen({super.key});

  @override
  State<DistributorBroadcastScreen> createState() =>
      _DistributorBroadcastScreenState();
}

class _DistributorBroadcastScreenState
    extends State<DistributorBroadcastScreen> {
  static const _categories = ['A', 'B', 'C', 'D'];
  static const int _maxPhotoBytes = 10 * 1024 * 1024;
  static const int _maxVideoBytes = 50 * 1024 * 1024;

  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  final _urlCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  final _imagePicker = ImagePicker();

  // Target selection state
  String _targetMode = 'category'; // 'category' | 'individual'
  bool _allCategories = false;
  final Set<String> _selectedCategories = {'A'};

  // Individual retailer search state
  String _searchCategoryFilter = '';
  List<RetailerItem> _retailers = [];
  bool _loadingRetailers = false;
  String? _retailerError;
  final Map<int, RetailerItem> _selectedRetailers = {};
  Timer? _searchDebounce;

  // Attachments state
  String? _photoPath;
  Uint8List? _photoBytes;
  String _photoName = '';
  String? _videoPath;
  Uint8List? _videoBytes;
  String _videoName = '';
  int _videoSizeBytes = 0;

  // Others -> Share location state
  double? _latitude;
  double? _longitude;
  String _locationAddress = '';
  bool _fetchingLocation = false;

  // Overview & send state
  Map<String, int> _categoryCounts = {};
  List<BroadcastItem> _recentBroadcasts = [];
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _loadOverview();
    _loadRetailers();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    _urlCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadOverview() async {
    try {
      final ov = await DistributorManageService.getBroadcastOverview(limit: 15);
      if (!mounted) return;
      setState(() {
        _categoryCounts = ov.categoryCounts;
        _recentBroadcasts = ov.items;
      });
    } catch (_) {
      // Non-fatal: UI works cleanly even before backend overview is populated.
    }
  }

  Future<void> _loadRetailers() async {
    setState(() {
      _loadingRetailers = true;
      _retailerError = null;
    });
    try {
      final page = await DistributorManageService.getRetailers(
        page: 1,
        limit: 30,
        search: _searchCtrl.text.trim(),
        category: _searchCategoryFilter,
      );
      if (!mounted) return;
      setState(() {
        _retailers = page.items;
        _loadingRetailers = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _retailerError = e.message;
        _loadingRetailers = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _retailerError = 'Could not load retailers.';
        _loadingRetailers = false;
      });
    }
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), _loadRetailers);
  }

  void _toggleAllCategories() {
    setState(() {
      _allCategories = true;
      _selectedCategories.clear();
    });
  }

  void _toggleCategory(String cat) {
    setState(() {
      _allCategories = false;
      if (_selectedCategories.contains(cat)) {
        if (_selectedCategories.length > 1) {
          _selectedCategories.remove(cat);
        }
      } else {
        _selectedCategories.add(cat);
      }
    });
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final x = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 82,
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (bytes.length > _maxPhotoBytes) {
        if (mounted) {
          showStatus(context, 'Photo must be under 10 MB.', error: true);
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _photoPath = x.path.isNotEmpty ? x.path : null;
        _photoBytes = bytes;
        _photoName = x.name.isNotEmpty ? x.name : 'photo.jpg';
      });
    } catch (_) {
      if (mounted) showStatus(context, 'Could not pick photo.', error: true);
    }
  }

  void _showPhotoOptions() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined,
                  color: AppColors.blue),
              title: const Text('Take Photo'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickPhoto(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined,
                  color: AppColors.blue),
              title: const Text('Choose from Gallery'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickPhoto(ImageSource.gallery);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _pickVideoFromCameraOrGallery(ImageSource source) async {
    try {
      final x = await _imagePicker.pickVideo(
        source: source,
        maxDuration: const Duration(minutes: 3),
      );
      if (x == null) return;
      final size = await x.length();
      if (size <= 0 || size > _maxVideoBytes) {
        if (mounted) {
          showStatus(context, 'Video must be under 50 MB.', error: true);
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _videoPath = x.path;
        _videoBytes = null;
        _videoName = x.name.isNotEmpty ? x.name : 'video.mp4';
        _videoSizeBytes = size;
      });
    } catch (_) {
      if (mounted) showStatus(context, 'Could not pick video.', error: true);
    }
  }

  Future<void> _pickVideoFile() async {
    try {
      final f = await FilePicker.pickFile(type: FileType.video);
      if (f == null) return;
      final size = (await f.length()) ?? 0;
      if (size <= 0 || size > _maxVideoBytes) {
        if (mounted) {
          showStatus(context, 'Video must be under 50 MB.', error: true);
        }
        return;
      }
      final path = f.path ?? '';
      final bytes = path.isEmpty ? await f.readAsBytes() : null;
      if (!mounted) return;
      setState(() {
        _videoPath = path.isNotEmpty ? path : null;
        _videoBytes = bytes;
        _videoName = f.name.isNotEmpty ? f.name : 'video.mp4';
        _videoSizeBytes = size;
      });
    } catch (_) {
      if (mounted) showStatus(context, 'Could not open video file.', error: true);
    }
  }

  void _showVideoOptions() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.videocam_outlined,
                  color: Color(0xFF7C4DFF)),
              title: const Text('Record Video'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickVideoFromCameraOrGallery(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.video_library_outlined,
                  color: Color(0xFF7C4DFF)),
              title: const Text('Choose Video from Gallery'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickVideoFromCameraOrGallery(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.folder_open_outlined,
                  color: Color(0xFF7C4DFF)),
              title: const Text('Browse Video File'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickVideoFile();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _fetchingLocation = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) {
          showStatus(context, 'Please enable GPS / location services.',
              error: true);
        }
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        if (mounted) {
          showStatus(context, 'Location permission denied.', error: true);
        }
        return;
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      String addr = '';
      try {
        final marks =
            await Geocoding().placemarkFromCoordinates(p.latitude, p.longitude);
        if (marks.isNotEmpty) {
          final m = marks.first;
          final parts = <String?>[
            m.street,
            m.subLocality,
            m.locality,
            m.administrativeArea,
            m.postalCode,
          ]
              .map((e) => e?.trim() ?? '')
              .where((e) => e.isNotEmpty)
              .toList();
          addr = parts.join(', ');
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _latitude = p.latitude;
        _longitude = p.longitude;
        _locationAddress = addr.isNotEmpty
            ? addr
            : '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}';
      });
    } catch (_) {
      if (mounted) {
        showStatus(context, 'Unable to fetch current location.', error: true);
      }
    } finally {
      if (mounted) setState(() => _fetchingLocation = false);
    }
  }

  Future<void> _pickOnMap() async {
    final picked = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(builder: (_) => const LocationPickerScreen()),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _latitude = picked.lat;
      _longitude = picked.lng;
      _locationAddress = picked.address.isNotEmpty
          ? picked.address
          : '${picked.lat.toStringAsFixed(5)}, ${picked.lng.toStringAsFixed(5)}';
    });
  }

  String? _validateUrl(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return null;
    final candidate =
        s.toLowerCase().startsWith('http://') || s.toLowerCase().startsWith('https://')
            ? s
            : 'https://$s';
    final uri = Uri.tryParse(candidate);
    if (uri == null || !uri.hasAuthority || !uri.host.contains('.')) {
      return 'Enter a valid URL (e.g. https://example.com)';
    }
    return null;
  }

  String _targetSummaryText() {
    if (_targetMode == 'category') {
      if (_allCategories) {
        final cnt = _categoryCounts['ALL'];
        return cnt != null
            ? 'Target: All Categories ($cnt retailers)'
            : 'Target: All Categories';
      }
      final cats = _selectedCategories.toList()..sort();
      return 'Target: Category ${cats.join(", ")} Retailers';
    }
    if (_selectedRetailers.isEmpty) {
      return 'Select at least one retailer to send';
    }
    if (_selectedRetailers.length == 1) {
      return 'Target: ${_selectedRetailers.values.first.title}';
    }
    return 'Target: ${_selectedRetailers.length} selected retailers';
  }

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_targetMode == 'individual' && _selectedRetailers.isEmpty) {
      showStatus(context, 'Please search and select a retailer.', error: true);
      return;
    }

    setState(() => _sending = true);
    try {
      final locUrl = (_latitude != null && _longitude != null)
          ? 'https://maps.google.com/?q=$_latitude,$_longitude'
          : '';
      final result = await DistributorManageService.sendBroadcast(
        targetMode: _targetMode,
        categories: _targetMode == 'category'
            ? (_allCategories ? ['ALL'] : (_selectedCategories.toList()..sort()))
            : const [],
        retailerIds: _targetMode == 'individual'
            ? _selectedRetailers.keys.toList()
            : const [],
        title: _titleCtrl.text.trim(),
        body: _bodyCtrl.text.trim(),
        url: _urlCtrl.text.trim(),
        photoPath: _photoPath,
        photoBytes: _photoBytes,
        photoFilename: _photoName.isEmpty ? 'photo.jpg' : _photoName,
        videoPath: _videoPath,
        videoBytes: _videoBytes,
        videoFilename: _videoName.isEmpty ? 'video.mp4' : _videoName,
        latitude: _latitude,
        longitude: _longitude,
        locationAddress: _locationAddress,
        locationUrl: locUrl,
      );
      if (!mounted) return;
      showStatus(
        context,
        result.message.isNotEmpty
            ? result.message
            : 'Broadcast sent to ${result.recipientCount} retailer(s).',
      );
      _resetFormAfterSend();
      _loadOverview();
    } on ApiException catch (e) {
      if (mounted) showStatus(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        showStatus(context, 'Failed to send broadcast. Please try again.',
            error: true);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _resetFormAfterSend() {
    setState(() {
      _titleCtrl.clear();
      _bodyCtrl.clear();
      _urlCtrl.clear();
      _photoPath = null;
      _photoBytes = null;
      _photoName = '';
      _videoPath = null;
      _videoBytes = null;
      _videoName = '';
      _videoSizeBytes = 0;
      _latitude = null;
      _longitude = null;
      _locationAddress = '';
    });
  }

  void _openHistorySheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (_, ctrl) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Row(
                children: [
                  Icon(Icons.history_rounded, color: AppColors.blue),
                  SizedBox(width: 8),
                  Text(
                    'Recent Broadcasts',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.border),
            Expanded(
              child: _recentBroadcasts.isEmpty
                  ? const Center(
                      child: Text(
                        'No broadcasts sent yet.',
                        style: TextStyle(color: AppColors.muted),
                      ),
                    )
                  : ListView.separated(
                      controller: ctrl,
                      padding: const EdgeInsets.all(16),
                      itemCount: _recentBroadcasts.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final b = _recentBroadcasts[i];
                        final badge = b.isCategory
                            ? 'Cat ${b.targetCategories.isEmpty ? "ALL" : b.targetCategories}'
                            : (b.isIndividual ? 'Individual' : 'Broadcast');
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      b.title,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.text,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: AppColors.blue.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      '$badge • ${b.recipientCount}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.blue,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                b.body,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.muted,
                                ),
                              ),
                              if (b.photoUrl.isNotEmpty ||
                                  b.videoUrl.isNotEmpty ||
                                  b.url.isNotEmpty ||
                                  b.locationUrl.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    if (b.photoUrl.isNotEmpty)
                                      _miniTag(Icons.image_outlined, 'Photo'),
                                    if (b.videoUrl.isNotEmpty)
                                      _miniTag(
                                          Icons.videocam_outlined, 'Video'),
                                    if (b.url.isNotEmpty)
                                      _miniTag(Icons.link_rounded, 'URL'),
                                    if (b.locationUrl.isNotEmpty)
                                      _miniTag(Icons.location_on_outlined,
                                          'Location'),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 6),
                              Text(
                                formatDate(b.createdAt),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _miniTag(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.inputBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: AppColors.muted),
            const SizedBox(width: 4),
            Text(label,
                style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          ],
        ),
      );

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB';
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: const HugeIcon(
            icon: HugeIcons.strokeRoundedChevronLeft,
            color: AppColors.text,
            strokeWidth: 1.5,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text(
          'Broadcast',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Broadcast History',
            icon: const Icon(Icons.history_rounded, color: AppColors.text),
            onPressed: _openHistorySheet,
          ),
          IconButton(
            tooltip: 'WhatsApp Reports',
            icon: const Icon(Icons.chat_outlined, color: AppColors.muted),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const DistributorWhatsappReportScreen(),
              ),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                children: [
                  _buildAudienceSection(),
                  const SizedBox(height: 16),
                  _buildMessageFormCard(),
                  const SizedBox(height: 16),
                  _buildMediaUploadCard(),
                  const SizedBox(height: 16),
                  _buildOthersLocationCard(),
                ],
              ),
            ),
            _buildBottomBar(),
          ],
        ),
      ),
    );
  }

  // ───────────── 1. Top Audience Selector (Category A/B/C/D + Individual) ─────────────

  Widget _buildAudienceSection() {
    return _SectionCard(
      icon: Icons.groups_rounded,
      iconColor: AppColors.blue,
      title: 'Select Retailers',
      subtitle: 'Choose retailer category (A, B, C, D) or pick individually',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Mode segmented switch
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _ModeButton(
                    label: 'By Category',
                    icon: Icons.category_outlined,
                    selected: _targetMode == 'category',
                    onTap: () => setState(() => _targetMode = 'category'),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _ModeButton(
                    label: 'Individual Retailer',
                    icon: Icons.person_search_outlined,
                    selected: _targetMode == 'individual',
                    onTap: () => setState(() => _targetMode = 'individual'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_targetMode == 'category')
            _buildCategorySelector()
          else
            _buildIndividualRetailerPicker(),
        ],
      ),
    );
  }

  Widget _buildCategorySelector() {
    Color catColor(String c) => switch (c) {
          'A' => const Color(0xFF0A7A50),
          'B' => const Color(0xFF1A6FD4),
          'C' => const Color(0xFFB45309),
          'D' => const Color(0xFF7C4DFF),
          _ => AppColors.text,
        };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _CategoryChip(
              label: 'All',
              count: _categoryCounts['ALL'],
              selected: _allCategories,
              color: AppColors.blue,
              onTap: _toggleAllCategories,
            ),
            for (final c in _categories)
              _CategoryChip(
                label: 'Cat $c',
                count: _categoryCounts[c],
                selected: !_allCategories && _selectedCategories.contains(c),
                color: catColor(c),
                onTap: () => _toggleCategory(c),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Notification will be delivered to all retailers in the selected category.',
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      ],
    );
  }

  Widget _buildIndividualRetailerPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_selectedRetailers.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in _selectedRetailers.values)
                Chip(
                  backgroundColor: AppColors.blue.withValues(alpha: 0.1),
                  side: BorderSide(color: AppColors.blue.withValues(alpha: 0.3)),
                  label: Text(
                    '${r.title}${r.category.isNotEmpty ? " (${r.category})" : ""}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.blue,
                    ),
                  ),
                  deleteIcon: const Icon(Icons.close,
                      size: 16, color: AppColors.blue),
                  onDeleted: () =>
                      setState(() => _selectedRetailers.remove(r.id)),
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        TextField(
          controller: _searchCtrl,
          onChanged: _onSearchChanged,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search retailer by name, shop, phone or code...',
            hintStyle: const TextStyle(fontSize: 13, color: AppColors.muted),
            prefixIcon: const Icon(Icons.search_rounded,
                size: 20, color: AppColors.muted),
            suffixIcon: _searchCtrl.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear,
                        size: 18, color: AppColors.muted),
                    onPressed: () {
                      _searchCtrl.clear();
                      _loadRetailers();
                    },
                  )
                : null,
            filled: true,
            fillColor: AppColors.inputBg,
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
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
              borderSide: const BorderSide(color: AppColors.blue, width: 1.4),
            ),
          ),
        ),
        const SizedBox(height: 8),
        // Quick category filter inside search
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final f in ['', ..._categories])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(f.isEmpty ? 'All' : 'Cat $f'),
                    selected: _searchCategoryFilter == f,
                    selectedColor: AppColors.blue.withValues(alpha: 0.14),
                    backgroundColor: AppColors.inputBg,
                    side: BorderSide(
                      color: _searchCategoryFilter == f
                          ? AppColors.blue
                          : AppColors.border,
                    ),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _searchCategoryFilter == f
                          ? AppColors.blue
                          : AppColors.text,
                    ),
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) {
                      setState(() => _searchCategoryFilter = f);
                      _loadRetailers();
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          constraints: const BoxConstraints(maxHeight: 240),
          decoration: BoxDecoration(
            color: AppColors.inputBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: _loadingRetailers
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                )
              : _retailerError != null
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(_retailerError!,
                                style: const TextStyle(
                                    color: AppColors.dangerText, fontSize: 13)),
                          ),
                          TextButton(
                            onPressed: _loadRetailers,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    )
                  : _retailers.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(20),
                          child: Center(
                            child: Text(
                              'No matching retailers found.',
                              style: TextStyle(
                                  fontSize: 13, color: AppColors.muted),
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: _retailers.length,
                          separatorBuilder: (_, _) => const Divider(
                              height: 1, color: AppColors.border),
                          itemBuilder: (_, i) {
                            final r = _retailers[i];
                            final selected =
                                _selectedRetailers.containsKey(r.id);
                            final subtitleParts = <String>[
                              if (r.name.isNotEmpty && r.name != r.title) r.name,
                              if (r.mobile.isNotEmpty) r.mobile,
                              if (r.city.isNotEmpty) r.city,
                            ];
                            return InkWell(
                              onTap: () {
                                setState(() {
                                  if (selected) {
                                    _selectedRetailers.remove(r.id);
                                  } else {
                                    _selectedRetailers[r.id] = r;
                                  }
                                });
                              },
                              child: Container(
                                color: selected
                                    ? AppColors.blue.withValues(alpha: 0.06)
                                    : null,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 18,
                                      backgroundColor: selected
                                          ? AppColors.blue
                                          : AppColors.blue.withValues(alpha: 0.1),
                                      child: Text(
                                        r.title.isNotEmpty
                                            ? r.title[0].toUpperCase()
                                            : 'R',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: selected
                                              ? Colors.white
                                              : AppColors.blue,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            r.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.text,
                                            ),
                                          ),
                                          if (subtitleParts.isNotEmpty)
                                            Text(
                                              subtitleParts.join(' • '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.muted,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    if (r.category.isNotEmpty)
                                      Container(
                                        margin:
                                            const EdgeInsets.only(right: 8),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppColors.card,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                              color: AppColors.border),
                                        ),
                                        child: Text(
                                          r.category,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.text,
                                          ),
                                        ),
                                      ),
                                    Icon(
                                      selected
                                          ? Icons.check_circle_rounded
                                          : Icons.radio_button_unchecked_rounded,
                                      color: selected
                                          ? AppColors.blue
                                          : AppColors.muted,
                                      size: 22,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }

  // ───────────── 2. Message Form Card (Title, Body, URL) ─────────────

  Widget _buildMessageFormCard() {
    return _SectionCard(
      icon: Icons.campaign_outlined,
      iconColor: const Color(0xFF0099FF),
      title: 'Broadcast Details',
      subtitle: 'Appears in the retailer\'s notifications',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel('Title *'),
          TextFormField(
            controller: _titleCtrl,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 200,
            validator: requiredValidator,
            decoration: _boxInputDecoration(
              hint: 'e.g. Weekend Scheme Offer',
              icon: Icons.title_rounded,
            ).copyWith(counterText: ''),
          ),
          const SizedBox(height: 14),
          _fieldLabel('Body *'),
          TextFormField(
            controller: _bodyCtrl,
            textCapitalization: TextCapitalization.sentences,
            minLines: 4,
            maxLines: 7,
            validator: requiredValidator,
            decoration: _boxInputDecoration(
              hint: 'Write your message for retailers...',
              icon: Icons.notes_rounded,
              alignTop: true,
            ),
          ),
          const SizedBox(height: 14),
          _fieldLabel('URL (Optional)'),
          TextFormField(
            controller: _urlCtrl,
            keyboardType: TextInputType.url,
            validator: _validateUrl,
            decoration: _boxInputDecoration(
              hint: 'https://example.com/offer',
              icon: Icons.link_rounded,
            ).copyWith(
              suffixIcon: _urlCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear,
                          size: 18, color: AppColors.muted),
                      onPressed: () => setState(() => _urlCtrl.clear()),
                    )
                  : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    );
  }

  // ───────────── 3. Media Uploads Card (Photo & Video) ─────────────

  Widget _buildMediaUploadCard() {
    return _SectionCard(
      icon: Icons.perm_media_outlined,
      iconColor: const Color(0xFF7C4DFF),
      title: 'Media Attachments',
      subtitle: 'Optionally attach a photo or video',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Upload Photo
          if (_photoBytes == null)
            _UploadTile(
              icon: Icons.add_photo_alternate_outlined,
              color: AppColors.blue,
              title: 'Upload Photo',
              subtitle: 'JPG, PNG or WEBP (max 10 MB)',
              onTap: _showPhotoOptions,
            )
          else
            Container(
              decoration: BoxDecoration(
                color: AppColors.inputBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(12)),
                    child: Image.memory(
                      _photoBytes!,
                      width: double.infinity,
                      height: 165,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                    child: Row(
                      children: [
                        const Icon(Icons.image_outlined,
                            size: 18, color: AppColors.blue),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$_photoName • ${_formatBytes(_photoBytes!.length)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.text),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Change photo',
                          icon: const Icon(Icons.edit_outlined,
                              size: 18, color: AppColors.blue),
                          onPressed: _showPhotoOptions,
                        ),
                        IconButton(
                          tooltip: 'Remove photo',
                          icon: const Icon(Icons.close_rounded,
                              size: 18, color: AppColors.dangerText),
                          onPressed: () => setState(() {
                            _photoPath = null;
                            _photoBytes = null;
                            _photoName = '';
                          }),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          // Upload Video
          if (_videoPath == null && _videoBytes == null)
            _UploadTile(
              icon: Icons.video_call_outlined,
              color: const Color(0xFF7C4DFF),
              title: 'Upload Video',
              subtitle: 'MP4, MOV or WEBM (max 50 MB)',
              onTap: _showVideoOptions,
            )
          else
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
              decoration: BoxDecoration(
                color: const Color(0xFF7C4DFF).withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border:
                    Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: const Color(0xFF7C4DFF).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.play_circle_filled_rounded,
                        color: Color(0xFF7C4DFF), size: 24),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _videoName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.text,
                          ),
                        ),
                        Text(
                          'Video attached • ${_formatBytes(_videoSizeBytes)}',
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Change video',
                    icon: const Icon(Icons.edit_outlined,
                        size: 18, color: Color(0xFF7C4DFF)),
                    onPressed: _showVideoOptions,
                  ),
                  IconButton(
                    tooltip: 'Remove video',
                    icon: const Icon(Icons.close_rounded,
                        size: 18, color: AppColors.dangerText),
                    onPressed: () => setState(() {
                      _videoPath = null;
                      _videoBytes = null;
                      _videoName = '';
                      _videoSizeBytes = 0;
                    }),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ───────────── 4. Others -> Share Location Card ─────────────

  Widget _buildOthersLocationCard() {
    final hasLocation = _latitude != null && _longitude != null;
    return _SectionCard(
      icon: Icons.tune_rounded,
      iconColor: const Color(0xFFE53935),
      title: 'Others',
      subtitle: 'Share location with retailers',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _fetchingLocation ? null : _useCurrentLocation,
                  icon: _fetchingLocation
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location_rounded, size: 18),
                  label: Text(
                      _fetchingLocation ? 'Locating...' : 'Share Location'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFE53935),
                    side: BorderSide(
                        color: const Color(0xFFE53935).withValues(alpha: 0.45)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickOnMap,
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('Pick on Map'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.blue,
                    side: BorderSide(color: AppColors.blue.withValues(alpha: 0.45)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
          if (hasLocation) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
              decoration: BoxDecoration(
                color: const Color(0xFFE53935).withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: const Color(0xFFE53935).withValues(alpha: 0.28)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.location_on_rounded,
                      color: Color(0xFFE53935), size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _locationAddress,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_latitude!.toStringAsFixed(5)}, ${_longitude!.toStringAsFixed(5)}',
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove location',
                    icon: const Icon(Icons.close_rounded,
                        size: 18, color: AppColors.dangerText),
                    onPressed: () => setState(() {
                      _latitude = null;
                      _longitude = null;
                      _locationAddress = '';
                    }),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ───────────── Bottom Send Bar ─────────────

  Widget _buildBottomBar() {
    return Container(
      padding: EdgeInsets.fromLTRB(
          16, 10, 16, 12 + MediaQuery.paddingOf(context).bottom),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.notifications_active_outlined,
                  size: 15, color: AppColors.blue),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _targetSummaryText(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: _sending ? null : _send,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.blue,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
              label: Text(
                _sending ? 'Sending Broadcast...' : 'Send Broadcast',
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

  static Widget _fieldLabel(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.text,
          ),
        ),
      );

  static InputDecoration _boxInputDecoration({
    required String hint,
    required IconData icon,
    bool alignTop = false,
  }) =>
      InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 13, color: AppColors.muted),
        prefixIcon: alignTop
            ? Padding(
                padding: const EdgeInsets.only(bottom: 56),
                child: Icon(icon, size: 20, color: AppColors.muted),
              )
            : Icon(icon, size: 20, color: AppColors.muted),
        filled: true,
        fillColor: AppColors.inputBg,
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
          borderSide: const BorderSide(color: AppColors.blue, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.dangerText),
        ),
      );
}

class _SectionCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Widget child;

  const _SectionCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: iconColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ModeButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.card : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      elevation: selected ? 0.5 : 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? AppColors.blue : AppColors.muted,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? AppColors.blue : AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final int? count;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _CategoryChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? color.withValues(alpha: 0.12) : AppColors.inputBg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? color : AppColors.border,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                Icon(Icons.check_circle_rounded, size: 15, color: color),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: selected ? color : AppColors.text,
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: selected
                        ? color.withValues(alpha: 0.18)
                        : AppColors.border.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: selected ? color : AppColors.muted,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _UploadTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _UploadTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.inputBg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              Icon(Icons.upload_rounded, color: color, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
