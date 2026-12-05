import 'package:flutter/material.dart';

import '../../core/audio/audio_scope.dart';
import '../../core/state/game_controller.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_fonts.dart';

/// Entrar (e-mail/senha ou Google) ou criar conta. Quando a sessão abre,
/// chama [onSignedIn]; quem decide a próxima tela é o navegador raiz.
class LoginScreen extends StatefulWidget {
  final GameController controller;
  final VoidCallback onSignedIn;

  const LoginScreen({
    super.key,
    required this.controller,
    required this.onSignedIn,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _creating = false;

  @override
  void dispose() {
    // Mensagem velha não pode seguir o usuário para outra tela.
    widget.controller.consumeMessages();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _toggleMode() {
    widget.controller.consumeMessages();
    setState(() {
      _creating = !_creating;
      _confirm.clear();
    });
  }

  Future<void> _submit() async {
    final ok = _creating
        ? await widget.controller.createAccount(
            _email.text,
            _password.text,
            _confirm.text,
          )
        : await widget.controller.signInWithEmail(_email.text, _password.text);
    _finish(ok);
  }

  Future<void> _google() async {
    _finish(await widget.controller.signInWithGoogle());
  }

  void _finish(bool ok) {
    if (mounted && ok) widget.onSignedIn();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AnimatedBuilder(
                animation: widget.controller,
                builder: (context, _) => _buildForm(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm() {
    final controller = widget.controller;
    final busy = controller.isLoading;
    final error = controller.errorMessage;
    final info = controller.infoMessage;

    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.casino_rounded, size: 64, color: context.palette.accent),
          const SizedBox(height: 12),
          Text(
            _creating ? 'Criar conta' : 'Entrar',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontSize: 32,
              letterSpacing: 1.5,
              color: context.palette.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _creating
                ? 'Crie sua conta para guardar seu perfil e seu placar.'
                : 'Entre para jogar com o seu perfil e o seu placar.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.palette.textSecondary,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            key: const Key('login-email'),
            controller: _email,
            enabled: !busy,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'E-mail',
              prefixIcon: Icon(Icons.email_rounded),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('login-password'),
            controller: _password,
            enabled: !busy,
            obscureText: true,
            autofillHints: [
              _creating ? AutofillHints.newPassword : AutofillHints.password,
            ],
            textInputAction:
                _creating ? TextInputAction.next : TextInputAction.done,
            onSubmitted: _creating || busy ? null : (_) => _submit(),
            decoration: const InputDecoration(
              labelText: 'Senha',
              prefixIcon: Icon(Icons.lock_rounded),
              border: OutlineInputBorder(),
            ),
          ),
          if (_creating) ...[
            const SizedBox(height: 14),
            TextField(
              key: const Key('login-password-confirm'),
              controller: _confirm,
              enabled: !busy,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              onSubmitted: busy ? null : (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Repita a senha',
                prefixIcon: Icon(Icons.lock_outline_rounded),
                border: OutlineInputBorder(),
              ),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 14),
            _Message(text: error, color: context.palette.danger),
          ],
          if (info != null) ...[
            const SizedBox(height: 14),
            _Message(text: info, color: context.palette.success),
          ],
          const SizedBox(height: 20),
          SizedBox(
            height: 52,
            child: FilledButton(
              key: const Key('login-submit'),
              onPressed: comClique(context, busy ? null : _submit),
              child: busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : Text(
                      _creating ? 'CRIAR CONTA' : 'ENTRAR',
                      style: const TextStyle(
                        fontFamily: AppFonts.display,
                        fontSize: 16,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              key: const Key('login-google'),
              onPressed: comClique(context, busy ? null : _google),
              icon: const Icon(Icons.account_circle_rounded),
              label: const Text('Entrar com Google'),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              TextButton(
                key: const Key('login-toggle-mode'),
                onPressed: busy ? null : _toggleMode,
                child: Text(_creating ? 'Já tenho conta' : 'Criar conta'),
              ),
              if (!_creating)
                TextButton(
                  key: const Key('login-forgot'),
                  onPressed: busy
                      ? null
                      : () => widget.controller.sendPasswordReset(_email.text),
                  child: const Text('Esqueci minha senha'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final String text;
  final Color color;

  const _Message({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Text(
        text,
        style: TextStyle(color: context.palette.textPrimary, fontSize: 13),
      ),
    );
  }
}
