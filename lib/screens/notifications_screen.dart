import 'package:material_ui/material_ui.dart';
import 'package:hugeicons/hugeicons.dart';

import '../core/api_client.dart';
import '../core/debug_log.dart';
import '../core/models.dart';
import '../core/notification_router.dart';
import '../core/retailer_service.dart';
import '../widgets/app_widgets.dart';
import 'notification_media_screen.dart';

class NotificationsScreen extends StatefulWidget {
  final String route;
  final Future<NotificationsPage> Function({int page, int limit})?
      fetchNotifications;
  final Future<void> Function(int id)? onMarkRead;
  final Future<void> Function()? onMarkAllRead;

  const NotificationsScreen({
    super.key,
    this.route = 'v1/retailer/notifications',
    this.fetchNotifications,
    this.onMarkRead,
    this.onMarkAllRead,
  });

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  NotificationsPage? _data;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<NotificationsPage> _fetchPage() async {
    if (widget.fetchNotifications != null) {
      return widget.fetchNotifications!(page: 1, limit: 20);
    }
    final res = await ApiClient.instance.get(
      widget.route,
      query: const {'page': 1, 'limit': 20},
    );
    return RetailerService.parseNotifications(res);
  }

  Future<void> _sendMarkRead(int id) async {
    if (widget.onMarkRead != null) {
      await widget.onMarkRead!(id);
      return;
    }
    try {
      await ApiClient.instance.post(widget.route, body: {
        'action': 'mark_read',
        'notification_ids': [id],
      });
    } catch (_) {}
  }

  Future<void> _sendMarkAllRead() async {
    if (widget.onMarkAllRead != null) {
      await widget.onMarkAllRead!();
      return;
    }
    await ApiClient.instance.post(widget.route, body: {
      'action': 'mark_all_read',
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final next = await _fetchPage();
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
        _error = 'Could not load notifications.';
        _loading = false;
      });
    }
  }

  Future<void> _markAllRead() async {
    final items = _data?.notifications;
    if (items == null || items.every((n) => n.isRead)) return;
    setState(() {
      for (var i = 0; i < items.length; i++) {
        final old = items[i];
        if (!old.isRead) {
          items[i] = old.copyWith(isRead: true);
        }
      }
    });
    try {
      await _sendMarkAllRead();
      if (mounted) showStatus(context, 'All notifications marked as read.');
    } on ApiException catch (e) {
      if (mounted) showStatus(context, e.message, error: true);
    } catch (_) {}
  }

  bool get _isRetailerRoute =>
      widget.route.toLowerCase().contains('retailer');

  String? _effectiveLink(AppNotification n) {
    if (!_isRetailerRoute) {
      final l = (n.link ?? '').trim();
      return l.isEmpty ? null : l;
    }
    return resolveRetailerNotificationLink(
      link: n.link,
      title: n.title,
      message: n.message,
    );
  }

  void _onTap(AppNotification n) {
    if (!n.isRead && _data != null) {
      // optimistic: mark read locally + server
      final list = _data!.notifications;
      final idx = list.indexWhere((x) => x.id == n.id);
      if (idx >= 0) {
        setState(() => list[idx] = list[idx].copyWith(isRead: true));
      }
      _sendMarkRead(n.id);
    }
    final locUrl = (n.locationUrl ?? '').trim().isNotEmpty
        ? n.locationUrl!.trim()
        : (n.latitude != null && n.longitude != null
            ? 'https://maps.google.com/?q=${n.latitude},${n.longitude}'
            : '');
    final link = _effectiveLink(n);
    final highlightOrderId = _isRetailerRoute
        ? extractDraftOrderId(n.message, relatedId: n.relatedId)
        : null;
    DebugLog.log('list tap id=${n.id} link=$link order=$highlightOrderId');
    openNotificationMedia(
      Navigator.of(context),
      link: link,
      imageUrl: n.imageUrl,
      videoUrl: n.videoUrl,
      locationUrl: locUrl,
      title: n.title,
      highlightOrderId: highlightOrderId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasUnread = (_data?.notifications ?? const []).any((n) => !n.isRead);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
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
        actions: [
          if (hasUnread)
            TextButton(
              onPressed: _markAllRead,
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading && _data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _data == null) {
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

    final items = _data?.notifications ?? const <AppNotification>[];
    return RefreshIndicator(
      onRefresh: _load,
      child: items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 140),
                Icon(Icons.notifications_none_rounded, size: 56, color: AppColors.muted),
                SizedBox(height: 12),
                Center(
                  child: Text(
                    'No notifications yet',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              itemCount: items.length,
              separatorBuilder: (context, i) => const SizedBox(height: 10),
              itemBuilder: (context, i) => _NotificationTile(
                item: items[i],
                effectiveLink: _effectiveLink(items[i]),
                onTap: () => _onTap(items[i]),
              ),
            ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final AppNotification item;
  final String? effectiveLink;
  final VoidCallback onTap;
  const _NotificationTile({
    required this.item,
    this.effectiveLink,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final title = item.title.trim().isEmpty ? 'Notification' : item.title.trim();
    final message = item.message.trim();
    final when = _whenText(item);
    final link = (effectiveLink ?? item.link ?? '').trim();
    final rawLink = (item.link ?? '').trim();
    final imgRaw = (item.imageUrl ?? '').trim();
    final img = imgRaw.isNotEmpty
        ? imgRaw
        : (isNotificationImageUrl(link) ? link : '');
    final video = (item.videoUrl ?? '').trim();
    final locUrl = (item.locationUrl ?? '').trim().isNotEmpty
        ? item.locationUrl!.trim()
        : (item.latitude != null && item.longitude != null
            ? 'https://maps.google.com/?q=${item.latitude},${item.longitude}'
            : '');
    final locLabel = (item.locationAddress ?? '').trim().isNotEmpty
        ? item.locationAddress!.trim()
        : (item.latitude != null && item.longitude != null
            ? '${item.latitude!.toStringAsFixed(5)}, ${item.longitude!.toStringAsFixed(5)}'
            : 'Shared Location');

    final hasLink = link.isNotEmpty;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
      decoration: BoxDecoration(
        color: item.isRead ? AppColors.card : const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: item.isRead ? AppColors.border : const Color(0xFFBFDBFE),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: item.isRead ? AppColors.inputBg : const Color(0xFFDBEAFE),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.notifications_none_rounded,
                size: 22,
                color: item.isRead ? AppColors.muted : AppColors.blue,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: item.isRead ? FontWeight.w600 : FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                      if (hasLink)
                        const Padding(
                          padding: EdgeInsets.only(left: 6),
                          child: Icon(Icons.chevron_right_rounded,
                              size: 18, color: AppColors.muted),
                        ),
                      if (!item.isRead)
                        Container(
                          width: 8,
                          height: 8,
                          margin: const EdgeInsets.only(left: 8),
                          decoration: const BoxDecoration(
                            color: AppColors.blue,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                  if (message.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      message,
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, color: AppColors.muted, height: 1.35),
                    ),
                  ],
                  if (img.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _NotificationImage(url: img, title: title),
                    const SizedBox(height: 8),
                    _ActionChipCard(
                      icon: Icons.image_outlined,
                      color: const Color(0xFF0A7A50),
                      label: 'Image Attachment',
                      sublabel: 'Tap to view image',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => NotificationImageScreen(
                            imageUrl: img,
                            title: title,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (video.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _ActionChipCard(
                      icon: Icons.play_circle_outline_rounded,
                      color: const Color(0xFF7C4DFF),
                      label: 'Video Attachment',
                      sublabel: 'Tap to watch video',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => NotificationVideoScreen(
                            videoUrl: video,
                            title: title,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (locUrl.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _ActionChipCard(
                      icon: Icons.location_on_outlined,
                      color: const Color(0xFFE53935),
                      label: 'Shared Location',
                      sublabel: locLabel,
                      onTap: () => openExternalNotificationUrl(
                        locUrl,
                        nav: Navigator.of(context),
                        title: 'Shared Location',
                      ),
                    ),
                  ],
                  if (rawLink.isNotEmpty &&
                      !isReviewOrderNotificationKey(rawLink) &&
                      rawLink != img &&
                      rawLink != video &&
                      rawLink != locUrl) ...[
                    const SizedBox(height: 8),
                    _ActionChipCard(
                      icon: Icons.link_rounded,
                      color: AppColors.blue,
                      label: rawLink.toLowerCase().startsWith('http')
                          ? 'Open Link'
                          : 'View Details',
                      sublabel: rawLink,
                      onTap: onTap,
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.access_time_rounded,
                          size: 13, color: AppColors.muted),
                      const SizedBox(width: 4),
                      Flexible(child: Text(
                        when,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "28 Oct 2026, 05:30 PM" from created_at; falls back to server text.
String _whenText(AppNotification n) {
  final raw = (n.createdAt ?? '').trim();
  final d = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
  if (d != null) {
    final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final mm = d.minute.toString().padLeft(2, '0');
    final ap = d.hour >= 12 ? 'PM' : 'AM';
    return '${d.day} ${_months[d.month - 1]} ${d.year}, '
        '${h12.toString().padLeft(2, '0')}:$mm $ap';
  }
  final f = (n.formattedDate ?? '').trim();
  return f.isNotEmpty ? f : formatDate(raw);
}

class _NotificationImage extends StatelessWidget {
  final String url;
  final String title;
  const _NotificationImage({required this.url, this.title = 'Image'});

  void _openFull(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationImageScreen(imageUrl: url, title: title),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _openFull(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 180),
          child: SizedBox(
            width: double.infinity,
            child: Image.network(
              url,
              fit: BoxFit.cover,
              loadingBuilder: (c, child, p) => p == null
                  ? child
                  : Container(
                      height: 120,
                      color: AppColors.inputBg,
                      alignment: Alignment.center,
                      child: const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
              errorBuilder: (c, e, s) => Container(
                height: 70,
                color: AppColors.inputBg,
                alignment: Alignment.center,
                child: const Icon(Icons.broken_image_outlined,
                    color: AppColors.muted),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionChipCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String sublabel;
  final VoidCallback onTap;

  const _ActionChipCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.sublabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                    if (sublabel.trim().isNotEmpty)
                      Text(
                        sublabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(Icons.open_in_new_rounded, size: 15, color: color),
            ],
          ),
        ),
      ),
    );
  }
}