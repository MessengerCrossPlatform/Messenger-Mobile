import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/api_client.dart';
import 'core/app_state.dart';
import 'core/realtime.dart';
import 'core/session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final session = Session();
  await session.load();

  final api = ApiClient(session);
  final realtime = RealtimeClient(session);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<Session>.value(value: session),
        Provider<ApiClient>.value(value: api),
        Provider<RealtimeClient>.value(value: realtime),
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
