import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';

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

  int get _available => (_summary['available'] as num?)?.toInt() ?? 0;

  Future<void> _requestPayout() async {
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_t('Tarik saldo')),
        content: Text(_t(
            'Permintaan pencairan akan dikirim ke admin untuk diproses. Lanjutkan?')),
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
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post('me/payouts', {
        'bank_code': _bankCode,
        'account_number': _accountNumber.text.trim(),
        'account_name': _accountName.text.trim(),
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(_t('Saldo & pencairan'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                if (_error != null)
                  Card(
                    color: scheme.errorContainer,
                    child: ListTile(
                      leading: Icon(Icons.error_outline,
                          color: scheme.onErrorContainer),
                      title: Text(_error!),
                      trailing: TextButton(
                          onPressed: _load, child: Text(_t('Coba lagi'))),
                    ),
                  ),
                if (_error != null) const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_t('Gabungan semua akun driver/kurir'),
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFF6B7280))),
                        const SizedBox(height: 4),
                        Text(_t('Saldo siap cair'),
                            style: const TextStyle(fontSize: 12)),
                        Text(
                          'IDR ${_groupDigits(_available)}',
                          style: const TextStyle(
                              fontSize: 24, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${_t('Sedang diproses')}: IDR ${_groupDigits((_summary['processing'] as num?)?.toInt() ?? 0)}',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: scheme.onSurfaceVariant),
                              ),
                            ),
                            Text(
                              '${_t('Sudah dicairkan')}: IDR ${_groupDigits((_summary['paid'] as num?)?.toInt() ?? 0)}',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (_accounts.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ..._accounts.map((account) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text('${account['display_name'] ?? ''}',
                                  style: const TextStyle(fontSize: 12)),
                            ),
                            Text(
                              'IDR ${_groupDigits((account['available'] as num?)?.toInt() ?? 0)}',
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      )),
                ],
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_t('Rekening bank'),
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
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
                          onChanged: _busy
                              ? null
                              : (value) => setState(() => _bankCode = value),
                        ),
                        const SizedBox(height: 8),
                        _field(_accountNumber, 'Nomor rekening / e-wallet',
                            keyboard: TextInputType.number),
                        const SizedBox(height: 8),
                        _field(_accountName, 'Nama pemilik rekening'),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _busy ? null : _requestPayout,
                          child: _busy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(_t('Tarik saldo')),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _t('Minimal pencairan Rp10.000.'),
                          style: TextStyle(
                              fontSize: 11, color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(_t('Riwayat pencairan'),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                if (_payouts.isEmpty)
                  Text(_t('Belum ada pendapatan.'),
                      style: TextStyle(color: scheme.onSurfaceVariant))
                else
                  ..._payouts.map((payout) => Card(
                        child: ListTile(
                          dense: true,
                          title: Text(
                              'IDR ${_groupDigits((payout['amount'] as num?)?.toInt() ?? 0)}'),
                          subtitle: Text(
                              '${payout['bank_name'] ?? ''} · ${payout['account_number'] ?? ''}'),
                          trailing: _statusChip('${payout['status'] ?? ''}'),
                        ),
                      )),
                const SizedBox(height: 14),
                Text(_t('Pendapatan order'),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                if (_orders.isEmpty)
                  Text(_t('Belum ada pendapatan.'),
                      style: TextStyle(color: scheme.onSurfaceVariant))
                else
                  ..._orders.map((order) => Card(
                        child: ListTile(
                          dense: true,
                          title: Text('${order['label'] ?? ''}'),
                          subtitle: Text(
                              '${_t('Komisi platform')}: IDR ${_groupDigits((order['platform_fee'] as num?)?.toInt() ?? 0)}'),
                          trailing: Text(
                            'IDR ${_groupDigits((order['net'] as num?)?.toInt() ?? 0)}',
                            style:
                                const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      )),
              ],
            ),
    );
  }

  Widget _field(TextEditingController controller, String label,
      {TextInputType? keyboard}) {
    return TextField(
      controller: controller,
      keyboardType: keyboard,
      decoration: InputDecoration(
        labelText: _t(label),
        isDense: true,
      ),
    );
  }

  Widget _statusChip(String status) {
    final (label, color) = switch (status) {
      'paid' => (_t('Dibayar'), const Color(0xFF16A34A)),
      'failed' => (_t('Gagal'), const Color(0xFFDC2626)),
      _ => (_t('Menunggu'), const Color(0xFFB45309)),
    };
    return Text(label, style: TextStyle(fontSize: 12, color: color));
  }
}

String _groupDigits(int value) {
  final text = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    if (i > 0 && (text.length - i) % 3 == 0) buffer.write('.');
    buffer.write(text[i]);
  }
  return '${value < 0 ? '-' : ''}$buffer';
}
