import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Local persistence for unacknowledged order alerts and rating prompts so the
/// banner survives app restarts until the user presses OK.
class OrderAlertStore {
  OrderAlertStore._();

  static const _alertsKey = 'order_alerts_pending';
  static const _ratingKey = 'order_rating_prompts';

  static Future<List<Map<String, dynamic>>> loadAlerts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_alertsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveAlerts(List<Map<String, dynamic>> alerts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_alertsKey, jsonEncode(alerts));
  }

  static Future<int> ratingShownCount(int orderId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_ratingKey);
    if (raw == null || raw.isEmpty) return 0;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return 0;
      final value = decoded['$orderId'];
      return value is int ? value : 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> markRatingShown(int orderId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_ratingKey);
    Map<String, dynamic> map = {};
    try {
      final decoded = raw == null ? null : jsonDecode(raw);
      if (decoded is Map) map = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    map['$orderId'] = (map['$orderId'] is int ? map['$orderId'] as int : 0) + 1;
    await prefs.setString(_ratingKey, jsonEncode(map));
  }

  static Future<void> markRated(int orderId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_ratingKey);
    Map<String, dynamic> map = {};
    try {
      final decoded = raw == null ? null : jsonDecode(raw);
      if (decoded is Map) map = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    map['$orderId'] = 2;
    await prefs.setString(_ratingKey, jsonEncode(map));
  }
}
