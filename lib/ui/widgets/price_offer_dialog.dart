import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../l10n/ui_text.dart';

/// Compact "offer a price" dialog with a big amount field, quick add chips and
/// an optional price-lock switch.
Future<({int? price, bool lock})?> showPriceOfferDialog(
  BuildContext context, {
  required String title,
  int? initial,
  int? reference,
  String? currency,
  bool allowLock = false,
}) {
  return showDialog<({int? price, bool lock})>(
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
  final int? initial;
  final int? reference;
  final String? currency;
  final bool allowLock;

  @override
  State<_PriceOfferDialog> createState() => _PriceOfferDialogState();
}

class _PriceOfferDialogState extends State<_PriceOfferDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: _format(widget.initial));
  bool _lock = false;

  static final NumberFormat _thousands = NumberFormat.decimalPattern('id_ID');

  static String? _format(int? value) {
    if (value == null || value <= 0) return null;
    return _thousands.format(value);
  }

  int get _value {
    final digits = _controller.text.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  void _add(int amount) {
    final next = _value + amount;
    _controller.text = _thousands.format(next);
    _controller.selection =
        TextSelection.collapsed(offset: _controller.text.length);
    setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currency = widget.currency ?? 'IDR';
    final reference = widget.reference;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 6, 0),
                child: Row(
                  children: [
                    Icon(Icons.price_change_outlined,
                        size: 20, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.title,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, size: 20),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (reference != null && reference > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '${UiText.t(context, 'Harga saat ini')}: '
                          '$currency ${_thousands.format(reference)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    TextField(
                      controller: _controller,
                      keyboardType: TextInputType.number,
                      autofocus: true,
                      textAlign: TextAlign.end,
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.w800),
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        _ThousandsFormatter(_thousands),
                      ],
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: Padding(
                          padding: const EdgeInsets.only(left: 12, right: 6),
                          child: Center(
                            widthFactor: 1,
                            child: Text(
                              currency,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: scheme.primary,
                              ),
                            ),
                          ),
                        ),
                        prefixIconConstraints:
                            const BoxConstraints(minWidth: 0, minHeight: 0),
                        hintText: '0',
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final amount in const [1000, 5000, 10000])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ActionChip(
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              labelPadding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              label: Text(
                                '+${_thousands.format(amount)}',
                                style: const TextStyle(fontSize: 11),
                              ),
                              onPressed: () => _add(amount),
                            ),
                          ),
                        const Spacer(),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: UiText.t(context, 'Hapus'),
                          onPressed: () {
                            _controller.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.backspace_outlined, size: 18),
                        ),
                      ],
                    ),
                    if (widget.allowLock)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          title: Text(
                            UiText.t(context, 'Kunci harga'),
                            style: const TextStyle(fontSize: 13),
                          ),
                          subtitle: Text(
                            UiText.t(context,
                                'Pemesan tidak bisa menawar lagi setelah ini'),
                            style: const TextStyle(fontSize: 11),
                          ),
                          value: _lock,
                          onChanged: (value) => setState(() => _lock = value),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(UiText.t(context, 'Batal')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: _value <= 0
                            ? null
                            : () => Navigator.of(context)
                                .pop((price: _value, lock: _lock)),
                        child: Text(UiText.t(context, 'Kirim')),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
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
