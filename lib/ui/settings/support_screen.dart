import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_dialog.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _tickets = [];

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
      final data = await context.read<AuthStore>().api.get('support/tickets');
      final rows = (data['data'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() => _tickets = rows);
    } catch (error) {
      if (mounted) setState(() => _error = _t('Gagal memuat tiket.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createTicket() async {
    final subject = TextEditingController();
    final message = TextEditingController();
    String category = 'order';
    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(_t('Buat tiket')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: category,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: _t('Kategori'),
                    isDense: true,
                  ),
                  items: [
                    'order',
                    'payment',
                    'account',
                    'driver',
                    'safety',
                    'other',
                  ]
                      .map((code) => DropdownMenuItem(
                            value: code,
                            child: Text(_categoryLabel(code)),
                          ))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => category = value);
                    }
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: subject,
                  maxLength: 150,
                  decoration: InputDecoration(
                    labelText: _t('Subjek'),
                    isDense: true,
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: message,
                  maxLines: 4,
                  maxLength: 4000,
                  decoration: InputDecoration(
                    labelText: _t('Pesan'),
                    isDense: true,
                    counterText: '',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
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
    final subjectText = subject.text.trim();
    final messageText = message.text.trim();
    final chosenCategory = category;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    subject.dispose();
    message.dispose();
    if (created != true || !mounted) return;
    if (subjectText.length < 3 || messageText.length < 5) {
      showErrorSnack(context, _t('Subjek dan pesan wajib diisi.'));
      return;
    }
    try {
      await context.read<AuthStore>().api.post('support/tickets', {
        'subject': subjectText,
        'category': chosenCategory,
        'message': messageText,
      });
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  String _categoryLabel(String code) => switch (code) {
        'order' => _t('Pesanan'),
        'payment' => _t('Pembayaran'),
        'account' => _t('Akun'),
        'driver' => _t('Driver'),
        'safety' => _t('Keselamatan'),
        _ => _t('Lainnya'),
      };

  String _statusLabel(String code) => switch (code) {
        'pending' => _t('Diproses'),
        'resolved' => _t('Selesai'),
        'closed' => _t('Ditutup'),
        _ => _t('Terbuka'),
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(UiText.t(context, 'Bantuan & dukungan')),
        actions: [
          IconButton(
            tooltip: UiText.t(context, 'Hubungi lewat email'),
            icon: const Icon(Icons.email_outlined),
            onPressed: () => launchUrl(
              Uri.parse('mailto:support@ckamal.com'),
              mode: LaunchMode.externalApplication,
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createTicket,
        icon: const Icon(Icons.add_comment_outlined, size: 20),
        label: Text(_t('Buat tiket')),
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
                : _tickets.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            UiText.t(context, 'Belum ada tiket bantuan.'),
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(0, 0, 0, 90),
                          itemCount: _tickets.length,
                          separatorBuilder: (_, __) =>
                              const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final ticket = _tickets[index];
                            final status = '${ticket['status'] ?? 'open'}';
                            final open = status == 'open' || status == 'pending';
                            return ListTile(
                              dense: true,
                              title: Text(
                                '${ticket['subject'] ?? ''}',
                                style: const TextStyle(
                                    fontSize: 13.5, fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                '#${ticket['ticket_id']} · ${_categoryLabel('${ticket['category'] ?? 'other'}')} · ${_statusLabel(status)}',
                                style: const TextStyle(fontSize: 11),
                              ),
                              trailing: Icon(
                                open
                                    ? Icons.mark_chat_unread_outlined
                                    : Icons.check_circle_outline,
                                size: 18,
                                color: open ? scheme.primary : scheme.outline,
                              ),
                              onTap: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => SupportTicketScreen(
                                      ticketId: ticket['ticket_id'] as int,
                                      initial: ticket,
                                    ),
                                  ),
                                );
                                if (mounted) _load();
                              },
                            );
                          },
                        ),
                      ),
      ),
    );
  }
}

class SupportTicketScreen extends StatefulWidget {
  const SupportTicketScreen({
    super.key,
    required this.ticketId,
    this.initial,
  });

  final int ticketId;
  final Map<String, dynamic>? initial;

  @override
  State<SupportTicketScreen> createState() => _SupportTicketScreenState();
}

class _SupportTicketScreenState extends State<SupportTicketScreen> {
  final _reply = TextEditingController();
  bool _loading = true;
  bool _sending = false;
  Map<String, dynamic> _ticket = {};
  List<Map<String, dynamic>> _messages = [];

  String _t(String text) => UiText.t(context, text);

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) _ticket = Map<String, dynamic>.from(widget.initial!);
    _load();
  }

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await context
          .read<AuthStore>()
          .api
          .get('support/tickets/${widget.ticketId}');
      if (!mounted) return;
      setState(() {
        if (data['ticket'] is Map) {
          _ticket = Map<String, dynamic>.from(data['ticket'] as Map);
        }
        _messages = (data['messages'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await context
          .read<AuthStore>()
          .api
          .post('support/tickets/${widget.ticketId}/messages', {'message': text});
      _reply.clear();
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_t('Balasan terkirim.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _closeTicket() async {
    try {
      await context
          .read<AuthStore>()
          .api
          .post('support/tickets/${widget.ticketId}/close');
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final status = '${_ticket['status'] ?? 'open'}';
    final closed = status == 'closed';
    return Scaffold(
      appBar: AppBar(
        title: Text('${_ticket['subject'] ?? UiText.t(context, 'Tiket bantuan')}'),
        actions: [
          if (!closed)
            IconButton(
              tooltip: UiText.t(context, 'Tutup tiket'),
              icon: const Icon(Icons.done_all),
              onPressed: _closeTicket,
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              child: Text(
                '#${widget.ticketId} · ${_statusLabel(status)}',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.builder(
                      padding: const EdgeInsets.all(10),
                      itemCount: _messages.length,
                      itemBuilder: (context, index) {
                        final msg = _messages[index];
                        final admin = '${msg['sender_type']}' == 'admin';
                        return Align(
                          alignment: admin
                              ? Alignment.centerLeft
                              : Alignment.centerRight,
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 320),
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 8),
                            decoration: BoxDecoration(
                              color: admin
                                  ? scheme.surfaceContainerHigh
                                  : scheme.primary,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (admin)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 2),
                                    child: Text(
                                      _t('Tim ByDerr'),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.primary,
                                      ),
                                    ),
                                  ),
                                Text(
                                  '${msg['body'] ?? ''}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: admin
                                        ? scheme.onSurface
                                        : scheme.onPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            if (!closed)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _reply,
                        minLines: 1,
                        maxLines: 4,
                        decoration: InputDecoration(
                          hintText: _t('Tulis balasan…'),
                          isDense: true,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _sending ? null : _send,
                      icon: const Icon(Icons.send),
                      tooltip: UiText.t(context, 'Kirim'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _statusLabel(String code) => switch (code) {
        'pending' => _t('Diproses'),
        'resolved' => _t('Selesai'),
        'closed' => _t('Ditutup'),
        _ => _t('Terbuka'),
      };
}
