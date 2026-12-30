import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../services/location_service.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';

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
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Tambah kontak')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextBox(
              controller: name,
              autofocus: true,
              placeholder: _t('Nama'),
            ),
            const SizedBox(height: 8),
            TextBox(
              controller: phone,
              keyboardType: TextInputType.phone,
              placeholder: _t('Nomor telepon'),
            ),
            const SizedBox(height: 8),
            TextBox(
              controller: relation,
              placeholder: _t('Hubungan (opsional)'),
            ),
          ],
        ),
        actions: [
          Button(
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
        showAppToast(context, _t('Kontak darurat tersimpan.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deleteContact(Map<String, dynamic> contact) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Hapus kontak?')),
        content: Text('${contact['name'] ?? ''} · ${contact['phone'] ?? ''}'),
        actions: [
          Button(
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
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(_t('Kirim sinyal darurat (SOS)')),
        content: Text(
          _t('Sinyal darurat dikirim. Bagikan lokasi Anda ke kontak darurat.'),
        ),
        actions: [
          Button(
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
    if (!mounted) return;
    try {
      final res = await context.read<AuthStore>().api.post('safety/sos', {
        if (sample != null) 'lat': sample.latitude,
        if (sample != null) 'lng': sample.longitude,
      });
      if (!mounted) return;
      final mapUrl = '${res['map_url'] ?? ''}';
      final sentMessage =
          _t('Sinyal darurat dikirim. Bagikan lokasi Anda ke kontak darurat.');
      await _load();
      if (!mounted) return;
      showAppToast(context, sentMessage);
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
    await showAppDialog<void>(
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
          Button(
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
    final palette = context.sekitar;
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    final accent = theme.accentColor.normal;
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(UiText.t(context, 'Keselamatan & darurat')),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              backgroundColor: palette.dangerContainer.withValues(alpha: 0.35),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.sos, color: palette.danger),
                        const SizedBox(width: 8),
                        Text(
                          UiText.t(context, 'Darurat'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 46,
                      child: FilledButton(
                        style: ButtonStyle(
                          backgroundColor:
                              WidgetStatePropertyAll(palette.danger),
                          foregroundColor: WidgetStatePropertyAll(
                            palette.danger.basedOnLuminance(),
                          ),
                        ),
                        onPressed: _sosBusy ? null : _sendSos,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.warning_amber_rounded, size: 18),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                UiText.t(
                                    context, 'Kirim sinyal darurat (SOS)'),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Button(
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
                color: theme.resources.controlFillColorDefault
                    .withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    UiText.t(context, 'Panduan transaksi aman'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    UiText.t(context,
                        'Bayar hanya di dalam aplikasi. Jangan transfer ke rekening pribadi.'),
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    UiText.t(context,
                        'Hati-hati: jangan bagikan OTP, PIN, atau password kepada siapa pun.'),
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Button(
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
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
                Button(
                  onPressed: _addContact,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.person_add_alt_1, size: 18),
                      const SizedBox(width: 6),
                      Text(UiText.t(context, 'Tambah kontak')),
                    ],
                  ),
                ),
              ],
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: ProgressRing()),
              )
            else if (_contacts.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                child: Text(
                  UiText.t(context,
                      'Belum ada kontak darurat. Tambahkan orang yang bisa dihubungi saat darurat.'),
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              )
            else
              ..._contacts.map(
                (contact) => ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 4),
                  leading: Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent.withValues(alpha: 0.14),
                    ),
                    child: Text(
                      '${contact['name'] ?? ''}'.isEmpty
                          ? '?'
                          : '${contact['name']}'.characters.first.toUpperCase(),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  title: Text('${contact['name'] ?? ''}',
                      style: const TextStyle(fontSize: 13)),
                  subtitle: Text(
                    [
                      '${contact['phone'] ?? ''}',
                      if ('${contact['relation'] ?? ''}'.isNotEmpty)
                        '${contact['relation']}',
                    ].join(' · '),
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: Tooltip(
                    message: UiText.t(context, 'Hapus'),
                    child: IconButton(
                      iconButtonMode: IconButtonMode.small,
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () => _deleteContact(contact),
                    ),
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
          contentPadding: EdgeInsets.zero,
          title: Text('${contact['name'] ?? ''}',
              style: const TextStyle(fontSize: 13)),
          subtitle: Text(phone, style: const TextStyle(fontSize: 11)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: callLabel,
                child: IconButton(
                  iconButtonMode: IconButtonMode.small,
                  icon: const Icon(Icons.call, size: 18),
                  onPressed: () => launchUrl(
                    Uri.parse('tel:$phone'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
              ),
              Tooltip(
                message: smsLabel,
                child: IconButton(
                  iconButtonMode: IconButtonMode.small,
                  icon: const Icon(Icons.sms_outlined, size: 18),
                  onPressed: () => launchUrl(
                    Uri.parse(
                        'sms:$phone?body=${Uri.encodeComponent(message)}'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
