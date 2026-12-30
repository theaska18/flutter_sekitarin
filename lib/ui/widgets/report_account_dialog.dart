import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import 'app_dialog.dart';
import 'fluent/app_dialogs.dart';
import 'fluent/app_messenger.dart';

/// Ask for a reason (and optional details) and POST an account report.
/// Returns true when the report was sent.
Future<bool> showReportAccountDialog(
  BuildContext context, {
  required int accountId,
  String? accountName,
}) async {
  final result = await showAppDialog<Map<String, String>>(
    context: context,
    builder: (dialogContext) => _ReportAccountDialog(accountName: accountName),
  );
  if (result == null || !context.mounted) return false;
  final category = result['category'] ?? '';
  final description = result['description'] ?? '';
  if (category.isEmpty) return false;
  final payload = <String, dynamic>{
    'target_account_id': accountId,
    'category': category,
  };
  if (description.isNotEmpty) payload['description'] = description;
  try {
    await context.read<AuthStore>().api.post('reports', payload);
    if (context.mounted) {
      showAppToast(context, UiText.t(context, 'Laporan terkirim.'));
    }
    return true;
  } catch (error) {
    if (context.mounted) showErrorSnack(context, error);
    return false;
  }
}

class _ReportAccountDialog extends StatefulWidget {
  const _ReportAccountDialog({this.accountName});

  final String? accountName;

  @override
  State<_ReportAccountDialog> createState() => _ReportAccountDialogState();
}

class _ReportAccountDialogState extends State<_ReportAccountDialog> {
  final TextEditingController _details = TextEditingController();
  String? _selected;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  List<(String, String, IconData)> _reasons(BuildContext context) => [
    ('spam', UiText.t(context, 'Spam'), FluentIcons.report_hacked),
    ('abuse', UiText.t(context, 'Pelecehan'), FluentIcons.people),
    ('fraud', UiText.t(context, 'Penipuan'), FluentIcons.warning),
    (
      'inappropriate',
      UiText.t(context, 'Tidak pantas'),
      FluentIcons.flag,
    ),
    ('other', UiText.t(context, 'Lainnya'), FluentIcons.document),
  ];

  Widget _reasonTile(
    BuildContext context, {
    required String key,
    required String label,
    required IconData icon,
  }) {
    final theme = FluentTheme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = theme.accentColor.normal;
    final primary = theme.resources.textFillColorPrimary;
    final secondary = theme.resources.textFillColorSecondary;
    final selected = _selected == key;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: ExcludeSemantics(
        child: HoverButton(
          onPressed: () => setState(() => _selected = key),
          builder: (context, states) {
            final hovered = states.isHovered || states.isFocused;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 110),
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 9),
              decoration: BoxDecoration(
                color: selected
                    ? accent.withValues(alpha: dark ? 0.20 : 0.11)
                    : (hovered
                        ? theme.resources.subtleFillColorSecondary
                            .withValues(alpha: dark ? 0.5 : 0.6)
                        : Colors.transparent),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: selected
                      ? accent.withValues(alpha: dark ? 0.45 : 0.36)
                      : theme.resources.dividerStrokeColorDefault
                          .withValues(alpha: 0.65),
                  width: selected ? 0.9 : 0.6,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 15,
                    color: selected ? accent : secondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500,
                        color: primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    selected
                        ? FluentIcons.radio_btn_on
                        : FluentIcons.radio_btn_off,
                    size: 14,
                    color: selected ? accent : secondary,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final secondary = theme.resources.textFillColorSecondary;
    final owner = (widget.accountName ?? '').trim();
    final title = owner.isEmpty
        ? UiText.t(context, 'Laporkan akun')
        : '${UiText.t(context, 'Laporkan akun')} · $owner';
    final labelStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: secondary,
    );
    return AppDialog(
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(UiText.t(context, 'Pilih alasan'), style: labelStyle),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoCols = constraints.maxWidth >= 380;
              final reasons = _reasons(context);
              final tileWidth = twoCols
                  ? (constraints.maxWidth - 6) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final reason in reasons)
                    SizedBox(
                      width: tileWidth,
                      child: _reasonTile(
                        context,
                        key: reason.$1,
                        label: reason.$2,
                        icon: reason.$3,
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          Text(
            UiText.t(context, 'Detail tambahan (opsional)'),
            style: labelStyle,
          ),
          const SizedBox(height: 5),
          TextBox(
            controller: _details,
            minLines: 2,
            maxLines: 3,
            inputFormatters: [
              LengthLimitingTextInputFormatter(500),
            ],
            style: const TextStyle(fontSize: 12.5, height: 1.35),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            placeholder: UiText.t(context, 'Ceritakan apa yang terjadi…'),
            placeholderStyle: TextStyle(fontSize: 12.5, color: secondary),
          ),
        ],
      ),
      actions: [
        Button(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(UiText.t(context, 'Batal')),
        ),
        AppDangerButton(
          onPressed: _selected == null
              ? null
              : () => Navigator.of(context).pop(<String, String>{
                    'category': _selected!,
                    'description': _details.text.trim(),
                  }),
          child: Text(UiText.t(context, 'Kirim laporan')),
        ),
      ],
    );
  }
}
