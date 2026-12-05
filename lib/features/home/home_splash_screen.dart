import 'package:dotlottie_loader/dotlottie_loader.dart';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../../core/audio/audio_scope.dart';
import '../../core/constants/game_assets.dart';
import '../../core/platform/navegador.dart';
import '../../core/state/game_controller.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_fonts.dart';
import '../../core/widgets/safe_rive_asset.dart';
import 'install_hint.dart';

class HomeSplashScreen extends StatefulWidget {
  final GameController controller;
  final VoidCallback onContinue;
  final Navegador navegador;

  const HomeSplashScreen({
    super.key,
    required this.controller,
    required this.navegador,
    required this.onContinue,
  });

  @override
  State<HomeSplashScreen> createState() => _HomeSplashScreenState();
}

class _HomeSplashScreenState extends State<HomeSplashScreen> {
  bool? _serverOnline;

  @override
  void initState() {
    super.initState();
    // Publicado, quem confere o servidor é a tela de acordar (Tarefa 10).
    if (!widget.controller.isPublished) _checkServer();
  }

  Future<void> _checkServer() async {
    final ok = await widget.controller.checkServerHealth();
    if (mounted) {
      setState(() => _serverOnline = ok);
    }
  }

  Future<void> _openServerDialog() async {
    final textController = TextEditingController(
      text: widget.controller.serverHost,
    );
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.palette.surface,
        title: const Text('Servidor Local (Wi-Fi)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Informe o IP e porta do computador rodando o backend Dart (ex.: 192.168.1.15:8080).',
              style: TextStyle(color: context.palette.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: textController,
              decoration: const InputDecoration(
                labelText: 'Host:Porta',
                hintText: '192.168.1.15:8080',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, textController.text),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    textController.dispose();

    if (saved != null && saved.trim().isNotEmpty) {
      await widget.controller.updateServerHost(saved);
      await _checkServer();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(
            child: Opacity(
              opacity: 0.22,
              child: SafeRiveAsset(
                assetPath: GameAssets.orangeFog,
                fit: BoxFit.cover,
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        height: 230,
                        child: DotLottieLoader.fromAsset(
                          GameAssets.homeCoverLottie,
                          frameBuilder: (context, dotlottie) {
                            if (dotlottie != null &&
                                dotlottie.animations.isNotEmpty) {
                              return Lottie.memory(
                                dotlottie.animations.values.first,
                                fit: BoxFit.contain,
                              );
                            }
                            return Center(
                              child: Icon(
                                Icons.casino_rounded,
                                size: 96,
                                color: context.palette.accent,
                              ),
                            );
                          },
                          errorBuilder: (context, error, stack) => Center(
                            child: Icon(
                              Icons.casino_rounded,
                              size: 96,
                              color: context.palette.accent,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Encolhe só o necessário para caber numa linha.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'GUESS THE NUMBER',
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AppFonts.display,
                            fontSize: 32,
                            letterSpacing: 1.5,
                            color: context.palette.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Descubra o número secreto dos adversários, sobreviva até o fim e evolua até o Nível 30.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          color: context.palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 28),
                      SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: FilledButton.icon(
                          onPressed: comClique(context, widget.onContinue),
                          icon: const Icon(Icons.play_arrow_rounded, size: 28),
                          label: const Text(
                            'ENTRAR NO JOGO',
                            style: TextStyle(fontSize: 16),
                          ),
                        ),
                      ),
                      InstallHint(
                        navegador: widget.navegador,
                        dispensada: widget.controller.installHintDismissed,
                        aoFechar: widget.controller.dismissInstallHint,
                      ),
                      if (!widget.controller.isPublished) ...[
                        const SizedBox(height: 16),
                        InkWell(
                          onTap: _openServerDialog,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: context.palette.surface.withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: context.palette.surfaceLight),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.circle,
                                  size: 10,
                                  color: _serverOnline == true
                                      ? context.palette.success
                                      : (_serverOnline == false
                                            ? context.palette.danger
                                            : context.palette.gold),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Servidor: ${widget.controller.serverHost}',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: context.palette.textSecondary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.settings_rounded,
                                  size: 16,
                                  color: context.palette.accent,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
