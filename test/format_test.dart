import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/ui/common.dart';

void main() {
  test('typeIcon maps account types', () {
    expect(typeIcon('driver_motor'), Icons.two_wheeler);
    expect(typeIcon('warung'), Icons.storefront);
    expect(typeIcon('unknown'), Icons.person);
  });

  test('messagePreview handles media and deleted messages', () {
    expect(messagePreview({'type': 'image'}), '📷 Foto');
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
}
