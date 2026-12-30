import 'package:fluent_ui/fluent_ui.dart';

import '../../l10n/ui_text.dart';

/// Composer for a fenced code block message. Pops with
/// `{'language': String, 'code': String}`.
class CodeComposerSheet extends StatefulWidget {
  const CodeComposerSheet({super.key});

  @override
  State<CodeComposerSheet> createState() => _CodeComposerSheetState();
}

class _CodeComposerSheetState extends State<CodeComposerSheet> {
  final TextEditingController _language = TextEditingController();
  final TextEditingController _code = TextEditingController();

  @override
  void dispose() {
    _language.dispose();
    _code.dispose();
    super.dispose();
  }

  void _submit() {
    final code = _code.text.trim();
    if (code.isEmpty) return;
    Navigator.of(context).pop({
      'language': _language.text.trim(),
      'code': code,
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final media = MediaQuery.sizeOf(context);
    final maxHeight = media.height * (media.width > media.height ? 0.88 : 0.78);

    Widget languageField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          UiText.t(context, 'Bahasa (opsional)'),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: theme.resources.textFillColorSecondary,
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 36,
          child: TextBox(
            controller: _language,
            style: const TextStyle(fontSize: 13),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            placeholder: 'dart, js, python, sql',
            placeholderStyle: TextStyle(
              fontSize: 12.5,
              color: theme.resources.textFillColorSecondary,
            ),
          ),
        ),
      ],
    );

    Widget codeField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          UiText.t(context, 'Tulis kode…'),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: theme.resources.textFillColorSecondary,
          ),
        ),
        const SizedBox(height: 4),
        TextBox(
          controller: _code,
          autofocus: true,
          minLines: 6,
          maxLines: 10,
          style: const TextStyle(
            fontSize: 12.5,
            height: 1.4,
            fontFamily: 'monospace',
          ),
          padding: const EdgeInsets.all(10),
          placeholder: UiText.t(context, 'Tulis kode…'),
          onChanged: (_) => setState(() {}),
        ),
      ],
    );

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      FluentIcons.code,
                      size: 16,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      UiText.t(context, 'Kode'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: theme.resources.textFillColorPrimary,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 34,
                    height: 34,
                    child: Tooltip(
                      message: UiText.t(context, 'Tutup'),
                      child: IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: const ButtonStyle(
                          padding: WidgetStatePropertyAll(EdgeInsets.zero),
                        ),
                        icon: Icon(
                          FluentIcons.chrome_close,
                          size: 17,
                          color: theme.resources.textFillColorSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 500;
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 150, child: languageField),
                        const SizedBox(width: 10),
                        Expanded(child: codeField),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      languageField,
                      const SizedBox(height: 8),
                      codeField,
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SizedBox(
                    height: 34,
                    child: Button(
                      style: ButtonStyle(
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 12),
                        ),
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        UiText.t(context, 'Batal'),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 34,
                    child: FilledButton(
                      style: ButtonStyle(
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 14),
                        ),
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                      onPressed: _code.text.trim().isEmpty ? null : _submit,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(FluentIcons.send, size: 14),
                          const SizedBox(width: 6),
                          Text(
                            UiText.t(context, 'Kirim'),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
