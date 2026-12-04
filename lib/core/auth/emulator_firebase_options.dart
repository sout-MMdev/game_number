import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

/// Opções do projeto de demonstração do emulador (sem segredos). O servidor
/// em modo emulador confere que o token é do projeto `demo-guess-the-number`.
const FirebaseOptions emulatorFirebaseOptions = FirebaseOptions(
  apiKey: 'demo-api-key',
  appId: '1:000000000000:web:0000000000000000000000',
  messagingSenderId: '000000000000',
  projectId: 'demo-guess-the-number',
  authDomain: 'demo-guess-the-number.firebaseapp.com',
);
