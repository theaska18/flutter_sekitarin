import 'dart:convert';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:intl/intl.dart';

import '../core/api_exception.dart';
import '../l10n/generated/app_localizations.dart';
import '../l10n/ui_text.dart';
import './theme.dart';
import './widgets/fluent/app_messenger.dart';

String accountName(Map<String, dynamic>? account) {
  if (account == null) return 'Akun';
  return '${account['display_name'] ?? account['handle'] ?? 'Akun'}';
}

String peerName(Map<String, dynamic> conversation) {
  final title = conversation['title'];
  if (conversation['type'] == 'group' && title != null && '$title'.isNotEmpty) {
    return '$title';
  }
  final peer = conversation['peer'];
  if (peer is Map && peer['display_name'] != null) {
    return '${peer['display_name']}';
  }
  if (title != null && '$title'.isNotEmpty) return '$title';
  return 'Percakapan';
}

IconData typeIcon(String? type) {
  switch (type) {
    case 'warung':
      return FluentIcons.shop;
    case 'restoran':
      return FluentIcons.eat_drink;
    case 'tambal_ban':
      return FluentIcons.repair;
    case 'driver_motor':
      return FluentIcons.car;
    case 'driver_mobil':
      return FluentIcons.car;
    case 'kurir_makanan':
      return FluentIcons.delivery_truck;
    case 'terapis':
      return FluentIcons.health;
    case 'jasa_panggilan':
      return FluentIcons.home;
    case 'jasa_umum':
      return FluentIcons.repair;
    case 'apotek':
      return FluentIcons.pill;
    case 'klinik':
      return FluentIcons.medical;
    case 'laundry':
      return FluentIcons.shop;
    case 'salon':
      return FluentIcons.cut;
    case 'katering':
      return FluentIcons.cake;
    case 'teknisi':
      return FluentIcons.lightning_bolt;
    case 'cuci_kendaraan':
      return FluentIcons.car;
    case 'bengkel':
      return FluentIcons.repair;
    case 'petshop':
      return FluentIcons.cat;
    case 'kurir_barang':
      return FluentIcons.delivery_truck;
    default:
      return FluentIcons.contact;
  }
}

Color typeColor(BuildContext context, String? type) {
  switch (type) {
    case 'driver_motor':
    case 'driver_mobil':
      return context.sekitar.info;
    case 'warung':
    case 'restoran':
      return context.sekitar.warning;
    case 'tambal_ban':
    case 'jasa_umum':
      return context.sekitar.accent;
    case 'terapis':
      return context.sekitar.accent;
    case 'jasa_panggilan':
      return context.sekitar.info;
    case 'kurir_makanan':
    case 'kurir_barang':
      return context.sekitar.successText;
    case 'apotek':
    case 'klinik':
      return context.sekitar.danger;
    case 'laundry':
    case 'cuci_kendaraan':
      return context.sekitar.info;
    case 'salon':
    case 'petshop':
      return context.sekitar.accent;
    case 'katering':
      return context.sekitar.warning;
    case 'teknisi':
    case 'bengkel':
      return context.sekitar.accent;
    default:
      return context.sekitar.info;
  }
}

String timeRemaining(dynamic iso) {
  if (iso == null) return '';
  final parsed = DateTime.tryParse('$iso')?.toLocal();
  if (parsed == null) return '';
  final diff = parsed.difference(DateTime.now());
  if (diff.isNegative || diff.inSeconds <= 0)
    return UiText.global('Kedaluwarsa');
  final hours = diff.inHours.toString().padLeft(2, '0');
  final minutes = (diff.inMinutes % 60).toString().padLeft(2, '0');
  final seconds = (diff.inSeconds % 60).toString().padLeft(2, '0');
  return UiText.global('Sisa {0}', ['$hours:$minutes:$seconds']);
}

/// Coarse remaining time without the "Sisa" prefix ("21 j", "43 mnt").
String timeRemainingValue(dynamic iso) {
  if (iso == null) return '';
  final parsed = DateTime.tryParse('$iso')?.toLocal();
  if (parsed == null) return '';
  final diff = parsed.difference(DateTime.now());
  if (diff.isNegative || diff.inMinutes < 1) {
    return UiText.global('{0} mnt', ['1']);
  }
  if (diff.inHours < 1) {
    return UiText.global('{0} mnt', ['${diff.inMinutes}']);
  }
  if (diff.inDays < 1) {
    return UiText.global('{0} j', ['${diff.inHours}']);
  }
  return UiText.global('{0} h', ['${diff.inDays}']);
}

/// Coarse remaining time (no seconds) for long deadlines such as a business
/// activation window: "Sisa 21 j", "Sisa 43 mnt", "Sisa 2 h".
String timeRemainingShort(dynamic iso) {
  if (iso == null) return '';
  final parsed = DateTime.tryParse('$iso')?.toLocal();
  if (parsed == null) return '';
  final diff = parsed.difference(DateTime.now());
  if (diff.isNegative || diff.inMinutes < 1) {
    return UiText.global('Sisa {0}', [UiText.global('{0} mnt', ['1'])]);
  }
  if (diff.inHours < 1) {
    return UiText.global(
      'Sisa {0}',
      [UiText.global('{0} mnt', ['${diff.inMinutes}'])],
    );
  }
  if (diff.inDays < 1) {
    return UiText.global(
      'Sisa {0}',
      [UiText.global('{0} j', ['${diff.inHours}'])],
    );
  }
  return UiText.global(
    'Sisa {0}',
    [UiText.global('{0} h', ['${diff.inDays}'])],
  );
}

String timeAgoShort(dynamic iso) {
  final parsed = DateTime.tryParse('$iso')?.toLocal();
  if (parsed == null) return '';
  final diff = DateTime.now().difference(parsed);
  if (diff.isNegative || diff.inMinutes < 1) {
    return UiText.global('baru saja');
  }
  if (diff.inMinutes < 60) {
    return UiText.global('{0} mnt', ['${diff.inMinutes}']);
  }
  if (diff.inHours < 24) {
    return UiText.global('{0} j', ['${diff.inHours}']);
  }
  if (diff.inDays < 30) {
    return UiText.global('{0} h', ['${diff.inDays}']);
  }
  if (diff.inDays < 365) {
    return UiText.global('{0} bln', ['${diff.inDays ~/ 30}']);
  }
  return UiText.global('{0} th', ['${diff.inDays ~/ 365}']);
}

String timeAgo(dynamic iso) {
  if (iso == null) return '';
  final parsed = DateTime.tryParse('$iso')?.toLocal();
  if (parsed == null) return '';
  final diff = DateTime.now().difference(parsed);
  if (diff.isNegative || diff.inMinutes < 1) return UiText.global('baru saja');
  if (diff.inMinutes < 60)
    return UiText.global('{0} menit lalu', ['${diff.inMinutes}']);
  if (diff.inHours < 24)
    return UiText.global('{0} jam lalu', ['${diff.inHours}']);
  if (diff.inDays < 7)
    return UiText.global('{0} hari lalu', ['${diff.inDays}']);
  if (diff.inDays < 30) {
    return UiText.global('{0} minggu lalu', ['${diff.inDays ~/ 7}']);
  }
  if (diff.inDays < 365) {
    return UiText.global('{0} bulan lalu', ['${diff.inDays ~/ 30}']);
  }
  return UiText.global('{0} tahun lalu', ['${diff.inDays ~/ 365}']);
}

const _indonesianMonths = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

/// Sticky chat date label: "27 November", or "27 November 2025" when the
/// date is not in the current year.
String chatDateLabel(dynamic iso) {
  final parsed = DateTime.tryParse('$iso')?.toLocal();
  if (parsed == null) return '';
  final month = UiText.global(_indonesianMonths[parsed.month - 1]);
  final label = '${parsed.day} $month';
  return parsed.year == DateTime.now().year ? label : '$label ${parsed.year}';
}

/// Message time: relative while under 60 minutes, then the wall clock
/// ("02:30"). The date is provided by the sticky day header.
String chatMessageTime(dynamic iso) {
  if (iso == null) return '';
  final parsed = DateTime.tryParse('$iso')?.toLocal();
  if (parsed == null) return '';
  final diff = DateTime.now().difference(parsed);
  if (!diff.isNegative && diff.inMinutes < 60) return timeAgo(iso);
  return DateFormat('HH:mm').format(parsed);
}

/// Human-readable distance for nearby posts: "850 m" or "1,2 km".
/// Encodes normalized voice-note amplitude samples (0..1) into a compact
/// waveform string stored in the message body ("wv:1,4,9,...").
String encodeVoiceWaveform(List<double> samples, {int bars = 28}) {
  if (samples.isEmpty) return '';
  final result = <int>[];
  for (var i = 0; i < bars; i++) {
    final start = (i * samples.length / bars).floor();
    final end = (((i + 1) * samples.length / bars).ceil())
        .clamp(start + 1, samples.length);
    var peak = 0.0;
    for (var j = start; j < end && j < samples.length; j++) {
      if (samples[j] > peak) peak = samples[j];
    }
    result.add((peak.clamp(0.0, 1.0) * 9).round().clamp(1, 9));
  }
  return 'wv:${result.join(',')}';
}

/// Parses the waveform stored by [encodeVoiceWaveform]; returns an empty list
/// for ordinary text bodies (older voice notes have no waveform).
List<int> decodeVoiceWaveform(String? body) {
  final text = '${body ?? ''}'.trim();
  if (!text.startsWith('wv:')) return const [];
  final parts = text.substring(3).split(',');
  final bars = <int>[];
  for (final part in parts) {
    final value = int.tryParse(part.trim());
    if (value == null) return const [];
    bars.add(value.clamp(1, 9));
  }
  return bars.length >= 4 ? bars : const [];
}

/// OSRM has no traffic data, so its duration is only the free-flow driving
/// time. Clamp it to a realistic cruising speed and add the delays a real
/// trip in Indonesia hits: traffic lights/junctions, urban density and the
/// time-of-day congestion (morning and evening rush hours).
double realisticRouteSeconds(double meters, double routerSeconds) {
  if (meters <= 0) return routerSeconds;
  final km = meters / 1000;
  final capKmh = km <= 3
      ? 20.0
      : km <= 10
          ? 28.0
          : km <= 25
              ? 36.0
              : 46.0;
  final cruising = meters / (capKmh * 1000 / 3600);
  // Roughly one stop every ~65 m: lights, junctions and pedestrian crossings.
  final junctions = km * 15.0;
  final base = math.max(routerSeconds, cruising) + junctions;

  final now = DateTime.now();
  final hour = now.hour + now.minute / 60;
  final double traffic;
  if (hour >= 6 && hour < 9) {
    traffic = 1.30; // pagi berangkat kerja/sekolah
  } else if (hour >= 9 && hour < 11) {
    traffic = 1.10;
  } else if (hour >= 11 && hour < 16) {
    traffic = 1.18; // siang, banyak kendaraan niaga
  } else if (hour >= 16 && hour < 19.5) {
    traffic = 1.40; // jam pulang kerja
  } else if (hour >= 19.5 && hour < 22) {
    traffic = 1.12;
  } else {
    traffic = 1.0; // malam
  }
  return base * 1.06 * traffic;
}

/// Traffic condition used for the ETA estimate (time-of-day congestion).
/// Returns 0 = lancar, 1 = ramai, 2 = padat.
int trafficLevel([DateTime? at]) {
  final now = at ?? DateTime.now();
  final hour = now.hour + now.minute / 60;
  if ((hour >= 6 && hour < 9) || (hour >= 16 && hour < 19.5)) return 2;
  if ((hour >= 9 && hour < 11) || (hour >= 11 && hour < 16)) return 1;
  if (hour >= 19.5 && hour < 22) return 1;
  return 0;
}

double trafficFactor([DateTime? at]) {
  final level = trafficLevel(at);
  if (level == 2) return 1.35;
  if (level == 1) return 1.15;
  return 1.0;
}

String formatDistance(dynamic meters) {
  final value = meters is num ? meters.toDouble() : double.tryParse('$meters');
  if (value == null || value <= 0) return '';
  if (value >= 1000) {
    final km = NumberFormat('0.0', UiText.languageCode).format(value / 1000);
    return '$km km';
  }
  return '${value.round()} m';
}

/// Countdown for the 5 minute order negotiation window: "04:59".
String negotiationCountdown(dynamic iso) {
  final end = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (end == null) return '';
  final diff = end.difference(DateTime.now());
  if (diff.isNegative) return '00:00';
  final minutes = diff.inMinutes.toString().padLeft(2, '0');
  final seconds = (diff.inSeconds % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

String formatWhen(dynamic iso) {
  if (iso == null) return '';
  final parsed = DateTime.tryParse('$iso')?.toLocal();
  if (parsed == null) return '';
  return DateFormat('d MMM HH:mm', UiText.languageCode).format(parsed);
}

/// Decodes the JSON body attached to order/order_action chat messages.
Map<String, dynamic> decodeOrderMessageBody(dynamic body) {
  if (body is Map) return Map<String, dynamic>.from(body);
  final raw = '$body'.trim();
  if (raw.isEmpty) return <String, dynamic>{};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
  } catch (_) {}
  return <String, dynamic>{};
}

/// Localized call-history bubble title (kind + direction from the viewer).
String callLogTitle(
  String Function(String) tr,
  Map<String, dynamic> data, {
  required bool outgoing,
}) {
  final video = '${data['call_kind'] ?? ''}' == 'video';
  if (video) {
    return tr(outgoing ? 'Panggilan video keluar' : 'Panggilan video masuk');
  }
  return tr(outgoing ? 'Panggilan suara keluar' : 'Panggilan suara masuk');
}

/// Formats a connected call duration like "2 mnt 05 dtk" / "45 dtk".
String callLogDurationText(String Function(String) tr, int seconds) {
  final total = seconds < 0 ? 0 : seconds;
  final minutes = total ~/ 60;
  final rest = total % 60;
  if (minutes <= 0) {
    return tr('{0} dtk').replaceAll('{0}', '$rest');
  }
  return tr('{0} mnt {1} dtk')
      .replaceAll('{0}', '$minutes')
      .replaceAll('{1}', rest.toString().padLeft(2, '0'));
}

String callLogStatusText(
  String Function(String) tr,
  Map<String, dynamic> data, {
  required bool outgoing,
}) {
  switch ('${data['status'] ?? ''}') {
    case 'ended':
      final seconds = (data['duration_seconds'] as num?)?.toInt() ?? 0;
      return callLogDurationText(tr, seconds);
    case 'declined':
      return tr('Ditolak');
    case 'canceled':
      return outgoing ? tr('Dibatalkan') : tr('Tidak dijawab');
    case 'missed':
      return tr('Tidak dijawab');
    default:
      return tr('Tidak dijawab');
  }
}

bool callLogIsMissed(
  Map<String, dynamic> data, {
  required bool outgoing,
}) {
  final status = '${data['status'] ?? ''}';
  if (status == 'missed' || status == 'declined') return true;
  return status == 'canceled' && !outgoing;
}

String callMessagePreview(
  String Function(String) tr,
  Map<String, dynamic> data,
) {
  final video = '${data['call_kind'] ?? ''}' == 'video';
  final kind = tr(video ? 'Panggilan video' : 'Panggilan suara');
  switch ('${data['status'] ?? ''}') {
    case 'ended':
      final seconds = (data['duration_seconds'] as num?)?.toInt() ?? 0;
      return '$kind · ${callLogDurationText(tr, seconds)}';
    case 'declined':
      return '$kind · ${tr('Ditolak')}';
    case 'canceled':
      return '$kind · ${tr('Dibatalkan')}';
    default:
      return '$kind · ${tr('Tidak dijawab')}';
  }
}

/// Localized label for a driver-order action chat message.
String orderActionText(
  String Function(String) tr,
  Map<String, dynamic> data,
) {
  final action = '${data['action'] ?? ''}';
  final amount = formatMoney(
    '${data['currency'] ?? 'IDR'}',
    (data['amount'] as num?) ?? 0,
  );
  final code = '${data['code'] ?? ''}'.trim();
  String withCode(String text) =>
      code.isEmpty ? text : '$code · $text';
  switch (action) {
    case 'offer':
      final locked = data['locked'] == true;
      return withCode([
        tr('Penawaran driver'),
        amount,
        if (locked) tr('Harga dikunci'),
      ].join(' · '));
    case 'counter':
      return withCode('${tr('Tawar balik')} · $amount');
    case 'accept':
      if ('${data['kind'] ?? ''}' == 'market') {
        return withCode(tr('Penjual menerima pesananmu'));
      }
      return withCode(tr('Driver menyetujui dan akan menjemputmu'));
    case 'request_cancel':
      return tr('Minta batal');
    case 'cancel_rejected':
      return tr('Disetujui');
    case 'cancel':
      final rawReason = '${data['reason'] ?? ''}'.trim();
      final reason = switch (rawReason) {
        'requester_cancelled' => tr('Dibatalkan pemesan'),
        'driver_cancelled' => tr('Dibatalkan driver'),
        'destination_report' => tr('Tujuan tidak sesuai'),
        'out_of_stock' => tr('Stok habis'),
        'closed' => tr('Toko tutup'),
        'busy' => tr('Sedang sibuk'),
        'too_far' => tr('Terlalu jauh'),
        'timeout' => tr('Order kedaluwarsa'),
        _ => rawReason,
      };
      final base = code.isEmpty
          ? tr('Order dibatalkan')
          : tr('{0} dibatalkan').replaceAll('{0}', code);
      return reason.isEmpty
          ? base
          : '$base\n${tr('Alasan pembatalan')}: $reason';
    case 'finish':
      return withCode(tr('Order selesai'));
    case 'payment':
      if ('${data['payment_status'] ?? ''}' != 'paid') {
        return tr('Belum dibayar');
      }
      final channel = '${data['channel'] ?? ''}'.trim().toLowerCase();
      if (channel == 'cash') return withCode(tr('Tunai lunas'));
      if (channel.isNotEmpty) {
        final name = paymentChannelName(channel.toUpperCase());
        return withCode(tr('Transfer {0} lunas').replaceAll('{0}', name));
      }
      return withCode(tr('Pembayaran diterima'));
    case 'rate':
      return '${tr('Beri penilaian')} · ${data['rating'] ?? ''}★';
    case 'phase':
      return withCode(
        '${data['phase'] ?? ''}' == 'delivering'
            ? tr('Driver mengantarmu')
            : tr('Driver menjemputmu'),
      );
    case 'pickup':
      return withCode(tr('Driver menjemputmu'));
    case 'delivering':
      return withCode(tr('Driver mengantarmu'));
    case 'progress':
      return withCode(tr('Pesanan sedang diproses'));
    case 'deliver':
      return withCode(tr('Pesanan sedang diantar'));
    case 'courier':
      final name = '${data['courier_name'] ?? ''}'.trim();
      final plate = '${data['courier_plate'] ?? ''}'.trim();
      final who = [
        if (name.isNotEmpty) name,
        if (plate.isNotEmpty) plate,
      ].join(' · ');
      final stage = '${data['stage'] ?? ''}';
      final label = switch (stage) {
        'assigned' => tr('Kurir ditugaskan'),
        'pickup' => tr('Kurir menuju lokasi'),
        'picked' => tr('Pesanan diambil kurir'),
        'delivering' => tr('Kurir mengantar pesanan'),
        'done' => tr('Pesanan tiba di tujuan'),
        'cancelled' => tr('Kurir membatalkan'),
        _ => tr('Kurir'),
      };
      return withCode(who.isEmpty ? label : '$label: $who');
    case 'picked':
      return withCode(
        '${data['job_kind'] ?? 'ride'}' == 'delivery'
            ? tr('Sudah diambil')
            : tr('Sudah dijemput'),
      );
    case 'destination_report':
      final reason = '${data['reason'] ?? ''}'.trim();
      final base = code.isEmpty
          ? tr('Tujuan tidak sesuai')
          : '${tr('Tujuan tidak sesuai')} · $code';
      return reason.isEmpty ? base : '$base\n${tr('Alasan pembatalan')}: $reason';
    case 'expired':
      return code.isEmpty
          ? tr('Order kedaluwarsa')
          : tr('{0} kedaluwarsa').replaceAll('{0}', code);
    default:
      return tr('Order');
  }
}

/// Parses a shared contact card stored as text (`👤 Name\n@handle`).
/// Returns `{name, handle}` without the leading `@`, or null for normal text.
Map<String, String>? parseContactCardBody(String body) {
  final lines = body
      .trim()
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
  if (lines.length != 2 || !lines.first.startsWith('👤 ')) return null;
  final name = lines.first.substring('👤 '.length).trim();
  if (!lines.last.startsWith('@')) return null;
  final handle = lines.last.substring(1).trim();
  if (name.isEmpty || handle.isEmpty) return null;
  if (name.length > 120 || handle.length > 60) return null;
  return {'name': name, 'handle': handle};
}

String messagePreview(Map<String, dynamic>? message) {
  if (message == null) return UiText.global('Belum ada pesan');
  if (message['deleted_at'] != null) return UiText.global('Pesan ini dihapus');
  final type = '${message['type'] ?? 'text'}';
  switch (type) {
    case 'image':
      return UiText.global('Foto');
    case 'file':
      return UiText.global('File');
    case 'audio':
      return UiText.global('Voice note');
    case 'location':
      return UiText.global('Lokasi');
    case 'poll':
      final poll = message['poll'];
      final question =
          poll is Map ? '${poll['question'] ?? ''}'.trim() : '';
      return question.isEmpty ? UiText.global('Poll') : question;
    case 'broadcast_order':
      return UiText.global('Order driver otomatis');
    case 'order':
      final data = decodeOrderMessageBody(message['body']);
      final amount = (data['amount'] as num?) ?? 0;
      final code = '${data['code'] ?? ''}'.trim();
      final prefix = code.isEmpty ? UiText.global('Order') : code;
      return amount > 0
          ? '$prefix · ${formatMoney('${data['currency'] ?? 'IDR'}', amount)}'
          : prefix;
    case 'order_action':
      return orderActionText(UiText.global,
          decodeOrderMessageBody(message['body']));
    case 'call':
      return callMessagePreview(
          UiText.global, decodeOrderMessageBody(message['body']));
    default:
      final body = '${message['body'] ?? ''}';
      if (body.startsWith('e2ee:v1:')) {
        return UiText.global('Pesan terenkripsi');
      }
      if (body.startsWith('sticker:')) return body.substring(8);
      if (body.startsWith('gif:')) return 'GIF';
      if (body.trimLeft().startsWith('```')) return UiText.global('Kode');
      final contact = parseContactCardBody(body);
      if (contact != null) {
        return '${UiText.global('Kontak')}: ${contact['name']}';
      }
      return body;
  }
}

IconData? messagePreviewIcon(Map<String, dynamic>? message) {
  if (message == null || message['deleted_at'] != null) return null;
  switch ('${message['type'] ?? 'text'}') {
    case 'image':
      return FluentIcons.photo;
    case 'file':
      return FluentIcons.attach;
    case 'audio':
      return FluentIcons.microphone;
    case 'location':
      return FluentIcons.location;
    case 'poll':
      return FluentIcons.poll_results;
    case 'broadcast_order':
      return FluentIcons.taxi;
    case 'order':
    case 'order_action':
      return FluentIcons.receipt_check;
    case 'call':
      final data = decodeOrderMessageBody(message['body']);
      return '${data['call_kind'] ?? ''}' == 'video'
          ? FluentIcons.video
          : FluentIcons.phone;
    default:
      if (parseContactCardBody('${message['body'] ?? ''}') != null) {
        return FluentIcons.contact;
      }
      return null;
  }
}

String rupiah(num value) => formatMoney('IDR', value);

/// Money text that follows the app language for non-rupiah currencies.
///
/// Rupiah always uses the Indonesian convention (`Rp 42.000`, no decimals),
/// while other currencies use the locale's grouping/decimals and symbol, e.g.
/// `en` + USD → `$1,234.50`, `de` + EUR → `1.234,50 €`.
String formatMoney(String? currency, num? value, {String? locale}) {
  final code = (currency ?? 'IDR').trim().toUpperCase();
  final amount = value ?? 0;
  final language = locale ?? UiText.languageCode;
  final isRupiah = code.isEmpty || code == 'IDR' || code == 'RP';
  if (isRupiah) {
    try {
      return NumberFormat.currency(
        locale: 'id_ID',
        symbol: 'Rp ',
        decimalDigits: 0,
      ).format(amount);
    } catch (_) {
      final digits = NumberFormat.decimalPattern('id').format(amount.round().abs());
      return 'Rp ${amount < 0 ? '-' : ''}$digits';
    }
  }
  try {
    return NumberFormat.simpleCurrency(locale: language, name: code)
        .format(amount);
  } catch (_) {
    final digits = NumberFormat.decimalPattern('id').format(amount.round().abs());
    return '$code ${amount < 0 ? '-' : ''}$digits';
  }
}

String normalizeUsername(String value) {
  return value.trim().toLowerCase().replaceFirst(RegExp(r'^@+'), '');
}

bool validUsername(String value) {
  return RegExp(r'^[a-z0-9._]{3,40}$').hasMatch(normalizeUsername(value));
}

String paymentChannelName(String code) {
  switch (code.trim().toUpperCase()) {
    case 'BC':
      return 'BCA VA';
    case 'OV':
      return 'OVO';
    case 'DA':
      return 'DANA';
    case 'SP':
      return 'ShopeePay';
    case 'LA':
      return 'LinkAja';
    case 'NQ':
      return 'Nobu QRIS';
    default:
      return code.trim();
  }
}

String orderStatusLabel(String? status) {
  switch (status) {
    case 'pending':
      return UiText.global('Menunggu');
    case 'accepted':
      return UiText.global('Diterima');
    case 'in_progress':
      return UiText.global('Diproses');
    case 'delivering':
      return UiText.global('Diantar');
    case 'completed':
      return UiText.global('Selesai');
    case 'cancelled':
      return UiText.global('Dibatalkan');
    default:
      return UiText.global('Status');
  }
}

Color orderStatusColor(BuildContext context, String? status) {
  switch (status) {
    case 'pending':
      return context.sekitar.warning;
    case 'accepted':
      return context.sekitar.info;
    case 'in_progress':
    case 'delivering':
      return context.sekitar.accent;
    case 'completed':
      return context.sekitar.successText;
    case 'cancelled':
      return context.sekitar.danger;
    default:
      return context.sekitar.muted;
  }
}

String orderTypeLabel(String? type) {
  switch (type) {
    case 'food':
      return UiText.global('Makanan');
    case 'ride':
      return UiText.global('Ojek / Ride');
    case 'service':
      return UiText.global('Jasa');
    default:
      return UiText.global('Order');
  }
}

String orderTypeForAccount(String? typeCode) {
  switch (typeCode) {
    case 'warung':
    case 'restoran':
      return 'food';
    case 'driver_motor':
    case 'driver_mobil':
    case 'kurir_makanan':
      return 'ride';
    default:
      return 'service';
  }
}

/// Turns an API/network error into a message in the app language. Server
/// messages are Indonesian today, so known error codes map to localized text
/// and unknown codes fall back to the server message.
String apiErrorMessage(BuildContext context, Object error) {
  final l10n = AppLocalizations.of(context);
  if (error is ApiException) {
    switch (error.code) {
      case 'network_error':
        return l10n.apiErrorNetwork;
      case 'timeout':
        return l10n.apiErrorTimeout;
      case 'tls_error':
        return l10n.apiErrorTls;
      case 'unauthorized':
        return l10n.apiErrorUnauthorized;
      case 'forbidden':
        return l10n.apiErrorForbidden;
      case 'not_found':
        return l10n.apiErrorNotFound;
      case 'conflict':
        return l10n.apiErrorConflict;
      case 'busy':
        return l10n.apiErrorBusy;
      case 'validation_error':
      case 'unprocessable':
        return l10n.apiErrorValidation;
      case 'rate_limited':
      case 'too_many_requests':
        return l10n.apiErrorRateLimited;
      case 'server_error':
      case 'internal_error':
        return l10n.apiErrorServer;
      case 'upload_failed':
        return l10n.apiErrorUpload;
      case 'prepaid_required':
        return l10n.apiErrorPrepaid;
      case 'payment_required':
        return l10n.apiErrorPaymentRequired;
    }
    if (error.code.startsWith('http_5')) return l10n.apiErrorServer;
    final message = error.message.trim();
    return message.isEmpty ? l10n.apiErrorGeneric : message;
  }
  final text = '$error'.trim();
  return text.isEmpty ? l10n.apiErrorGeneric : text;
}

void showErrorSnack(BuildContext context, Object error) {
  showAppToast(context, apiErrorMessage(context, error), error: true);
}

/// Centers page content and caps its width on tablets so lists keep a
/// comfortable reading width in portrait and landscape.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({super.key, required this.child, this.maxWidth = 720});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// The price currently on the table for a chat order. The last offer decides
/// whether the requester or driver price is the active one.
num? currentOrderPrice(Object? order) {
  if (order is! Map) return null;
  final driver = order['driver_price'] as num?;
  final requester = order['requester_price'] as num?;
  final lastBy = '${order['last_offer_by'] ?? ''}';
  if (lastBy == 'driver') return driver ?? requester;
  if (lastBy == 'requester') return requester ?? driver;
  return driver ?? requester;
}

/// Status label for an automatic driver job. Ride jobs pick up a passenger,
/// delivery jobs pick up goods, so wording differs.
String broadcastStatusLabel(
  BuildContext context,
  Map<String, dynamic> job,
) {
  final status = '${job['status'] ?? ''}';
  final ride = '${job['kind'] ?? 'ride'}' != 'delivery';
  return switch (status) {
    'mencari' => UiText.t(context, 'Mencari driver'),
    'ditahan' => UiText.t(context, 'Ditahan'),
    'ditugaskan' =>
      UiText.t(context, ride ? 'Sedang dijemput' : 'Menuju lokasi'),
    'menuju_pickup' =>
      UiText.t(context, ride ? 'Sedang dijemput' : 'Menuju lokasi'),
    'diambil' => UiText.t(context, ride ? 'Sudah dijemput' : 'Sudah diambil'),
    'mengantar' =>
      UiText.t(context, ride ? 'Dalam perjalanan' : 'Mengantar'),
    'selesai' => UiText.t(context, 'Selesai'),
    'kedaluwarsa' => UiText.t(context, 'Tidak ada driver'),
    _ => UiText.t(context, 'Dibatalkan'),
  };
}


/// Adaptive warning panel colours that stay legible in light and dark themes.
({Color bg, Color border, Color icon, Color title, Color body}) warningTone(
  BuildContext context,
) {
  return (
    bg: context.sekitar.warningContainer,
    border: context.sekitar.warningBorder,
    icon: context.sekitar.warningIcon,
    title: context.sekitar.onWarningContainer,
    body: context.sekitar.warningBody,
  );
}


/// Locale-aware date formatting without MaterialLocalizations.
String formatMediumDate(BuildContext context, DateTime value) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  return DateFormat.yMMMd(locale).format(value);
}

String formatFullDate(BuildContext context, DateTime value) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  return DateFormat.yMMMMEEEEd(locale).format(value);
}

String backButtonTooltip(BuildContext context) =>
    FluentLocalizations.of(context).backButtonTooltip;
