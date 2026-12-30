import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_dialog.dart';

/// Affiliate program: own code, share link, apply code, and commission stats.
class AffiliateScreen extends StatefulWidget {
  const AffiliateScreen({super.key});

  @override
  State<AffiliateScreen> createState() => _AffiliateScreenState();
}

class _AffiliateScreenState extends State<AffiliateScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _data = {};

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<AuthStore>().api.get('affiliate');
      if (!mounted) return;
      setState(() => _data = Map<String, dynamic>.from(data));
    } catch (error) {
      if (mounted) setState(() => _error = _t('Gagal memuat data affiliate.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _share() async {
    final url = '${_data['share_url'] ?? ''}';
    final text =
        '${_t('Gabung ByDerr dengan kode affiliate saya')} ${_data['code'] ?? ''} · $url';
    await Clipboard.setData(ClipboardData(text: text));
    await Share.share(text);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('Tautan affiliate disalin.'))),
      );
    }
  }

  Future<void> _copyCode() async {
    final code = '${_data['code'] ?? ''}';
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('Kode disalin.'))),
      );
    }
  }

  Future<void> _applyCode() async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Pakai kode affiliate')),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'AFF...', isDense: true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ],
      ),
    );
    final code = controller.text.trim();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    controller.dispose();
    if (ok != true || !mounted) return;
    if (code.isEmpty) {
      showErrorSnack(context, _t('Kode affiliate wajib diisi.'));
      return;
    }
    try {
      await context.read<AuthStore>().api.post('affiliate/apply', {'code': code});
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_t('Kode affiliate tersimpan.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currency = '${_data['currency'] ?? 'IDR'}';
    final referrals = (_data['referrals'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(_t('Program affiliate')),
        actions: [
          IconButton(
            tooltip: _t('Bagikan tautan'),
            onPressed: _data.isEmpty ? null : _share,
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: _load,
                          child: Text(UiText.t(context, 'Coba lagi')),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _t('Kode affiliate Anda'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Expanded(
                                      child: SelectableText(
                                        '${_data['code'] ?? ''}',
                                        style: const TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: _t('Salin'),
                                      onPressed: _copyCode,
                                      icon: const Icon(Icons.copy, size: 18),
                                    ),
                                  ],
                                ),
                                Text(
                                  '${_t('Komisi')}: ${_data['commission_percent'] ?? 0}% ${_t('dari komisi platform per order selesai')}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: FilledButton.icon(
                                        onPressed: _share,
                                        icon: const Icon(Icons.share, size: 16),
                                        label: Text(_t('Bagikan tautan'),
                                            style: const TextStyle(fontSize: 12)),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: _applyCode,
                                        icon: const Icon(Icons.edit_outlined, size: 16),
                                        label: Text(_t('Pakai kode affiliate'),
                                            style: const TextStyle(fontSize: 12)),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _stat(
                                scheme,
                                _t('Diundang'),
                                '${_data['invited_count'] ?? 0}',
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _stat(
                                scheme,
                                _t('Order'),
                                '${_data['orders_count'] ?? 0}',
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _stat(
                                scheme,
                                _t('Total komisi'),
                                formatMoney(currency, (_data['total_earned'] as num?) ?? 0),
                              ),
                            ),
                          ],
                        ),
                        if (_data['applied'] is Map) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer.withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${_t('Anda memakai kode')} ${(_data['applied'] as Map)['code']} · ${(_data['applied'] as Map)['commission_percent']}%',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Text(
                          _t('Pengguna yang bergabung'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        if (referrals.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: Text(
                              _t('Belum ada pengguna yang bergabung dengan kode Anda.'),
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        else
                          ...referrals.map((r) => ListTile(
                                dense: true,
                                contentPadding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                leading: const Icon(Icons.person_outline, size: 20),
                                title: Text(
                                  '${r['display_name'] ?? ''}${'${r['handle'] ?? ''}'.isEmpty ? '' : ' · @${r['handle']}'}',
                                  style: const TextStyle(fontSize: 13),
                                ),
                                subtitle: Text(
                                  '${r['orders']} ${_t('order')} · ${formatMoney(currency, (r['earned'] as num?) ?? 0)}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              )),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _stat(ColorScheme scheme, String label, String value) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}
