import 'dart:async';
import 'dart:io';
import 'dart:ui' show Color, Size;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';


/// Native desktop shell (macOS/Windows/Linux): system tray, close-to-tray and
/// window activation from notifications.
class DesktopShell with WindowListener, TrayListener {
  DesktopShell._();

  static final DesktopShell instance = DesktopShell._();

  bool _initialized = false;
  bool _quitting = false;
  bool _windowVisible = true;

  bool get supported =>
      !kIsWeb &&
      (Platform.isMacOS || Platform.isWindows || Platform.isLinux);

  Future<void> init() async {
    if (_initialized || !supported) return;
    _initialized = true;
    try {
      await windowManager.ensureInitialized();
      const options = WindowOptions(
        size: Size(1280, 800),
        minimumSize: Size(960, 600),
        center: true,
        title: 'ByDerr',
        backgroundColor: const Color(0xFF202020),
      );
      unawaited(windowManager.waitUntilReadyToShow(options, () async {
        await windowManager.show();
        await windowManager.focus();
      }));
      await windowManager.setPreventClose(true);
      windowManager.addListener(this);
      await _initTray();
    } catch (error) {
      debugPrint('Desktop shell init failed: $error');
    }
  }

  Future<void> _initTray() async {
    try {
      final path = await _trayIconPath();
      if (path != null) {
        await trayManager.setIcon(path);
      }
      await trayManager.setToolTip('ByDerr');
      await trayManager.setContextMenu(
        Menu(items: [
          MenuItem(key: 'show', label: 'Buka ByDerr'),
          MenuItem.separator(),
          MenuItem(key: 'quit', label: 'Keluar'),
        ]),
      );
      trayManager.addListener(this);
    } catch (error) {
      debugPrint('Tray init failed: $error');
    }
  }

  Future<String?> _trayIconPath() async {
    try {
      final data = await rootBundle.load('assets/brand/app_icon.png');
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}${Platform.pathSeparator}byderr_tray.png');
      await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  Future<void> showWindow() async {
    if (!supported) return;
    try {
      await windowManager.setSkipTaskbar(false);
      await windowManager.show();
      await windowManager.focus();
      _windowVisible = true;
    } catch (_) {}
  }

  Future<void> hideToTray() async {
    if (!supported) return;
    try {
      await windowManager.hide();
      await windowManager.setSkipTaskbar(true);
      _windowVisible = false;
    } catch (_) {}
  }

  bool get windowVisible => _windowVisible;

  @override
  void onWindowClose() {
    if (_quitting) return;
    unawaited(hideToTray());
  }

  @override
  void onTrayIconMouseDown() {
    unawaited(showWindow());
  }

  @override
  void onTrayIconRightMouseDown() {
    unawaited(trayManager.popUpContextMenu());
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show':
        unawaited(showWindow());
      case 'quit':
        unawaited(quit());
    }
  }

  Future<void> quit() async {
    _quitting = true;
    try {
      await trayManager.destroy();
    } catch (_) {}
    try {
      await windowManager.setPreventClose(false);
      await windowManager.close();
    } catch (_) {}
  }
}
