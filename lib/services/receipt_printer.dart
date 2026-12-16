import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../l10n/ui_text.dart';
import '../ui/common.dart';

/// Builds ESC/POS bytes for a 58 mm (32-column) Bluetooth thermal printer from
/// the same receipt data shown in the on-screen paper receipt.
Uint8List buildMarketOrderReceipt({
  required BuildContext context,
  required Map<String, dynamic> order,
  required Map<String, dynamic> provider,
  required List items,
}) {
  const width = 32;
  final bytes = <int>[];
  void add(List<int> value) => bytes.addAll(value);
  void text(String value) => add(_ascii(value).codeUnits);
  void line([String value = '']) {
    text(value);
    bytes.add(0x0A);
  }

  void align(int mode) => add([0x1B, 0x61, mode]); // 0 left, 1 center, 2 right
  void bold(bool on) => add([0x1B, 0x45, on ? 1 : 0]);
  void size({bool doubleWidth = false, bool doubleHeight = false}) {
    final n = (doubleWidth ? 0x10 : 0) | (doubleHeight ? 0x01 : 0);
    add([0x1D, 0x21, n]);
  }

  String separator() => '-' * width;
  String leftRight(String left, String right) {
    final l = _ascii(left);
    final r = _ascii(right);
    final space = width - l.length - r.length;
    if (space >= 1) return '$l${' ' * space}$r';
    final maxLeft = width - r.length - 1;
    if (maxLeft <= 0) return r;
    return '${l.substring(0, maxLeft)} $r';
  }

  List<String> wrap(String value, int maxWidth) {
    final clean = _ascii(value).trim();
    if (clean.isEmpty) return const [];
    final out = <String>[];
    for (final paragraph in clean.split('\n')) {
      var current = '';
      for (final word in paragraph.split(RegExp(r'\s+'))) {
        if (word.isEmpty) continue;
        if (current.isEmpty) {
          if (word.length <= maxWidth) {
            current = word;
          } else {
            for (var i = 0; i < word.length; i += maxWidth) {
              final end = (i + maxWidth < word.length)
                  ? i + maxWidth
                  : word.length;
              out.add(word.substring(i, end));
            }
          }
        } else if (current.length + 1 + word.length <= maxWidth) {
          current = '$current $word';
        } else {
          out.add(current);
          current = '';
          if (word.length <= maxWidth) {
            current = word;
          } else {
            for (var i = 0; i < word.length; i += maxWidth) {
              final end =
                  (i + maxWidth < word.length) ? i + maxWidth : word.length;
              out.add(word.substring(i, end));
            }
          }
        }
      }
      if (current.isNotEmpty) out.add(current);
    }
    return out;
  }

  final providerName = '${provider['display_name'] ?? ''}'.trim();
  final handle = '${provider['handle'] ?? ''}'.trim();
  final code = '${order['code'] ?? ''}'.trim();
  final statusLabel = orderStatusLabel('${order['status'] ?? ''}');
  final paymentMethod =
      '${order['payment_method'] ?? 'cash'}' == 'cash' ? 'TUNAI' : 'TRANSFER';
  final paymentStatus = _paymentStatusLabel(context, order['payment_status']);
  final currency = '${order['currency'] ?? 'IDR'}';

  final storedSubtotal = (order['subtotal'] as num?) ?? 0;
  var originalSubtotal = 0.0;
  for (final item in items) {
    if (item is! Map) continue;
    final qty = (item['quantity'] as num?) ?? 0;
    final price = (item['price'] as num?) ?? 0;
    final original = (item['original_price'] as num?) ?? price;
    originalSubtotal += original * qty;
  }
  if (originalSubtotal < storedSubtotal) {
    originalSubtotal = storedSubtotal.toDouble();
  }
  final itemDiscount = originalSubtotal - storedSubtotal;
  final voucherDiscount = (order['discount_total'] as num?) ?? 0;

  // ESC @ initialize
  add([0x1B, 0x40]);

  // Header
  align(1);
  if (providerName.isNotEmpty) {
    bold(true);
    size(doubleWidth: true, doubleHeight: true);
    for (final part in wrap(providerName.toUpperCase(), 16)) {
      line(part);
    }
    size();
    bold(false);
  }
  if (handle.isNotEmpty) line('@$handle');
  line(UiText.t(context, 'Struk pesanan').toUpperCase());
  line();

  // Order meta
  align(0);
  line(separator());
  final codeLines = wrap(code, width - 12);
  if (codeLines.isNotEmpty) {
    line('KODE ORDER  : ${codeLines.first}');
    for (final extra in codeLines.skip(1)) {
      line('              $extra');
    }
  }
  for (final part in wrap(
    UiText.t(context, 'Dibuat {0}', [formatWhen(order['created_at'])]),
    width,
  )) {
    line(part);
  }
  line('STATUS      : ${_ascii(statusLabel).toUpperCase()}');
  line(separator());

  // Items
  for (final item in items) {
    if (item is! Map) continue;
    final qty = (item['quantity'] as num?) ?? 0;
    final unitPrice = (item['price'] as num?) ?? 0;
    final lineTotal = (item['subtotal'] as num?) ?? unitPrice * qty;
    final priceText = formatMoney(currency, lineTotal);
    final name = '${item['name'] ?? ''}'.trim();
    final itemLines = wrap('${qty}x $name', width - priceText.length - 1);
    if (itemLines.isEmpty) {
      line(leftRight('${qty}x', priceText));
    } else {
      line(leftRight(itemLines.first, priceText));
      for (final extra in itemLines.skip(1)) {
        line('   $extra');
      }
    }
    final options = '${item['options_text'] ?? ''}'.trim();
    if (options.isNotEmpty) {
      for (final part in wrap(options, width - 3)) {
        line('   $part');
      }
    }
  }
  line(separator());

  // Totals
  if (itemDiscount > 0.005 || voucherDiscount > 0.005) {
    line(leftRight(
      UiText.t(context, 'Subtotal').toUpperCase(),
      formatMoney(currency, originalSubtotal),
    ));
    if (itemDiscount > 0.005) {
      line(leftRight(
        UiText.t(context, 'Diskon').toUpperCase(),
        '-${formatMoney(currency, itemDiscount)}',
      ));
    }
    if (voucherDiscount > 0.005) {
      line(leftRight(
        UiText.t(context, 'Voucher').toUpperCase(),
        '-${formatMoney(currency, voucherDiscount)}',
      ));
    }
  } else {
    line(leftRight(
      UiText.t(context, 'Subtotal').toUpperCase(),
      formatMoney(currency, storedSubtotal),
    ));
  }
  final deliveryFee = (order['delivery_fee'] as num?) ?? 0;
  if (deliveryFee > 0) {
    line(leftRight(
      UiText.t(context, 'Ongkir').toUpperCase(),
      formatMoney(currency, deliveryFee),
    ));
  }
  bold(true);
  size(doubleHeight: true);
  line(leftRight(
    UiText.t(context, 'Total').toUpperCase(),
    formatMoney(currency, (order['total'] as num?) ?? 0),
  ));
  size();
  bold(false);
  line(separator());

  // Payment
  line(leftRight('PEMBAYARAN', paymentMethod));
  line(leftRight('STATUS BAYAR', paymentStatus.toUpperCase()));
  line();
  line(separator());
  align(1);
  line(code);
  line();

  // Feed and cut (partial cut; ignored by printers without a cutter).
  add([0x1B, 0x64, 0x04]);
  add([0x1D, 0x56, 0x42, 0x00]);
  return Uint8List.fromList(bytes);
}

String _paymentStatusLabel(BuildContext context, dynamic rawStatus) {
  final status = '${rawStatus ?? 'unpaid'}';
  return switch (status) {
    'paid' => UiText.t(context, 'Lunas'),
    'unpaid' => UiText.t(context, 'Belum dibayar'),
    'failed' => UiText.t(context, 'Gagal'),
    'refunded' => UiText.t(context, 'Dikembalikan'),
    _ => status,
  };
}

/// Transliterates common Latin accents and replaces unsupported glyphs with
/// safe ASCII so ESC/POS code pages print cleanly.
String _ascii(String input) {
  const replacements = <String, String>{
    'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a',
    'À': 'A', 'Á': 'A', 'Â': 'A', 'Ã': 'A', 'Ä': 'A', 'Å': 'A',
    'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
    'È': 'E', 'É': 'E', 'Ê': 'E', 'Ë': 'E',
    'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
    'Ì': 'I', 'Í': 'I', 'Î': 'I', 'Ï': 'I',
    'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
    'Ò': 'O', 'Ó': 'O', 'Ô': 'O', 'Õ': 'O', 'Ö': 'O',
    'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
    'Ù': 'U', 'Ú': 'U', 'Û': 'U', 'Ü': 'U',
    'ñ': 'n', 'Ñ': 'N', 'ç': 'c', 'Ç': 'C', 'ß': 'ss',
    'ý': 'y', 'ÿ': 'y', 'Ý': 'Y',
    '’': "'", '‘': "'", '“': '"', '”': '"',
    '–': '-', '—': '-', '•': '-', '×': 'x', '…': '...',
  };
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    if (rune == 0x0A) {
      buffer.write('\n');
      continue;
    }
    if (rune >= 0x20 && rune <= 0x7E) {
      buffer.writeCharCode(rune);
      continue;
    }
    final ch = String.fromCharCode(rune);
    final mapped = replacements[ch];
    if (mapped != null) {
      buffer.write(mapped);
    } else {
      buffer.write('?');
    }
  }
  return buffer.toString();
}
