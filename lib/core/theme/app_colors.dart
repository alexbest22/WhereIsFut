import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  static const background = Color(0xff0b0e14),
      surface = Color(0xff151a24),
      primary = Color(0xff00e676),
      cyan = Color(0xff00e5ff),
      magenta = Color(0xffff2a85);
  static const text = Color(0xfff3f6fa),
      muted = Color(0xffa8b3c5),
      border = Color(0x14ffffff);

  /// Fundo translúcido das ações secundárias (botões tonais, ícones em
  /// círculo): a cor de destaque aparece sem pesar como um botão sólido.
  static const primaryTint = Color(0x2400e676);

  /// Fundo da ação de recusa ("Não vou"), no mesmo formato tonal.
  static const errorTint = Color(0x24ff7893), error = Color(0xffff7893);

  /// Destaque dos goleiros e das defesas.
  static const keeper = Color(0xffffd166);
}
