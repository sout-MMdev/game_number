import 'package:flutter/material.dart';

import '../../core/audio/audio_scope.dart';
import '../../core/constants/game_assets.dart';
import '../../core/state/game_controller.dart';
import '../../core/theme/app_palette.dart';
import '../../core/widgets/safe_rive_asset.dart';
import '../../models/game_models.dart';

class ProfileSetupScreen extends StatefulWidget {
  final GameController controller;
  final bool isEditing;
  final VoidCallback onSaved;

  /// "Sair" da criação do perfil (a conta ainda não tem nick). Na edição não
  /// aparece: o painel já tem o seu.
  final VoidCallback? onSignOut;

  const ProfileSetupScreen({
    super.key,
    required this.controller,
    this.isEditing = false,
    required this.onSaved,
    this.onSignOut,
  });

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  late final TextEditingController _nickController;
  late PlayerColor _selectedColor;

  @override
  void initState() {
    super.initState();
    final profile = widget.controller.profile;
    _nickController = TextEditingController(
      text: profile?.nick ?? widget.controller.savedNick ?? '',
    );
    _selectedColor =
        profile?.color ?? widget.controller.savedColor ?? PlayerColor.blue;
  }

  @override
  void dispose() {
    _nickController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final nick = _nickController.text.trim();
    if (nick.length < 2 || nick.length > 16) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Escolha um nick entre 2 e 16 caracteres.'),
        ),
      );
      return;
    }

    final ok = await widget.controller.syncProfile(
      nick: nick,
      color: _selectedColor,
    );
    if (!mounted) return;
    // Sessão encerrada (ex.: login vencido): a mensagem é da tela de login.
    if (!widget.controller.isSignedIn) return;

    if (ok) {
      widget.onSaved();
    } else if (widget.controller.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.controller.errorMessage!)),
      );
      widget.controller.consumeMessages();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colorValue = palette.playerFill(_selectedColor);
    final colorInk = palette.playerInk(_selectedColor);

    return Scaffold(
      appBar: widget.isEditing
          ? AppBar(title: const Text('Editar Perfil'))
          : widget.onSignOut == null
          ? null
          : AppBar(
              automaticallyImplyLeading: false,
              actions: [
                TextButton.icon(
                  key: const Key('profile-sign-out'),
                  onPressed: widget.onSignOut,
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Sair'),
                ),
                const SizedBox(width: 4),
              ],
            ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AnimatedBuilder(
                animation: widget.controller,
                builder: (context, _) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          width: 112,
                          height: 112,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: colorValue.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                            border: Border.all(color: colorInk, width: 4),
                          ),
                          child: const SafeRiveAsset(
                            assetPath: GameAssets.followEyes,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        widget.isEditing
                            ? 'Personalize seu Jogador'
                            : 'Crie seu Jogador',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Você pode trocar seu nick e cor quantas vezes quiser. Em uma mesma partida, cada jogador precisa ter nick e cor únicos.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: context.palette.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        controller: _nickController,
                        maxLength: 16,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          labelText: 'Seu Nick',
                          hintText: 'Ex.: Maxuel',
                          prefixIcon: Icon(Icons.person_rounded),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Escolha a cor do seu personagem:',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: PlayerColor.values.map((color) {
                          final selected = color == _selectedColor;
                          final c = palette.playerFill(color);
                          final ink = palette.playerInk(color);
                          final fg = palette.onPlayerFill(color);
                          return ChoiceChip(
                            selected: selected,
                            showCheckmark: true,
                            checkmarkColor: fg,
                            selectedColor: c,
                            backgroundColor: context.palette.surface,
                            side: BorderSide(
                              color: selected
                                  // O anel do escolhido é branco no escuro (como
                                  // sempre foi) e a cor do texto no claro.
                                  ? (Theme.of(context).brightness ==
                                            Brightness.dark
                                        ? Colors.white // tema: anel do escuro
                                        : palette.textPrimary)
                                  : ink,
                              width: selected ? 2 : 1.2,
                            ),
                            label: Text(
                              color.labelPt,
                              style: TextStyle(
                                color: selected ? fg : context.palette.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            avatar: CircleAvatar(
                              backgroundColor: c,
                              radius: 8,
                            ),
                            onSelected: (_) {
                              setState(() => _selectedColor = color);
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 28),
                      SizedBox(
                        height: 52,
                        child: FilledButton(
                          onPressed: comClique(
                            context,
                            widget.controller.isLoading ? null : _submit,
                          ),
                          child: widget.controller.isLoading
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : Text(
                                  widget.isEditing
                                      ? 'SALVAR ALTERAÇÕES'
                                      : 'IR PARA O PAINEL',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
