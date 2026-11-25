import 'package:material_ui/material_ui.dart';

/// Texto com algarismos de largura fixa, para relógios que mudam a cada
/// segundo.
///
/// A Oswald embarcada tem algarismos proporcionais ("1" ocupa 0,378 em e "0",
/// 0,517 em) e não oferece o recurso `tnum`, então
/// `FontFeature.tabularFigures()` não tem efeito nela. Cada algarismo fica numa
/// caixa da largura do mais largo e o texto não "treme" ao contar.
class TabularDigits extends StatelessWidget {
  const TabularDigits(
    this.text, {
    super.key,
    required this.style,
    this.digitWidthEm = .52,
  });
  final String text;
  final TextStyle style;

  /// Largura de cada algarismo, em frações do tamanho da fonte.
  final double digitWidthEm;

  static bool _isDigit(int unit) => unit >= 0x30 && unit <= 0x39;

  @override
  Widget build(BuildContext context) {
    final width =
        MediaQuery.textScalerOf(context).scale(style.fontSize ?? 14) *
        digitWidthEm;
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final unit in text.codeUnits)
            _isDigit(unit)
                ? SizedBox(
                    width: width,
                    child: Text(
                      String.fromCharCode(unit),
                      style: style,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      softWrap: false,
                    ),
                  )
                : Text(String.fromCharCode(unit), style: style, maxLines: 1),
        ],
      ),
    );
  }
}
