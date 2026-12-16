import 'package:material_ui/material_ui.dart';

import '../../../core/api_client.dart';
import '../../../widgets/app_widgets.dart';
import 'manage_models.dart';
import 'manage_service.dart';
import 'manage_widgets.dart';

/// Distributor notifications. Data from v1/distributor/notifications.
/// Tap to mark read, swipe to delete (own notifications only; shared
/// broadcast notifications are read-only on the server).
class DistributorNotificationsScreen extends StatefulWidget {
  const DistributorNotificationsScreen({super.key});

  @override
  State<DistributorNotificationsScreen> createState() =>
      _DistributorNotificationsScreenState();
}

class _DistributorNotificationsScreenState
    extends State<DistributorNotificationsScreen> {
  late final PagedLoader<AppNotice> _loader;
  bool _unreadOnly = false;
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _loader = PagedLoader<AppNotice>(_fetch)..reload();
  }

  @override
  void dispose() {
    _loader.dispose();
    super.dispose();
  }

  Future<PageResult<AppNotice>> _fetch(int page) async {
    final r = await DistributorManageService.getNotifications(
        page: page, unreadOnly: _unreadOnly);
    if (page == 1) _unread = r.unread;
    return PageResult(r.items, r.page);
  }

  void _toast(String m, {bool error = false}) {
    if (mounted) showStatus(context, m, error: error);
  }

  Future<void> _markRead(AppNotice n) async {
    if (n.isRead || !n.isMutable) return;
    final i = _loader.items.indexWhere((e) => e.id == n.id);
    if (i < 0) return;
    setState(() {
      _loader.items[i] = n.copyWith(isRead: true);
      if (_unread > 0) _unread -= 1;
    });
    _loader.touch();
    try {
      await DistributorManageService.markRead([n.id]);
    } on ApiException catch (e) {
      _toast(e.message, error: true);
      _loader.reload(silent: true);
    } catch (_) {
      _loader.reload(silent: true);
    }
  }

  Future<void> _markAll() async {
    try {
      await DistributorManageService.markAllRead();
      _toast('All marked as read.');
      _loader.reload(silent: true);
    } on ApiException catch (e) {
      _toast(e.message, error: true);
    } catch (_) {
      _toast('Could not update notifications.', error: true);
    }
  }

  Future<void> _delete(AppNotice n) async {
    // Remove first: a dismissed Dismissible must leave the tree right away.
    _loader.items.removeWhere((e) => e.id == n.id);
    if (mounted) setState(() {});
    _loader.touch();
    try {
      await DistributorManageService.deleteNotifications([n.id]);
    } on ApiException catch (e) {
      _toast(e.message, error: true);
      _loader.reload(silent: true);
    } catch (_) {
      _loader.reload(silent: true);
    }
  }

  Future<void> _clearAll() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Delete all'),
        content: const Text('Delete all your notifications?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.dangerText),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await DistributorManageService.deleteAllNotifications();
      _loader.reload(silent: true);
    } on ApiException catch (e) {
      _toast(e.message, error: true);
    } catch (_) {
      _toast('Could not delete notifications.', error: true);
    }
  }

  IconData _icon(String type) {
    final t = type.toLowerCase();
    if (t.contains('payment')) return Icons.payments_outlined;
    if (t.contains('order')) return Icons.shopping_bag_outlined;
    if (t.contains('manufacturer')) return Icons.factory_outlined;
    if (t.contains('retailer')) return Icons.storefront_outlined;
    return Icons.notifications_none_rounded;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: manageAppBar(context, 'Notifications', actions: [
        PopupMenuButton<String>(
          tooltip: 'More',
          onSelected: (v) => v == 'read' ? _markAll() : _clearAll(),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'read', child: Text('Mark all as read')),
            PopupMenuItem(value: 'clear', child: Text('Delete all')),
          ],
        ),
      ]),
      body: AnimatedBuilder(
        animation: _loader,
        builder: (context, _) => PagedListView<AppNotice>(
          loader: _loader,
          emptyText: 'No notifications.',
          emptyIcon: Icons.notifications_off_outlined,
          header: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(children: [
              Expanded(
                child: FilterRow(
                  options: [
                    const MapEntry('All', ''),
                    MapEntry('Unread ($_unread)', 'unread'),
                  ],
                  value: _unreadOnly ? 'unread' : '',
                  onChanged: (v) {
                    setState(() => _unreadOnly = v == 'unread');
                    _loader.reload();
                  },
                ),
              ),
            ]),
          ),
          itemBuilder: (_, n) => _tile(n),
        ),
      ),
    );
  }

  Widget _tile(AppNotice n) {
    final card = ManageCard(
      onTap: () => _markRead(n),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: n.isRead ? AppColors.bg : const Color(0xFFE8F1FC),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(_icon(n.type),
              size: 20, color: n.isRead ? AppColors.muted : AppColors.blue),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(n.message,
                style: TextStyle(
                    fontSize: 14,
                    height: 1.3,
                    fontWeight: n.isRead ? FontWeight.w500 : FontWeight.w700,
                    color: AppColors.text)),
            const SizedBox(height: 4),
            Text(n.createdAt,
                style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
        ),
        if (!n.isRead)
          Container(
            margin: const EdgeInsets.only(top: 4, left: 8),
            width: 9,
            height: 9,
            decoration: const BoxDecoration(
                color: AppColors.blue, shape: BoxShape.circle),
          ),
      ]),
    );
    if (!n.isMutable) return card; // shared broadcast: read-only
    return Dismissible(
      key: ValueKey('notice-${n.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
            color: AppColors.dangerBg, borderRadius: BorderRadius.circular(16)),
        child: const Icon(Icons.delete_outline_rounded,
            color: AppColors.dangerText),
      ),
      onDismissed: (_) => _delete(n),
      child: card,
    );
  }
}
