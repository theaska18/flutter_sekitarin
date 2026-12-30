import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../services/location_service.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_dialog.dart';

/// Emergency contacts, SOS sharing, and safe-transaction guide.
class SafetyScreen extends StatefulWidget {
  const SafetyScreen({super.key});

  @override
  State<SafetyScreen> createState() => _SafetyScreenState();
}

class _SafetyScreenState extends State<SafetyScreen> {
  bool _loading = true;
  bool _sosBusy = false;
  List<Map<String, dynamic>> _contacts = [];

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get('safety/contacts');
      final rows = (data['data'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _contacts = rows;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addContact() async {
    if (_contacts.length >= 5) {
      showErrorSnack(context, _t('Maksimal 5 kontak darurat.'));
      return;
    }
    final name = TextEditingController();
    final phone = TextEditingController();
    final relation = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Tambah kontak')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              decoration: InputDecoration(labelText: _t('Nama'), isDense: true),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration:
                  InputDecoration(labelText: _t('Nomor telepon'), isDense: true),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: relation,
              decoration:
                  InputDecoration(labelText: _t('Hubungan (opsional)'), isDense: true),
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
            child: Text(_t('Simpan')),
          ),
        ],
      ),
    );
    final nameText = name.text.trim();
    final phoneText = phone.text.trim();
    final relationText = relation.text.trim();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    name.dispose();
    phone.dispose();
    relation.dispose();
    if (saved != true || !mounted) return;
    if (nameText.isEmpty || phoneText.isEmpty) {
      showErrorSnack(context, _t('Nama dan nomor wajib diisi.'));
      return;
    }
    try {
      await context.read<AuthStore>().api.post('safety/contacts', {
        'name': nameText,
        'phone': phoneText,
        if (relationText.isNotEmpty) 'relation': relationText,
      });
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_t('Kontak darurat tersimpan.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deleteContact(Map<String, dynamic> contact) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Hapus kontak?')),
        content: Text('${contact['name'] ?? ''} · ${contact['phone'] ?? ''}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Hapus')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context
          .read<AuthStore>()
          .api
          .delete('safety/contacts/${contact['contact_id']}');
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _sendSos() async {
    if (_sosBusy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Kirim sinyal darurat (SOS)')),
        content: Text(
          _t('Sinyal darurat dikirim. Bagikan lokasi Anda ke kontak darurat.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_t('Darurat')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _sosBusy = true);
    LocationSample? sample;
    try {
      sample = await LocationService.quick();
    } catch (_) {}
    try {
      final res = await context.read<AuthStore>().api.post('safety/sos', {
        if (sample != null) 'lat': sample.latitude,
        if (sample != null) 'lng': sample.longitude,
      });
      if (!mounted) return;
      final mapUrl = '${res['map_url'] ?? ''}';
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('Sinyal darurat dikirim. Bagikan lokasi Anda ke kontak darurat.'))),
      );
      await _showSosContacts(mapUrl);
    } catch (error) {
      if (mounted) showErrorSnack(context, _t('Gagal mengirim sinyal darurat.'));
    } finally {
      if (mounted) setState(() => _sosBusy = false);
    }
  }

  Future<void> _showSosContacts(String mapUrl) async {
    final message = mapUrl.isEmpty
        ? 'SOS! ${_t('Sinyal darurat dikirim. Bagikan lokasi Anda ke kontak darurat.')}'
        : 'SOS! ${_t('Sinyal darurat dikirim. Bagikan lokasi Anda ke kontak darurat.')} $mapUrl';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Darurat')),
        content: ContactsSosList(
          contacts: _contacts,
          message: message,
          callLabel: _t('Telepon'),
          smsLabel: _t('Kirim SMS'),
        ),
        actions: [
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse('tel:112'),
              mode: LaunchMode.externalApplication,
            ),
            child: Text(_t('Hubungi 112')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Tutup')),
          ),
        ],
      ),
    );
  }

  Future<void> _openGuide() async {
    final url = AppConfig.safetyUrl;
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(UiText.t(context, 'Keselamatan & darurat'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              color: scheme.errorContainer.withValues(alpha: 0.35),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.sos, color: scheme.error),
                        const SizedBox(width: 8),
                        Text(
                          UiText.t(context, 'Darurat'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.error,
                        foregroundColor: scheme.onError,
                        minimumSize: const Size.fromHeight(46),
                      ),
                      onPressed: _sosBusy ? null : _sendSos,
                      icon: const Icon(Icons.warning_amber_rounded),
                      label: Text(UiText.t(context, 'Kirim sinyal darurat (SOS)')),
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => launchUrl(
                          Uri.parse('tel:112'),
                          mode: LaunchMode.externalApplication,
                        ),
                        child: Text(UiText.t(context, 'Hubungi 112')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    UiText.t(context, 'Panduan transaksi aman'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    UiText.t(context, 'Bayar hanya di dalam aplikasi. Jangan transfer ke rekening pribadi.'),
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    UiText.t(context, 'Hati-hati: jangan bagikan OTP, PIN, atau password kepada siapa pun.'),
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _openGuide,
                      child: Text(UiText.t(context, 'Panduan transaksi aman')),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    UiText.t(context, 'Kontak darurat'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
                TextButton.icon(
                  onPressed: _addContact,
                  icon: const Icon(Icons.person_add_alt_1, size: 18),
                  label: Text(UiText.t(context, 'Tambah kontak')),
                ),
              ],
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_contacts.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                child: Text(
                  UiText.t(context, 'Belum ada kontak darurat. Tambahkan orang yang bisa dihubungi saat darurat.'),
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              )
            else
              ..._contacts.map(
                (contact) => ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: CircleAvatar(
                    radius: 16,
                    child: Text(
                      '${contact['name'] ?? ''}'.isEmpty
                          ? '?'
                          : '${contact['name']}'.characters.first.toUpperCase(),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  title: Text('${contact['name'] ?? ''}', style: const TextStyle(fontSize: 13)),
                  subtitle: Text(
                    [
                      '${contact['phone'] ?? ''}',
                      if ('${contact['relation'] ?? ''}'.isNotEmpty) '${contact['relation']}',
                    ].join(' · '),
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: IconButton(
                    tooltip: UiText.t(context, 'Hapus'),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    onPressed: () => _deleteContact(contact),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Contact rows with call/SMS actions shown inside the SOS dialog.
class ContactsSosList extends StatelessWidget {
  const ContactsSosList({
    super.key,
    required this.contacts,
    required this.message,
    required this.callLabel,
    required this.smsLabel,
  });

  final List<Map<String, dynamic>> contacts;
  final String message;
  final String callLabel;
  final String smsLabel;

  @override
  Widget build(BuildContext context) {
    if (contacts.isEmpty) {
      return Text(
        UiText.t(
          context,
          'Belum ada kontak darurat. Tambahkan orang yang bisa dihubungi saat darurat.',
        ),
        style: const TextStyle(fontSize: 12),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: contacts.map((contact) {
        final phone = '${contact['phone'] ?? ''}';
        return ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text('${contact['name'] ?? ''}', style: const TextStyle(fontSize: 13)),
          subtitle: Text(phone, style: const TextStyle(fontSize: 11)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: callLabel,
                icon: const Icon(Icons.call, size: 18),
                onPressed: () => launchUrl(
                  Uri.parse('tel:$phone'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
              IconButton(
                tooltip: smsLabel,
                icon: const Icon(Icons.sms_outlined, size: 18),
                onPressed: () => launchUrl(
                  Uri.parse('sms:$phone?body=${Uri.encodeComponent(message)}'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
