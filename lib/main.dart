import 'package:flutter/material.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/api_client.dart';
import 'core/token_store.dart';
import 'core/ws_client.dart';
import 'services/call_service.dart';
import 'services/push_service.dart';
import 'services/update_service.dart';
import 'state/auth_store.dart';
import 'state/chat_cache.dart';
import 'state/last_location.dart';
import 'state/locale_controller.dart';
import 'state/network_status.dart';
import 'state/order_navigation.dart';
import 'state/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Keep decoded images bounded: the default (100 MiB / 1000 entries) lets the
  // feed, maps, avatars and chat photos pile up and dominate app memory.
  PaintingBinding.instance.imageCache
    ..maximumSize = 150
    ..maximumSizeBytes = 64 << 20;
  await PushService.initialize();
  await ChatCache.init();
  await LocaleController.instance.load();
  await LastLocation.init();
  await ThemeController.instance.init();
  await UpdateService.instance.init();
  final api = ApiClient();
  final store = await TokenStore.create();
  final ws = WsClient();
  final auth = AuthStore(api, store, ws);
  final network = NetworkStatus()..start();
  await auth.bootstrap();
  CallService.instance.attach(auth);
  FlutterCallkitIncoming.onEvent.listen((event) {
    if (event is! CallEventActionCallAccept) return;
    final extra = event.callKitParams.extra;
    if (extra == null || '${extra['kind']}' != 'chat_order') return;
    // "OK" only dismisses the order notification; the order stays in the
    // business list so the driver can answer it there.
    chatOrdersRefreshTick.value++;
  });
  UpdateService.instance.maybeAutoCheck();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<NetworkStatus>.value(value: network),
        ChangeNotifierProvider<AuthStore>.value(value: auth),
      ],
      child: const SekitarApp(),
    ),
  );
}
