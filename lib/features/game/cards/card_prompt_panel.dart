import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/game_models.dart';

/// Aviso com contagem regressiva: Escudo, Bola de fogo, número novo ou a
/// espera pela resposta de outro jogador.
class CardPromptPanel extends StatefulWidget {
  final PendingPrompt prompt;
  final String Function(String playerId) nickOf;
  final int maxRange;

  /// Número secreto atual do jogador: o novo precisa ser diferente.
  final int? currentNumber;
  final ValueChanged<bool> onShield;
  final ValueChanged<bool> onFireball;
  final ValueChanged<int> onNewSecret;

  const CardPromptPanel({
    super.key,
    required this.prompt,
    required this.nickOf,
    required this.maxRange,
    this.currentNumber,
    required this.onShield,
    required this.onFireball,
    required this.onNewSecret,
  });

  @override
  State<CardPromptPanel> createState() => _CardPromptPanelState();
}

class _CardPromptPanelState extends State<CardPromptPanel> {
  final _secretController = TextEditingController();
  Timer? _timer;
  late int _secondsLeft;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  @override
  void didUpdateWidget(CardPromptPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.prompt.id != widget.prompt.id) {
      _secretController.clear();
      _error = null;
      _startCountdown();
    } else if (oldWidget.prompt.deadline != widget.prompt.deadline) {
      // Mesmo aviso reenviado (ex.: resync) com o prazo restante.
      _startCountdown();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _secretController.dispose();
    super.dispose();
  }

  int _remaining() {
    final ms = widget.prompt.deadline.difference(clock.now()).inMilliseconds;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  void _startCountdown() {
    _timer?.cancel();
    _secondsLeft = _remaining();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      // Relê o prazo a cada tick: se o timer ficou pausado (app em segundo
      // plano) a contagem se corrige sozinha.
      setState(() => _secondsLeft = _remaining());
      if (_secondsLeft == 0) _timer?.cancel();
    });
  }

  void _confirmSecret() {
    final value = int.tryParse(_secretController.text.trim());
    if (value == null || value < 1 || value > widget.maxRange) {
      setState(() => _error = 'Digite um número entre 1 e ${widget.maxRange}.');
      return;
    }
    if (value == widget.currentNumber) {
      setState(() => _error = 'Escolha um número diferente do atual.');
      return;
    }
    setState(() => _error = null);
    widget.onNewSecret(value);
  }

  @override
  Widget build(BuildContext context) {
    final prompt = widget.prompt;
    final attacker = prompt.attackerId == null
        ? 'Alguém'
        : widget.nickOf(prompt.attackerId!);

    final String text;
    final List<Widget> actions;
    switch (prompt.kind) {
      case PromptKind.shield:
        text = '🛡️ $attacker chegou perto do seu número! Usar o Escudo?';
        actions = [
          _action('USAR ESCUDO', () => widget.onShield(true)),
          const SizedBox(height: 8),
          _secondary('Não usar', () => widget.onShield(false)),
        ];
      case PromptKind.fireball:
        text = '❄️ Gelo na sua vez! Usar ☄️ Bola de fogo?';
        actions = [
          _action('USAR BOLA DE FOGO', () => widget.onFireball(true)),
          const SizedBox(height: 8),
          _secondary('Passar a vez', () => widget.onFireball(false)),
        ];
      case PromptKind.newSecret:
        text =
            '🛡️ O Escudo funcionou! Escolha seu número novo (1 a ${widget.maxRange}).';
        actions = [
          TextField(
            controller: _secretController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            decoration: InputDecoration(
              hintText: '1 a ${widget.maxRange}',
              errorText: _error,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onSubmitted: (_) => _confirmSecret(),
          ),
          const SizedBox(height: 10),
          _action('CONFIRMAR', _confirmSecret),
          const SizedBox(height: 8),
          const Text(
            'Se não escolher, um número será sorteado.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ];
      case PromptKind.waiting:
        text = 'Aguardando ${widget.nickOf(prompt.playerId)}…';
        actions = const [];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '$_secondsLeft s',
              key: const ValueKey('prompt-countdown'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: AppColors.gold,
              ),
            ),
          ],
        ),
        if (actions.isNotEmpty) const SizedBox(height: 12),
        ...actions,
      ],
    );
  }

  Widget _action(String label, VoidCallback onPressed) => SizedBox(
    height: 48,
    child: FilledButton(
      onPressed: onPressed,
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
    ),
  );

  Widget _secondary(String label, VoidCallback onPressed) =>
      TextButton(onPressed: onPressed, child: Text(label));
}
