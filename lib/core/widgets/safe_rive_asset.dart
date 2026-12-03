import 'package:flutter/material.dart';
import 'package:rive/rive.dart';

/// Renderiza uma animação Rive (.riv) no app e permite usar fallback leve
/// em testes de widget (onde a DLL nativa do Rive não é carregada).
class SafeRiveAsset extends StatelessWidget {
  static bool useFallbackInTests = false;

  final String assetPath;
  final BoxFit fit;
  final double? width;
  final double? height;
  final Widget? fallback;

  const SafeRiveAsset({
    super.key,
    required this.assetPath,
    this.fit = BoxFit.contain,
    this.width,
    this.height,
    this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    if (useFallbackInTests) {
      return SizedBox(
        width: width,
        height: height,
        child: fallback ?? const SizedBox.shrink(),
      );
    }

    return SizedBox(
      width: width,
      height: height,
      child: RiveAnimation.asset(
        assetPath,
        fit: fit,
        placeHolder: fallback ?? const SizedBox.shrink(),
      ),
    );
  }
}
