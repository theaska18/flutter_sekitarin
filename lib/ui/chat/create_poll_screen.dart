import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../../l10n/ui_text.dart';
import '../theme.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';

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
  final FocusNode _questionFocus = FocusNode();
  final List<TextEditingController> _options = [
    TextEditingController(),
    TextEditingController(),
  ];
  final List<FocusNode> _focus = [FocusNode(), FocusNode()];
  bool _multiple = false;
  bool _anonymous = false;
  int _durationMinutes = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _question.addListener(_onQuestionChanged);
  }

  void _onQuestionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _question.removeListener(_onQuestionChanged);
    _questionFocus.dispose();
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
      _error = null;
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
      _error = null;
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
      final message = UiText.t(
        context,
        'Isi pertanyaan dan minimal 2 pilihan.',
      );
      setState(() => _error = message);
      if (question.isEmpty) {
        _questionFocus.requestFocus();
      } else {
        final emptyIndex =
            _options.indexWhere((controller) => controller.text.trim().isEmpty);
        if (emptyIndex >= 0 && emptyIndex < _focus.length) {
          _focus[emptyIndex].requestFocus();
        }
      }
      showAppToast(context, message);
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

  Widget _sectionCard({
    required BuildContext context,
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(12),
  }) {
    final scheme = _schemeOf(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant,
          width: 0.8,
        ),
      ),
      child: child,
    );
  }

  Widget _sectionHeader(
    BuildContext context, {
    required IconData icon,
    required String title,
    Widget? trailing,
  }) {
    final scheme = _schemeOf(context);
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: scheme.primary),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          trailing,
        ],
      ],
    );
  }

  Widget _optionRow(BuildContext context, int index) {
    final scheme = _schemeOf(context);
    final canRemove = _options.length > 2;
    return Padding(
      padding: EdgeInsets.only(bottom: index == _options.length - 1 ? 0 : 6),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Text(
              '${index + 1}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: scheme.primary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextBox(
              controller: _options[index],
              focusNode: _focus[index],
              textInputAction: index == _options.length - 1
                  ? TextInputAction.done
                  : TextInputAction.next,
              placeholder: '${UiText.t(context, 'Pilihan')} ${index + 1}',
              style: const TextStyle(fontSize: 13.5),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
          ),
          if (canRemove) ...[
            const SizedBox(width: 2),
            SizedBox(
              width: 32,
              height: 32,
              child: Tooltip(
                message: UiText.t(context, 'Hapus'),
                child: IconButton(
                  onPressed: () => _removeOption(index),
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(EdgeInsets.zero),
                  ),
                  icon: Icon(
                    FluentIcons.cancel,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _settingRow(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Widget trailing,
  }) {
    final scheme = _schemeOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.11),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: scheme.primary),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                height: 1.2,
                color: scheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 8),
          trailing,
        ],
      ),
    );
  }

  Widget _questionSection(BuildContext context) {
    final scheme = _schemeOf(context);
    return _sectionCard(
      context: context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeader(
            context,
            icon: FluentIcons.edit,
            title: UiText.t(context, 'Pertanyaan'),
            trailing: Text(
              '${_question.text.length}/200',
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextBox(
            controller: _question,
            focusNode: _questionFocus,
            textInputAction: TextInputAction.next,
            minLines: 1,
            maxLines: 3,
            inputFormatters: [LengthLimitingTextInputFormatter(200)],
            placeholder: UiText.t(context, 'Tulis pertanyaan'),
            style: const TextStyle(fontSize: 13.5),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
        ],
      ),
    );
  }

  Widget _optionsSection(BuildContext context) {
    final scheme = _schemeOf(context);
    return _sectionCard(
      context: context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeader(
            context,
            icon: FluentIcons.bulleted_list,
            title: UiText.t(context, 'Pilihan'),
            trailing: Text(
              '${_options.length}/10',
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _options.length; i++)
            _optionRow(context, i),
          if (_options.length < 10) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: SizedBox(
                height: 34,
                child: Button(
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                  onPressed: _addOption,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.add, size: 15),
                      const SizedBox(width: 6),
                      Text(
                        UiText.t(context, 'Tambah pilihan'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _settingsSection(BuildContext context) {
    final scheme = _schemeOf(context);
    return _sectionCard(
      context: context,
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
      child: Column(
        children: [
          _settingRow(
            context,
            icon: FluentIcons.checkbox,
            title: UiText.t(context, 'Izinkan lebih dari satu jawaban'),
            trailing: ToggleSwitch(
              checked: _multiple,
              onChanged: (value) => setState(() => _multiple = value),
            ),
          ),
          Container(
            height: 0.5,
            color: scheme.outlineVariant,
          ),
          _settingRow(
            context,
            icon: FluentIcons.hide,
            title: UiText.t(context, 'Poll anonim'),
            trailing: ToggleSwitch(
              checked: _anonymous,
              onChanged: (value) => setState(() => _anonymous = value),
            ),
          ),
          Container(
            height: 0.5,
            color: scheme.outlineVariant,
          ),
          _settingRow(
            context,
            icon: FluentIcons.timer,
            title: UiText.t(context, 'Batas waktu'),
            trailing: SizedBox(
              width: 132,
              child: ComboBox<int>(
                value: _durationMinutes,
                items: [
                  ComboBoxItem(
                    value: 0,
                    child: Text(
                      UiText.t(context, 'Tanpa batas'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  ComboBoxItem(
                    value: 60,
                    child: Text(
                      UiText.t(context, '1 jam'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  ComboBoxItem(
                    value: 1440,
                    child: Text(
                      UiText.t(context, '24 jam'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  ComboBoxItem(
                    value: 10080,
                    child: Text(
                      UiText.t(context, '7 hari'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
                onChanged: (value) =>
                    setState(() => _durationMinutes = value ?? 0),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget? _errorBanner(BuildContext context) {
    if (_error == null) return null;
    final scheme = _schemeOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: scheme.error.withValues(alpha: 0.25),
          width: 0.8,
        ),
      ),
      child: Row(
        children: [
          Icon(FluentIcons.error_badge, size: 16, color: scheme.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _error!,
              style: TextStyle(
                fontSize: 12,
                color: scheme.error,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        leading: Tooltip(
          message: FluentLocalizations.of(context).closeButtonLabel,
          child: IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(FluentIcons.cancel, size: 18),
          ),
        ),
        title: Text(UiText.t(context, 'Buat poll')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: SizedBox(
              height: 34,
              child: FilledButton(
                style: _buttonStyle(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: _send,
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
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 760 &&
              constraints.maxWidth > constraints.maxHeight;
          final form = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                _errorBanner(context)!,
                const SizedBox(height: 10),
              ],
              _questionSection(context),
              const SizedBox(height: 10),
              _optionsSection(context),
            ],
          );
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 18),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide ? 960 : 640),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: form),
                          const SizedBox(width: 14),
                          Expanded(
                            flex: 3,
                            child: _settingsSection(context),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          form,
                          const SizedBox(height: 10),
                          _settingsSection(context),
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    );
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
  Color get surface => _t.micaBackgroundColor;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => _p.danger;
  Color get errorContainer => _p.dangerContainer;
}

_Cs _schemeOf(BuildContext context) => _Cs(context);

ButtonStyle _buttonStyle({
  EdgeInsetsGeometry? padding,
}) {
  return ButtonStyle(
    padding: padding != null ? WidgetStatePropertyAll(padding) : null,
  );
}
