import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/core/widgets/player_card_widget.dart';
import 'package:where_is_fut/core/theme/app_theme.dart';
import 'package:where_is_fut/features/cards/domain/player_attributes.dart';

void main() {
  testWidgets(
    'renderizar quatro tiers, nomes longos e carta compacta sem overflow',
    (tester) async {
      for (final value in [60, 65, 80, 90]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Scaffold(
                body: Center(
                  child: PlayerCardWidget(
                    uid: 'u',
                    name: 'Nome muito longo para a carta do jogador',
                    position: 'goleiro',
                    width: value == 60 ? 104 : 264,
                    attributes: PlayerAttributes(
                      rit: value,
                      fin: value,
                      pas: value,
                      dri: value,
                      def: value,
                      fis: value,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('GOL'), findsOneWidget);
        expect(find.byKey(const ValueKey('card-overall-u')), findsOneWidget);
      }
    },
  );
}
