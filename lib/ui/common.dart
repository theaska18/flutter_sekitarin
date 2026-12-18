import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/api_exception.dart';
import '../l10n/generated/app_localizations.dart';
import '../l10n/ui_text.dart';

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
      return Icons.storefront;
    case 'restoran':
      return Icons.restaurant;
    case 'tambal_ban':
      return Icons.build;
    case 'driver_motor':
      return Icons.two_wheeler;
    case 'driver_mobil':
      return Icons.directions_car;
    case 'kurir_makanan':
      return Icons.delivery_dining;
    case 'terapis':
      return Icons.self_improvement;
    case 'jasa_panggilan':
      return Icons.home_repair_service;
    case 'jasa_umum':
      return Icons.handyman;
    case 'apotek':
      return Icons.local_pharmacy;
    case 'klinik':
      return Icons.medical_services;
    case 'laundry':
      return Icons.local_laundry_service;
    case 'salon':
      return Icons.content_cut;
    case 'katering':
      return Icons.cake;
    case 'teknisi':
      return Icons.electrical_services;
    case 'cuci_kendaraan':
      return Icons.local_car_wash;
    case 'bengkel':
      return Icons.car_repair;
    case 'petshop':
      return Icons.pets;
    case 'kurir_barang':
      return Icons.local_shipping;
    default:
      return Icons.person;
  }
}

Color typeColor(String? type) {
  switch (type) {
    case 'driver_motor':
    case 'driver_mobil':
      return const Color(0xFF1D4ED8);
    case 'warung':
    case 'restoran':
      return const Color(0xFFB45309);
    case 'tambal_ban':
    case 'jasa_umum':
      return const Color(0xFF7C3AED);
    case 'terapis':
      return const Color(0xFFBE185D);
    case 'jasa_panggilan':
      return const Color(0xFF0F766E);
    case 'kurir_makanan':
    case 'kurir_barang':
      return const Color(0xFF047857);
    case 'apotek':
    case 'klinik':
      return const Color(0xFFDC2626);
    case 'laundry':
    case 'cuci_kendaraan':
      return const Color(0xFF0284C7);
    case 'salon':
    case 'petshop':
      return const Color(0xFFDB2777);
    case 'katering':
      return const Color(0xFFB45309);
    case 'teknisi':
    case 'bengkel':
      return const Color(0xFF7C3AED);
    default:
      return const Color(0xFF0F766E);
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
    default:
      return '${message['body'] ?? ''}';
  }
}

IconData? messagePreviewIcon(Map<String, dynamic>? message) {
  if (message == null || message['deleted_at'] != null) return null;
  switch ('${message['type'] ?? 'text'}') {
    case 'image':
      return Icons.photo_outlined;
    case 'file':
      return Icons.attach_file;
    case 'audio':
      return Icons.mic_none;
    case 'location':
      return Icons.place_outlined;
    case 'poll':
      return Icons.poll_outlined;
    case 'broadcast_order':
      return Icons.local_taxi_outlined;
    default:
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

Color orderStatusColor(String? status) {
  switch (status) {
    case 'pending':
      return const Color(0xFFB45309);
    case 'accepted':
      return const Color(0xFF1D4ED8);
    case 'in_progress':
    case 'delivering':
      return const Color(0xFF7C3AED);
    case 'completed':
      return const Color(0xFF047857);
    case 'cancelled':
      return const Color(0xFFB91C1C);
    default:
      return const Color(0xFF475569);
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
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(apiErrorMessage(context, error))),
  );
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
  final dark = Theme.of(context).brightness == Brightness.dark;
  if (dark) {
    return (
      bg: const Color(0xFF3A2E12),
      border: const Color(0xFF8A6A1F),
      icon: const Color(0xFFFBBF24),
      title: const Color(0xFFFDE68A),
      body: const Color(0xFFE8D9A8),
    );
  }
  return (
    bg: const Color(0xFFFFF3CD),
    border: const Color(0xFFF0C36D),
    icon: const Color(0xFF8A5A00),
    title: const Color(0xFF5C4200),
    body: const Color(0xFF6B5200),
  );
}
