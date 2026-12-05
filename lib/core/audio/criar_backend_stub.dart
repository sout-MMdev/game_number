import 'audio_backend.dart';
import 'audioplayers_backend.dart';

/// Fora da web (Android/iOS nativos), o som segue com o audioplayers.
AudioBackend criarBackendDeAudio() => AudioplayersBackend();
