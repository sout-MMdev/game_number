import 'package:flutter/material.dart';

import '../../core/constants/game_assets.dart';
import '../../core/state/game_controller.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_fonts.dart';
import '../../core/widgets/safe_rive_asset.dart';

/// Cobre o app enquanto o servidor publicado acorda (o plano grátis dorme
/// depois de 15 min sem uso) e, se ele não responder, oferece "Tentar de novo".
class ServerWakeScreen extends StatelessWidget {
  final GameController controller;

  const ServerWakeScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final failed = controller.serverWakeStatus == ServerWakeStatus.failed;
    return Scaffold(
      key: const ValueKey('server-wake-screen'),
      backgroundColor: context.palette.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  failed ? Icons.cloud_off_rounded : Icons.cloud_sync_rounded,
                  size: 56,
                  color: failed ? context.palette.danger : context.palette.accent,
                ),
                const SizedBox(height: 20),
                Text(
                  failed ? 'O servidor não respondeu.' : 'Acordando o servidor…',
                  textAlign: TextAlign.center,
                  style: AppFonts.displayStyle.copyWith(
                    fontSize: 28,
                    color: context.palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                if (failed)
                  FilledButton(
                    key: const ValueKey('server-wake-retry'),
                    onPressed: controller.retryServerWake,
                    child: const Text('Tentar de novo'),
                  )
                else ...[
                  Text(
                    'Isso pode levar até 1 min.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: context.palette.textSecondary,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 24),
                  const SizedBox(
                    height: 72,
                    key: Key('wake-spinner'),
                    child: SafeRiveAsset(assetPath: GameAssets.sparkSpinner),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
