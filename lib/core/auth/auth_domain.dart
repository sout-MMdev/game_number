import 'package:firebase_core/firebase_core.dart';

/// Endereço do site publicado (Firebase Hosting).
const String siteHost = 'guess-the-number.web.app';

/// No site publicado, o login do Google passa a usar o próprio domínio do site
/// como `authDomain`: assim o redirecionamento do celular não depende de
/// cookies de outro domínio (que o Safari e o Chrome do celular bloqueiam).
/// Em qualquer outro endereço (localhost, firebaseapp.com) devolve a base.
FirebaseOptions opcoesParaOSite(FirebaseOptions base, {required String host}) {
  if (host != siteHost) return base;
  return base.copyWith(authDomain: siteHost);
}
