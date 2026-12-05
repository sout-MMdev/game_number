import 'package:guess_the_number/core/auth/auth_service.dart';

/// [AuthService] em memória para testes.
class FakeAuthService implements AuthService {
  /// Código do Firebase aplicado à próxima chamada de entrada (e limpo depois).
  String? nextFailure;

  /// Erro qualquer (que não é [AuthFailure]) lançado pela próxima chamada de
  /// entrada ou de "Esqueci minha senha" (e limpo depois).
  Object? nextError;

  /// Erro do login por redirecionamento, devolvido uma vez por
  /// [takeRedirectError].
  String? redirectError;

  /// Quantas vezes [idToken] foi chamado.
  int idTokenCalls = 0;

  AuthUser? _user;

  static String tokenFor(String uid) => 'tok:$uid';

  /// Define o usuário atual sem passar pelo fluxo de login.
  void signedInAs(String uid, {String? email}) {
    _user = AuthUser(uid: uid, email: email);
  }

  @override
  AuthUser? get currentUser => _user;

  @override
  Future<void> ready() async {}

  @override
  Future<String> idToken({bool forceRefresh = false}) async {
    idTokenCalls++;
    final user = _user;
    if (user == null) throw const AuthFailure('Faça login para continuar.');
    return tokenFor(user.uid);
  }

  /// Entra com o uid igual à parte do e-mail antes do '@'.
  @override
  Future<void> signInWithEmail(String email, String password) async {
    _failIfRequested();
    signedInAs(email.split('@').first, email: email);
  }

  @override
  Future<void> createAccount(String email, String password) =>
      signInWithEmail(email, password);

  @override
  Future<void> sendPasswordReset(String email) async => _failIfRequested();

  @override
  Future<void> signInWithGoogle() async {
    _failIfRequested();
    signedInAs('google-user');
  }

  @override
  String? takeRedirectError() {
    final erro = redirectError;
    redirectError = null;
    return erro;
  }

  @override
  Future<void> signOut() async => _user = null;

  void _failIfRequested() {
    final error = nextError;
    if (error != null) {
      nextError = null;
      throw error;
    }
    final code = nextFailure;
    if (code == null) return;
    nextFailure = null;
    throw AuthFailure(authErrorMessage(code));
  }
}
