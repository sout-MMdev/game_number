import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/game_models.dart';

/// Pergunta em quem usar [card]. Devolve o id do alvo, ou null se cancelou.
Future<String?> showCardTargetDialog(
  BuildContext context, {
  required CardType card,
  required List<MatchPlayer> targets,
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text('Usar ${card.emoji} ${card.labelPt} em quem?'),
      children: [
        for (final t in targets)
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(t.playerId),
            child: Text(t.nick, style: const TextStyle(fontSize: 16)),
          ),
      ],
    ),
  );
}

/// Pede o número novo do Coringa: 1..[maxRange] e diferente de [current].
Future<int?> showSwapNumberDialog(
  BuildContext context, {
  required int maxRange,
  required int? current,
}) {
  return showDialog<int>(
    context: context,
    builder: (_) => _SwapNumberDialog(maxRange: maxRange, current: current),
  );
}

class _SwapNumberDialog extends StatefulWidget {
  final int maxRange;
  final int? current;

  const _SwapNumberDialog({required this.maxRange, required this.current});

  @override
  State<_SwapNumberDialog> createState() => _SwapNumberDialogState();
}

class _SwapNumberDialogState extends State<_SwapNumberDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final value = int.tryParse(_controller.text.trim());
    if (value == null || value < 1 || value > widget.maxRange) {
      setState(
        () => _error = 'Digite um número válido entre 1 e ${widget.maxRange}.',
      );
      return;
    }
    if (value == widget.current) {
      setState(() => _error = 'Escolha um número diferente do atual.');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Escolha seu número novo (1 a ${widget.maxRange})'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
        decoration: InputDecoration(
          hintText: '1 a ${widget.maxRange}',
          errorText: _error,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _confirm(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('CANCELAR'),
        ),
        FilledButton(
          onPressed: _confirm,
          child: const Text('CONFIRMAR'),
        ),
      ],
    );
  }
}
