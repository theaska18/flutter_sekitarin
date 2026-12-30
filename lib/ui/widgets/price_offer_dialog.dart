import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../l10n/ui_text.dart';
import '../common.dart';
import 'fluent/app_dialogs.dart';

/// Compact "offer a price" dialog with a big amount field, quick add chips and
/// an optional price-lock switch.
Future<({num? price, bool lock})?> showPriceOfferDialog(
  BuildContext context, {
  required String title,
  num? initial,
  num? reference,
  String? currency,
  bool allowLock = false,
}) {
  return showAppDialog<({num? price, bool lock})>(
    context: context,
    builder: (dialogContext) => _PriceOfferDialog(
      title: title,
      initial: initial,
      reference: reference,
      currency: currency,
      allowLock: allowLock,
    ),
  );
}

class _PriceOfferDialog extends StatefulWidget {
  const _PriceOfferDialog({
    required this.title,
    this.initial,
    this.reference,
    this.currency,
    this.allowLock = false,
  });

  final String title;
  final num? initial;
  final num? reference;
  final String? currency;
  final bool allowLock;

  @override
  State<_PriceOfferDialog> createState() => _PriceOfferDialogState();
}

class _PriceOfferDialogState extends State<_PriceOfferDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: _format(widget.initial, widget.currency ?? 'IDR'),
  );
  bool _lock = false;

  static final NumberFormat _thousands = NumberFormat.decimalPattern('id_ID');

  static String? _format(num? value, String currency) {
    if (value == null || value <= 0) return null;
    if (currency.toUpperCase() == 'IDR') {
      return _thousands.format(value.round());
    }
    return value.toStringAsFixed(2);
  }

  num get _value {
    final currency = (widget.currency ?? 'IDR').toUpperCase();
    if (currency == 'IDR') {
      final digits = _controller.text.replaceAll(RegExp(r'[^0-9]'), '');
      return int.tryParse(digits) ?? 0;
    }
    final normalised = _controller.text
        .replaceAll(RegExp(r'[^0-9,.]'), '')
        .replaceAll(',', '.');
    return double.tryParse(normalised) ?? 0;
  }

  void _add(num amount) {
    final next = _value + amount;
    final currency = (widget.currency ?? 'IDR').toUpperCase();
    if (currency == 'IDR') {
      _controller.text = _thousands.format(next.round());
    } else {
      _controller.text = next == next.roundToDouble()
          ? next.toStringAsFixed(0)
          : next.toStringAsFixed(2);
    }
    _controller.selection = TextSelection.collapsed(
      offset: _controller.text.length,
    );
    setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final resources = theme.resources;
    final currency = widget.currency ?? 'IDR';
    final isIdr = currency.toUpperCase() == 'IDR';
    final reference = widget.reference;
    return AppDialog(
      title: Row(
        children: [
          Icon(FluentIcons.money, size: 20, color: theme.accentColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          Tooltip(
            message: UiText.t(context, 'Tutup'),
            child: IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(FluentIcons.chrome_close, size: 16),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (reference != null && reference > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '${UiText.t(context, 'Harga saat ini')}: '
                  '${formatMoney(currency, reference)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: resources.textFillColorSecondary,
                  ),
                ),
              ),
            Semantics(
              label: '${UiText.t(context, 'Nominal')} · ${widget.title}',
              textField: true,
              child: TextBox(
                controller: _controller,
                keyboardType: isIdr
                    ? TextInputType.number
                    : const TextInputType.numberWithOptions(decimal: true),
                autofocus: true,
                enableInteractiveSelection: false,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
                inputFormatters: isIdr
                    ? [
                        FilteringTextInputFormatter.digitsOnly,
                        _ThousandsFormatter(_thousands),
                      ]
                    : [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                onChanged: (_) => setState(() {}),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                placeholder: isIdr ? '0' : '0.00',
                prefix: Padding(
                  padding: const EdgeInsets.only(left: 12, right: 6),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      currency,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: theme.accentColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final amount
                          in (isIdr
                              ? const [1000, 5000, 10000]
                              : const [1, 5, 10]))
                        Button(
                          style: ButtonStyle(
                            padding: const WidgetStatePropertyAll(
                              EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            ),
                            shape: WidgetStatePropertyAll(
                              RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                          onPressed: () => _add(amount),
                          child: Text(
                            '+${_thousands.format(amount)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: resources.textFillColorPrimary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 44,
                  height: 44,
                  child: Tooltip(
                    message: UiText.t(context, 'Kosongkan'),
                    child: IconButton(
                      onPressed: () {
                        _controller.clear();
                        setState(() {});
                      },
                      icon: const Icon(FluentIcons.clear, size: 18),
                    ),
                  ),
                ),
              ],
            ),
            if (widget.allowLock)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            UiText.t(context, 'Kunci harga'),
                            style: const TextStyle(fontSize: 13),
                          ),
                          Text(
                            UiText.t(
                              context,
                              'Pemesan tidak bisa menawar lagi setelah ini',
                            ),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: resources.textFillColorSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ToggleSwitch(
                      checked: _lock,
                      onChanged: (value) => setState(() => _lock = value),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        SizedBox(
          height: 44,
          child: OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(UiText.t(context, 'Batal')),
          ),
        ),
        SizedBox(
          height: 44,
          child: FilledButton(
            onPressed: _value <= 0
                ? null
                : () => Navigator.of(context).pop((price: _value, lock: _lock)),
            child: Text(UiText.t(context, 'Kirim')),
          ),
        ),
      ],
    );
  }
}

/// Keeps the amount grouped with thousands separators while typing.
class _ThousandsFormatter extends TextInputFormatter {
  _ThousandsFormatter(this.format);

  final NumberFormat format;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      return const TextEditingValue();
    }
    final trimmed = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final text = format.format(int.parse(trimmed));
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
