import 'package:flutter/material.dart';

import '../theme/app_palette.dart';

/// Faixa exibida sob a AppBar enquanto o app tenta reconectar ao servidor.
///
/// Usar em `AppBar.bottom`: quando [visible] é falso não ocupa espaço.
class ReconnectingBanner extends StatelessWidget implements PreferredSizeWidget {
  static const double _height = 34;

  final bool visible;

  const ReconnectingBanner({super.key, required this.visible});

  @override
  Size get preferredSize => Size.fromHeight(visible ? _height : 0);

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();

    return Container(
      height: _height,
      width: double.infinity,
      color: context.palette.gold.withValues(alpha: 0.18),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.wifi_off_rounded, size: 16, color: context.palette.gold),
          SizedBox(width: 8),
          Flexible(
            child: Text(
              'Reconectando ao servidor…',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.palette.gold,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
