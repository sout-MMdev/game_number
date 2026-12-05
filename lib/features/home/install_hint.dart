import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/platform/navegador.dart';
import '../../core/theme/app_palette.dart';

/// A dica só aparece no celular, fora do app instalado, e se a pessoa ainda
/// não a fechou. No Android só quando o navegador já ofereceu a instalação.
bool deveMostrarDica(Navegador n, {required bool dispensada}) =>
    n.celular &&
    !n.instalado &&
    !dispensada &&
    (n.iPhone || (n.android && n.podePedirInstalacao));

/// Aviso na tela inicial para instalar o jogo na tela de início do celular.
class InstallHint extends StatefulWidget {
  final Navegador navegador;
  final bool dispensada;
  final Future<void> Function() aoFechar;

  const InstallHint({
    super.key,
    required this.navegador,
    required this.dispensada,
    required this.aoFechar,
  });

  @override
  State<InstallHint> createState() => _InstallHintState();
}

class _InstallHintState extends State<InstallHint> {
  bool _escondida = false;
  StreamSubscription<void>? _assinatura;

  @override
  void initState() {
    super.initState();
    _assinar();
  }

  @override
  void didUpdateWidget(InstallHint antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.navegador != widget.navegador) {
      _assinatura?.cancel();
      _assinar();
    }
  }

  void _assinar() {
    _assinatura = widget.navegador.mudancas.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _assinatura?.cancel();
    super.dispose();
  }

  Future<void> _instalar() async {
    final aceitou = await widget.navegador.pedirInstalacao();
    if (!mounted) return;
    // A oferta some depois do aviso: relê a visibilidade.
    setState(() {
      if (aceitou) _escondida = true;
    });
  }

  Future<void> _fechar() async {
    setState(() => _escondida = true);
    await widget.aoFechar();
  }

  @override
  Widget build(BuildContext context) {
    if (_escondida ||
        !deveMostrarDica(widget.navegador, dispensada: widget.dispensada)) {
      return const SizedBox.shrink();
    }
    final palette = context.palette;
    final iPhone = widget.navegador.iPhone;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        key: const Key('install-hint'),
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.surfaceLight),
        ),
        child: Row(
          children: [
            Icon(Icons.install_mobile_rounded, color: palette.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    iPhone
                        ? 'Para instalar: toque em Compartilhar (ou em "⋯" e depois Compartilhar) e escolha "Adicionar à Tela de Início".'
                        : 'Instale o jogo para abrir pela tela inicial.',
                    style: TextStyle(fontSize: 13, color: palette.textPrimary),
                  ),
                  if (!iPhone) ...[
                    const SizedBox(height: 8),
                    FilledButton.tonal(
                      key: const Key('install-hint-button'),
                      onPressed: _instalar,
                      child: const Text('Instalar o jogo'),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              key: const Key('install-hint-close'),
              tooltip: 'Fechar',
              icon: const Icon(Icons.close_rounded),
              onPressed: _fechar,
            ),
          ],
        ),
      ),
    );
  }
}
