class AppConfig {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://byderr.com/api/v1',
  );

  static const String wsUrlOverride = String.fromEnvironment(
    'WS_URL',
    defaultValue: 'wss://ws.byderr.com',
  );

  /// Public privacy policy page (served by the same host as the API).
  /// Base site URL (used as the payment return URL).
  static String get baseUrl {
    final base = Uri.parse(apiBaseUrl);
    return base.replace(path: '/', query: null, fragment: null).toString();
  }

  static String get privacyUrl {
    final base = Uri.parse(apiBaseUrl);
    return base
        .replace(path: '/privacy', query: null, fragment: null)
        .toString();
  }

  /// Public safety & safe transaction guide.
  static String get safetyUrl {
    final base = Uri.parse(apiBaseUrl);
    return base
        .replace(path: '/safety', query: null, fragment: null)
        .toString();
  }

  /// Public terms of service page.
  static String get termsUrl {
    final base = Uri.parse(apiBaseUrl);
    return base
        .replace(path: '/terms', query: null, fragment: null)
        .toString();
  }

  static Uri apiUri(String path, [Map<String, String>? query]) {
    final base = Uri.parse(apiBaseUrl);
    final cleanPath = path.startsWith('/') ? path.substring(1) : path;
    final prefix = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    return base.replace(
      path: '$prefix/$cleanPath',
      queryParameters: query == null || query.isEmpty ? null : query,
    );
  }

  static String get wsUrl {
    if (wsUrlOverride.isNotEmpty) {
      return wsUrlOverride;
    }
    final base = Uri.parse(apiBaseUrl);
    final scheme = base.scheme == 'https' ? 'wss' : 'ws';
    return Uri(
      scheme: scheme,
      host: base.host,
      port: 8090,
      path: '',
    ).toString();
  }

  // Firebase / FCM, supplied at build time:
  // --dart-define=FIREBASE_API_KEY=... --dart-define=FIREBASE_APP_ID=...
  // --dart-define=FIREBASE_MESSAGING_SENDER_ID=... --dart-define=FIREBASE_PROJECT_ID=...
  static const String firebaseApiKey =
      String.fromEnvironment('FIREBASE_API_KEY');
  static const String firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const String firebaseMessagingSenderId =
      String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const String firebaseProjectId =
      String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const String firebaseStorageBucket =
      String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  static const String firebaseIosBundleId = String.fromEnvironment(
    'FIREBASE_IOS_BUNDLE_ID',
    defaultValue: 'com.kamal.sekitarin',
  );

  // Firebase Web app config (public client config from the Firebase console).
  static const String firebaseWebApiKey = String.fromEnvironment(
    'FIREBASE_WEB_API_KEY',
    defaultValue: 'AIzaSyDND4m5pJJX7PwrrG4T8LRo8slmL-kaQOw',
  );
  static const String firebaseWebAppId = String.fromEnvironment(
    'FIREBASE_WEB_APP_ID',
    defaultValue: '1:747805421377:web:d7c90eba543ffb5896bbc0',
  );
  static const String firebaseWebMessagingSenderId = String.fromEnvironment(
    'FIREBASE_WEB_MESSAGING_SENDER_ID',
    defaultValue: '747805421377',
  );
  static const String firebaseWebProjectId = String.fromEnvironment(
    'FIREBASE_WEB_PROJECT_ID',
    defaultValue: 'sekitarin-773f7',
  );
  static const String firebaseAuthDomain = String.fromEnvironment(
    'FIREBASE_AUTH_DOMAIN',
    defaultValue: 'sekitarin-773f7.firebaseapp.com',
  );
  static const String firebaseWebVapidKey = String.fromEnvironment(
    'FIREBASE_WEB_VAPID_KEY',
  );

  static bool get firebaseConfigured =>
      firebaseApiKey.isNotEmpty &&
      firebaseAppId.isNotEmpty &&
      firebaseMessagingSenderId.isNotEmpty &&
      firebaseProjectId.isNotEmpty;

  static bool get firebaseWebConfigured =>
      firebaseWebApiKey.isNotEmpty &&
      firebaseWebAppId.isNotEmpty &&
      firebaseWebMessagingSenderId.isNotEmpty &&
      firebaseWebProjectId.isNotEmpty;

  static String absoluteUrl(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return path;
    }
    final base = Uri.parse(apiBaseUrl);
    return base.replace(path: path, query: null).toString();
  }
}
