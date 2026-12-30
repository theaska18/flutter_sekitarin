import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../theme.dart';

/// Referral program: own invite code, stats, invited users and code apply.
class ReferralScreen extends StatefulWidget {
  const ReferralScreen({super.key});

  @override
  State<ReferralScreen> createState() => _ReferralScreenState();
}

class _ReferralScreenState extends State<ReferralScreen> {
  bool _loading = true;
  bool _busy = false;
  Map<String, dynamic>? _data;
  final _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get('referrals');
      if (!mounted) return;
      setState(() {
        _data = data is Map ? Map<String, dynamic>.from(data) : null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  Future<void> _apply() async {
    final code = _code.text.trim();
    if (code.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post('referrals/apply', {'code': code});
      _code.clear();
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Kode undangan diterapkan.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final data = _data;
    final code = '${data?['code'] ?? ''}';
    final reward = (data?['reward_amount'] as num?) ?? 0;
    final currency = '${data?['currency'] ?? 'IDR'}';
    final invited = (data?['invited_count'] as num?)?.toInt() ?? 0;
    final rewarded = (data?['rewarded_count'] as num?)?.toInt() ?? 0;
    final total = (data?['total_reward'] as num?) ?? 0;
    final rows = data?['data'] is List
        ? (data!['data'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];
    final shareText =
        '${UiText.t(context, 'Ayo gabung ByDerr dengan kode undangan saya')} $code. '
        '${UiText.t(context, 'Kamu bisa dapat layanan sekitar, chat, dan order langsung dari aplikasi.')}';
    return Scaffold(
      appBar: AppBar(
        title: Text(UiText.t(context, 'Undang teman')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [scheme.primary, scheme.tertiary],
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          UiText.t(context, 'Kode undangan Anda'),
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onPrimary.withValues(alpha: 0.85),
                          ),
                        ),
                        const SizedBox(height: 4),
                        SelectableText(
                          code,
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3,
                            color: scheme.onPrimary,
                            fontFamily: 'monospace',
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          UiText.t(
                            context,
                            'Dapatkan {0} untuk setiap teman yang menyelesaikan transaksi pertamanya.',
                            [formatMoney(currency, reward)],
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onPrimary.withValues(alpha: 0.9),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: scheme.onPrimary,
                                side: BorderSide(
                                  color: scheme.onPrimary.withValues(alpha: 0.5),
                                ),
                              ),
                              onPressed: () async {
                                await Clipboard.setData(ClipboardData(text: code));
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        UiText.t(context, 'Kode disalin.'),
                                      ),
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(Icons.copy, size: 17),
                              label: Text(UiText.t(context, 'Salin kode')),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: scheme.onPrimary,
                                foregroundColor: scheme.primary,
                              ),
                              onPressed: () async {
                                await Share.share(shareText);
                              },
                              icon: const Icon(Icons.share, size: 17),
                              label: Text(UiText.t(context, 'Bagikan')),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _statCard(
                          context,
                          UiText.t(context, 'Diundang'),
                          '$invited',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _statCard(
                          context,
                          UiText.t(context, 'Berhasil'),
                          '$rewarded',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _statCard(
                          context,
                          UiText.t(context, 'Total hadiah'),
                          formatMoney(currency, total),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            UiText.t(context, 'Punya kode undangan?'),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _code,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  decoration: InputDecoration(
                                    hintText: UiText.t(context, 'Masukkan kode'),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: _busy ? null : _apply,
                                child: Text(UiText.t(context, 'Terapkan')),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    UiText.t(context, 'Teman yang bergabung'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (rows.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: Text(
                          UiText.t(context, 'Belum ada teman yang bergabung.'),
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    )
                  else
                    Card(
                      margin: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final row in rows)
                            ListTile(
                              dense: true,
                              title: Text(
                                '${row['display_name'] ?? ''}${'${row['handle'] ?? ''}'.isEmpty ? '' : ' · @${row['handle']}'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ),
                              subtitle: Text(
                                timeAgo('${row['created_at'] ?? ''}'),
                                style: const TextStyle(fontSize: 11),
                              ),
                              trailing: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: '${row['status']}' == 'rewarded'
                                      ? context.sekitar.success
                                          .withValues(alpha: 0.15)
                                      : scheme.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  UiText.t(
                                    context,
                                    '${row['status']}' == 'rewarded'
                                        ? 'Berhasil'
                                        : 'Menunggu',
                                  ),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: '${row['status']}' == 'rewarded'
                                        ? context.sekitar.success
                                        : scheme.onSurfaceVariant,
                                  ),
                                ),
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

  Widget _statCard(BuildContext context, String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}
