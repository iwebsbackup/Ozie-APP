import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../screens/notifications_screen.dart';
import 'api_client.dart';
import 'config.dart';
import 'debug_log.dart';
import 'live_refresh.dart';
import 'notification_router.dart';
import 'router.dart';

class _PushTarget {
  final String? link;
  final String? imageUrl;
  final String? videoUrl;
  final String? locationUrl;
  final String? title;
  final String? body;
  final int? relatedId;

  const _PushTarget({
    this.link,
    this.imageUrl,
    this.videoUrl,
    this.locationUrl,
    this.title,
    this.body,
    this.relatedId,
  });

  bool get hasAction =>
      (link != null && link!.isNotEmpty) ||
      (videoUrl != null && videoUrl!.isNotEmpty) ||
      (locationUrl != null && locationUrl!.isNotEmpty) ||
      (imageUrl != null && imageUrl!.isNotEmpty);

  String encode() => jsonEncode({
        if (link != null && link!.isNotEmpty) 'link': link,
        if (imageUrl != null && imageUrl!.isNotEmpty) 'image': imageUrl,
        if (videoUrl != null && videoUrl!.isNotEmpty) 'video_url': videoUrl,
        if (locationUrl != null && locationUrl!.isNotEmpty)
          'location_url': locationUrl,
        if (title != null && title!.isNotEmpty) 'title': title,
        if (body != null && body!.isNotEmpty) 'body': body,
        if (relatedId != null && relatedId! > 0) 'related_id': relatedId,
      });

  static int? _parsePositiveInt(dynamic v) {
    if (v == null) return null;
    final parsed = v is int ? v : int.tryParse(v.toString().trim());
    return (parsed != null && parsed > 0) ? parsed : null;
  }

  static _PushTarget fromPayload(String? payload) {
    final raw = (payload ?? '').trim();
    if (raw.isEmpty) return const _PushTarget();
    if (raw.startsWith('{')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          String? pick(String k) {
            final v = decoded[k]?.toString().trim();
            return (v == null || v.isEmpty) ? null : v;
          }

          return _PushTarget(
            link: pick('link'),
            imageUrl: pick('image') ?? pick('image_url'),
            videoUrl: pick('video_url'),
            locationUrl: pick('location_url'),
            title: pick('title'),
            body: pick('body') ?? pick('message'),
            relatedId: _parsePositiveInt(decoded['related_id']),
          );
        }
      } catch (_) {}
    }
    return _PushTarget(link: raw);
  }

  static _PushTarget fromRemoteMessage(RemoteMessage m) {
    String? pick(String key) {
      final v = m.data[key]?.toString().trim();
      return (v == null || v.isEmpty) ? null : v;
    }

    final img = pick('image') ??
        pick('image_url') ??
        pick('photo_url') ??
        pick('photo') ??
        (() {
          final u = m.notification?.android?.imageUrl?.trim();
          return (u == null || u.isEmpty) ? null : u;
        })();
    final title = (m.notification?.title ?? m.data['title']?.toString())?.trim();
    final body = (m.notification?.body ??
            m.data['body']?.toString() ??
            m.data['message']?.toString())
        ?.trim();

    return _PushTarget(
      link: pick('link'),
      imageUrl: img,
      videoUrl: pick('video_url'),
      locationUrl: pick('location_url'),
      title: (title == null || title.isEmpty) ? null : title,
      body: (body == null || body.isEmpty) ? null : body,
      relatedId: _parsePositiveInt(m.data['related_id']),
    );
  }
}

class _PushLifecycleObserver with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && ApiClient.instance.hasToken) {
      PushService.register();
    }
  }
}

class PushService {
  PushService._();

  static final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'ozie_default',
    'Ozie Notifications',
    description: 'Orders, schemes, returns and other updates',
    importance: Importance.high,
  );

  static bool _inited = false;
  static bool _initializing = false;
  static bool _pendingOpen = false;
  static bool _observerAdded = false;
  static String? _lastSent;
  static _PushTarget? _pendingTarget;
  static String notificationsRoute = 'v1/retailer/notifications';
  static final _PushLifecycleObserver _lifecycleObserver =
      _PushLifecycleObserver();

  static String get _platform => Platform.isIOS ? 'ios' : 'android';

  /// App start pe ek baar (main). Listeners lagata hai.
  /// Har step alag try/catch me: ek fail ho to baaki ruke nahi.
  static Future<void> init() async {
    if (_inited || _initializing || !AppConfig.firebaseReady) {
      DebugLog.log(
        'init skipped inited=$_inited initializing=$_initializing fbReady=${AppConfig.firebaseReady}',
        tag: 'PUSH',
      );
      return;
    }
    _initializing = true;
    DebugLog.log('push init start', tag: 'PUSH');
    try {
      // 1. Local notifications (foreground display + local tap)
      try {
        await _local.initialize(
          const InitializationSettings(
            android: AndroidInitializationSettings('@mipmap/launcher_icon'),
            iOS: DarwinInitializationSettings(),
          ),
          onDidReceiveNotificationResponse: (r) {
            DebugLog.log('local tap payload=${r.payload}', tag: 'PUSH');
            _openNotifications(_PushTarget.fromPayload(r.payload));
          },
        );
        await _local
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.createNotificationChannel(_channel);
      } catch (e, st) {
        DebugLog.error('push init: local notifications', e, st);
      }

      // 2. iOS foreground banner
      try {
        await FirebaseMessaging.instance
            .setForegroundNotificationPresentationOptions(
                alert: true, badge: true, sound: true);
      } catch (e, st) {
        DebugLog.error('push init: ios presentation', e, st);
      }

      // 3. FCM listeners (independent of local notifications)
      try {
        FirebaseMessaging.onMessage.listen((m) {
          DebugLog.log(
            'fg msg id=${m.messageId} notif=${m.notification != null} dataKeys=${m.data.keys.join(",")}',
            tag: 'PUSH',
          );
          LiveRefresh.bump(); // credit/limit etc. changed -> screens refetch
          _onForeground(m);
        });
        FirebaseMessaging.onMessageOpenedApp.listen((m) {
          DebugLog.log('openedApp msg id=${m.messageId} data=${m.data}', tag: 'PUSH');
          LiveRefresh.bump();
          _openNotifications(_PushTarget.fromRemoteMessage(m));
        });
        FirebaseMessaging.instance.onTokenRefresh.listen((t) {
          DebugLog.log('token refreshed len=${t.length}', tag: 'PUSH');
          _lastSent = null;
          if (ApiClient.instance.hasToken) _send(t);
        });
      } catch (e, st) {
        DebugLog.error('push init: listeners', e, st, 'PUSH');
      }

      // 4. App killed thi, notification tap se khuli (FCM OR local notification)
      try {
        final initial = await FirebaseMessaging.instance.getInitialMessage();
        if (initial != null) {
          DebugLog.log('initial FCM msg id=${initial.messageId}', tag: 'PUSH');
          _pendingOpen = true;
          _pendingTarget = _PushTarget.fromRemoteMessage(initial);
        } else {
          final details = await _local.getNotificationAppLaunchDetails();
          if (details != null && details.didNotificationLaunchApp) {
            DebugLog.log(
              'initial local launch payload=${details.notificationResponse?.payload}',
              tag: 'PUSH',
            );
            _pendingOpen = true;
            _pendingTarget =
                _PushTarget.fromPayload(details.notificationResponse?.payload);
          }
        }
      } catch (e, st) {
        DebugLog.error('push init: initial message', e, st, 'PUSH');
      }

      if (!_observerAdded) {
        WidgetsBinding.instance.addObserver(_lifecycleObserver);
        _observerAdded = true;
      }

      _inited = true;
      DebugLog.log('push init done', tag: 'PUSH');
    } finally {
      _initializing = false;
    }
  }

  /// Login / me() ke baad. force=true => server ko phir bhejo (user badal sakta hai).
  static Future<void> register({bool force = false}) async {
    if (!AppConfig.firebaseReady || !ApiClient.instance.hasToken) {
      DebugLog.log(
        'register skipped fbReady=${AppConfig.firebaseReady} hasToken=${ApiClient.instance.hasToken}',
        tag: 'PUSH',
      );
      return;
    }
    try {
      await init();
      if (Platform.isAndroid) {
        await _local
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
      } else {
        await FirebaseMessaging.instance.requestPermission();
      }
      final t = await FirebaseMessaging.instance.getToken();
      if (t == null) {
        DebugLog.warn('FCM getToken returned null', tag: 'PUSH');
        return; // iOS: APNs token late aaye to onTokenRefresh sambhal lega
      }
      if (!force && t == _lastSent) return;
      await _send(t);
      DebugLog.log('device token registered (${t.substring(0, t.length > 10 ? 10 : t.length)}...)', tag: 'PUSH');
    } catch (e, st) {
      DebugLog.error('register', e, st, 'PUSH');
    }
  }

  /// Logout se PEHLE call. Server se token hatao + device token reset.
  static Future<void> unregister() async {
    if (!AppConfig.firebaseReady) return;
    try {
      final t = await FirebaseMessaging.instance.getToken();
      if (t != null && ApiClient.instance.hasToken) {
        await ApiClient.instance.post('v1/auth/device-token', body: {
          'token': t,
          'platform': _platform,
          'action': 'delete',
        });
      }
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
    _lastSent = null;
  }

  /// MainShell khulne ke baad call: killed-state tap ko handle karta hai.
  static void openPendingIfAny() {
    if (_pendingOpen) {
      _pendingOpen = false;
      final target = _pendingTarget ?? const _PushTarget();
      _pendingTarget = null;
      _openNotifications(target);
    }
  }

  static Future<void> _send(String token) async {
    await ApiClient.instance.post('v1/auth/device-token', body: {
      'token': token,
      'platform': _platform,
    });
    _lastSent = token;
  }

  static String _firstNonEmpty(List<String?> values) {
    for (final v in values) {
      final s = v?.trim() ?? '';
      if (s.isNotEmpty) return s;
    }
    return '';
  }

  /// Image URL se bytes (timeout 8s). Fail => null (text-only notification).
  static Future<Uint8List?> _downloadImage(String url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final bytes = await res.fold<BytesBuilder>(
        BytesBuilder(copy: false),
        (b, d) => b..add(d),
      );
      return bytes.takeBytes();
    } catch (e) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Called from background isolate when a data-only FCM message arrives while
  /// the app is in background/killed state (notification block absent).
  static Future<void> showBackgroundDataMessage(RemoteMessage m) async {
    if (!Platform.isAndroid || m.notification != null) return;
    final title = (m.data['title']?.toString() ?? '').trim();
    final body =
        (m.data['body']?.toString() ?? m.data['message']?.toString() ?? '')
            .trim();
    if (title.isEmpty && body.isEmpty) return;

    final local = FlutterLocalNotificationsPlugin();
    await local.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/launcher_icon'),
      ),
    );
    await local
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);

    final imgUrl = _firstNonEmpty([
      m.data['image']?.toString(),
      m.data['image_url']?.toString(),
      m.data['photo_url']?.toString(),
      m.data['photo']?.toString(),
    ]);
    StyleInformation? style;
    if (imgUrl.startsWith('http')) {
      final bytes = await _downloadImage(imgUrl);
      if (bytes != null) {
        final bmp = ByteArrayAndroidBitmap(bytes);
        style = BigPictureStyleInformation(
          bmp,
          largeIcon: bmp,
          hideExpandedLargeIcon: true,
          contentTitle: title.isEmpty ? 'Ozie' : title,
          summaryText: body,
        );
      }
    }

    final target = _PushTarget.fromRemoteMessage(m);
    await local.show(
      m.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title.isEmpty ? 'Ozie' : title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/launcher_icon',
          styleInformation: style,
        ),
      ),
      payload: target.encode(),
    );
  }

  static Future<void> _onForeground(RemoteMessage m) async {
    // Android foreground mein system tray nahi dikhata, local dikhao.
    // iOS ko upar wali presentation options handle karti hain.
    if (!Platform.isAndroid) return;
    final n = m.notification;
    if (n == null) {
      await showBackgroundDataMessage(m);
      return;
    }

    // Image: data['image'] / image_url / photo_url ya notification.android.imageUrl
    final imgUrl = _firstNonEmpty([
      m.data['image']?.toString(),
      m.data['image_url']?.toString(),
      m.data['photo_url']?.toString(),
      m.data['photo']?.toString(),
      n.android?.imageUrl,
    ]);
    StyleInformation? style;
    if (imgUrl.startsWith('http')) {
      final bytes = await _downloadImage(imgUrl);
      if (bytes != null) {
        final bmp = ByteArrayAndroidBitmap(bytes);
        style = BigPictureStyleInformation(
          bmp,
          largeIcon: bmp,
          hideExpandedLargeIcon: true,
          contentTitle: n.title,
          summaryText: n.body,
        );
      }
    }

    final target = _PushTarget.fromRemoteMessage(m);
    await _local.show(
      n.hashCode,
      n.title,
      n.body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/launcher_icon',
          styleInformation: style,
        ),
      ),
      payload: target.encode(),
    );
  }

  static void _openNotifications(_PushTarget target) {
    final nav = navigatorKey.currentState;
    final isRetailer = notificationsRoute.toLowerCase().contains('retailer');
    final resolvedLink = isRetailer
        ? resolveRetailerNotificationLink(
            link: target.link,
            title: target.title,
            message: target.body,
          )
        : target.link;
    final hasAction =
        target.hasAction || (resolvedLink != null && resolvedLink.isNotEmpty);
    final highlightOrderId = isRetailer
        ? extractDraftOrderId(target.body, relatedId: target.relatedId)
        : null;
    DebugLog.log(
      '_openNotifications link=$resolvedLink hasAction=$hasAction nav=${nav != null} token=${ApiClient.instance.hasToken}',
      tag: 'PUSH',
    );
    // App abhi boot ho rahi / login nahi => baad mein khulega
    if (nav == null || !ApiClient.instance.hasToken) {
      _pendingOpen = true;
      _pendingTarget = target;
      return;
    }
    // list first so Back returns to notifications, then the linked screen/media
    nav.push(MaterialPageRoute<void>(
      builder: (_) => NotificationsScreen(route: notificationsRoute),
    ));
    if (hasAction) {
      try {
        openNotificationMedia(
          nav,
          link: resolvedLink,
          imageUrl: target.imageUrl,
          videoUrl: target.videoUrl,
          locationUrl: target.locationUrl,
          title: target.title,
          highlightOrderId: highlightOrderId,
        );
      } catch (e, st) {
        DebugLog.error('openNotificationMedia', e, st, 'PUSH');
      }
    }
  }
}
