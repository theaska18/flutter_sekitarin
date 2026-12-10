import 'package:flutter/material.dart';

import '../../l10n/ui_text.dart';

/// Create-poll composer: question, dynamic options and "allow multiple".
///
/// Pops with `{'question': ..., 'options': [...], 'multiple': bool}`.
class CreatePollScreen extends StatefulWidget {
  const CreatePollScreen({super.key});

  @override
  State<CreatePollScreen> createState() => _CreatePollScreenState();
}

class _CreatePollScreenState extends State<CreatePollScreen> {
  final TextEditingController _question = TextEditingController();
  final List<TextEditingController> _options = [
    TextEditingController(),
    TextEditingController(),
  ];
  final List<FocusNode> _focus = [FocusNode(), FocusNode()];
  bool _multiple = false;

  @override
  void dispose() {
    _question.dispose();
    for (final controller in _options) {
      controller.dispose();
    }
    for (final node in _focus) {
      node.dispose();
    }
    super.dispose();
  }

  void _addOption() {
    if (_options.length >= 10) return;
    setState(() {
      _options.add(TextEditingController());
      _focus.add(FocusNode());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.last.requestFocus();
    });
  }

  void _removeOption(int index) {
    if (_options.length <= 2) return;
    setState(() {
      _options.removeAt(index).dispose();
      _focus.removeAt(index).dispose();
    });
  }

  void _send() {
    final question = _question.text.trim();
    final options = _options
        .map((controller) => controller.text.trim())
        .where((text) => text.isNotEmpty)
        .toList();
    if (question.isEmpty || options.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            UiText.t(context, 'Isi pertanyaan dan minimal 2 pilihan.'),
          ),
        ),
      );
      return;
    }
    Navigator.of(context).pop({
      'question': question,
      'options': options,
      'multiple': _multiple,
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close),
        ),
        title: Text(UiText.t(context, 'Buat poll')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              onPressed: _send,
              child: Text(UiText.t(context, 'Kirim')),
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              UiText.t(context, 'Pertanyaan'),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _question,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                hintText: UiText.t(context, 'Tulis pertanyaan'),
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              UiText.t(context, 'Pilihan'),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < _options.length; i++) ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _options[i],
                      focusNode: _focus[i],
                      textInputAction: i == _options.length - 1
                          ? TextInputAction.done
                          : TextInputAction.next,
                      decoration: InputDecoration(
                        hintText:
                            '${UiText.t(context, 'Pilihan')} ${i + 1}',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                        suffixIcon: _options.length > 2
                            ? IconButton(
                                padding: EdgeInsets.zero,
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () => _removeOption(i),
                              )
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            if (_options.length < 10)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: _addOption,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(UiText.t(context, 'Tambah pilihan')),
                ),
              ),
            const SizedBox(height: 6),
            Card(
              child: SwitchListTile(
                dense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                title: Text(
                  UiText.t(context, 'Izinkan lebih dari satu jawaban'),
                  style: const TextStyle(fontSize: 13),
                ),
                value: _multiple,
                onChanged: (value) => setState(() => _multiple = value),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
