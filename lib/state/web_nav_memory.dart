import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers the active home tab and open chat room across browser refreshes
/// on Flutter Web. No-op on mobile/desktop so their startup behavior is
/// unchanged.
class WebNavMemory {
  static String _tabKey(Object? userId) =>
      'sekitar_web_tab_${userId ?? 'anon'}';
  static String _chatKey(Object? userId) =>
      'sekitar_web_chat_${userId ?? 'anon'}';

  static Future<void> saveTab(Object? userId, String tab) async {
    if (!kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tabKey(userId), tab);
    } catch (_) {}
  }

  static Future<String?> loadTab(Object? userId) async {
    if (!kIsWeb) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_tabKey(userId));
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveChat(
    Object? userId,
    Map<String, dynamic> conversation,
  ) async {
    if (!kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_chatKey(userId), jsonEncode(conversation));
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> loadChat(Object? userId) async {
    if (!kIsWeb) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_chatKey(userId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      return decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearChat(Object? userId) async {
    if (!kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_chatKey(userId));
    } catch (_) {}
  }

  static Future<void> clearForUser(Object? userId) async {
    if (!kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tabKey(userId));
      await prefs.remove(_chatKey(userId));
    } catch (_) {}
  }
}
