import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'app.dart';
import 'core/audio/audio_service.dart';
import 'core/audio/audioplayers_backend.dart';
import 'core/audio/music_director.dart';
import 'core/config/app_config.dart';
import 'core/auth/auth_domain.dart';
import 'core/auth/emulator_firebase_options.dart';
import 'core/auth/firebase_auth_service.dart';
import 'core/network/api_client.dart';
import 'core/platform/navegador.dart';
import 'core/network/ws_client.dart';
import 'core/state/game_controller.dart';
import 'core/storage/local_storage.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Com --dart-define=USE_AUTH_EMULATOR=true usa o projeto de demonstração
  // (o servidor em modo emulador confere esse projeto no token).
  final navegador = navegadorDoSistema();
  await Firebase.initializeApp(
    options: const bool.fromEnvironment('USE_AUTH_EMULATOR')
        ? emulatorFirebaseOptions
        : opcoesParaOSite(
            DefaultFirebaseOptions.currentPlatform,
            host: navegador.host,
          ),
  );
  final authService = FirebaseAuthService(
    usarRedirecionamento: kIsWeb && navegador.celular,
  );
  await authService.init();

  final storage = await LocalStorage.init();
  final config = AppConfig.fromEnvironment();
  final apiClient = ApiClient(
    host: config.serverUrl ?? storage.serverHost,
    idToken: authService.idToken,
  );
  final wsClient = WsClient(idToken: authService.idToken);
  final controller = GameController(
    storage: storage,
    apiClient: apiClient,
    wsClient: wsClient,
    auth: authService,
    config: config,
  );
  await controller.initialize();

  final audio = AudioService(
    backend: AudioplayersBackend(),
    storage: storage,
    exigeToqueInicial: kIsWeb,
  );
  MusicDirector(controller: controller, audio: audio).start();

  runApp(GuessTheNumberApp(
      controller: controller,
      audio: audio,
      navegador: navegador,
    ));
}
