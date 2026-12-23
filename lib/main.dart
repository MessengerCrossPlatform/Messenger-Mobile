import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/api_client.dart';
import 'core/app_state.dart';
import 'core/push_service.dart';
import 'core/realtime.dart';
import 'core/session.dart';
import 'core/update_service.dart';
import 'core/messenger_audio.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await MessengerAudio.initialize();

  final session = Session();
  await session.load();

  final api = ApiClient(session);
  final realtime = RealtimeClient(session);
  final updateService = UpdateService();
  final pushService = PushService(session: session, api: api);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<Session>.value(value: session),
        Provider<ApiClient>.value(value: api),
        Provider<RealtimeClient>.value(value: realtime),
        ChangeNotifierProvider<UpdateService>.value(value: updateService),
        ChangeNotifierProvider<PushService>.value(value: pushService),
        ChangeNotifierProvider<AppState>(
          create: (_) => AppState(
            session: session,
            api: api,
            realtime: realtime,
          ),
        ),
      ],
      child: const MessengerApp(),
    ),
  );
}
