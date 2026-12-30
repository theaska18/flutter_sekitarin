import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';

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
    final created = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(_t('Buat tiket')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_t('Kategori'), style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 4),
                ComboBox<String>(
                  value: category,
                  isExpanded: true,
                  items: [
                    'order',
                    'payment',
                    'account',
                    'driver',
                    'safety',
                    'other',
                  ]
                      .map((code) => ComboBoxItem(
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
                Text(_t('Subjek'), style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 4),
                TextBox(
                  controller: subject,
                  maxLength: 150,
                ),
                const SizedBox(height: 8),
                Text(_t('Pesan'), style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 4),
                TextBox(
                  controller: message,
                  maxLines: 4,
                  maxLength: 4000,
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
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          UiText.t(context, 'Bantuan & dukungan'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Tooltip(
            message: UiText.t(context, 'Hubungi lewat email'),
            child: IconButton(
              icon: const Icon(FluentIcons.mail),
              onPressed: () => launchUrl(
                Uri.parse('mailto:support@ckamal.com'),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FilledButton(
        onPressed: _createTicket,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(FluentIcons.comment_add, size: 18),
            const SizedBox(width: 6),
            Text(_t('Buat tiket')),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(child: ProgressRing())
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
                            style: TextStyle(color: muted),
                          ),
                        ),
                      )
                    : _PullRefresh(
                        onRefresh: _load,
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(0, 0, 0, 90),
                          itemCount: _tickets.length,
                          separatorBuilder: (_, __) => const Divider(),
                          itemBuilder: (context, index) {
                            final ticket = _tickets[index];
                            final status = '${ticket['status'] ?? 'open'}';
                            final open = status == 'open' || status == 'pending';
                            return ListTile(
                              title: Text(
                                '${ticket['subject'] ?? ''}',
                                style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                '#${ticket['ticket_id']} · ${_categoryLabel('${ticket['category'] ?? 'other'}')} · ${_statusLabel(status)}',
                                style: const TextStyle(fontSize: 11),
                              ),
                              trailing: Icon(
                                open
                                    ? FluentIcons.comment
                                    : FluentIcons.completed,
                                size: 18,
                                color: open ? accent : muted,
                              ),
                              onPressed: () async {
                                await Navigator.of(context).push(
                                  FluentPageRoute<void>(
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
        showAppToast(context, _t('Balasan terkirim.'));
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
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    final onAccent = accent.basedOnLuminance();
    final status = '${_ticket['status'] ?? 'open'}';
    final closed = status == 'closed';
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          '${_ticket['subject'] ?? UiText.t(context, 'Tiket bantuan')}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (!closed)
            Tooltip(
              message: UiText.t(context, 'Tutup tiket'),
              child: IconButton(
                icon: const Icon(FluentIcons.completed),
                onPressed: _closeTicket,
              ),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: theme.resources.controlFillColorDefault
                  .withValues(alpha: 0.5),
              child: Text(
                '#${widget.ticketId} · ${_statusLabel(status)}',
                style: TextStyle(fontSize: 11, color: muted),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: ProgressRing())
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
                                  ? theme.resources.controlFillColorDefault
                                  : accent,
                              borderRadius: BorderRadius.circular(8),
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
                                        color: accent,
                                      ),
                                    ),
                                  ),
                                Text(
                                  '${msg['body'] ?? ''}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: admin
                                        ? theme.resources.textFillColorPrimary
                                        : onAccent,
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
                      child: TextBox(
                        controller: _reply,
                        minLines: 1,
                        maxLines: 4,
                        placeholder: _t('Tulis balasan…'),
                      ),
                    ),
                    Tooltip(
                      message: UiText.t(context, 'Kirim'),
                      child: IconButton(
                        onPressed: _sending ? null : _send,
                        icon: const Icon(FluentIcons.send),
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

  String _statusLabel(String code) => switch (code) {
        'pending' => _t('Diproses'),
        'resolved' => _t('Selesai'),
        'closed' => _t('Ditutup'),
        _ => _t('Terbuka'),
      };
}

/// Minimal Fluent pull-to-refresh wrapper for scrollable lists.
class _PullRefresh extends StatefulWidget {
  const _PullRefresh({required this.onRefresh, required this.child});

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<_PullRefresh> createState() => _PullRefreshState();
}

class _PullRefreshState extends State<_PullRefresh> {
  double _drag = 0;
  bool _refreshing = false;

  bool _onNotification(ScrollNotification notification) {
    if (_refreshing) return false;
    if (notification is OverscrollNotification &&
        notification.overscroll < 0) {
      _drag += -notification.overscroll;
    } else if (notification is ScrollEndNotification) {
      final trigger = _drag > 60;
      _drag = 0;
      if (trigger) _refresh();
    }
    return false;
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onNotification,
          child: widget.child,
        ),
        if (_refreshing)
          const Positioned(
            top: 10,
            left: 0,
            right: 0,
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: ProgressRing(strokeWidth: 2),
              ),
            ),
          ),
      ],
    );
  }
}
