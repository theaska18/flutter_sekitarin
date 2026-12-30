import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:provider/provider.dart';
import 'package:qr/qr.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../theme.dart';
import '../widgets/fluent/app_buttons.dart';

/// Web login via QR: shows a short-lived QR that a signed-in phone approves.
class QrLoginPanel extends StatefulWidget {
  const QrLoginPanel({super.key});

  @override
  State<QrLoginPanel> createState() => _QrLoginPanelState();
}

class _QrLoginPanelState extends State<QrLoginPanel> {
  String? _qrData;
  String? _qrId;
  String? _claimToken;
  DateTime? _expiresAt;
  String? _error;
  bool _loading = true;
  bool _approved = false;
  Timer? _poll;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    _poll?.cancel();
    _tick?.cancel();
    setState(() {
      _loading = true;
      _error = null;
      _approved = false;
      _qrData = null;
      _qrId = null;
      _claimToken = null;
      _expiresAt = null;
    });
    try {
      final data = await context.read<AuthStore>().startQrLogin();
      if (!mounted) return;
      setState(() {
        _qrId = '${data['qr_id'] ?? ''}';
        _claimToken = '${data['claim_token'] ?? ''}';
        _qrData = '${data['qr_data'] ?? ''}';
        final seconds = (data['expires_in'] as num?)?.toInt() ?? 120;
        _expiresAt = DateTime.now().add(Duration(seconds: seconds));
        _loading = false;
      });
      _poll = Timer.periodic(const Duration(seconds: 2), (_) => _check());
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = UiText.t(context, 'Gagal membuat QR. Coba lagi.');
      });
    }
  }

  Future<void> _check() async {
    final id = _qrId;
    final claim = _claimToken;
    if (id == null || claim == null || _approved) return;
    final expires = _expiresAt;
    if (expires != null && DateTime.now().isAfter(expires)) {
      _poll?.cancel();
      _tick?.cancel();
      if (mounted) setState(() {});
      return;
    }
    try {
      final data = await context.read<AuthStore>().pollQrLogin(id, claim);
      if (!mounted) return;
      final status = '${data['status'] ?? ''}';
      if (status == 'approved') {
        _approved = true;
        _poll?.cancel();
        _tick?.cancel();
        if (mounted) setState(() {});
        return;
      }
      if (status == 'expired' || status == 'denied') {
        _poll?.cancel();
        _tick?.cancel();
        if (mounted) {
          setState(() {
            _error = status == 'denied'
                ? UiText.t(context, 'Login ditolak di HP.')
                : UiText.t(context, 'QR kedaluwarsa.');
          });
        }
      }
    } catch (_) {
      // Transient network error: keep polling until the QR expires.
    }
  }

  String _countdown() {
    final expires = _expiresAt;
    if (expires == null) return '';
    final left = expires.difference(DateTime.now()).inSeconds;
    if (left <= 0) return '0:00';
    final m = left ~/ 60;
    final s = (left % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  bool get _expired =>
      _expiresAt != null && DateTime.now().isAfter(_expiresAt!);

  @override
  Widget build(BuildContext context) {
    final palette = context.sekitar;
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          UiText.t(context, 'Login dengan QR'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          UiText.t(
            context,
            'Buka aplikasi ByDerr di HP, lalu pilih Pindai QR Login.',
          ),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            height: 1.35,
            color: muted,
          ),
        ),
        const SizedBox(height: 12),
        if (_approved)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 36),
            child: Column(
              children: [
                Icon(FluentIcons.completed, size: 48, color: accent),
                const SizedBox(height: 8),
                Text(
                  UiText.t(context, 'Login berhasil'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          )
        else if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: ProgressRing(),
          )
        else if (_qrData != null && !_expired && _error == null)
          Builder(
            builder: (context) {
              final size = (MediaQuery.sizeOf(context).width - 110)
                  .clamp(220.0, 320.0);
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SizedBox(
                  width: size,
                  height: size,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: Size.square(size),
                        painter: _QrPainter(_qrData!),
                      ),
                      Container(
                        width: size * 0.24,
                        height: size * 0.24,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Image.asset(
                            'assets/brand/app_icon.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Icon(Icons.qr_code_2,
                size: 72, color: theme.resources.controlStrokeColorDefault),
          ),
        if (_error != null && !_approved) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: palette.danger),
          ),
        ],
        if (!_approved && !_loading && _qrData != null) ...[
          const SizedBox(height: 8),
          if (_expired || _error != null)
            AppButton(
              style: AppButtonStyle.outlined,
              onPressed: _start,
              icon: const Icon(FluentIcons.refresh, size: 16),
              label: UiText.t(context, 'Buat QR baru'),
            )
          else
            Text(
              '${UiText.t(context, 'Berlaku')} ${_countdown()}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
        ],
      ],
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data);

  final String data;

  @override
  void paint(Canvas canvas, Size size) {
    final qr = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.H,
    );
    final image = QrImage(qr);
    final n = image.moduleCount;
    final module = size.width / n;
    final dark = Paint()..color = Colors.black;
    final light = Paint()..color = Colors.white;
    canvas.drawRect(Offset.zero & size, light);
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        if (image.isDark(r, c)) {
          canvas.drawRect(
            Rect.fromLTWH(c * module, r * module, module + 0.4, module + 0.4),
            dark,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) =>
      oldDelegate.data != data;
}
