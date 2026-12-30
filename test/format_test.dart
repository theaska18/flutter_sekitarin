import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/ui/common.dart';

void main() {
  test('typeIcon maps account types', () {
    expect(typeIcon('driver_motor'), FluentIcons.car);
    expect(typeIcon('warung'), FluentIcons.shop);
    expect(typeIcon('unknown'), FluentIcons.contact);
  });

  test('messagePreview handles media and deleted messages', () {
    expect(messagePreview({'type': 'image'}), 'Foto');
    expect(messagePreview({'type': 'text', 'body': 'Halo'}), 'Halo');
    expect(messagePreview({'deleted_at': '2026-01-01'}), 'Pesan ini dihapus');
  });

  test('timeRemaining formats countdown and expiry', () {
    final now = DateTime.now().toUtc();
    expect(
      timeRemaining(now.subtract(const Duration(seconds: 1)).toIso8601String()),
      'Kedaluwarsa',
    );
    expect(
      timeRemaining(now.add(const Duration(hours: 2)).toIso8601String()),
      startsWith('Sisa 01:59:'),
    );
  });

  test('timeAgo formats relative post times', () {
    final now = DateTime.now().toUtc();
    expect(timeAgo(now.toIso8601String()), 'baru saja');
    expect(
      timeAgo(now.subtract(const Duration(minutes: 2)).toIso8601String()),
      '2 menit lalu',
    );
    expect(
      timeAgo(now.subtract(const Duration(hours: 3)).toIso8601String()),
      '3 jam lalu',
    );
    expect(
      timeAgo(now.subtract(const Duration(days: 2)).toIso8601String()),
      '2 hari lalu',
    );
  });

  test('formatMoney follows locale for foreign currencies', () {
    expect(formatMoney('IDR', 42000), 'Rp 42.000');
    expect(formatMoney('IDR', 42000, locale: 'en'), 'Rp 42.000');
    expect(formatMoney('USD', 1234.5, locale: 'en'), contains(r'$1,234.50'));
    expect(formatMoney('EUR', 1234.5, locale: 'de'), contains('1.234,50'));
    expect(formatMoney('USD', 1234.5, locale: 'id'), contains('1.234,50'));
    expect(formatMoney('JPY', 1234.5, locale: 'en'), contains('1,235'));
  });

  test('username normalization and validation', () {
    expect(normalizeUsername('@Aska.Development'), 'aska.development');
    expect(validUsername('aska.development'), true);
    expect(validUsername('ab'), false);
    expect(validUsername('bad name'), false);
  });

  test('order helpers map account types and statuses', () {
    expect(orderTypeForAccount('warung'), 'food');
    expect(orderTypeForAccount('driver_motor'), 'ride');
    expect(orderTypeForAccount('tambal_ban'), 'service');
    expect(orderStatusLabel('in_progress'), 'Diproses');
    expect(orderStatusLabel('cancelled'), 'Dibatalkan');
    expect(orderTypeLabel('ride'), 'Ojek / Ride');
  });

  test('call history helpers format direction, status and duration', () {
    String tr(String key) => key;
    final ended = <String, dynamic>{
      'call_kind': 'video',
      'status': 'ended',
      'duration_seconds': 65,
    };
    expect(callLogTitle(tr, ended, outgoing: true), 'Panggilan video keluar');
    expect(callLogTitle(tr, ended, outgoing: false), 'Panggilan video masuk');
    expect(callLogStatusText(tr, ended, outgoing: true), '1 mnt 05 dtk');
    expect(callLogIsMissed(ended, outgoing: false), false);
    expect(
      callMessagePreview(tr, ended),
      'Panggilan video · 1 mnt 05 dtk',
    );
    final missed = <String, dynamic>{
      'call_kind': 'video',
      'status': 'missed',
      'duration_seconds': 0,
    };
    expect(callLogStatusText(tr, missed, outgoing: false), 'Tidak dijawab');
    expect(callLogIsMissed(missed, outgoing: false), true);
    final canceled = <String, dynamic>{
      'call_kind': 'voice',
      'status': 'canceled',
      'duration_seconds': 0,
    };
    expect(callLogStatusText(tr, canceled, outgoing: true), 'Dibatalkan');
    expect(callLogStatusText(tr, canceled, outgoing: false), 'Tidak dijawab');
    expect(callMessagePreview(tr, canceled), 'Panggilan suara · Dibatalkan');
    final message = <String, dynamic>{
      'type': 'call',
      'body': '{"kind":"call","call_kind":"video","status":"ended","duration_seconds":9}',
    };
    expect(messagePreview(message), contains('9 dtk'));
    expect(messagePreviewIcon(message), FluentIcons.video);
  });
}
