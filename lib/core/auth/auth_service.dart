/// Usuário autenticado (só o que o app precisa).
class AuthUser {
  final String uid;
  final String? email;

  const AuthUser({required this.uid, this.email});
}

/// Falha de login. `message == null` quer dizer cancelamento (sem aviso).
class AuthFailure implements Exception {
  final String? message;

  const AuthFailure(this.message);

  @override
  String toString() => 'AuthFailure($message)';
}

const String authGenericMessage = 'Não foi possível entrar agora. Tente de novo.';

/// Converte um código do Firebase Auth em mensagem pt-BR (null = cancelamento).
String? authErrorMessage(String code) {
  switch (code) {
    case 'wrong-password':
    case 'user-not-found':
    case 'invalid-credential':
    case 'invalid-login-credentials':
      return 'E-mail ou senha incorretos.';
    case 'invalid-email':
      return 'E-mail inválido.';
    case 'email-already-in-use':
      return 'Já existe uma conta com esse e-mail.';
    case 'weak-password':
      return 'A senha precisa ter pelo menos 6 caracteres.';
    case 'too-many-requests':
      return 'Muitas tentativas. Espere um pouco e tente de novo.';
    case 'network-request-failed':
      return 'Sem internet. Confira a conexão e tente de novo.';
    case 'popup-blocked':
      return 'O navegador bloqueou a janela do Google. Libere pop-ups para este site.';
    case 'unauthorized-domain':
    case 'operation-not-supported-in-this-environment':
      return 'Entrar com Google ainda não funciona neste endereço. Use e-mail e senha.';
    case 'user-disabled':
      return 'Esta conta foi desativada.';
    case 'popup-closed-by-user':
    case 'redirect-cancelled-by-user':
    case 'user-cancelled':
    case 'cancelled-popup-request':
      return null;
    default:
      return authGenericMessage;
  }
}

/// Serviço de login. Os métodos que entram lançam [AuthFailure].
abstract interface class AuthService {
  AuthUser? get currentUser;

  /// Completa quando o estado de login inicial já é conhecido (na web a sessão
  /// guardada é restaurada de forma assíncrona).
  Future<void> ready();

  /// Token de identidade do usuário atual; lança [AuthFailure] sem login.
  Future<String> idToken({bool forceRefresh = false});

  Future<void> signInWithEmail(String email, String password);
  Future<void> createAccount(String email, String password);

  /// Engole `user-not-found` e `invalid-email` para não revelar contas.
  Future<void> sendPasswordReset(String email);

  Future<void> signInWithGoogle();

  /// Erro do login por redirecionamento (a página recarregou ao voltar do
  /// Google). Devolve a mensagem uma única vez e limpa; null se não houve.
  String? takeRedirectError();

  Future<void> signOut();
}
