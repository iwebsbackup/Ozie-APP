import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../widgets/app_widgets.dart';

/// Fullscreen zoomable image viewer for image notifications.
class NotificationImageScreen extends StatelessWidget {
  final String imageUrl;
  final String title;

  const NotificationImageScreen({
    super.key,
    required this.imageUrl,
    this.title = 'Image',
  });

  Future<void> _openInBrowser(BuildContext context) async {
    final uri = Uri.tryParse(imageUrl.trim()) ??
        Uri.tryParse(Uri.encodeFull(imageUrl.trim()));
    if (uri == null) return;
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        showStatus(context, 'Could not open image in browser.', error: true);
      }
    } catch (_) {
      if (context.mounted) {
        showStatus(context, 'Could not open image in browser.', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayTitle = title.trim().isEmpty ? 'Image' : title.trim();
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(
          displayTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Open in browser',
            icon: const Icon(Icons.open_in_new_rounded),
            onPressed: () => _openInBrowser(context),
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 5.0,
          child: Image.network(
            imageUrl.trim(),
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return const Center(
                child: CircularProgressIndicator(color: Colors.white),
              );
            },
            errorBuilder: (context, error, stack) => Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.broken_image_outlined,
                    size: 56,
                    color: Colors.white54,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Unable to load image inside the app.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => _openInBrowser(context),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Open in Browser'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// In-app HTML5 video player for video broadcast notifications.
/// Falls back cleanly to external player/browser via the AppBar action.
class NotificationVideoScreen extends StatefulWidget {
  final String videoUrl;
  final String title;

  const NotificationVideoScreen({
    super.key,
    required this.videoUrl,
    this.title = 'Video',
  });

  @override
  State<NotificationVideoScreen> createState() =>
      _NotificationVideoScreenState();
}

class _NotificationVideoScreenState extends State<NotificationVideoScreen> {
  late final WebViewController _controller;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) {
          if (mounted) setState(() => _loading = false);
        },
        onWebResourceError: (e) {
          if ((e.isForMainFrame ?? true) && mounted) {
            setState(() {
              _loading = false;
              _error = 'Could not play video inside the app.';
            });
          }
        },
      ));
    _loadVideo();
  }

  void _loadVideo() {
    setState(() {
      _loading = true;
      _error = null;
    });
    final escapedUrl = const HtmlEscape().convert(widget.videoUrl.trim());
    final html = '''
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0">
<style>
  html, body {
    margin: 0;
    padding: 0;
    width: 100%;
    height: 100%;
    background: #000;
    display: flex;
    align-items: center;
    justify-content: center;
    overflow: hidden;
  }
  video {
    width: 100%;
    height: 100%;
    max-width: 100vw;
    max-height: 100vh;
    object-fit: contain;
    background: #000;
  }
</style>
</head>
<body>
  <video controls autoplay playsinline preload="metadata" src="$escapedUrl">
    Your device cannot play this video inline.
  </video>
</body>
</html>
''';
    _controller.loadHtmlString(html, baseUrl: widget.videoUrl.trim());
  }

  Future<void> _openExternal() async {
    final uri = Uri.tryParse(widget.videoUrl.trim()) ??
        Uri.tryParse(Uri.encodeFull(widget.videoUrl.trim()));
    if (uri == null) return;
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        showStatus(context, 'No external app found to open this video.',
            error: true);
      }
    } catch (_) {
      if (mounted) {
        showStatus(context, 'Could not open video externally.', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayTitle =
        widget.title.trim().isEmpty ? 'Video' : widget.title.trim();
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(
          displayTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Open externally',
            icon: const Icon(Icons.open_in_new_rounded),
            onPressed: _openExternal,
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading)
            const Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
          if (_error != null)
            Container(
              color: Colors.black,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.videocam_off_outlined,
                    size: 56,
                    color: Colors.white54,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton(
                        onPressed: _loadVideo,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white38),
                        ),
                        child: const Text('Retry'),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        onPressed: _openExternal,
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text('Open Externally'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// In-app WebView fallback for notification URLs when external browser launch
/// is unavailable or fails.
class NotificationWebViewScreen extends StatefulWidget {
  final String url;
  final String title;

  const NotificationWebViewScreen({
    super.key,
    required this.url,
    this.title = 'Link',
  });

  @override
  State<NotificationWebViewScreen> createState() =>
      _NotificationWebViewScreenState();
}

class _NotificationWebViewScreenState extends State<NotificationWebViewScreen> {
  late final WebViewController _controller;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) {
          if (mounted) {
            setState(() {
              _loading = true;
              _error = null;
            });
          }
        },
        onPageFinished: (_) {
          if (mounted) setState(() => _loading = false);
        },
        onWebResourceError: (e) {
          if ((e.isForMainFrame ?? true) && mounted) {
            setState(() {
              _loading = false;
              _error = 'Could not load page.';
            });
          }
        },
      ));
    _load();
  }

  void _load() {
    final uri = Uri.tryParse(widget.url.trim()) ??
        Uri.tryParse(Uri.encodeFull(widget.url.trim()));
    if (uri == null) {
      setState(() {
        _loading = false;
        _error = 'Invalid link.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    _controller.loadRequest(uri);
  }

  Future<void> _openExternal() async {
    final uri = Uri.tryParse(widget.url.trim()) ??
        Uri.tryParse(Uri.encodeFull(widget.url.trim()));
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final displayTitle =
        widget.title.trim().isEmpty ? 'Link' : widget.title.trim();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _controller.canGoBack()) {
          await _controller.goBack();
        } else if (mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          backgroundColor: AppColors.card,
          surfaceTintColor: Colors.transparent,
          title: Text(
            displayTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              tooltip: 'Reload',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _load,
            ),
            IconButton(
              tooltip: 'Open in browser',
              icon: const Icon(Icons.open_in_new_rounded),
              onPressed: _openExternal,
            ),
          ],
        ),
        body: Stack(
          children: [
            WebViewWidget(controller: _controller),
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            if (_error != null)
              Container(
                color: AppColors.bg,
                alignment: Alignment.center,
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, style: const TextStyle(color: AppColors.text)),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _load, child: const Text('Retry')),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
