
import '../../l10n/ui_text.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/services.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_messenger.dart';
import '../theme.dart';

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
  bool _anonymous = false;
  int _durationMinutes = 0;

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
      showAppToast(context, UiText.t(context, 'Isi pertanyaan dan minimal 2 pilihan.'),);
      return;
    }
    Navigator.of(context).pop({
      'question': question,
      'options': options,
      'multiple': _multiple,
      'anonymous': _anonymous,
      'closes_at': _durationMinutes > 0
          ? DateTime.now()
              .toUtc()
              .add(Duration(minutes: _durationMinutes))
              .toIso8601String()
          : null,
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    return AppScaffold(appBar: AppBar(leading: _iconBtn(tooltip: MaterialLocalizations.of(context).closeButtonTooltip, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)), title: Text(UiText.t(context, 'Buat poll')), actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton(
              style: _buttonStyle(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              onPressed: _send,
              child: Text(UiText.t(context, 'Kirim')),
            ),
          ),
        ]), body: Padding(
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
            TextBox(controller: _question, textInputAction: TextInputAction.next, placeholder: UiText.t(context, 'Tulis pertanyaan')),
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
                    child: TextBox(controller: _options[i], focusNode: _focus[i], textInputAction: i == _options.length - 1
                          ? TextInputAction.done
                          : TextInputAction.next, placeholder: '${UiText.t(context, 'Pilihan')} ${i + 1}', suffix: _options.length > 2
                            ? _iconBtn(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 18), onPressed: () => _removeOption(i))
                            : null),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            if (_options.length < 10)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Button(style: _buttonStyle(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ), onPressed: _addOption, child: _btnChild(const Icon(Icons.add, size: 18), Text(UiText.t(context, 'Tambah pilihan')))),
              ),
            const SizedBox(height: 6),
            Card(child: Column(
                children: [
                  ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0), title: Text(
                      UiText.t(context, 'Izinkan lebih dari satu jawaban'),
                      style: const TextStyle(fontSize: 13),
                    ), trailing: ToggleSwitch(checked: _multiple, onChanged: (value) => setState(() => _multiple = value))),
                  const Divider(size: 1),
                  ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0), leading: const Icon(Icons.visibility_off_outlined, size: 19), title: Text(
                      UiText.t(context, 'Poll anonim'),
                      style: const TextStyle(fontSize: 13),
                    ), trailing: ToggleSwitch(checked: _anonymous, onChanged: (value) => setState(() => _anonymous = value))),
                  const Divider(size: 1),
                  ListTile(contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 0), leading: const Icon(Icons.timer_outlined, size: 19), title: Text(
                      UiText.t(context, 'Batas waktu'),
                      style: const TextStyle(fontSize: 13),
                    ), trailing: ComboBox<int>(
                      value: _durationMinutes,
                      items: [
                        ComboBoxItem(value: 0, child: Text(UiText.t(context, 'Tanpa batas'))),
                        ComboBoxItem(value: 60, child: Text(UiText.t(context, '1 jam'))),
                        ComboBoxItem(value: 1440, child: Text(UiText.t(context, '24 jam'))),
                        ComboBoxItem(value: 10080, child: Text(UiText.t(context, '7 hari'))),
                      ],
                      onChanged: (value) =>
                          setState(() => _durationMinutes = value ?? 0),
                    )),
                ],
              )),
          ],
        ),
      ));
  }
}

class _Cs {
  _Cs(BuildContext context) : _t = FluentTheme.of(context) {
    _p = context.sekitar;
  }
  final FluentThemeData _t;
  late final SekitarColors _p;
  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondary => _t.accentColor.normal;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.12);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => _p.accent;
  Color get tertiaryContainer => _p.accent.withValues(alpha: 0.14);
  Color get onTertiaryContainer => _t.resources.textFillColorPrimary;
  Color get surface => _t.micaBackgroundColor;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surfaceContainer => _t.cardColor;
  Color get surfaceContainerLow => _t.resources.cardBackgroundFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => _t.resources.controlFillColorSecondary;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => _p.danger;
  Color get onError => Colors.white;
  Color get errorContainer => _p.dangerContainer;
  Color get onErrorContainer => _p.onDangerContainer;
  Color get shadow => _t.shadowColor;
  Color get inverseSurface => _t.brightness == Brightness.dark ? const Color(0xFFE8E8E8) : const Color(0xFF2B2B2B);
  Color get onInverseSurface => _t.brightness == Brightness.dark ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
}

_Cs _schemeOf(BuildContext context) => _Cs(context);


ButtonStyle _buttonStyle({
  Size? minimumSize, EdgeInsetsGeometry? padding, VisualDensity? visualDensity,
}) {
  return ButtonStyle(
    padding: padding != null ? WidgetStatePropertyAll(padding) : null,
  );
}

Widget _btnChild(Widget? icon, Widget? label) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null) icon,
      if (icon != null && label != null) const SizedBox(width: 6),
      if (label != null) Flexible(child: label),
    ],
  );
}

Widget _iconBtn({
  required Widget icon, VoidCallback? onPressed, EdgeInsetsGeometry? padding, String? tooltip, VisualDensity? visualDensity,
}) {
  Widget themed = icon;
  final button = IconButton(
    icon: themed,
    onPressed: onPressed,
  );
  return tooltip != null && tooltip.isNotEmpty
      ? Tooltip(message: tooltip, child: button)
      : button;
}
