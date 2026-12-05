import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'src/audio_handler.dart';
import 'src/library_store.dart';
import 'src/ui/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final store = LibraryStore(prefs);

  final handler = await _createHandler();
  await handler.replaceQueue(store.loadSongs());
  await handler.setEqualizerEnabled(store.loadEqualizerEnabled());
  await handler.setEqualizerGains(store.loadEqualizerGains());
  await handler.setAmplifierGain(store.loadAmplifierGain());

  runApp(MinimalPlayerApp(handler: handler, store: store));
}

Future<AppAudioHandler> _createHandler() async {
  // audio_service sólo tiene implementación nativa en móvil/escritorio Apple.
  // En Linux (donde también probamos la UI) usamos el handler directamente.
  if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
    return AudioService.init<AppAudioHandler>(
      builder: AppAudioHandler.new,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.jdalmas.minimal_player.audio',
        androidNotificationChannelName: 'Reproducción',
        androidNotificationOngoing: false,
        androidStopForegroundOnPause: true,
      ),
    );
  }
  return AppAudioHandler();
}

class MinimalPlayerApp extends StatelessWidget {
  const MinimalPlayerApp({
    super.key,
    required this.handler,
    required this.store,
  });

  final AppAudioHandler handler;
  final LibraryStore store;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF6750A4);
    return MaterialApp(
      title: 'Música',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: HomeScreen(handler: handler, store: store),
    );
  }
}
