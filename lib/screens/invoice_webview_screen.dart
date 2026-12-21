import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../widgets/app_widgets.dart';

/// Shows the signed invoice_view URL inside the app.
///
/// Why a WebView (and not the browser): the invoice web page has its own
/// "Back" button that does `history.back()` / goes to the website login.
/// Inside the app we catch that button and simply close this screen, so the
/// user lands back in the app.
class InvoiceWebViewScreen extends StatefulWidget {
  final String invoiceId;

  /// Signed invoice_view URL (`...route=v1/retailer/invoice_view&id=..&expires=..&token=..`).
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
  bool _loading = true;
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

  /// Only the invoice API pages (route=v1/...) stay in the WebView.
  /// Website login / home / anything else = the page's Back target -> close.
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

    final route = uri.queryParameters['route'] ?? '';
    final isApiPage = route.startsWith('v1/');
    if (!isApiPage) {
      _close();
      return NavigationDecision.prevent;
    }

    // PDF / download: WebView can't download files -> external app/browser.
    final low = r.url.toLowerCase();
    if (low.contains('pdf') || low.contains('download')) {
      try {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        if (mounted) showStatus(context, 'Could not open PDF.', error: true);
      }
      return NavigationDecision.prevent;
    }
    return NavigationDecision.navigate;
  }

  void _load() {
    setState(() {
      _loading = true;
      _error = null;
    });
    _c.loadRequest(Uri.parse(widget.url));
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
