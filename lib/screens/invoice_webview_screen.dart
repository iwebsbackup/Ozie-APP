import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/config.dart';
import '../widgets/app_widgets.dart';

/// Resolves relative invoice/document URLs against [AppConfig.baseUrl].
String resolveAppDocumentUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return '';
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  final origin = Uri.parse(AppConfig.baseUrl).origin;
  if (trimmed.startsWith('/')) return '$origin$trimmed';
  return '$origin/$trimmed';
}

/// Shows the signed invoice_view URL or website invoice/note page inside the app.
///
/// Why a WebView (and not the browser): the invoice web page has its own
/// "Back" button that does `history.back()` / goes to the website login.
/// Inside the app we catch that button and simply close this screen, so the
/// user lands back in the app.
class InvoiceWebViewScreen extends StatefulWidget {
  final String invoiceId;

  /// Signed invoice_view URL (`...route=v1/retailer/invoice_view&id=..&expires=..&token=..`)
  /// or a direct website invoice / transfer note URL.
  final String url;

  const InvoiceWebViewScreen({
    super.key,
    required this.invoiceId,
    required this.url,
  });

  @override
  State<InvoiceWebViewScreen> createState() => _InvoiceWebViewScreenState();
}

class _InvoiceWebViewScreenState extends State<InvoiceWebViewScreen> {
  late final WebViewController _c;
  late final String _resolvedUrl = resolveAppDocumentUrl(widget.url);
  late final Uri? _initialUri = Uri.tryParse(_resolvedUrl);
  bool _loading = true;
  bool _initialLoadStarted = false;
  String? _error;

  /// JS run after every page load: turns the page's own Back button and
  /// history.back() into a message to the app.
  static const String _js = r'''
(function () {
  if (window.__appBackHooked) return;
  window.__appBackHooked = true;
  function goApp() { AppBack.postMessage('back'); }
  try {
    history.back = goApp;
    history.go = function (n) { if (n < 0) goApp(); };
  } catch (e) {}
  document.addEventListener('click', function (ev) {
    var el = ev.target && ev.target.closest
        ? ev.target.closest('a,button,[onclick]') : null;
    if (!el) return;
    var t = (el.textContent || '').replace(/\s+/g, ' ').trim().toLowerCase();
    if (t === 'back' || t === 'go back' || t === 'close') {
      ev.preventDefault();
      ev.stopPropagation();
      goApp();
    }
  }, true);
})();
''';

  void _close() {
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _openExternally(Uri uri) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        showStatus(context, 'Could not open document in browser.', error: true);
      }
    } catch (_) {
      if (mounted) {
        showStatus(context, 'Could not open document in browser.', error: true);
      }
    }
  }

  bool _isAllowedInWebView(Uri uri) {
    final route = uri.queryParameters['route'] ?? '';
    if (route.startsWith('v1/')) return true;

    final initial = _initialUri;
    if (initial == null || uri.host != initial.host) {
      return false;
    }

    final pathLow = uri.path.toLowerCase();
    final initialPathLow = initial.path.toLowerCase();

    // Always allow the initial invoice / note page itself.
    if (pathLow == initialPathLow) return true;

    // Close if the web page tries to navigate back to login/home/dashboard.
    if (pathLow == '/' ||
        pathLow.endsWith('/login.php') ||
        pathLow.endsWith('/login') ||
        pathLow.endsWith('/dashboard.php') ||
        pathLow.endsWith('/dashboard') ||
        (pathLow.endsWith('/index.php') && !route.startsWith('v1/'))) {
      return false;
    }

    // Allow invoice, transfer note, challan, receipt, print, and document pages.
    return pathLow.contains('invoice') ||
        pathLow.contains('note') ||
        pathLow.contains('print') ||
        pathLow.contains('receipt') ||
        pathLow.contains('challan') ||
        pathLow.contains('stn') ||
        pathLow.contains('transfer') ||
        pathLow.contains('bill') ||
        pathLow.contains('pdf') ||
        pathLow.contains('view');
  }

  /// Only the invoice / document pages stay in the WebView.
  /// Website login / home / dashboard = the page's Back target -> close.
  FutureOr<NavigationDecision> _onNav(NavigationRequest r) async {
    final uri = Uri.tryParse(r.url);
    if (uri == null) return NavigationDecision.prevent;
    final scheme = uri.scheme.toLowerCase();

    if (scheme == 'about' || scheme == 'data' || scheme == 'blob') {
      return NavigationDecision.navigate;
    }
    if (scheme != 'http' && scheme != 'https') {
      // tel:, mailto:, intent: ... -> hand over to the OS.
      try {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
      return NavigationDecision.prevent;
    }

    final isSameAsInitial = _initialUri != null &&
        uri.host == _initialUri.host &&
        uri.path == _initialUri.path;

    // PDF / download links triggered after initial page load -> external app.
    final low = r.url.toLowerCase();
    final isFileDownload = low.endsWith('.pdf') ||
        low.contains('.pdf?') ||
        low.contains('download=1') ||
        low.contains('download=true') ||
        low.contains('action=download');
    if (isFileDownload && _initialLoadStarted && !isSameAsInitial) {
      await _openExternally(uri);
      return NavigationDecision.prevent;
    }

    if (!_isAllowedInWebView(uri)) {
      _close();
      return NavigationDecision.prevent;
    }

    return NavigationDecision.navigate;
  }

  void _load() {
    final uri = _initialUri;
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'Invalid document URL.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _initialLoadStarted = true;
    });
    _c.loadRequest(uri);
  }

  @override
  void initState() {
    super.initState();
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('AppBack', onMessageReceived: (_) => _close())
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: _onNav,
        onPageStarted: (_) {
          if (mounted) setState(() => _loading = true);
        },
        onPageFinished: (_) async {
          try {
            await _c.runJavaScript(_js);
          } catch (_) {}
          if (mounted) setState(() => _loading = false);
        },
        onWebResourceError: (e) {
          if (e.isForMainFrame ?? true) {
            if (mounted) {
              setState(() {
                _loading = false;
                _error = 'Could not load invoice.';
              });
            }
          }
        },
      ));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final uri = _initialUri;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        // System back: go back inside the invoice pages if possible,
        // otherwise leave to the app.
        if (await _c.canGoBack()) {
          await _c.goBack();
        } else if (mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          title: Text(widget.invoiceId),
          backgroundColor: AppColors.card,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
          ),
          actions: [
            if (uri != null && uri.hasScheme)
              IconButton(
                tooltip: 'Open in browser',
                icon: const Icon(Icons.open_in_new_rounded),
                onPressed: () => _openExternally(uri),
              ),
            IconButton(
              tooltip: 'Reload',
              icon: const Icon(Icons.refresh),
              onPressed: _load,
            ),
          ],
        ),
        body: Stack(
          children: [
            WebViewWidget(controller: _c),
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            if (_error != null)
              Container(
                color: AppColors.bg,
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton(
                          onPressed: _load,
                          child: const Text('Retry'),
                        ),
                        if (uri != null && uri.hasScheme)
                          OutlinedButton.icon(
                            onPressed: () => _openExternally(uri),
                            icon: const Icon(Icons.open_in_new_rounded, size: 16),
                            label: const Text('Open in Browser'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
