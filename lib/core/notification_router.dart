import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'debug_log.dart';
import '../screens/bank_card_screen.dart';
import '../screens/cart_screen.dart';
import '../screens/catalog_screen.dart';
import '../screens/coming_soon_screen.dart';
import '../screens/invoices_screen.dart';
import '../screens/notification_media_screen.dart';
import '../screens/pending_payments_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/tabs/orders_tab.dart';
import '../screens/schemes_screen.dart';

const Map<String, String> _kLinkTitles = {
  'orders': 'Orders',
  'review_orders': 'Review Orders',
  'review-orders': 'Review Orders',
  'review_order': 'Review Orders',
  'draft_order': 'Review Orders',
  'draft_orders': 'Review Orders',
  'new_order': 'New Order',
  'catalog': 'Catalog',
  'bank_card': 'Bank Card',
  'team': 'My Team',
};

const Set<String> _kReviewOrderKeys = {
  'review_orders',
  'review-orders',
  'review_order',
  'draft_order',
  'draft_orders',
};

bool isReviewOrderNotificationKey(String? raw) {
  final k = (raw ?? '').trim().toLowerCase();
  return _kReviewOrderKeys.contains(k);
}

bool isDraftOrderReviewNotification({
  String? link,
  String? title,
  String? message,
}) {
  if (isReviewOrderNotificationKey(link)) return true;
  final combined = '${title ?? ''} ${message ?? ''}'.toLowerCase();
  return combined.contains('draft order') ||
      combined.contains('submitted for your review') ||
      combined.contains('new order for review');
}

int? extractDraftOrderId(String? text, {int? relatedId}) {
  final raw = (text ?? '').trim();
  if (raw.isNotEmpty) {
    final m = RegExp(r'#(\d+)').firstMatch(raw) ??
        RegExp(r'\border\s*#?\s*(\d+)\b', caseSensitive: false).firstMatch(raw);
    if (m != null) {
      final parsed = int.tryParse(m.group(1)!);
      if (parsed != null && parsed > 0) return parsed;
    }
  }
  if (relatedId != null && relatedId > 0) return relatedId;
  return null;
}

String? resolveRetailerNotificationLink({
  String? link,
  String? title,
  String? message,
}) {
  final l = (link ?? '').trim();
  if (l.isNotEmpty) return l;
  if (isDraftOrderReviewNotification(title: title, message: message)) {
    return 'review_orders';
  }
  return null;
}

const Set<String> _kVideoExts = {
  '.mp4',
  '.mov',
  '.webm',
  '.3gp',
  '.mkv',
  '.avi',
  '.m4v',
};

const Set<String> _kImageExts = {
  '.jpg',
  '.jpeg',
  '.png',
  '.webp',
  '.gif',
};

String _titleFor(String key) {
  final t = _kLinkTitles[key];
  if (t != null) return t;
  return key
      .split('_')
      .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

String _normalizeWebUrl(String raw) {
  final s = raw.trim();
  final lower = s.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    return s;
  }
  if (lower.startsWith('www.')) {
    return 'https://$s';
  }
  return s;
}

bool _isWebUrl(String raw) {
  final lower = raw.trim().toLowerCase();
  return lower.startsWith('https://') ||
      lower.startsWith('http://') ||
      lower.startsWith('www.');
}

bool _hasExtension(String raw, Set<String> exts) {
  final uri = Uri.tryParse(_normalizeWebUrl(raw)) ??
      Uri.tryParse(Uri.encodeFull(_normalizeWebUrl(raw)));
  final path = (uri?.path ?? raw).toLowerCase();
  return exts.any(path.endsWith);
}

bool isNotificationVideoUrl(String raw) =>
    _isWebUrl(raw) && _hasExtension(raw, _kVideoExts);

bool isNotificationImageUrl(String raw) =>
    _isWebUrl(raw) && _hasExtension(raw, _kImageExts);

Future<bool> openExternalNotificationUrl(
  String raw, {
  NavigatorState? nav,
  String? title,
}) async {
  final normalized = _normalizeWebUrl(raw);
  if (normalized.isEmpty) return false;

  if (isNotificationVideoUrl(normalized) && nav != null) {
    nav.push(MaterialPageRoute<void>(
      builder: (_) => NotificationVideoScreen(
        videoUrl: normalized,
        title: title ?? 'Video',
      ),
    ));
    return true;
  }

  if (isNotificationImageUrl(normalized) && nav != null) {
    nav.push(MaterialPageRoute<void>(
      builder: (_) => NotificationImageScreen(
        imageUrl: normalized,
        title: title ?? 'Image',
      ),
    ));
    return true;
  }

  final uri = Uri.tryParse(normalized) ?? Uri.tryParse(Uri.encodeFull(normalized));
  if (uri == null) return false;

  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      return true;
    }
  } catch (e, st) {
    DebugLog.error('launchUrl(external)', e, st);
  }

  try {
    if (await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) {
      return true;
    }
  } catch (e, st) {
    DebugLog.error('launchUrl(inApp)', e, st);
  }

  if (nav != null) {
    nav.push(MaterialPageRoute<void>(
      builder: (_) => NotificationWebViewScreen(
        url: normalized,
        title: title ?? 'Link',
      ),
    ));
    return true;
  }
  return false;
}

/// Open what a notification points to.
///  - video url          -> in-app video player
///  - image url          -> fullscreen image viewer
///  - `http(s)://...`    -> external browser (with in-app fallback)
///  - known screen key   -> that screen (retailer panel only has real ones)
///  - any other key      -> ComingSoonScreen (screen not built yet)
///  - empty              -> returns false (caller keeps default behaviour)
bool openNotificationLink(
  NavigatorState nav,
  String? link, {
  String? title,
  int? highlightOrderId,
}) {
  final raw = (link ?? '').trim();
  DebugLog.log('router raw="$raw"', tag: 'PUSH');
  if (raw.isEmpty) return false;

  if (_isWebUrl(raw)) {
    DebugLog.log('router -> open url', tag: 'PUSH');
    unawaited(openExternalNotificationUrl(raw, nav: nav, title: title));
    return true;
  }

  final key = raw.toLowerCase();
  DebugLog.log('router key=$key', tag: 'PUSH');
  Widget screen;
  switch (key) {
    // Real screens. Only the retailer panel has screens; admin offers
    // these only when target = Retailers. Other panels use https links.
    case 'review_orders':
    case 'review-orders':
    case 'review_order':
    case 'draft_order':
    case 'draft_orders':
      screen = ReviewOrdersScreen(highlightOrderId: highlightOrderId);
      break;
    case 'orders':
      screen = const ReviewOrdersScreen();
      break;
    case 'schemes':
      screen = const SchemesScreen();
      break;
    case 'cart':
      screen = const CartScreen();
      break;
    case 'catalog':
      screen = const CatalogScreen();
      break;
    case 'bank_card':
      screen = const BankCardScreen();
      break;
    case 'payments':
    case 'pending_payments':
      screen = const PendingPaymentsScreen();
      break;
    case 'invoices':
    case 'invoice':
      screen = const InvoicesScreen();
      break;
    case 'profile':
      screen = const ProfileScreen();
      break;
    default:
      screen = ComingSoonScreen(title: _titleFor(key));
  }
  nav.push(MaterialPageRoute<void>(builder: (_) => screen));
  return true;
}

/// Opens the best available attachment/target for a notification:
/// link (URL or screen key) -> video -> location -> image.
bool openNotificationMedia(
  NavigatorState nav, {
  String? link,
  String? imageUrl,
  String? videoUrl,
  String? locationUrl,
  String? title,
  int? highlightOrderId,
}) {
  final l = (link ?? '').trim();
  if (l.isNotEmpty) {
    return openNotificationLink(
      nav,
      l,
      title: title,
      highlightOrderId: highlightOrderId,
    );
  }
  final v = (videoUrl ?? '').trim();
  if (v.isNotEmpty) {
    nav.push(MaterialPageRoute<void>(
      builder: (_) => NotificationVideoScreen(
        videoUrl: v,
        title: title ?? 'Video',
      ),
    ));
    return true;
  }
  final loc = (locationUrl ?? '').trim();
  if (loc.isNotEmpty) {
    unawaited(openExternalNotificationUrl(
      loc,
      nav: nav,
      title: title ?? 'Shared Location',
    ));
    return true;
  }
  final img = (imageUrl ?? '').trim();
  if (img.isNotEmpty) {
    nav.push(MaterialPageRoute<void>(
      builder: (_) => NotificationImageScreen(
        imageUrl: img,
        title: title ?? 'Image',
      ),
    ));
    return true;
  }
  return false;
}