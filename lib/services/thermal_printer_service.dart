import 'dart:typed_data';

import 'package:flutter/services.dart';

class PrinterDevice {
  const PrinterDevice({required this.name, required this.address});

  final String name;
  final String address;
}

class ThermalPrinterException implements Exception {
  const ThermalPrinterException(this.code, [this.message = '']);

  final String code;
  final String message;

  @override
  String toString() => message.isNotEmpty ? message : code;
}

/// Native Android Bluetooth Classic (SPP) bridge for ESC/POS thermal printers.
class ThermalPrinterService {
  static const _channel = MethodChannel('sekitarin/thermal_printer');

  static Future<List<PrinterDevice>> listPrinters() async {
    try {
      final rows = await _channel.invokeListMethod<dynamic>('listPrinters');
      return (rows ?? const [])
          .whereType<Map>()
          .map((row) => PrinterDevice(
                name: '${row['name'] ?? row['address'] ?? ''}',
                address: '${row['address'] ?? ''}',
              ))
          .where((device) => device.address.isNotEmpty)
          .toList();
    } on PlatformException catch (error) {
      throw ThermalPrinterException(
        error.code,
        error.message ?? '',
      );
    } on MissingPluginException {
      throw const ThermalPrinterException('unsupported');
    }
  }

  static Future<void> printBytes(String address, Uint8List data) async {
    try {
      await _channel.invokeMethod<void>('print', {
        'address': address,
        'data': data,
      });
    } on PlatformException catch (error) {
      throw ThermalPrinterException(
        error.code,
        error.message ?? '',
      );
    } on MissingPluginException {
      throw const ThermalPrinterException('unsupported');
    }
  }

  static Future<void> openBluetoothSettings() async {
    try {
      await _channel.invokeMethod<void>('openBluetoothSettings');
    } catch (_) {}
  }
}
