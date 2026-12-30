import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_dialog.dart';
import 'order_payment_screen.dart';
import '../theme.dart';

/// Driver/courier earnings and payout requests.
class DriverEarningsScreen extends StatefulWidget {
  const DriverEarningsScreen({super.key});

  @override
  State<DriverEarningsScreen> createState() => _DriverEarningsScreenState();
}

class _DriverEarningsScreenState extends State<DriverEarningsScreen> {
  final _accountNumber = TextEditingController();
  final _accountName = TextEditingController();

  bool _loading = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _payouts = [];
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _accounts = [];
  List<Map<String, String>> _banks = [];
  String? _bankCode;
  bool _hideAccount = true;
  String? _coolingUntil;
  String _payoutFilter = 'all';

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _accountNumber.dispose();
    _accountName.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<AuthStore>().api;
      final data = await api.get('me/earnings');
      List<Map<String, String>> banks = [];
      try {
        final bankData = await api.get('payout-banks');
        banks = (bankData['data'] as List? ?? [])
            .whereType<Map>()
            .map((row) => {
                  'code': '${row['code'] ?? ''}',
                  'name': '${row['name'] ?? row['code'] ?? ''}',
                })
            .where((row) => row['code']!.isNotEmpty)
            .toList();
      } catch (_) {
        banks = const [
          {'code': 'BCA', 'name': 'Bank Central Asia (BCA)'},
          {'code': 'BNI', 'name': 'Bank Negara Indonesia (BNI)'},
          {'code': 'BRI', 'name': 'Bank Rakyat Indonesia (BRI)'},
          {'code': 'MANDIRI', 'name': 'Bank Mandiri'},
        ];
      }
      if (!mounted) return;
      final bank = data['bank'];
      setState(() {
        _summary = data['summary'] is Map
            ? Map<String, dynamic>.from(data['summary'] as Map)
            : {};
        _payouts = (data['payouts'] as List? ?? [])
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _orders = (data['orders'] as List? ?? [])
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _accounts = (data['accounts'] as List? ?? [])
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _banks = banks;
        _coolingUntil = data['cooling_until'] is String && '${data['cooling_until']}'.isNotEmpty ? '${data['cooling_until']}' : null;
        if (bank is Map) {
          final code = '${bank['bank_code'] ?? ''}';
          _bankCode = banks.any((row) => row['code'] == code) ? code : null;
          _accountNumber.text = '${bank['account_number'] ?? ''}';
          _accountName.text = '${bank['account_name'] ?? ''}';
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = _t('Gagal memuat pendapatan.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  num get _available => (_summary['available'] as num?) ?? 0;
  String get _currency => '${_summary['currency'] ?? 'IDR'}';
  num get _debt => (_summary['debt'] as num?) ?? 0;
  num get _debtLimit => (_summary['debt_limit'] as num?) ?? 0;

  Future<void> _payDebt() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => OrderPaymentScreen(
            order: {
              'order_id': 0,
              'currency': _currency,
              'total': _debt,
              'end': {'label': _t('Hutang')},
            },
            kind: 'debt',
          ),
        ),
      );
      if (mounted) await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _securityOtp(String purpose, String title) async {
    try {
      final sent = await context.read<AuthStore>().api.post('me/security/otp', {
        'purpose': purpose,
      });
      final masked = '${sent['masked_email'] ?? ''}';
      if (!mounted) return null;
      final controller = TextEditingController();
      final code = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                masked.isEmpty
                    ? _t('Kode 6 digit dikirim ke email Anda.')
                    : UiText.t(dialogContext, 'Kode 6 digit dikirim ke email Anda.', [masked]).replaceAll('{0}', masked),
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(labelText: 'OTP', counterText: ''),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
              child: Text(UiText.t(dialogContext, 'Ya')),
            ),
          ],
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      controller.dispose();
      if (code == null || code.trim().length != 6) return null;
      return code.trim();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
      return null;
    }
  }

  Future<void> _requestPayout() async {
    if (_debt > 0) {
      showErrorSnack(
          context, _t('Lunasi hutang terlebih dahulu sebelum mencairkan saldo.'));
      return;
    }
    if (_available < 10000) {
      showErrorSnack(context, _t('Minimal pencairan Rp10.000.'));
      return;
    }
    if (_bankCode == null ||
        _bankCode!.isEmpty ||
        _accountNumber.text.trim().length < 6 ||
        _accountName.text.trim().length < 2) {
      showErrorSnack(context, _t('Lengkapi data rekening terlebih dahulu.'));
      return;
    }
    String money(num value) => formatMoney(_currency, value);
    final scheme = Theme.of(context).colorScheme;
    Widget row(String label, String value, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 12, color: scheme.onSurfaceVariant)),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: bold ? 14 : 12,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        );
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Tarik saldo')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            row(_t('Jumlah'), money(_available)),
            row(_t('Biaya admin'), money(0)),
            const Divider(height: 12),
            row(_t('Diterima'), money(_available), bold: true),
            const SizedBox(height: 6),
            Text(
              '${_t('Estimasi')}: ${_t('1–3 hari kerja')}',
              style: TextStyle(
                  fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          TextButton(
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
    if (ok != true) return;
    if (!await _confirmPin()) return;
    final otp = await _securityOtp('payout', _t('Verifikasi pencairan'));
    if (otp == null) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post('me/payouts', {
        'bank_code': _bankCode,
        'account_number': _accountNumber.text.trim(),
        'account_name': _accountName.text.trim(),
        'otp': otp,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('Permintaan pencairan dikirim.'))),
      );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirmPin() async {
    final auth = context.read<AuthStore>();
    final rawId = auth.user?['user_id'] ?? auth.user?['id'];
    final userId = rawId is int ? rawId : int.tryParse('$rawId');
    if (userId == null || !await auth.hasPinFor(userId)) return true;
    if (!mounted) return false;
    final controller = TextEditingController();
    final pin = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Konfirmasi PIN')),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          maxLength: 6,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'PIN'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: Text(UiText.t(dialogContext, 'Ya')),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 350));
    controller.dispose();
    if (pin == null) return false;
    final valid = await auth.verifyPinFor(userId, pin.trim());
    if (!valid && mounted) {
      showErrorSnack(context, _t('PIN salah'));
    }
    return valid;
  }

  Future<void> _saveBank() async {
    if (_bankCode == null ||
        _accountNumber.text.trim().length < 6 ||
        _accountName.text.trim().length < 2) {
      showErrorSnack(context, _t('Lengkapi data rekening terlebih dahulu.'));
      return;
    }
    final otp = await _securityOtp('payout_account', _t('Verifikasi perubahan rekening'));
    if (otp == null) return;
    setState(() => _busy = true);
    try {
      final saved = await context.read<AuthStore>().api.post('me/payout-account', {
        'bank_code': _bankCode,
        'account_number': _accountNumber.text.trim(),
        'account_name': _accountName.text.trim(),
        'otp': otp,
      });
      if (!mounted) return;
      if (saved['cooling_until'] is String) {
        setState(() => _coolingUntil = '${saved['cooling_until']}');
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('Rekening tersimpan.'))),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelPayout(Map<String, dynamic> payout) async {
    final id = payout['payout_id'];
    if (id is! int) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Batalkan pencairan?')),
        content: Text(
          formatMoney('IDR', (payout['amount'] as num?) ?? 0),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Ya')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post('me/payouts/$id/cancel', {});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('Pencairan dibatalkan.'))),
      );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportStatement() async {
    String esc(String value) => '"${value.replaceAll('"', '""')}"';
    final buffer = StringBuffer();
    buffer.writeln(['Tipe', 'Tanggal', 'Keterangan', 'Akun', 'Kotor', 'Komisi', 'Net', 'Status']
        .map(esc)
        .join(','));
    for (final order in _orders) {
      buffer.writeln([
        'Order',
        '${chatDateLabel(order['finished_at'])} ${chatMessageTime(order['finished_at'])}',
        '${order['label'] ?? ''}',
        '${order['account_name'] ?? ''}',
        '${order['amount'] ?? 0}',
        '${order['platform_fee'] ?? 0}',
        '${order['net'] ?? 0}',
        '${order['payout_status'] ?? ''}',
      ].map(esc).join(','));
    }
    for (final payout in _payouts) {
      buffer.writeln([
        'Payout',
        '${chatDateLabel(payout['requested_at'])} ${chatMessageTime(payout['requested_at'])}',
        '${payout['bank_name'] ?? ''} ${payout['account_number'] ?? ''}',
        '${payout['account_name'] ?? ''}',
        '${payout['amount'] ?? 0}',
        '${payout['fee'] ?? 0}',
        '${(payout['amount'] as num? ?? 0) - (payout['fee'] as num? ?? 0)}',
        '${payout['status'] ?? ''}',
      ].map(esc).join(','));
    }
    try {
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/pendapatan-${DateTime.now().millisecondsSinceEpoch}.csv',
      );
      await file.writeAsString(buffer.toString(), flush: true);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'text/csv')],
        subject: _t('Saldo & pencairan'),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  void _showOrderDetail(Map<String, dynamic> order) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        String row(String label, String value) => '$label: $value';
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _t('Detail pendapatan'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                Text(row(_t('Tanggal'),
                    formatWhen(order['finished_at']))),
                Text(row(_t('Akun'), '${order['account_name'] ?? ''}')),
                Text(row(_t('Jarak'),
                    '${((order['distance_m'] as num? ?? 0) / 1000).toStringAsFixed(1)} km')),
                Text(row(_t('Kotor'),
                    formatMoney('IDR', (order['amount'] as num?) ?? 0))),
                Text(row(_t('Komisi'),
                    formatMoney('IDR', (order['platform_fee'] as num?) ?? 0))),
                Text(row(_t('Bersih'),
                    formatMoney('IDR', (order['net'] as num?) ?? 0))),
                Text(row(_t('Status'),
                    _orderPayoutLabel('${order['payout_status'] ?? ''}'))),
              ],
            ),
          ),
        );
      },
    );
  }

  String _orderPayoutLabel(String status) {
    switch (status) {
      case 'pending':
        return _t('Tersedia');
      case 'requested':
        return _t('Diproses');
      case 'paid':
        return _t('Dibayar');
      default:
        return status;
    }
  }

  String _dateText(dynamic iso) {
    if ('${iso ?? ''}'.isEmpty) return '';
    return '${chatDateLabel(iso)} ${chatMessageTime(iso)}';
  }

  String _maskedAccount(String number) {
    if (!_hideAccount || number.length < 5) return number;
    return '•••• ${number.substring(number.length - 4)}';
  }

  Widget _balanceCard(ColorScheme scheme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_t('Gabungan semua akun bisnis'),
                style: TextStyle(
                    fontSize: 12, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 4),
            Text(_t('Saldo siap cair'),
                style: const TextStyle(fontSize: 12)),
            Text(
              formatMoney(_currency, _available),
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: _available < 0
                      ? (Theme.of(context).brightness == Brightness.dark
                          ? context.sekitar.danger
                          : context.sekitar.danger)
                      : null),
            ),
            if (_debt > 0) ...[
              const SizedBox(height: 6),
              Text(
                '${_t('Hutang')}: ${formatMoney(_currency, _debt)}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? context.sekitar.danger
                      : context.sekitar.danger,
                ),
              ),
              Text(
                _t('Batas hutang: {0}')
                    .replaceAll('{0}', formatMoney(_currency, _debtLimit)),
                style: TextStyle(
                    fontSize: 11, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  shape: const StadiumBorder(),
                ),
                onPressed: _busy ? null : _payDebt,
                icon: const Icon(Icons.payments_outlined, size: 18),
                label: Text(_t('Bayar hutang')),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${_t('Sedang diproses')}: '
                    '${formatMoney(_currency, (_summary['processing'] as num?) ?? 0)}',
                    style: TextStyle(
                        fontSize: 11, color: scheme.onSurfaceVariant),
                  ),
                ),
                Text(
                  '${_t('Sudah dicairkan')}: '
                  '${formatMoney(_currency, (_summary['paid'] as num?) ?? 0)}',
                  style: TextStyle(
                      fontSize: 11, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            if (_accounts.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final account in _accounts)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('${account['display_name'] ?? ''}',
                            style: const TextStyle(fontSize: 12)),
                      ),
                      Text(
                        formatMoney(
                            '${account['currency_code'] ?? _currency}',
                            (account['available'] as num?) ?? 0),
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: ((account['available'] as num?) ?? 0) < 0
                                ? scheme.error
                                : null),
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

  Widget _bankCard(ColorScheme scheme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_t('Rekening bank'),
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _bankCode,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: _t('Bank / e-wallet'),
                isDense: true,
              ),
              items: _banks
                  .map((bank) => DropdownMenuItem<String>(
                        value: bank['code'],
                        child: Text(bank['name'] ?? '',
                            overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged:
                  _busy ? null : (value) => setState(() => _bankCode = value),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _accountNumber,
              keyboardType: TextInputType.number,
              obscureText: _hideAccount,
              decoration: InputDecoration(
                labelText: _t('Nomor rekening / e-wallet'),
                isDense: true,
                suffixIcon: IconButton(
                  tooltip: _t('Tampilkan'),
                  icon: Icon(
                      _hideAccount ? Icons.visibility : Icons.visibility_off,
                      size: 18),
                  onPressed: () =>
                      setState(() => _hideAccount = !_hideAccount),
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _accountName,
              decoration: InputDecoration(
                labelText: _t('Nama pemilik rekening'),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : _saveBank,
                    child: Text(_t('Simpan rekening'),
                        style: const TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy || _available < 10000
                        ? null
                        : _requestPayout,
                    child: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(_t('Tarik saldo'),
                            style: const TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _t('Minimal pencairan Rp10.000.'),
              style:
                  TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
            if (_coolingUntil != null) ...[
              const SizedBox(height: 4),
              Text(
                _t('Rekening baru diubah. Pencairan dapat dilakukan 24 jam setelah perubahan terakhir.'),
                style: TextStyle(fontSize: 11, color: scheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _payoutCard(Map<String, dynamic> payout, ColorScheme scheme) {
    final status = '${payout['status'] ?? ''}';
    final amount = (payout['amount'] as num?) ?? 0;
    final fee = (payout['fee'] as num?) ?? 0;
    final number = '${payout['account_number'] ?? ''}';
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        formatMoney('IDR', amount),
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                      if (fee > 0) ...[
                        const SizedBox(width: 6),
                        Text(
                          '· ${_t('Biaya admin')} ${formatMoney('IDR', fee)}',
                          style: TextStyle(
                              fontSize: 9.5,
                              color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_dateText(payout['requested_at'])} · '
                    '${payout['bank_name'] ?? ''} ${_maskedAccount(number)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 10.5, color: scheme.onSurfaceVariant),
                  ),
                  if (status == 'pending')
                    Text(
                      '${_t('Estimasi')}: ${_t('1–3 hari kerja')}',
                      style: TextStyle(
                          fontSize: 9.5, color: scheme.onSurfaceVariant),
                    ),
                  if ('${payout['processed_at'] ?? ''}'.isNotEmpty &&
                      status != 'pending')
                    Text(
                      _dateText(payout['processed_at']),
                      style: TextStyle(
                          fontSize: 9.5, color: scheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _statusChip(status),
                if (status == 'pending')
                  TextButton(
                    onPressed: _busy ? null : () => _cancelPayout(payout),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(64, 44),
                      tapTargetSize: MaterialTapTargetSize.padded,
                    ),
                    child: Text(
                      UiText.t(context, 'Batal'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: scheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _orderCard(Map<String, dynamic> order, ColorScheme scheme) {
    final net = (order['net'] as num?) ?? 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        onTap: () => _showOrderDetail(order),
        title: Text(
          '${order['label'] ?? ''}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12.5),
        ),
        subtitle: Text(
          '${_dateText(order['finished_at'])} · '
          '${order['account_name'] ?? ''}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              formatMoney('IDR', net),
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
            Text(
              _orderPayoutLabel('${order['payout_status'] ?? ''}'),
              style: TextStyle(
                  fontSize: 9, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final payouts = _payouts.where((payout) {
      if (_payoutFilter == 'all') return true;
      return '${payout['status']}' == _payoutFilter;
    }).toList();
    final left = <Widget>[
      if (_error != null)
        Card(
          color: scheme.errorContainer,
          child: ListTile(
            leading:
                Icon(Icons.error_outline, color: scheme.onErrorContainer),
            title: Text(_error!),
            trailing: TextButton(
                onPressed: _load, child: Text(_t('Coba lagi'))),
          ),
        ),
      if (_error != null) const SizedBox(height: 10),
      _balanceCard(scheme),
      const SizedBox(height: 10),
      _bankCard(scheme),
    ];
    final right = <Widget>[
      Row(
        children: [
          Expanded(
            child: Text(_t('Riwayat pencairan'),
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700)),
          ),
          IconButton(
            tooltip: _t('Segarkan'),
            visualDensity: VisualDensity.compact,
            onPressed: _load,
            icon: const Icon(Icons.refresh, size: 18),
          ),
        ],
      ),
      Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final entry in [
            ('all', UiText.t(context, 'Semua')),
            ('pending', _t('Menunggu')),
            ('paid', _t('Dibayar')),
            ('cancelled', _t('Dibatalkan')),
          ])
            ChoiceChip(
              label: Text(entry.$2, style: const TextStyle(fontSize: 12)),
              selected: _payoutFilter == entry.$1,
              showCheckmark: false,
              materialTapTargetSize: MaterialTapTargetSize.padded,
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              onSelected: (_) =>
                  setState(() => _payoutFilter = entry.$1),
            ),
        ],
      ),
      const SizedBox(height: 6),
      if (payouts.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            _t('Belum ada pencairan.'),
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        )
      else
        for (final payout in payouts) _payoutCard(payout, scheme),
      const SizedBox(height: 14),
      Text(_t('Pendapatan order'),
          style: const TextStyle(
              fontSize: 13, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      if (_orders.isEmpty)
        Text(_t('Belum ada pendapatan.'),
            style: TextStyle(color: scheme.onSurfaceVariant))
      else
        for (final order in _orders) _orderCard(order, scheme),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(_t('Saldo & pencairan')),
        actions: [
          IconButton(
            tooltip: _t('Ekspor'),
            onPressed: _loading ? null : _exportStatement,
            icon: const Icon(Icons.ios_share),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= 900) {
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints:
                              const BoxConstraints(maxWidth: 1100),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 420,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: left,
                                ),
                              ),
                              const SizedBox(width: 20),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: right,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    ...left,
                    const SizedBox(height: 14),
                    ...right,
                  ],
                );
              },
            ),
    );
  }

  Widget _statusChip(String status) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (label, color) = switch (status) {
      'paid' => (
          _t('Dibayar'),
          dark ? context.sekitar.success : context.sekitar.success
        ),
      'failed' => (
          _t('Gagal'),
          dark ? context.sekitar.danger : context.sekitar.danger
        ),
      'cancelled' => (
          _t('Dibatalkan'),
          dark ? context.sekitar.muted : context.sekitar.muted
        ),
      _ => (
          _t('Menunggu'),
          dark ? context.sekitar.warningBright : context.sekitar.warning
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
