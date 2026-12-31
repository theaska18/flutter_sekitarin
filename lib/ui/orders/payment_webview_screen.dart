import 'package:fluent_ui/fluent_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../l10n/ui_text.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';

/// In-app WebView for the Duitku hosted payment page.
///
/// Only http(s) pages are rendered. Channel deep links (ovo://, dana://, …) and
/// any other scheme are handed to the OS so the payment app can open. Reaching
/// the merchant return URL closes the screen with `true`.
class PaymentWebViewScreen extends StatefulWidget {
  const PaymentWebViewScreen({super.key, required this.url, this.returnUrl});

  final String url;
  final String? returnUrl;

  @override
  State<PaymentWebViewScreen> createState() => _PaymentWebViewScreenState();
}

class _PaymentWebViewScreenState extends State<PaymentWebViewScreen> {
  late final WebViewController _controller;
  int _progress = 0;
  String? _host;
  bool _failed = false;

  String _t(String text) => UiText.t(context, text);

  bool _isReturnUrl(String url) {
    final target = widget.returnUrl;
    if (target == null || target.isEmpty) return false;
    final current = Uri.tryParse(url);
    final expected = Uri.tryParse(target);
    if (current == null || expected == null) return false;
    if (current.host != expected.host) return false;
    final path = current.path;
    return path == expected.path || path == '/' || path.isEmpty;
  }

  @override
  void initState() {
    super.initState();
    _host = Uri.tryParse(widget.url)?.host;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFFFFFFF))
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onPageStarted: (url) {
            if (!mounted) return;
            setState(() {
              _failed = false;
              _host = Uri.tryParse(url)?.host;
            });
          },
          onPageFinished: (url) {
            if (_isReturnUrl(url) && mounted) {
              Navigator.of(context).pop(true);
            }
          },
          onWebResourceError: (error) {
            if (mounted) setState(() => _failed = true);
          },
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null) return NavigationDecision.prevent;
            if (uri.scheme == 'http' || uri.scheme == 'https') {
              return NavigationDecision.navigate;
            }
            // ovo://, dana://, shopee:// — open the payment app instead.
            launchUrl(uri, mode: LaunchMode.externalApplication);
            return NavigationDecision.prevent;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  Future<void> _confirmClose() async {
    final leave = await showAppDialog(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Tutup pembayaran?')),
        content: Text(
          _t(
            'Pembayaran belum tentu selesai. Anda dapat membuka halaman ini lagi dari detail pembayaran.',
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Tetap di sini')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Tutup')),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmClose();
      },
      child: AppScaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_t('Pembayaran')),
              if (_host != null)
                Text(
                  _host!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                  ),
                ),
            ],
          ),
          leading: Tooltip(
            message: _t('Tutup'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              icon: const Icon(FluentIcons.cancel),
              onPressed: _confirmClose,
            ),
          ),
          actions: [
            Tooltip(
              message: _t('Buka di browser'),
              child: IconButton(
                icon: const Icon(FluentIcons.open_in_new_window),
                onPressed: () => launchUrl(
                  Uri.parse(widget.url),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            if (_progress < 100) ProgressBar(value: _progress.toDouble()),
            Expanded(
              child: _failed
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(FluentIcons.wifi, size: 40),
                            const SizedBox(height: 12),
                            Text(_t('Gagal memuat halaman pembayaran.')),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () => _controller.reload(),
                              child: Text(_t('Coba lagi')),
                            ),
                          ],
                        ),
                      ),
                    )
                  : WebViewWidget(controller: _controller),
            ),
          ],
        ),
      ),
    );
  }
}
