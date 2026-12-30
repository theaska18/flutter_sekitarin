// ignore_for_file: unused_element_parameter
import 'dart:async';
import 'dart:io' show Platform;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/order_navigation.dart';
import '../chat/chat_room_screen.dart';
import '../map/directions_screen.dart';
import '../../services/direction_service.dart';
import '../../services/receipt_printer.dart';
import '../../services/receipt_pdf.dart';
import '../../services/thermal_printer_service.dart';
import '../business/order_track_screen.dart';
import '../common.dart';
import 'tax_invoice_screen.dart';
import '../widgets/rate_order_dialog.dart';
import 'order_payment_screen.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_network_image.dart';
import '../widgets/signature_pad.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import 'package:flutter/services.dart';

class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({super.key, required this.orderId, this.initial});

  final int orderId;
  final Map<String, dynamic>? initial;

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  String get _currency => '${_order?['currency'] ?? 'IDR'}';
  Map<String, dynamic>? _order;
  bool _loading = true;
  bool _busy = false;
  Timer? _poll;
  String? _deliveryAddressLabel;
  String? _reverseCoords;
  bool _reverseBusy = false;
  List<Map<String, dynamic>> _disputes = [];
  bool _proofBusy = false;

  @override
  void initState() {
    super.initState();
    _order = widget.initial;
    chatOrdersRefreshTick.addListener(_onOrdersTick);
    _load();
    _loadDisputes();
    if (widget.initial != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _ensureDeliveryAddress(),
      );
    }
    _poll = Timer.periodic(const Duration(seconds: 6), (_) {
      if (WidgetsBinding.instance.lifecycleState != null &&
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      if (['completed', 'cancelled'].contains(_status)) return;
      _load(silent: true);
    });
  }

  @override
  void dispose() {
    chatOrdersRefreshTick.removeListener(_onOrdersTick);
    _poll?.cancel();
    super.dispose();
  }

  void _onOrdersTick() {
    if (mounted) _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final data = await context.read<AuthStore>().api.get(
        'orders/${widget.orderId}',
      );
      if (!mounted) return;
      if (data is Map && data['order'] is Map) {
        setState(() {
          _order = Map<String, dynamic>.from(data['order'] as Map);
        });
        _ensureDeliveryAddress();
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Future<void> _loadDisputes() async {
    try {
      final data = await context.read<AuthStore>().api.get(
        'orders/${widget.orderId}/disputes',
      );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : <Map<String, dynamic>>[];
      if (mounted) setState(() => _disputes = rows);
    } catch (_) {}
  }

  String _disputeReasonLabel(String reason) {
    return switch (reason) {
      'not_received' => UiText.t(context, 'Pesanan tidak diterima'),
      'wrong_item' => UiText.t(context, 'Barang/jasa tidak sesuai'),
      'damaged' => UiText.t(context, 'Barang rusak'),
      'late' => UiText.t(context, 'Terlambat'),
      'overcharge' => UiText.t(context, 'Biaya tidak sesuai'),
      _ => UiText.t(context, 'Lainnya'),
    };
  }

  String _refundMethodLabel(String? method) {
    return switch (method) {
      'cash_return' => UiText.t(context, 'Kembali tunai'),
      'other' => UiText.t(context, 'Lainnya'),
      _ => UiText.t(context, 'Transfer manual'),
    };
  }

  String _disputeStatusLabel(String status) {
    return switch (status) {
      'accepted' => UiText.t(context, 'Diterima'),
      'rejected' => UiText.t(context, 'Ditolak'),
      'escalated' => UiText.t(context, 'Dieskalasi'),
      'resolved' => UiText.t(context, 'Selesai'),
      _ => UiText.t(context, 'Menunggu penjual'),
    };
  }

  Future<int?> _pickAndUploadEvidence() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 75,
      maxWidth: 1280,
    );
    if (picked == null) return null;
    try {
      final media = await context.read<AuthStore>().api.uploadFile(
        'media',
        filePath: picked.path,
        purpose: 'service',
      );
      final id =
          media['media_id'] ??
          (media['media'] is Map ? (media['media'] as Map)['media_id'] : null);
      return id is num ? id.toInt() : null;
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
      return null;
    }
  }

  Future<void> _openDispute() async {
    final description = TextEditingController();
    final requestedAmount = TextEditingController();
    var reason = 'not_received';
    var mediaId = null as int?;
    final submitted = await showAppDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Ajukan komplain')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      UiText.t(dialogContext, 'Alasan'),
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    ComboBox<String>(
                      value: reason,
                      isExpanded: true,
                      items: [
                        for (final code in const [
                          'not_received',
                          'wrong_item',
                          'damaged',
                          'late',
                          'overcharge',
                          'other',
                        ])
                          ComboBoxItem(
                            value: code,
                            child: Text(_disputeReasonLabel(code)),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => reason = value);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _TField(
                  controller: description,
                  maxLines: 3,
                  label: UiText.t(dialogContext, 'Deskripsi masalah'),
                ),
                const SizedBox(height: 10),
                _TField(
                  controller: requestedAmount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  label: UiText.t(dialogContext, 'Jumlah refund yang diminta'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () async {
                    final id = await _pickAndUploadEvidence();
                    if (id != null) setDialogState(() => mediaId = id);
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        mediaId == null
                            ? FluentIcons.photo2_add
                            : FluentIcons.completed_solid,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        mediaId == null
                            ? UiText.t(dialogContext, 'Lampirkan foto bukti')
                            : UiText.t(dialogContext, 'Foto terlampir'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Kirim')),
            ),
          ],
        ),
      ),
    );
    final text = description.text.trim();
    final requested = double.tryParse(requestedAmount.text.trim());
    description.dispose();
    requestedAmount.dispose();
    if (submitted != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context
          .read<AuthStore>()
          .api
          .post('orders/${widget.orderId}/disputes', {
            'reason': reason,
            'description': text,
            if (requested != null && requested > 0)
              'requested_refund_amount': requested,
            if (mediaId != null) 'evidence_media_id': mediaId,
          });
      await _loadDisputes();
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Komplain dikirim.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _respondDispute(Map<String, dynamic> dispute) async {
    final note = TextEditingController();
    final action = await showAppDialog(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Tanggapi komplain')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${dispute['description'] ?? ''}'),
            const SizedBox(height: 10),
            _TField(
              controller: note,
              label: UiText.t(dialogContext, 'Catatan'),
            ),
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop('reject'),
            child: Text(UiText.t(dialogContext, 'Tolak')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('accept'),
            child: Text(UiText.t(dialogContext, 'Terima & refund')),
          ),
        ],
      ),
    );
    final text = note.text.trim();
    note.dispose();
    if (action == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post(
        'orders/${widget.orderId}/disputes/${dispute['dispute_id']}',
        {'action': action, 'note': text},
      );
      await _loadDisputes();
      await _load(silent: true);
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Tanggapan terkirim.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _escalateDispute(Map<String, dynamic> dispute) async {
    final note = TextEditingController();
    final ok = await showAppDialog(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Naikkan ke admin')),
        content: _TField(
          controller: note,
          maxLines: 3,
          label: UiText.t(dialogContext, 'Catatan (opsional)'),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Kirim')),
          ),
        ],
      ),
    );
    final text = note.text.trim();
    note.dispose();
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post(
        'orders/${widget.orderId}/disputes/${dispute['dispute_id']}/escalate',
        {'note': text},
      );
      await _loadDisputes();
      if (mounted) {
        showAppToast(
          context,
          UiText.t(context, 'Komplain dieskalasi ke admin.'),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<int?> _uploadSignature() async {
    final bytes = await showSignaturePad(
      context,
      title: UiText.t(context, 'Tanda tangan'),
    );
    if (bytes == null || bytes.isEmpty || !mounted) return null;
    try {
      final data = await context.read<AuthStore>().api.uploadBytes(
        'media',
        bytes: bytes,
        filename: 'signature.png',
        purpose: 'service',
      );
      final media = data['media'];
      final id = data['media_id'] ?? (media is Map ? media['media_id'] : null);
      return id is num ? id.toInt() : null;
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
      return null;
    }
  }

  Future<void> _submitPickupProof() async {
    final note = TextEditingController();
    var mediaId = null as int?;
    var signatureId = null as int?;
    final confirmed = await showAppDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Bukti pengambilan')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _TField(
                  controller: note,
                  label: UiText.t(dialogContext, 'Catatan (opsional)'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    final id = await _pickAndUploadEvidence();
                    if (id != null) setDialogState(() => mediaId = id);
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        mediaId == null
                            ? FluentIcons.photo2_add
                            : FluentIcons.completed_solid,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        mediaId == null
                            ? UiText.t(dialogContext, 'Ambil foto bukti')
                            : UiText.t(dialogContext, 'Foto terlampir'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                OutlinedButton(
                  onPressed: () async {
                    final id = await _uploadSignature();
                    if (id != null) setDialogState(() => signatureId = id);
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        signatureId == null
                            ? FluentIcons.edit
                            : FluentIcons.completed_solid,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        signatureId == null
                            ? UiText.t(dialogContext, 'Tanda tangan pengambil')
                            : UiText.t(dialogContext, 'Tanda tangan tersimpan'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Simpan')),
            ),
          ],
        ),
      ),
    );
    final noteText = note.text.trim();
    note.dispose();
    if (confirmed != true || !mounted) return;
    setState(() => _proofBusy = true);
    try {
      await context
          .read<AuthStore>()
          .api
          .post('orders/${widget.orderId}/pickup-proof', {
            if (mediaId != null) 'media_id': mediaId,
            if (signatureId != null) 'signature_media_id': signatureId,
            if (noteText.isNotEmpty) 'note': noteText,
          });
      await _load(silent: true);
      if (mounted) {
        showAppToast(
          context,
          UiText.t(context, 'Bukti pengambilan tersimpan.'),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _proofBusy = false);
    }
  }

  Future<void> _submitProof() async {
    final note = TextEditingController();
    final otp = TextEditingController();
    var mediaId = null as int?;
    var signatureId = null as int?;
    final confirmed = await showAppDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Bukti pengantaran')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _TField(
                  controller: otp,
                  maxLength: 4,
                  keyboardType: TextInputType.number,
                  label: UiText.t(dialogContext, 'OTP dari pemesan'),
                ),
                _TField(
                  controller: note,
                  label: UiText.t(dialogContext, 'Catatan (opsional)'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    final id = await _pickAndUploadEvidence();
                    if (id != null) setDialogState(() => mediaId = id);
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        mediaId == null
                            ? FluentIcons.photo2_add
                            : FluentIcons.completed_solid,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        mediaId == null
                            ? UiText.t(dialogContext, 'Ambil foto bukti')
                            : UiText.t(dialogContext, 'Foto terlampir'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                OutlinedButton(
                  onPressed: () async {
                    final id = await _uploadSignature();
                    if (id != null) setDialogState(() => signatureId = id);
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        signatureId == null
                            ? FluentIcons.edit
                            : FluentIcons.completed_solid,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        signatureId == null
                            ? UiText.t(dialogContext, 'Tanda tangan penerima')
                            : UiText.t(dialogContext, 'Tanda tangan tersimpan'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Simpan')),
            ),
          ],
        ),
      ),
    );
    final noteText = note.text.trim();
    final otpText = otp.text.trim();
    note.dispose();
    otp.dispose();
    if (confirmed != true || !mounted) return;
    setState(() => _proofBusy = true);
    try {
      await context
          .read<AuthStore>()
          .api
          .post('orders/${widget.orderId}/delivery-proof', {
            if (mediaId != null) 'media_id': mediaId,
            if (signatureId != null) 'signature_media_id': signatureId,
            if (otpText.isNotEmpty) 'otp': otpText,
            if (noteText.isNotEmpty) 'note': noteText,
          });
      await _load(silent: true);
      if (mounted) {
        showAppToast(
          context,
          UiText.t(context, 'Bukti pengantaran tersimpan.'),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _proofBusy = false);
    }
  }

  Widget? _disputeProofCards(BuildContext context, _LocalScheme scheme) {
    final order = _order;
    if (order == null) return null;
    final proof = order['delivery_proof'] is Map
        ? Map<String, dynamic>.from(order['delivery_proof'] as Map)
        : <String, dynamic>{};
    final pickupProof = order['pickup_proof'] is Map
        ? Map<String, dynamic>.from(order['pickup_proof'] as Map)
        : <String, dynamic>{};
    final proofMedia = proof['media_id'];
    final proofSignature = proof['signature_media_id'];
    final pickupMedia = pickupProof['media_id'];
    final pickupSignature = pickupProof['signature_media_id'];
    final otp = '${order['delivery_otp'] ?? ''}';
    final status = _status;
    final active = ['accepted', 'in_progress', 'delivering'].contains(status);
    final cards = <Widget>[];
    if (_isCustomer && otp.isNotEmpty && active) {
      cards.add(
        Card(
          margin: EdgeInsets.zero,
          backgroundColor: scheme.primaryContainer.withValues(alpha: 0.5),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(FluentIcons.password_field, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        UiText.t(context, 'OTP pengantaran'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        otp,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 4,
                        ),
                      ),
                      Text(
                        UiText.t(
                          context,
                          'Berikan OTP ini saat menerima barang.',
                        ),
                        style: const TextStyle(fontSize: 11.5),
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
    if ((proofMedia is num && proofMedia > 0) ||
        (proofSignature is num && proofSignature > 0)) {
      cards.add(
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  UiText.t(context, 'Bukti pengantaran'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (proofMedia is num && proofMedia > 0)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: AppNetworkImage(
                      url: AppConfig.absoluteUrl(
                        '/api/v1/media/${proofMedia.toInt()}',
                      ),
                      height: 160,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                if (proofSignature is num && proofSignature > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: AppNetworkImage(
                        url: AppConfig.absoluteUrl(
                          '/api/v1/media/${proofSignature.toInt()}',
                        ),
                        height: 110,
                        width: double.infinity,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                if ('${proof['note'] ?? ''}'.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '${proof['note']}',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                if ('${proof['at'] ?? ''}'.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      timeAgo('${proof['at']}'),
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    if ((pickupMedia is num && pickupMedia > 0) ||
        (pickupSignature is num && pickupSignature > 0) ||
        '${pickupProof['note'] ?? ''}'.trim().isNotEmpty) {
      cards.add(
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  UiText.t(context, 'Bukti pengambilan'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (pickupMedia is num && pickupMedia > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: AppNetworkImage(
                        url: AppConfig.absoluteUrl(
                          '/api/v1/media/${pickupMedia.toInt()}',
                        ),
                        height: 150,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                if (pickupSignature is num && pickupSignature > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: AppNetworkImage(
                        url: AppConfig.absoluteUrl(
                          '/api/v1/media/${pickupSignature.toInt()}',
                        ),
                        height: 100,
                        width: double.infinity,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                if ('${pickupProof['note'] ?? ''}'.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '${pickupProof['note']}',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    if (_isProvider && active) {
      cards.add(
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton(
                onPressed: _proofBusy ? null : _submitProof,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.photo2_add, size: 18),
                    const SizedBox(width: 6),
                    Text(UiText.t(context, 'Unggah bukti pengantaran')),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: _proofBusy ? null : _submitPickupProof,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.package, size: 18),
                    const SizedBox(width: 6),
                    Text(UiText.t(context, 'Unggah bukti pengambilan')),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (_disputes.isNotEmpty) {
      cards.add(
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  UiText.t(context, 'Komplain'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                for (final dispute in _disputes)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _disputeReasonLabel('${dispute['reason']}'),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              _disputeStatusLabel('${dispute['status']}'),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: dispute['status'] == 'rejected'
                                    ? scheme.error
                                    : scheme.primary,
                              ),
                            ),
                          ],
                        ),
                        if ('${dispute['description'] ?? ''}'.trim().isNotEmpty)
                          Text(
                            '${dispute['description']}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        if (dispute['requested_refund_amount'] is num)
                          Text(
                            '${UiText.t(context, 'Jumlah refund yang diminta')}: '
                            '${formatMoney(_currency, dispute['requested_refund_amount'] as num)}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        if ('${dispute['response_note'] ?? ''}'
                            .trim()
                            .isNotEmpty)
                          Text(
                            '${dispute['response_note']}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        if (dispute['refund_amount'] is num) ...[
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      '${dispute['refund_status'] ?? ''}' ==
                                              'completed'
                                          ? FluentIcons.completed_solid
                                          : FluentIcons.timer,
                                      size: 14,
                                      color:
                                          '${dispute['refund_status'] ?? ''}' ==
                                              'completed'
                                          ? context.sekitar.success
                                          : context.sekitar.warningStrong,
                                    ),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        '${UiText.t(context, 'Refund')} '
                                        '${formatMoney(_currency, (dispute['refund_amount'] as num))}'
                                        ' · ${UiText.t(context, '${dispute['refund_status'] ?? ''}' == 'completed' ? 'Refund selesai' : 'Menunggu transfer manual')}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  [
                                    '${UiText.t(context, 'Metode')}: ${_refundMethodLabel(dispute['refund_method'] as String?)}',
                                    if ('${dispute['refund_reference'] ?? ''}'
                                        .trim()
                                        .isNotEmpty)
                                      '${UiText.t(context, 'Referensi')}: ${dispute['refund_reference']}',
                                    if ('${dispute['refunded_at'] ?? ''}'
                                        .trim()
                                        .isNotEmpty)
                                      '${UiText.t(context, 'Selesai')}: '
                                          '${'${dispute['refunded_at']}'.split('T').first}',
                                  ].join(' · '),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (dispute['evidence_media_id'] is num)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: AppNetworkImage(
                                url: AppConfig.absoluteUrl(
                                  '/api/v1/media/${(dispute['evidence_media_id'] as num).toInt()}',
                                ),
                                height: 110,
                                width: 160,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        if (_isProvider &&
                            [
                              'open',
                              'escalated',
                            ].contains('${dispute['status']}'))
                          Align(
                            alignment: Alignment.centerRight,
                            child: Button(
                              onPressed: () => _respondDispute(dispute),
                              child: Text(UiText.t(context, 'Tanggapi')),
                            ),
                          ),
                        if (_isCustomer &&
                            [
                              'open',
                              'rejected',
                            ].contains('${dispute['status']}'))
                          Align(
                            alignment: Alignment.centerRight,
                            child: Button(
                              onPressed: _busy
                                  ? null
                                  : () => _escalateDispute(dispute),
                              child: Text(
                                UiText.t(context, 'Naikkan ke admin'),
                              ),
                            ),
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
    if (_isCustomer &&
        !['cancelled'].contains(status) &&
        !_disputes.any(
          (d) => ['open', 'escalated', 'rejected'].contains('${d['status']}'),
        )) {
      cards.add(
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: _busy ? null : _openDispute,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(FluentIcons.warning, size: 18),
                const SizedBox(width: 6),
                Text(UiText.t(context, 'Ajukan komplain')),
              ],
            ),
          ),
        ),
      );
    }
    if (cards.isEmpty) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          cards[i],
        ],
      ],
    );
  }

  bool get _isCustomer {
    final order = _order;
    final userId = context.read<AuthStore>().user?['user_id'];
    final customer = order?['customer'];
    return customer is Map && customer['user_id'] == userId;
  }

  bool get _isProvider {
    final order = _order;
    final provider = order?['provider'];
    if (provider is! Map) return false;
    final auth = context.read<AuthStore>();
    return auth.accounts.any(
      (account) => account['account_id'] == provider['account_id'],
    );
  }

  String get _status => '${_order?['status'] ?? ''}';

  String _cancelReason(String code) {
    return switch (code) {
      'out_of_stock' => UiText.t(context, 'Stok habis'),
      'closed' => UiText.t(context, 'Warung tutup'),
      'busy' => UiText.t(context, 'Sedang ramai'),
      'too_far' => UiText.t(context, 'Terlalu jauh'),
      'timeout' => UiText.t(context, 'Tidak dikonfirmasi dalam 3 menit'),
      _ => UiText.t(context, 'Dibatalkan'),
    };
  }

  String _courierText(Map<String, dynamic> courier) {
    final status = '${courier['status'] ?? ''}';
    final driver = '${courier['driver_name'] ?? ''}'.trim();
    final label = switch (status) {
      'mencari' => UiText.t(context, 'Mencari kurir'),
      'ditahan' => UiText.t(context, 'Ditahan'),
      'ditugaskan' => UiText.t(context, 'Ditugaskan'),
      'menuju_pickup' => UiText.t(context, 'Menuju lokasi'),
      'diambil' => UiText.t(context, 'Sudah diambil'),
      'mengantar' => UiText.t(context, 'Mengantar'),
      'selesai' => UiText.t(context, 'Selesai'),
      _ => UiText.t(context, 'Dibatalkan'),
    };
    return driver.isEmpty ? label : '$label · $driver';
  }

  void _trackCourier(Map<String, dynamic> courier) {
    final order = _order;
    final driverAccountId = courier['driver_account_id'];
    if (order == null || driverAccountId is! int) return;
    final startLat =
        courier['pickup_lat'] ??
        (order['pickup'] is Map ? (order['pickup'] as Map)['lat'] : null);
    final startLng =
        courier['pickup_lng'] ??
        (order['pickup'] is Map ? (order['pickup'] as Map)['lng'] : null);
    final endLat =
        courier['drop_lat'] ??
        (order['delivery'] is Map ? (order['delivery'] as Map)['lat'] : null);
    final endLng =
        courier['drop_lng'] ??
        (order['delivery'] is Map ? (order['delivery'] as Map)['lng'] : null);
    if (startLat is! num ||
        startLng is! num ||
        endLat is! num ||
        endLng is! num)
      return;
    final courierStatus = '${courier['status'] ?? ''}';
    Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => OrderTrackScreen(
          order: {
            ...order,
            'status': courierStatus == 'mengantar'
                ? 'mengantar'
                : 'in_progress',
            'start': {'lat': startLat, 'lng': startLng},
            'end': {'lat': endLat, 'lng': endLng},
          },
          driverAccountId: driverAccountId,
          driverName: '${courier['driver_name'] ?? ''}',
        ),
      ),
    );
  }

  Future<void> _rateCourier(int jobId, String driverName) async {
    final result = await showRateOrderDialog(
      context,
      subtitle: driverName.isEmpty ? UiText.t(context, 'Kurir') : driverName,
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post('broadcast/$jobId/rate', {
        'rating': result.stars,
        'body': result.body,
      });
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _action(String action, [Map<String, dynamic>? body]) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await context.read<AuthStore>().api.post(
        'orders/${widget.orderId}/$action',
        body,
      );
      if (!mounted) return;
      if (data['order'] is Map) {
        setState(() {
          _order = Map<String, dynamic>.from(data['order'] as Map);
        });
      }
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _canEditItems {
    final order = _order;
    if (order == null) return false;
    if ('${order['type']}' == 'ride') return false;
    final items = order['items'];
    if (items is List &&
        items.any(
          (item) => item is Map && '${item['options_text'] ?? ''}'.isNotEmpty,
        )) {
      return false;
    }
    if (_status != 'pending') return false;
    if ('${order['payment_status'] ?? 'unpaid'}' == 'paid') return false;
    return _isProvider || _isCustomer;
  }

  Future<void> _openMarketPayment() async {
    final order = _order;
    if (order == null) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => OrderPaymentScreen(order: order, kind: 'market'),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _rateOrder() async {
    final order = _order;
    if (order == null) return;
    final provider = order['provider'] is Map
        ? Map<String, dynamic>.from(order['provider'] as Map)
        : const <String, dynamic>{};
    final parts = <String>[
      if ('${provider['display_name'] ?? ''}'.trim().isNotEmpty)
        '${provider['display_name']}'.trim(),
      formatMoney(_currency, (order['total'] as num?) ?? 0),
    ];
    final result = await showRateOrderDialog(
      context,
      subtitle: parts.join(' · '),
    );
    if (result == null || !mounted) return;
    try {
      await context.read<AuthStore>().api.post(
        'orders/${widget.orderId}/rate',
        {'rating': result.stars, 'body': result.body},
      );
      await _load();
      if (!mounted) return;
      chatOrdersRefreshTick.value++;
      showAppToast(
        context,
        UiText.t(context, 'Terima kasih atas penilaian Anda'),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  bool get _canPrintReceipt {
    final order = _order;
    if (order == null) return false;
    final status = '${order['payment_status'] ?? 'unpaid'}';
    final method = '${order['payment_method'] ?? 'cash'}';
    return status == 'paid' || method == 'cash';
  }

  Future<void> _printReceipt() async {
    final order = _order;
    if (order == null) return;
    if (!_canPrintReceipt) {
      showErrorSnack(
        context,
        UiText.t(
          context,
          'Cetak struk hanya tersedia setelah pembayaran transfer lunas atau untuk pembayaran tunai.',
        ),
      );
      return;
    }
    final provider = order['provider'] is Map
        ? Map<String, dynamic>.from(order['provider'] as Map)
        : <String, dynamic>{};
    final items = order['items'] is List ? order['items'] as List : const [];
    if (!Platform.isAndroid) {
      await shareOrderReceiptPdf(
        context,
        order: order,
        provider: provider,
        items: items,
        currency: _currency,
      );
      return;
    }
    try {
      final status = await Permission.bluetoothConnect.request();
      if (!status.isGranted) {
        if (mounted) {
          showErrorSnack(
            context,
            UiText.t(context, 'Izin Bluetooth diperlukan untuk mencetak.'),
          );
        }
        return;
      }
    } catch (_) {}
    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    final lastAddress = prefs.getString('sekitar_thermal_printer');
    if (!mounted) return;
    final printed = await showAppSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PrinterPickerSheet(
        lastAddress: lastAddress,
        onPrint: (device) async {
          final bytes = buildMarketOrderReceipt(
            context: context,
            order: order,
            provider: provider,
            items: items,
          );
          await ThermalPrinterService.printBytes(device.address, bytes);
          await prefs.setString('sekitar_thermal_printer', device.address);
        },
      ),
    );
    if (printed == true && mounted) {
      showAppToast(context, UiText.t(context, 'Struk dicetak.'));
    }
  }

  Future<void> _editItems() async {
    final order = _order;
    if (order == null || !_canEditItems) return;
    final provider = order['provider'] is Map
        ? Map<String, dynamic>.from(order['provider'] as Map)
        : <String, dynamic>{};
    final providerId = provider['account_id'];
    if (providerId is! int) return;
    final api = context.read<AuthStore>().api;
    List<Map<String, dynamic>> services = [];
    try {
      final data = await api.get(
        'accounts/$providerId/services',
        query: {'include_inactive': '1'},
      );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
          : const [];
      services = rows
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .where(
            (item) =>
                item['is_active'] != false &&
                '${item['kind']}' ==
                    ('${order['type']}' == 'food' ? 'product' : 'service'),
          )
          .toList();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
      return;
    }
    if (!mounted) return;
    final initial = <int, int>{};
    for (final item in (order['items'] as List? ?? const [])) {
      if (item is Map && item['service_id'] is int) {
        initial[item['service_id'] as int] =
            (item['quantity'] as num?)?.toInt() ?? 1;
      }
    }
    final result = await showAppSheet<List<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => _EditItemsSheet(
        services: services,
        initial: initial,
        currency: _currency,
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final data = await api.post('orders/${widget.orderId}/items', {
        'items': result,
      });
      if (!mounted) return;
      if (data['order'] is Map) {
        setState(() {
          _order = Map<String, dynamic>.from(data['order'] as Map);
        });
      }
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject() async {
    final controller = TextEditingController();
    var code = 'out_of_stock';
    final result = await showAppDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Tolak order')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ComboBox<String>(
                value: code,
                isExpanded: true,
                items: [
                  for (final entry in [
                    ('out_of_stock', 'Stok habis'),
                    ('closed', 'Warung tutup'),
                    ('busy', 'Sedang ramai'),
                    ('too_far', 'Terlalu jauh'),
                    ('other', 'Lainnya'),
                  ])
                    ComboBoxItem<String>(
                      value: entry.$1,
                      child: Text(UiText.t(dialogContext, entry.$2)),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setDialogState(() => code = value);
                },
              ),
              _TField(
                controller: controller,
                label: UiText.t(dialogContext, 'Alasan (opsional)'),
              ),
            ],
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            AppDangerButton(
              onPressed: () => Navigator.of(
                dialogContext,
              ).pop({'reason_code': code, 'reason': controller.text.trim()}),
              child: Text(UiText.t(dialogContext, 'Tolak')),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result != null) await _action('reject', result);
  }

  Map<String, dynamic>? _customerPoint() {
    final order = _order;
    if (order == null) return null;
    final delivery = order['delivery'];
    if (delivery is Map && delivery['lat'] is num && delivery['lng'] is num) {
      return Map<String, dynamic>.from(delivery);
    }
    final location = order['customer_location'];
    if (location is Map && location['lat'] is num && location['lng'] is num) {
      return Map<String, dynamic>.from(location);
    }
    return null;
  }

  Future<void> _navigateToCustomer() async {
    final order = _order;
    final point = _customerPoint();
    if (order == null || point == null) {
      showErrorSnack(
        context,
        UiText.t(context, 'Lokasi pemesan belum tersedia.'),
      );
      return;
    }
    final customerName =
        '${(order['customer'] as Map?)?['display_name'] ?? UiText.t(context, 'Pemesan')}';
    final target = DirectionTarget(
      name: customerName,
      lat: (point['lat'] as num).toDouble(),
      lng: (point['lng'] as num).toDouble(),
      ref: 'market_${order['order_id']}',
    );
    final previous = DirectionService.instance.active;
    if (previous != null && previous.accountId != target.accountId) {
      final replace = await showAppDialog(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Rute sudah aktif')),
          content: Text(
            UiText.t(dialogContext, 'Ganti rute aktif dengan rute ke pemesan?'),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Matikan & ganti')),
            ),
          ],
        ),
      );
      if (replace != true) return;
    }
    DirectionService.instance.start(target);
    if (!mounted) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(builder: (_) => DirectionsScreen(target: target)),
    );
  }

  Future<void> _requestCourier() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await context.read<AuthStore>().api.post(
        'orders/${widget.orderId}/courier',
      );
      if (!mounted) return;
      if (data['job'] is Map) {
        await _load();
      }
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Mencari kurir'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final controller = TextEditingController();
    final reason = await showAppDialog(
      context: context,
      builder: (context) => AppAlertDialog(
        title: Text(UiText.t(context, 'Batalkan order?')),
        content: _TField(
          controller: controller,
          label: UiText.t(context, 'Alasan (opsional)'),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(UiText.t(context, 'Tidak')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: Text(UiText.t(context, 'Batalkan')),
          ),
        ],
      ),
    );
    if (reason != null) {
      await _action('cancel', {'reason': reason});
    }
  }

  Future<void> _reviewService(Map<String, dynamic> item) async {
    final serviceId = item['service_id'];
    if (serviceId is! int || _status != 'completed') return;
    var rating = 5;
    final body = TextEditingController();
    final sent = await showAppDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Nilai produk')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item['name'] ?? ''}',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var star = 1; star <= 5; star++)
                      IconButton(
                        onPressed: () => setDialogState(() => rating = star),
                        icon: Icon(
                          star <= rating ? FluentIcons.favorite_star_fill : FluentIcons.favorite_star,
                          color: context.sekitar.warningBright,
                          size: 30,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                _TField(
                  controller: body,
                  maxLines: 3,
                  maxLength: 500,
                  label: UiText.t(dialogContext, 'Tulis ulasan (opsional)'),
                ),
              ],
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Kirim ulasan')),
            ),
          ],
        ),
      ),
    );
    final text = body.text.trim();
    body.dispose();
    if (sent != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.post(
        'services/$serviceId/reviews/create',
        {'order_id': widget.orderId, 'rating': rating, 'body': text},
      );
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Ulasan produk dikirim.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _confirmReceipt() async {
    if (_busy) return;
    final ok = await showAppDialog(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Konfirmasi pesanan diterima')),
        content: Text(
          UiText.t(
            dialogContext,
            'Dana escrow akan dilepas ke penjual setelah Anda konfirmasi.',
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Ya')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post(
        'orders/${widget.orderId}/confirm-receipt',
      );
      await _load(silent: true);
      if (mounted) {
        showAppToast(
          context,
          UiText.t(
            context,
            'Pesanan dikonfirmasi. Dana diteruskan ke penjual.',
          ),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareTrip() async {
    if (_busy) return;
    try {
      final res = await context.read<AuthStore>().api.post(
        'safety/trip-share',
        {'order_id': widget.orderId},
      );
      final url = '${res['url'] ?? ''}';
      if (url.isEmpty) return;
      await Share.share(
        '${UiText.t(context, 'Bagikan perjalanan')}: $url',
        subject: '${_order?['code'] ?? ''}',
      );
      if (mounted) {
        showAppToast(
          context,
          UiText.t(context, 'Tautan perjalanan siap dibagikan.'),
        );
      }
    } catch (_) {
      if (mounted) {
        showErrorSnack(
          context,
          UiText.t(context, 'Gagal membuat tautan perjalanan.'),
        );
      }
    }
  }

  Future<void> _chat() async {
    final order = _order;
    if (order == null) return;
    try {
      final auth = context.read<AuthStore>();
      final customer = order['customer'];
      final customerAccountId = customer is Map && customer['account_id'] is int
          ? customer['account_id'] as int
          : auth.personalAccountId;
      final body = _isCustomer
          ? {
              'type': 'direct',
              'account_id': (order['provider'] as Map)['account_id'],
              if (customerAccountId != null) 'my_account_id': customerAccountId,
            }
          : {
              'type': 'direct',
              'user_id': (order['customer'] as Map)['user_id'],
            };
      final providerId = (order['provider'] as Map)['account_id'];
      final data = await auth.api.post(
        'conversations',
        body,
        _isProvider && providerId is int ? '$providerId' : null,
      );
      final conversation = data['conversation'];
      if (!mounted || conversation is! Map) return;
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => ChatRoomScreen(
            conversation: Map<String, dynamic>.from(conversation),
          ),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _ensureDeliveryAddress() async {
    final delivery = _order?['delivery'];
    if (delivery is! Map) return;
    if ('${delivery['address'] ?? ''}'.trim().isNotEmpty) return;
    final lat = delivery['lat'];
    final lng = delivery['lng'];
    if (lat is! num || lng is! num) return;
    final key = '$lat,$lng';
    if (_reverseCoords == key || _reverseBusy) return;
    _reverseBusy = true;
    try {
      final data = await context.read<AuthStore>().api.get(
        'geocode/reverse',
        query: {'lat': '$lat', 'lng': '$lng'},
      );
      if (!mounted) return;
      final first = data is Map && data['data'] is Map
          ? Map<String, dynamic>.from(data['data'] as Map)
          : null;
      final address = '${first?['address'] ?? ''}'.trim();
      final street = '${first?['street'] ?? ''}'.trim();
      final name = '${first?['name'] ?? ''}'.trim();
      final label = address.isNotEmpty
          ? address
          : (street.isNotEmpty ? street : name);
      setState(() {
        _reverseCoords = key;
        if (label.isNotEmpty) _deliveryAddressLabel = label;
      });
    } catch (_) {
      // Coordinates remain the fallback when reverse geocoding fails.
    } finally {
      _reverseBusy = false;
    }
  }

  String _paymentStatusLabel(String status) {
    return switch (status) {
      'paid' => UiText.t(context, 'Lunas'),
      'unpaid' => UiText.t(context, 'Belum dibayar'),
      'failed' => UiText.t(context, 'Gagal'),
      'refunded' => UiText.t(context, 'Dikembalikan'),
      _ => status,
    };
  }

  bool _canMarkPaid() {
    final order = _order;
    if (order == null || !_isProvider) return false;
    if (_status == 'cancelled') return false;
    if ('${order['payment_status'] ?? 'unpaid'}' == 'paid') return false;
    if ('${order['payment_method'] ?? 'cash'}' != 'cash') return false;
    return [
      'accepted',
      'in_progress',
      'delivering',
      'completed',
    ].contains(_status);
  }

  bool get _transferUnpaid {
    final order = _order;
    if (order == null) return false;
    return '${order['payment_method'] ?? 'cash'}' == 'transfer' &&
        '${order['payment_status'] ?? 'unpaid'}' != 'paid';
  }

  Widget _paymentHint(BuildContext context) {
    String? message;
    if (_status == 'pending' && _transferUnpaid && _isCustomer) {
      message = UiText.t(
        context,
        'Menunggu konfirmasi penjual. Pembayaran tersedia setelah order diterima.',
      );
    } else if (_status == 'accepted' && _transferUnpaid) {
      if (_isCustomer) {
        message = UiText.t(
          context,
          'Selesaikan pembayaran agar pesanan diproses.',
        );
      } else if (_isProvider) {
        message = UiText.t(
          context,
          'Menunggu pemesan menyelesaikan pembayaran transfer.',
        );
      }
    }
    if (message == null) return const SizedBox.shrink();
    final scheme = _schemeOf(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(FluentIcons.info, size: 15, color: scheme.primary),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.25,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _primaryActions(BuildContext context) {
    final widgets = <Widget>[];
    final scheme = _schemeOf(context);
    if (_isCustomer) {
      if (_status == 'accepted' && _transferUnpaid) {
        widgets.add(
          FilledButton(
            onPressed: _busy ? null : _openMarketPayment,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(FluentIcons.payment_card, size: 18),
                const SizedBox(width: 6),
                Text(UiText.t(context, 'Bayar sekarang')),
              ],
            ),
          ),
        );
      } else if (_status == 'completed') {
        if (_order?['escrow_pending'] == true) {
          widgets.add(
            FilledButton(
              onPressed: _busy ? null : _confirmReceipt,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.verified_brand, size: 18),
                  const SizedBox(width: 6),
                  Text(UiText.t(context, 'Konfirmasi pesanan diterima')),
                ],
              ),
            ),
          );
        }
        if (_order?['is_pos'] != true && _order?['rating'] == null) {
          widgets.add(
            OutlinedButton(
              onPressed: _busy ? null : _rateOrder,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.favorite_star, size: 18),
                  const SizedBox(width: 6),
                  Text(UiText.t(context, 'Beri penilaian')),
                ],
              ),
            ),
          );
        }
      }
      return widgets;
    }
    if (!_isProvider) return widgets;
    if (_status == 'pending') {
      widgets.add(
        FilledButton(
          onPressed: _busy ? null : () => _action('accept'),
          child: Text(UiText.t(context, 'Terima order')),
        ),
      );
      widgets.add(
        OutlinedButton(
          style: ButtonStyle(
            foregroundColor: WidgetStatePropertyAll(scheme.error),
          ),
          onPressed: _busy ? null : _reject,
          child: Text(UiText.t(context, 'Tolak order')),
        ),
      );
    } else if (_status == 'accepted') {
      final waitingTransfer = _transferUnpaid;
      widgets.add(
        FilledButton(
          onPressed: _busy || waitingTransfer
              ? null
              : () => _action('progress'),
          child: Text(UiText.t(context, 'Mulai proses')),
        ),
      );
    } else if (_status == 'in_progress' && _order?['type'] == 'food') {
      final hasDelivery = _order?['delivery'] is Map;
      widgets.add(
        FilledButton(
          onPressed: _busy
              ? null
              : () => _action(hasDelivery ? 'deliver' : 'complete'),
          child: Text(
            UiText.t(context, hasDelivery ? 'Mulai antar' : 'Siap diambil'),
          ),
        ),
      );
    }
    return widgets;
  }

  List<Widget> _secondaryActions(BuildContext context) {
    final scheme = _schemeOf(context);
    final widgets = <Widget>[];
    if (_canMarkPaid() && _status != 'pending') {
      widgets.add(
        OutlinedButton(
          onPressed: _busy
              ? null
              : () => _action('payment', {'status': 'paid'}),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(FluentIcons.payment_card, size: 18),
              const SizedBox(width: 6),
              Text(UiText.t(context, 'Tandai sudah dibayar')),
            ],
          ),
        ),
      );
    }
    if (_isProvider) {
      final courier = _order?['courier'];
      if (_order?['delivery'] is Map &&
          '${_order?['delivery_mode'] ?? 'external'}' != 'internal' &&
          !_transferUnpaid &&
          ['accepted', 'in_progress'].contains(_status) &&
          (courier == null ||
              ['batal', 'selesai'].contains('${(courier as Map)['status']}'))) {
        widgets.add(
          OutlinedButton(
            onPressed: _busy ? null : _requestCourier,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(FluentIcons.megaphone, size: 18),
                const SizedBox(width: 6),
                Text(UiText.t(context, 'Cari kurir')),
              ],
            ),
          ),
        );
      }
      if (_canEditItems) {
        widgets.add(
          OutlinedButton(
            onPressed: _busy ? null : _editItems,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(FluentIcons.edit_note, size: 18),
                const SizedBox(width: 6),
                Text(UiText.t(context, 'Ubah item')),
              ],
            ),
          ),
        );
      }
      final pickupInProgress =
          _status == 'in_progress' &&
          _order?['type'] == 'food' &&
          _order?['delivery'] is! Map;
      if (['accepted', 'in_progress', 'delivering'].contains(_status) &&
          !pickupInProgress) {
        widgets.add(
          OutlinedButton(
            onPressed: _busy ? null : () => _action('complete'),
            child: Text(UiText.t(context, 'Selesaikan order')),
          ),
        );
      }
    }
    if (['pending', 'accepted'].contains(_status) &&
        (_isCustomer || _isProvider)) {
      widgets.add(
        Button(
          onPressed: _busy ? null : _cancel,
          child: Text(
            UiText.t(context, 'Batalkan order'),
            style: TextStyle(color: scheme.error),
          ),
        ),
      );
    }
    return widgets;
  }

  Widget _actionButtons(BuildContext context) {
    final primary = _primaryActions(context);
    if (primary.isEmpty) return const SizedBox.shrink();
    if (primary.length > 1) {
      return Row(
        children: [
          Expanded(child: primary[0]),
          const SizedBox(width: 8),
          Expanded(child: primary[1]),
        ],
      );
    }
    return SizedBox(width: double.infinity, height: 48, child: primary.first);
  }

  Widget _receiptDashed() {
    return const SizedBox(
      height: 1,
      width: double.infinity,
      child: CustomPaint(painter: _ReceiptDashedPainter()),
    );
  }

  Widget _receiptRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label.toUpperCase(),
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                letterSpacing: 0.2,
                color: _ReceiptColors.muted,
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: _ReceiptColors.ink,
            ),
          ),
        ],
      ),
    );
  }

  Widget _progressCard(BuildContext context, _LocalScheme scheme) {
    final order = _order;
    final isDelivery = order?['delivery'] is Map;
    final steps = <(String, String)>[
      ('pending', 'Menunggu'),
      ('accepted', 'Diterima'),
      ('in_progress', 'Diproses'),
      if (isDelivery) ('delivering', 'Diantar'),
      ('completed', 'Selesai'),
    ];
    final orderIndex = switch (_status) {
      'pending' => 0,
      'accepted' => 1,
      'in_progress' => 2,
      'delivering' => isDelivery ? 3 : 2,
      'completed' => steps.length - 1,
      _ => 0,
    };
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          children: [
            for (var i = 0; i < steps.length; i++) ...[
              if (i > 0)
                Expanded(
                  flex: 1,
                  child: Container(
                    height: 2,
                    color: i <= orderIndex
                        ? scheme.primary
                        : scheme.outlineVariant,
                  ),
                ),
              Expanded(
                flex: 3,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      i <= orderIndex
                          ? FluentIcons.completed_solid
                          : FluentIcons.radio_btn_off,
                      size: 18,
                      color: i <= orderIndex
                          ? scheme.primary
                          : scheme.outlineVariant,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      UiText.t(context, steps[i].$2),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        height: 1.15,
                        fontWeight: i == orderIndex
                            ? FontWeight.w800
                            : FontWeight.w500,
                        color: i <= orderIndex
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget? _orderInfoCard(
    BuildContext context,
    _LocalScheme scheme,
    Map<String, dynamic> order,
  ) {
    final delivery = order['delivery'] is Map
        ? Map<String, dynamic>.from(order['delivery'] as Map)
        : null;
    final dropoff = order['dropoff'] is Map
        ? Map<String, dynamic>.from(order['dropoff'] as Map)
        : null;
    final isInternal = '${order['delivery_mode'] ?? 'external'}' == 'internal';
    final deliveryAddress = '${delivery?['address'] ?? ''}'.trim();
    final lat = delivery?['lat'];
    final lng = delivery?['lng'];
    final coords = lat is num && lng is num
        ? '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}'
        : '';
    final addressText = deliveryAddress.isNotEmpty
        ? deliveryAddress
        : (_deliveryAddressLabel ?? coords);
    final notes = '${order['notes'] ?? ''}'.trim();
    final cancelCode = order['cancel_code'];
    if (delivery == null &&
        dropoff == null &&
        notes.isEmpty &&
        cancelCode == null) {
      return null;
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (delivery != null) ...[
              Row(
                children: [
                  Icon(
                    isInternal
                        ? FluentIcons.home
                        : FluentIcons.delivery_truck,
                    size: 18,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          UiText.t(context, 'Cara pengiriman'),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          isInternal
                              ? UiText.t(
                                  context,
                                  'Kirim internal · dikirim sendiri oleh usaha',
                                )
                              : UiText.t(
                                  context,
                                  'Diantar · penawaran kurir makanan',
                                ),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(FluentIcons.map_pin, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          UiText.t(context, 'Alamat pengantaran'),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          addressText.isNotEmpty
                              ? addressText
                              : UiText.t(context, 'Lokasi belum tersedia'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (deliveryAddress.isNotEmpty && coords.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              coords,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_isProvider && _customerPoint() != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: SizedBox(
                    height: 44,
                    child: Button(
                      onPressed: _busy ? null : _navigateToCustomer,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(FluentIcons.map_directions, size: 18),
                          const SizedBox(width: 6),
                          Text(UiText.t(context, 'Lihat rute')),
                        ],
                      ),
                    ),
                  ),
                ),
              if (order['courier'] is Map) ...[
                const SizedBox(height: 6),
                Builder(
                  builder: (context) {
                    final courier = Map<String, dynamic>.from(
                      order['courier'] as Map,
                    );
                    final courierStatus = '${courier['status'] ?? ''}';
                    final jobId = courier['job_id'];
                    final rating = courier['rating'] as int?;
                    final driverName = '${courier['driver_name'] ?? ''}'.trim();
                    final activeCourier = ![
                      'batal',
                      'selesai',
                      'kedaluwarsa',
                    ].contains(courierStatus);
                    final canTrack =
                        _isCustomer &&
                        activeCourier &&
                        courier['driver_account_id'] is int;
                    final canRateCourier =
                        _isCustomer &&
                        _status == 'completed' &&
                        jobId is int &&
                        rating == null;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              FluentIcons.delivery_truck,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _courierText(courier),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            if (rating != null) ...[
                              Icon(
                                FluentIcons.favorite_star_fill,
                                size: 14,
                                color: context.sekitar.warningBright,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                '$rating',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (canTrack)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: SizedBox(
                              height: 44,
                              child: Button(
                                onPressed: () => _trackCourier(courier),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(FluentIcons.location, size: 18),
                                    const SizedBox(width: 6),
                                    Text(UiText.t(context, 'Lacak kurir')),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        if (canRateCourier)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: SizedBox(
                              height: 44,
                              child: OutlinedButton(
                                onPressed: _busy
                                    ? null
                                    : () => _rateCourier(jobId, driverName),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(FluentIcons.favorite_star, size: 18),
                                    const SizedBox(width: 6),
                                    Text(UiText.t(context, 'Nilai kurir')),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ],
            if (dropoff != null) ...[
              if (delivery != null) const SizedBox(height: 20),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(FluentIcons.flag, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          UiText.t(context, 'Tujuan'),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          '${dropoff['address'] ?? '${dropoff['lat']}, ${dropoff['lng']}'}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
            if (notes.isNotEmpty) ...[
              if (delivery != null || dropoff != null)
                const SizedBox(height: 20),
              Text(
                UiText.t(context, 'Catatan: {0}', [notes]),
                style: const TextStyle(fontSize: 12.5),
              ),
            ],
            if (cancelCode != null) ...[
              if (delivery != null || dropoff != null || notes.isNotEmpty)
                const SizedBox(height: 20),
              Text(
                _cancelReason('$cancelCode'),
                style: TextStyle(
                  color: scheme.error,
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _receiptCard(
    BuildContext context,
    Map<String, dynamic> order,
    Map<String, dynamic> provider,
    List items,
  ) {
    final paymentStatus = '${order['payment_status'] ?? 'unpaid'}';
    final methodLabel = order['payment_method'] == 'cash'
        ? UiText.t(context, 'Tunai')
        : UiText.t(context, 'Transfer');
    final handle = '${provider['handle'] ?? ''}'.trim();
    final code = '${order['code'] ?? ''}';
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final storedSubtotal = (order['subtotal'] as num?) ?? 0;
    var originalSubtotal = 0.0;
    for (final item in items) {
      if (item is! Map) continue;
      final qty = (item['quantity'] as num?) ?? 0;
      final price = (item['price'] as num?) ?? 0;
      final original = (item['original_price'] as num?) ?? price;
      originalSubtotal += original * qty;
    }
    if (originalSubtotal < storedSubtotal)
      originalSubtotal = storedSubtotal.toDouble();
    final itemDiscount = originalSubtotal - storedSubtotal;
    final voucherDiscount = (order['discount_total'] as num?) ?? 0;
    return Container(
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: dark ? const Color(0x73000000) : const Color(0x29000000),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipPath(
        clipper: const _ReceiptClipper(),
        child: Container(
          color: _ReceiptColors.paper,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Column(
                  children: [
                    Text(
                      UiText.t(context, 'Struk pesanan').toUpperCase(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        letterSpacing: 2.2,
                        fontWeight: FontWeight.w700,
                        color: _ReceiptColors.muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${provider['display_name'] ?? ''}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _ReceiptColors.ink,
                      ),
                    ),
                    if (handle.isNotEmpty)
                      Text(
                        '@$handle',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          color: _ReceiptColors.muted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _receiptDashed(),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          UiText.t(context, 'Kode order').toUpperCase(),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10.5,
                            color: _ReceiptColors.muted,
                          ),
                        ),
                        Text(
                          code,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: _ReceiptColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: _ReceiptColors.ink, width: 1.2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      orderStatusLabel(_status).toUpperCase(),
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: _ReceiptColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    FluentIcons.clock,
                    size: 13,
                    color: _ReceiptColors.muted,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      UiText.t(context, 'Dibuat {0}', [
                        formatWhen(order['created_at']),
                      ]).toUpperCase(),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        color: _ReceiptColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _receiptDashed(),
              const SizedBox(height: 10),
              for (final item in items)
                if (item is Map)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 28,
                          child: Text(
                            '${item['quantity']}×',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _ReceiptColors.ink,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${item['name'] ?? ''}',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _ReceiptColors.ink,
                                ),
                              ),
                              if ('${item['options_text'] ?? ''}'.isNotEmpty)
                                Text(
                                  '${item['options_text']}',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11.5,
                                    color: _ReceiptColors.muted,
                                  ),
                                ),
                              if (_isCustomer &&
                                  _status == 'completed' &&
                                  item['service_id'] is int)
                                GestureDetector(
                                  onTap: () => _reviewService(
                                    Map<String, dynamic>.from(item),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          FluentIcons.favorite_star,
                                          size: 13,
                                          color: _ReceiptColors.muted,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          UiText.t(context, 'Nilai produk'),
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: _ReceiptColors.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Builder(
                          builder: (context) {
                            final qty = (item['quantity'] as num?) ?? 0;
                            final unitPrice = (item['price'] as num?) ?? 0;
                            final unitOriginal =
                                (item['original_price'] as num?) ?? unitPrice;
                            final lineTotal =
                                (item['subtotal'] as num?) ?? unitPrice * qty;
                            final lineOriginal = unitOriginal * qty;
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (lineOriginal > lineTotal + 0.005)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: Text(
                                      formatMoney(_currency, lineOriginal),
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 11,
                                        color: _ReceiptColors.muted,
                                        decoration: TextDecoration.lineThrough,
                                      ),
                                    ),
                                  ),
                                Text(
                                  formatMoney(_currency, lineTotal),
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: _ReceiptColors.ink,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
              _receiptDashed(),
              const SizedBox(height: 8),
              if (itemDiscount > 0.005 || voucherDiscount > 0.005) ...[
                _receiptRow(
                  context,
                  UiText.t(context, 'Subtotal'),
                  formatMoney(_currency, originalSubtotal),
                ),
                if (itemDiscount > 0.005)
                  _receiptRow(
                    context,
                    UiText.t(context, 'Diskon'),
                    '-${formatMoney(_currency, itemDiscount)}',
                  ),
                if (voucherDiscount > 0.005)
                  _receiptRow(
                    context,
                    UiText.t(context, 'Voucher'),
                    '-${formatMoney(_currency, voucherDiscount)}',
                  ),
              ] else
                _receiptRow(
                  context,
                  UiText.t(context, 'Subtotal'),
                  formatMoney(_currency, storedSubtotal),
                ),
              if (((order['delivery_fee'] as num?) ?? 0) > 0)
                _receiptRow(
                  context,
                  UiText.t(context, 'Ongkir'),
                  formatMoney(_currency, (order['delivery_fee'] as num?) ?? 0),
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      UiText.t(context, 'Total').toUpperCase(),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _ReceiptColors.ink,
                      ),
                    ),
                  ),
                  Text(
                    formatMoney(_currency, (order['total'] as num?) ?? 0),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _ReceiptColors.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _receiptDashed(),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      UiText.t(context, 'Pembayaran').toUpperCase(),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _ReceiptColors.ink,
                      ),
                    ),
                  ),
                  Text(
                    methodLabel.toUpperCase(),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: _ReceiptColors.muted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: _ReceiptColors.ink),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _paymentStatusLabel(paymentStatus).toUpperCase(),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _ReceiptColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _receiptDashed(),
              const SizedBox(height: 12),
              Center(
                child: Column(
                  children: [
                    ExcludeSemantics(
                      child: SizedBox(
                        width: 156,
                        height: 28,
                        child: CustomPaint(
                          painter: _ReceiptBarcodePainter(code),
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      code,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        letterSpacing: 1.2,
                        color: _ReceiptColors.muted,
                      ),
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

  Widget? _ratingCard(BuildContext context) {
    final order = _order;
    if (order == null) return null;
    final raw = order['rating'];
    if (raw is! num) return null;
    final stars = raw.toInt();
    final body = '${order['rating_body'] ?? ''}'.trim();
    final scheme = _schemeOf(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isProvider
                  ? UiText.t(context, 'Penilaian pembeli')
                  : UiText.t(context, 'Penilaian Anda'),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                for (var i = 1; i <= 5; i++)
                  Icon(
                    i <= stars ? FluentIcons.favorite_star_fill : FluentIcons.favorite_star,
                    size: 18,
                    color: context.sekitar.warningBright,
                  ),
              ],
            ),
            if (body.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(body, style: const TextStyle(fontSize: 12.5, height: 1.3)),
            ],
          ],
        ),
      ),
    );
  }

  Widget? _historySection(BuildContext context, List events) {
    final grouped = <Map<String, dynamic>>[];
    for (final event in events) {
      if (event is! Map) continue;
      final status = '${event['status'] ?? ''}';
      final line =
          '${event['note'] ?? ''} • ${formatWhen(event['created_at'])}';
      if (grouped.isNotEmpty && grouped.last['status'] == status) {
        (grouped.last['lines'] as List<String>).add(line);
      } else {
        grouped.add({
          'status': status,
          'lines': <String>[line],
        });
      }
    }
    if (grouped.isEmpty) return null;
    final scheme = _schemeOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          UiText.t(context, 'Riwayat status'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              for (final group in grouped)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 2,
                  ),
                  leading: Icon(
                    FluentIcons.circle_fill,
                    size: 10,
                    color: orderStatusColor(
                      context,
                      group['status'] as String?,
                    ),
                  ),
                  title: Text(orderStatusLabel(group['status'] as String?)),
                  subtitle: Text(
                    (group['lines'] as List<String>).join('\n'),
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _bottomActionBar(BuildContext context, _LocalScheme scheme) {
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [_paymentHint(context), _actionButtons(context)],
              ),
            ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    if (_loading && order == null) {
      return AppScaffold(
        appBar: AppBar(title: Text(UiText.t(context, 'Order'))),
        body: const Center(child: ProgressRing()),
      );
    }
    if (order == null) {
      return AppScaffold(
        appBar: AppBar(
          leading: IconButton(
            iconButtonMode: IconButtonMode.small,
            icon: const Icon(FluentIcons.back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),

          title: Text(UiText.t(context, 'Order')),
        ),
        body: Center(child: Text(UiText.t(context, 'Order tidak ditemukan'))),
      );
    }
    final scheme = _schemeOf(context);
    final provider = order['provider'] is Map
        ? Map<String, dynamic>.from(order['provider'] as Map)
        : <String, dynamic>{};
    final items = order['items'] is List ? order['items'] as List : const [];
    final events = order['events'] is List ? order['events'] as List : const [];
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final secondary = _secondaryActions(context);
    final history = _historySection(context, events);
    final receipt = _receiptCard(context, order, provider, items);
    final infoCard = _orderInfoCard(context, scheme, order);
    final ratingCard = _ratingCard(context);
    final progressCard = _status != 'cancelled'
        ? _progressCard(context, scheme)
        : null;
    final hasPrimary = _primaryActions(context).isNotEmpty;
    final hasSideActions = hasPrimary || secondary.isNotEmpty;
    final leftColumn = <Widget>[
      if (progressCard != null) ...[progressCard, const SizedBox(height: 12)],
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: receipt,
        ),
      ),
      if (infoCard != null) ...[const SizedBox(height: 14), infoCard],
      if (_disputeProofCards(context, scheme) != null) ...[
        const SizedBox(height: 14),
        _disputeProofCards(context, scheme)!,
      ],
      if (ratingCard != null) ...[const SizedBox(height: 14), ratingCard],
      if (history != null) ...[const SizedBox(height: 16), history],
    ];
    final secondaryList = <Widget>[
      for (var i = 0; i < secondary.length; i++) ...[
        if (i > 0) const SizedBox(height: 8),
        secondary[i],
      ],
    ];
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),

        title: Text(
          '${order['code'] ?? UiText.t(context, 'Order')}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_isProvider && _customerPoint() != null)
            Tooltip(
              message: UiText.t(context, 'Rute ke pemesan'),
              child: IconButton(
                iconButtonMode: IconButtonMode.small,
                onPressed: _navigateToCustomer,
                icon: const Icon(FluentIcons.map_directions),
              ),
            ),
          Tooltip(
            message: UiText.t(context, 'Bagikan perjalanan'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _shareTrip,
              icon: const Icon(FluentIcons.share),
            ),
          ),
          Tooltip(
            message: UiText.t(context, 'Faktur pajak'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: () {
                Navigator.of(context).push(
                  FluentPageRoute<void>(
                    builder: (_) => TaxInvoiceScreen(orderId: widget.orderId),
                  ),
                );
              },
              icon: const Icon(FluentIcons.bill),
            ),
          ),
          Tooltip(
            message: _canPrintReceipt
                ? UiText.t(context, 'Cetak struk')
                : UiText.t(
                    context,
                    'Cetak struk hanya tersedia setelah pembayaran transfer lunas atau untuk pembayaran tunai.',
                  ),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _busy || !_canPrintReceipt ? null : _printReceipt,
              icon: const Icon(FluentIcons.print),
            ),
          ),
          Tooltip(
            message: UiText.t(context, 'Chat'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              onPressed: _chat,
              icon: const Icon(FluentIcons.chat),
            ),
          ),
        ],
      ),
      body: wide && hasSideActions
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                        children: leftColumn,
                      ),
                    ),
                  ),
                ),
                Container(width: 1, color: scheme.outlineVariant),
                Container(
                  width: 360,
                  color: scheme.surfaceContainerLow,
                  child: SafeArea(
                    top: false,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                      children: [
                        _paymentHint(context),
                        if (hasPrimary) _actionButtons(context),
                        if (hasPrimary && secondary.isNotEmpty)
                          const SizedBox(height: 12),
                        ...secondaryList,
                      ],
                    ),
                  ),
                ),
              ],
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  children: [
                    ...leftColumn,
                    if (secondary.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      if (!hasPrimary) _paymentHint(context),
                      ...secondaryList,
                    ],
                  ],
                ),
              ),
            ),
      bottomNavigationBar: !wide && hasPrimary
          ? _bottomActionBar(context, scheme)
          : null,
    );
  }
}

class _ReceiptColors {
  static const paper = Color(0xFFFFFDF6);
  static const ink = Color(0xFF1F2937);
  static const muted = Color(0xFF6B7280);
  static const line = Color(0xFFB8B2A6);
}

class _ReceiptClipper extends CustomClipper<Path> {
  const _ReceiptClipper();

  @override
  Path getClip(Size size) {
    const toothWidth = 10.0;
    const depth = 4.5;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height - depth);
    final count = (size.width / toothWidth).ceil();
    final step = size.width / count;
    var x = size.width;
    while (x > 0) {
      path.lineTo(x - step / 2, size.height);
      path.lineTo(x - step, size.height - depth);
      x -= step;
    }
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant _ReceiptClipper oldClipper) => false;
}

class _ReceiptDashedPainter extends CustomPainter {
  const _ReceiptDashedPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _ReceiptColors.line
      ..strokeWidth = 1;
    const dash = 4.0;
    const gap = 3.0;
    var x = 0.0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 0.5), Offset(x + dash, 0.5), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _ReceiptDashedPainter oldDelegate) => false;
}

class _ReceiptBarcodePainter extends CustomPainter {
  const _ReceiptBarcodePainter(this.code);

  final String code;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = _ReceiptColors.ink;
    final seed = code.isEmpty
        ? 7
        : code.codeUnits.fold<int>(7, (a, b) => a + b);
    var x = 0.0;
    var i = 0;
    while (x < size.width - 1) {
      final widths = ((seed >> (i % 16)) & 3) + 1;
      final bar = (widths == 1 || widths == 3) ? 2.0 : 1.0;
      final gap = widths.isEven ? 2.0 : 3.0;
      canvas.drawRect(Rect.fromLTWH(x, 0, bar, size.height), paint);
      x += bar + gap;
      i++;
    }
  }

  @override
  bool shouldRepaint(covariant _ReceiptBarcodePainter oldDelegate) =>
      oldDelegate.code != code;
}

class _PrinterPickerSheet extends StatefulWidget {
  const _PrinterPickerSheet({required this.lastAddress, required this.onPrint});

  final String? lastAddress;
  final Future<void> Function(PrinterDevice device) onPrint;

  @override
  State<_PrinterPickerSheet> createState() => _PrinterPickerSheetState();
}

class _PrinterPickerSheetState extends State<_PrinterPickerSheet> {
  List<PrinterDevice> _devices = [];
  bool _loading = true;
  String? _error;
  String? _printing;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _errorMessage(Object error) {
    final code = error is ThermalPrinterException ? error.code : '';
    return switch (code) {
      'bluetooth_off' => UiText.t(
        context,
        'Bluetooth mati. Aktifkan Bluetooth lalu coba lagi.',
      ),
      'permission' => UiText.t(
        context,
        'Izin Bluetooth diperlukan untuk mencetak.',
      ),
      'unsupported' => UiText.t(context, 'Gagal mencetak struk.'),
      _ => UiText.t(context, 'Gagal mencetak struk.'),
    };
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await ThermalPrinterService.listPrinters();
      if (!mounted) return;
      setState(() {
        _devices = rows;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _errorMessage(error);
      });
    }
  }

  Future<void> _print(PrinterDevice device) async {
    if (_printing != null) return;
    setState(() {
      _printing = device.address;
      _error = null;
    });
    try {
      await widget.onPrint(device);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _printing = null;
        _error = _errorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final ordered = List<PrinterDevice>.from(_devices)
      ..sort((a, b) {
        if (a.address == widget.lastAddress) return -1;
        if (b.address == widget.lastAddress) return 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    UiText.t(context, 'Pilih printer Bluetooth'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Tooltip(
                  message: UiText.t(context, 'Tutup'),
                  child: IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(FluentIcons.cancel),
                  ),
                ),
              ],
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: ProgressRing()),
              )
            else if (_error != null || ordered.isEmpty) ...[
              const SizedBox(height: 8),
              Icon(
                _error != null
                    ? FluentIcons.print
                    : FluentIcons.bluetooth,
                size: 36,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(height: 10),
              Text(
                _error ??
                    UiText.t(
                      context,
                      'Tidak ada printer Bluetooth yang dipasangkan. Pasangkan printer dari Setelan Bluetooth terlebih dahulu.',
                    ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Button(
                    onPressed: _load,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.refresh, size: 18),
                        const SizedBox(width: 6),
                        Text(UiText.t(context, 'Coba lagi')),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: ThermalPrinterService.openBluetoothSettings,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.bluetooth, size: 18),
                        const SizedBox(width: 6),
                        Text(UiText.t(context, 'Buka setelan Bluetooth')),
                      ],
                    ),
                  ),
                ],
              ),
            ] else ...[
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: ordered.length,
                  separatorBuilder: (_, __) => const Divider(),
                  itemBuilder: (_, index) {
                    final device = ordered[index];
                    final busy = _printing == device.address;
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: const Icon(FluentIcons.print),
                      title: Text(
                        device.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        device.address,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                        ),
                      ),
                      trailing: busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: ProgressRing(strokeWidth: 2),
                            )
                          : Icon(
                              device.address == widget.lastAddress
                                  ? FluentIcons.completed_solid
                                  : FluentIcons.chevron_right,
                              color: device.address == widget.lastAddress
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                      onPressed: () => _print(device),
                    );
                  },
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: scheme.error),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _EditItemsSheet extends StatefulWidget {
  const _EditItemsSheet({
    required this.services,
    required this.initial,
    required this.currency,
  });

  final List<Map<String, dynamic>> services;
  final Map<int, int> initial;
  final String currency;

  @override
  State<_EditItemsSheet> createState() => _EditItemsSheetState();
}

class _EditItemsSheetState extends State<_EditItemsSheet> {
  late final Map<int, int> _qty = Map<int, int>.from(widget.initial);

  num _unitPrice(Map<String, dynamic> service) {
    final price = (service['price'] as num?)?.toDouble() ?? 0;
    final discount = (service['discount_price'] as num?)?.toDouble();
    if (discount != null && discount > 0 && discount < price) return discount;
    return price;
  }

  num get _total {
    var total = 0.0;
    for (final service in widget.services) {
      final id = service['service_id'] as int;
      total += _unitPrice(service) * (_qty[id] ?? 0);
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      UiText.t(context, 'Ubah item'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    formatMoney(widget.currency, _total),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final service in widget.services) _row(service, scheme),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(UiText.t(context, 'Batal')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        final items = <Map<String, dynamic>>[
                          for (final service in widget.services)
                            if ((_qty[service['service_id'] as int] ?? 0) > 0)
                              {
                                'service_id': service['service_id'],
                                'quantity': _qty[service['service_id'] as int],
                              },
                        ];
                        if (items.isEmpty) return;
                        Navigator.of(context).pop(items);
                      },
                      child: Text(UiText.t(context, 'Simpan perubahan')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(Map<String, dynamic> service, _LocalScheme scheme) {
    final id = service['service_id'] as int;
    final qty = _qty[id] ?? 0;
    final stock = (service['stock_quantity'] as num?)?.toInt();
    final max = service['track_stock'] == true && stock != null
        ? stock + (widget.initial[id] ?? 0)
        : null;
    final canAdd = max == null || qty < max;
    final price = _unitPrice(service);
    final original = (service['price'] as num?) ?? 0;
    return ListTile(
      contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 8),
      title: Text('${service['name'] ?? ''}'),
      subtitle: Row(
        children: [
          if (price < original) ...[
            Text(
              formatMoney(widget.currency, original),
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant,
                decoration: TextDecoration.lineThrough,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            formatMoney(widget.currency, price),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: price < original ? scheme.primary : null,
            ),
          ),
          if (max != null) ...[
            const SizedBox(width: 8),
            Text('· ${UiText.t(context, 'stok')} $stock'),
          ],
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: qty <= 0
                ? null
                : () => setState(() => _qty[id] = qty - 1),
            icon: const Icon(FluentIcons.remove),
          ),
          Text('$qty'),
          IconButton(
            onPressed: canAdd ? () => setState(() => _qty[id] = qty + 1) : null,
            icon: const Icon(FluentIcons.circle_addition),
          ),
        ],
      ),
    );
  }
}

class _LocalScheme {
  _LocalScheme(this.context);
  final BuildContext context;
  FluentThemeData get _t => FluentTheme.of(context);

  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.10);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => context.sekitar.accent;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surface => _t.micaBackgroundColor;
  Color get surfaceContainer => _t.cardColor;
  Color get surfaceContainerLow =>
      _t.resources.cardBackgroundFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => _t.resources.controlFillColorSecondary;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => context.sekitar.danger;
  Color get errorContainer => context.sekitar.dangerContainer;
  Color get onErrorContainer => context.sekitar.onDangerContainer;
  Color get shadow => _t.shadowColor;
}

_LocalScheme _schemeOf(BuildContext context) => _LocalScheme(context);

class _TField extends StatelessWidget {
  const _TField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.placeholder,
    this.prefixText,
    this.prefixIcon,
    this.suffixIcon,
    this.helperText,
    this.errorText,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.obscureText = false,
    this.readOnly = false,
    this.autofocus = false,
    this.enabled = true,
    this.autocorrect = true,
    this.style,
    this.textAlign = TextAlign.start,
    this.scrollPadding,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? label;
  final String? placeholder;
  final String? prefixText;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final String? helperText;
  final String? errorText;
  final int maxLines;
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final bool obscureText;
  final bool readOnly;
  final bool autofocus;
  final bool enabled;
  final bool autocorrect;
  final TextStyle? style;
  final TextAlign textAlign;
  final EdgeInsetsGeometry? scrollPadding;

  @override
  Widget build(BuildContext context) {
    final resources = FluentTheme.of(context).resources;
    final field = TextBox(
      controller: controller,
      focusNode: focusNode,
      placeholder: placeholder,
      prefix: prefixText == null && prefixIcon == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (prefixIcon != null) prefixIcon!,
                if (prefixText != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(prefixText!),
                  ),
              ],
            ),
      suffix: suffixIcon,
      maxLines: maxLines,
      minLines: minLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      onTap: onTap,
      obscureText: obscureText,
      readOnly: readOnly,
      autofocus: autofocus,
      enabled: enabled,
      autocorrect: autocorrect,
      style: style,
      textAlign: textAlign,
      scrollPadding: scrollPadding ?? const EdgeInsetsDirectional.all(20),
    );
    if (label == null && helperText == null && errorText == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(label!, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 4),
        ],
        field,
        if (helperText != null) ...[
          const SizedBox(height: 4),
          Text(
            helperText!,
            style: TextStyle(
              fontSize: 11,
              color: resources.textFillColorSecondary,
            ),
          ),
        ],
        if (errorText != null) ...[
          const SizedBox(height: 4),
          Text(
            errorText!,
            style: TextStyle(
              fontSize: 11,
              color: FluentTheme.of(context).resources.systemFillColorCritical,
            ),
          ),
        ],
      ],
    );
  }
}
