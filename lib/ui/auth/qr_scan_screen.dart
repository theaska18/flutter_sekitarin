import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'pin_pad.dart';

/// Scans a QR shown by the web login page and asks the user to approve it.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  bool _handled = false;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handled || _busy) return;
    String? raw;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value != null && value.isNotEmpty) {
        raw = value;
        break;
      }
    }
    if (raw == null) return;
    final uri = Uri.tryParse(raw);
    final id = uri?.queryParameters['id'];
    final token = uri?.queryParameters['token'];
    if (uri == null ||
        uri.scheme != 'byderr' ||
        uri.host != 'qr-login' ||
        id == null ||
        id.isEmpty ||
        token == null ||
        token.isEmpty) {
      return;
    }
    _handled = true;
    await _confirm(id, token);
  }

  Future<void> _confirm(String qrId, String token) async {
    if (!mounted) return;
    final auth = context.read<AuthStore>();
    final name = '${auth.activeAccount?['display_name'] ?? auth.user?['display_name'] ?? ''}';
    final approved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Izinkan login di browser ini?')),
        content: Text(
          UiText.t(
            dialogContext,
            'Login sebagai {0}. Hanya setujui jika Anda sendiri yang membuka halaman login web.',
            [name],
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Tolak')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Izinkan')),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (approved != true) {
      try {
        await auth.denyQrLogin(qrId, token);
      } catch (_) {}
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final userId = auth.user?['user_id'];
    final uid = userId is int ? userId : int.tryParse('$userId');
    if (uid != null) {
      final hasPin = await auth.hasPinFor(uid);
      if (hasPin && mounted) {
        final verified = await Navigator.of(context).push<bool>(
          FluentPageRoute<bool>(
            builder: (_) => PinEntryScreen(userId: uid),
          ),
        );
        if (!mounted) return;
        if (verified != true) {
          _handled = false;
          _busy = false;
          return;
        }
      }
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await auth.approveQrLogin(qrId, token);
      if (!mounted) return;
      showAppToast(context, UiText.t(context, 'Login web disetujui.'));
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      showErrorSnack(context, error);
      setState(() {
        _busy = false;
      });
      _handled = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          UiText.t(context, 'Pindai QR Login'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Stack(
        children: [
          MobileScanner(controller: _controller, onDetect: _onDetect),
          if (_busy)
            const ColoredBox(
              color: Color(0x8A000000),
              child: Center(child: ProgressRing()),
            ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 28,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                UiText.t(
                  context,
                  'Arahkan kamera ke QR di halaman login web ByDerr.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 12.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
