import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../config.dart';

enum UpdatePhase { idle, checking, queued, ready, error }

/// Automatically checks for and downloads APK updates in the background
/// (WorkManager, Wi-Fi only). When the APK is ready the header shows a badge
/// and the user only has to run the installer.
class UpdateService extends ChangeNotifier {
  UpdateService._();

  static final UpdateService instance = UpdateService._();

  static const String _statusKey = 'sekitar_update_status';
  static const String _checkedAtKey = 'sekitar_update_checked_at';
  static const String _oneOffTask = 'sekitarin-update-download';
  static const String _periodicTask = 'sekitarin-update-periodic';
  static const String _installerChannel = 'sekitarin/installer';

  SharedPreferences? _prefs;
  Timer? _poll;
  int _pollTicks = 0;

  UpdatePhase phase = UpdatePhase.idle;
  String? version;
  int? build;
  String? notes;
  String? error;
  String? filePath;
  String? sha256;
  int? fileSize;
  String installedVersion = '';
  String installedBuild = '';

  bool get ready => phase == UpdatePhase.ready && filePath != null;
  bool get busy => phase == UpdatePhase.checking || phase == UpdatePhase.queued;

  static UpdateService get _self => instance;

  Future<void> init() async {
    if (!Platform.isAndroid) return;
    _prefs = await SharedPreferences.getInstance();
    try {
      final info = await PackageInfo.fromPlatform();
      installedVersion = info.version;
      installedBuild = info.buildNumber;
    } catch (_) {}
    try {
      await Workmanager().initialize(updateCallbackDispatcher);
      await _registerPeriodic();
    } catch (_) {
      // Background scheduling is best-effort; manual update still works.
    }
    await refreshStatus();
  }

  Future<void> _registerPeriodic() async {
    await Workmanager().registerPeriodicTask(
      _periodicTask,
      'sekitarin-update-check',
      frequency: const Duration(hours: 6),
      constraints: Constraints(networkType: NetworkType.unmetered),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 15),
    );
  }

  /// Checks the manifest and queues a Wi-Fi-only background download.
  /// Returns 'latest', 'queued' or 'ready'.
  Future<String> checkForUpdate({bool manual = false}) async {
    if (!Platform.isAndroid) {
      if (manual) {
        phase = UpdatePhase.error;
        error = 'Update APK hanya tersedia di Android.';
        notifyListeners();
      }
      return 'error';
    }
    if (phase == UpdatePhase.checking) return 'busy';
    phase = UpdatePhase.checking;
    error = null;
    notifyListeners();
    try {
      final remote = await fetchLatestManifest();
      if (remote == null) throw Exception('Manifest update tidak tersedia.');
      final info = await PackageInfo.fromPlatform();
      final remoteBuild = int.tryParse('${remote['build']}') ?? 0;
      await _prefs?.setString(
        _checkedAtKey,
        DateTime.now().toIso8601String(),
      );
      // Split-per-ABI APKs get 1000*ABI added to versionCode (arm64 = +2000),
      // so PackageInfo.buildNumber is not comparable to the manifest's base
      // build number. Version names are the reliable comparison.
      if (!isNewerVersion('${remote['version'] ?? ''}', info.version)) {
        phase = UpdatePhase.idle;
        version = null;
        build = null;
        filePath = null;
        notifyListeners();
        return 'latest';
      }
      version = '${remote['version'] ?? ''}';
      build = remoteBuild;
      notes = '${remote['notes'] ?? ''}';
      sha256 = '${remote['sha256'] ?? ''}';
      fileSize = int.tryParse('${remote['size'] ?? ''}');
      final existing = await _apkFile(remoteBuild);
      if (existing != null && await verifyApk(existing, sha256 ?? '')) {
        filePath = existing.path;
        phase = UpdatePhase.ready;
        notifyListeners();
        await _persistStatus();
        return 'ready';
      }
      await _persistStatus();
      phase = UpdatePhase.queued;
      notifyListeners();
      await Workmanager().registerOneOffTask(
        _oneOffTask,
        'sekitarin-update-download',
        inputData: {
          'version': version,
          'build': remoteBuild,
          'url': AppConfig.absoluteUrl(
            '${remote['url'] ?? '/api/v1/app/download'}',
          ),
          'sha256': sha256,
          'size': fileSize,
          'notes': notes,
        },
        constraints: Constraints(networkType: NetworkType.unmetered),
        existingWorkPolicy: ExistingWorkPolicy.replace,
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(minutes: 10),
      );
      _startPolling();
      return 'queued';
    } catch (e) {
      phase = UpdatePhase.error;
      error = 'Gagal memeriksa update: $e';
      notifyListeners();
      return 'error';
    }
  }

  Future<Map<String, dynamic>?> fetchLatestManifest() async {
    try {
      final response = await http
          .get(Uri.parse(AppConfig.absoluteUrl('/api/v1/app/latest')))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;
      final app = decoded['app'];
      return app is Map ? Map<String, dynamic>.from(app) : null;
    } catch (_) {
      return null;
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _pollTicks = 0;
    _poll = Timer.periodic(const Duration(seconds: 3), (_) async {
      _pollTicks++;
      await refreshStatus(silent: true);
      if (phase == UpdatePhase.ready ||
          phase == UpdatePhase.error ||
          _pollTicks > 400) {
        _poll?.cancel();
        _poll = null;
        if (_pollTicks > 400 && phase == UpdatePhase.queued) {
          phase = UpdatePhase.error;
          error = 'Unduhan background belum selesai. Coba lagi.';
          notifyListeners();
        }
      }
    });
  }

  Future<void> refreshStatus({bool silent = false}) async {
    if (!Platform.isAndroid) return;
    _prefs ??= await SharedPreferences.getInstance();
    final raw = _prefs?.getString(_statusKey);
    if (raw == null) {
      if (phase == UpdatePhase.queued) return;
      if (phase != UpdatePhase.ready) phase = UpdatePhase.idle;
      if (!silent) notifyListeners();
      return;
    }
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return;
      final storedBuild = int.tryParse('${data['build'] ?? ''}') ?? 0;
      final storedVersion = '${data['version'] ?? ''}';
      final info = await PackageInfo.fromPlatform();
      final path = '${data['path'] ?? ''}';
      final file = path.isEmpty ? null : File(path);
      if (!isNewerVersion(storedVersion, info.version) ||
          file == null ||
          !file.existsSync()) {
        await clearStatus(deleteFile: false);
        return;
      }
      final storedSha = '${data['sha256'] ?? ''}';
      if (storedSha.isNotEmpty && !await verifyApk(file, storedSha)) {
        await clearStatus();
        phase = UpdatePhase.error;
        error = 'File update rusak. Coba unduh ulang.';
        notifyListeners();
        return;
      }
      version = '${data['version'] ?? ''}';
      build = storedBuild;
      notes = '${data['notes'] ?? ''}';
      sha256 = storedSha;
      filePath = path;
      phase = UpdatePhase.ready;
      error = null;
      notifyListeners();
    } catch (_) {
      // Ignore malformed status.
    }
  }

  Future<void> cancelDownload() async {
    if (!Platform.isAndroid) return;
    try {
      await Workmanager().cancelByUniqueName(_oneOffTask);
    } catch (_) {}
    _poll?.cancel();
    _poll = null;
    await clearStatus();
    phase = UpdatePhase.idle;
    error = null;
    notifyListeners();
  }

  Future<void> clearStatus({bool deleteFile = true}) async {
    _prefs ??= await SharedPreferences.getInstance();
    if (deleteFile && filePath != null) {
      try {
        final file = File(filePath!);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
    await _prefs?.remove(_statusKey);
    filePath = null;
    version = null;
    build = null;
    sha256 = null;
    fileSize = null;
    if (phase == UpdatePhase.ready) phase = UpdatePhase.idle;
    notifyListeners();
  }

  Future<void> _persistStatus() async {
    if (phase != UpdatePhase.ready || filePath == null) return;
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs?.setString(
      _statusKey,
      jsonEncode({
        'version': version,
        'build': build,
        'path': filePath,
        'sha256': sha256,
        'notes': notes,
      }),
    );
  }

  /// Opens the installer, asking for the "install unknown apps" permission
  /// first when needed.
  Future<bool> install() async {
    final path = filePath;
    if (path == null) return false;
    final file = File(path);
    if (!await file.exists()) {
      await clearStatus(deleteFile: false);
      phase = UpdatePhase.error;
      error = 'File update sudah tidak ada. Unduh ulang.';
      notifyListeners();
      return false;
    }
    const channel = MethodChannel(_installerChannel);
    try {
      final allowed = await channel.invokeMethod<bool>('canInstall') ?? true;
      if (!allowed) {
        await channel.invokeMethod('openSettings');
        return false;
      }
    } catch (_) {
      // Older Android or channel missing: let the installer handle it.
    }
    final result = await OpenFilex.open(path);
    return result.type == ResultType.done;
  }

  Future<File?> _apkFile(int build) async {
    try {
      final dir = Directory(
        '${(await getApplicationSupportDirectory()).path}/updates',
      );
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final file = File('${dir.path}/sekitar-$build.apk');
      return await file.exists() ? file : null;
    } catch (_) {
      return null;
    }
  }

  Future<DateTime?> lastCheckedAt() async {
    _prefs ??= await SharedPreferences.getInstance();
    final raw = _prefs?.getString(_checkedAtKey);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  /// Called on app start/resume: refreshes local state and checks at most
  /// once every 6 hours.
  Future<void> maybeAutoCheck() async {
    if (!Platform.isAndroid) return;
    await refreshStatus(silent: true);
    if (ready || phase == UpdatePhase.queued) return;
    final last = await lastCheckedAt();
    if (last != null &&
        DateTime.now().difference(last) < const Duration(hours: 6)) {
      return;
    }
    await checkForUpdate();
  }
}

/// Compares dotted version names (e.g. 0.12.78 > 0.12.77).
bool isNewerVersion(String remote, String current) {
  final a = remote.trim().split('.');
  final b = current.trim().split('.');
  final length = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < length; i++) {
    final left = i < a.length ? int.tryParse(a[i]) ?? 0 : 0;
    final right = i < b.length ? int.tryParse(b[i]) ?? 0 : 0;
    if (left != right) return left > right;
  }
  return false;
}

Future<bool> verifyApk(File file, String expectedSha) async {
  if (expectedSha.isEmpty) {
    return await file.length() > 100000;
  }
  try {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString().toLowerCase() == expectedSha.toLowerCase();
  } catch (_) {
    return false;
  }
}

@pragma('vm:entry-point')
void updateCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    try {
      final prefs = await SharedPreferences.getInstance();
      final info = await PackageInfo.fromPlatform();
      Map<String, dynamic>? remote;
      if (inputData != null && inputData['url'] != null) {
        remote = inputData;
      } else {
        remote = await UpdateService._self.fetchLatestManifest();
      }
      if (remote == null) return false;
      final build = int.tryParse('${remote['build']}') ?? 0;
      final version = '${remote['version'] ?? ''}';
      if (!isNewerVersion(version, info.version)) return true;
      final url = '${remote['url'] ?? ''}';
      final expectedSha = '${remote['sha256'] ?? ''}';
      final notes = '${remote['notes'] ?? ''}';
      if (url.isEmpty) return false;
      final dir = Directory(
        '${(await getApplicationSupportDirectory()).path}/updates',
      );
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final part = File('${dir.path}/sekitar-$build.apk.part');
      final apk = File('${dir.path}/sekitar-$build.apk');
      final client = HttpClient();
      try {
        final request = await client.getUrl(Uri.parse(url));
        final response = await request.close();
        if (response.statusCode != 200) return false;
        final sink = part.openWrite();
        await response.forEach(sink.add);
        await sink.flush();
        await sink.close();
      } finally {
        client.close(force: true);
      }
      if (!await verifyApk(part, expectedSha)) {
        try {
          await part.delete();
        } catch (_) {}
        return false;
      }
      if (await apk.exists()) await apk.delete();
      await part.rename(apk.path);
      // Remove older cached APKs.
      for (final entity in dir.listSync()) {
        if (entity is File &&
            entity.path != apk.path &&
            entity.path.endsWith('.apk')) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
      await prefs.setString(
        'sekitar_update_status',
        jsonEncode({
          'version': version,
          'build': build,
          'path': apk.path,
          'sha256': expectedSha,
          'notes': notes,
        }),
      );
      return true;
    } catch (_) {
      return false;
    }
  });
}
