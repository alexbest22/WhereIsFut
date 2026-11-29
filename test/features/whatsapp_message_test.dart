import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_is_fut/core/theme/app_theme.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';
import 'package:where_is_fut/features/groups/presentation/group_providers.dart';
import 'package:where_is_fut/features/groups/presentation/invite_share.dart';
import 'package:where_is_fut/features/matches/domain/live_match_models.dart';
import 'package:where_is_fut/features/matches/domain/match_repository.dart';
import 'package:where_is_fut/features/matches/domain/whatsapp_message.dart';
import 'package:where_is_fut/features/matches/presentation/live_providers.dart';
import 'package:where_is_fut/features/matches/presentation/match_providers.dart';
import 'package:where_is_fut/features/matches/presentation/teams_screen.dart';

import '../support/fake_live_match_repository.dart';

class _RecordingSharer implements InviteSharer {
  final texts = <String>[];
  @override
  Future<void> share(String text, {required String subject}) async {
    texts.add(text);
  }
}

void main() {
  test('montar a lista numerada com vagas livres e espera', () {
    final text = attendanceListMessage(
      groupName: ' Futsal de Quarta ',
      location: 'Quadra Central',
      when: '03/12/2026 às 19:00',
      line: ['Ana', 'Beto', 'Caio'],
      lineCapacity: 4,
      keepers: ['Duda'],
      keeperCapacity: 2,
      lineWaiting: ['Edu'],
      siteUrl: 'https://where-is-fut.web.app',
    );
    expect(
      text,
      [
        '⚽ *Futsal de Quarta*',
        '🗓️ 03/12/2026 às 19:00',
        '📍 Quadra Central',
        '',
        '*Linha (3/4)*',
        '1. Ana',
        '2. Beto',
        '3. Caio',
        '4.',
        '',
        '*Goleiros (1/2)*',
        '1. Duda',
        '2.',
        '',
        '*Espera de linha*',
        '1. Edu',
        '',
        'Confirme sua presença no WhereIsFut: https://where-is-fut.web.app',
      ].join('\n'),
    );
  });

  test('omitir local, goleiros e espera quando não existem', () {
    final text = attendanceListMessage(
      groupName: 'Racha',
      location: '  ',
      when: 'hoje',
      line: const [],
      lineCapacity: 2,
      keepers: const [],
      keeperCapacity: 0,
      siteUrl: 'site',
    );
    expect(text, isNot(contains('📍')));
    expect(text, isNot(contains('Goleiros')));
    expect(text, isNot(contains('Espera')));
    expect(text, contains('*Linha (0/2)*\n1.\n2.'));
  });

  test('listar os times em ordem com goleiro marcado e média', () {
    final text = teamsMessage(
      groupName: 'Racha',
      when: '03/12/2026 às 19:00',
      teams: {
        'B': [(name: 'Rival', position: 'pivo')],
        'A': [
          (name: 'Duda', position: 'goleiro'),
          (name: 'Ana', position: 'ala'),
        ],
      },
      averages: {'A': '70,5', 'B': '71,0'},
      siteUrl: 'site',
    );
    expect(
      text,
      [
        '⚽ *Racha* · times sorteados',
        '🗓️ 03/12/2026 às 19:00',
        '',
        '*Time A* · média 70,5',
        '🧤 Duda (Goleiro)',
        '• Ana (Ala)',
        '',
        '*Time B* · média 71,0',
        '• Rival (Pivô)',
        '',
        'Times sorteados com equilíbrio pelo WhereIsFut: site',
      ].join('\n'),
    );
  });

  testWidgets('compartilhar e copiar os times sorteados', (t) async {
    final repo = FakeLiveMatches(() => DateTime.utc(2026, 12, 3));
    repo.state = const LiveMatchState(
      status: 'aberta',
      drawId: 'draw',
      rosterVersion: 4,
    );
    addTearDown(repo.close);
    final sharer = _RecordingSharer();
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          liveRepositoryProvider('owner').overrideWithValue(repo),
          inviteSharerProvider.overrideWithValue(sharer),
          groupDetailsProvider(('owner', 'g')).overrideWith(
            (ref) => Stream.value(
              const PeladaGroup(
                id: 'g',
                name: 'Futsal de Quarta',
                location: 'Quadra Central',
                timeZone: 'America/Sao_Paulo',
              ),
            ),
          ),
          matchProvider(('owner', 'g', 'm')).overrideWith(
            (ref) => Stream.value(
              FootballMatch(
                id: 'm',
                groupId: 'g',
                startsAt: DateTime.utc(2026, 12, 3, 22),
                maxPlayers: 10,
                maxGoalkeepers: 2,
                status: MatchStatus.aberta,
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const TeamsScreen(
            uid: 'owner',
            groupId: 'g',
            matchId: 'm',
            canManage: true,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final button = find.byKey(const Key('teams-share'));
    await t.ensureVisible(button);
    await t.tap(button);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('share-message-send')));
    await t.pumpAndSettle();
    expect(sharer.texts, hasLength(1));
    final text = sharer.texts.single;
    expect(text, startsWith('⚽ *Futsal de Quarta* · times sorteados'));
    expect(text, contains('03/12/2026 às 19:00'));
    expect(text, contains('*Time A*'));
    expect(text, contains('• Dono (Ala)'));
    expect(text, contains('🧤 Goleiro (Goleiro)'));

    await t.tap(button);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('share-message-copy')));
    await t.pumpAndSettle();
    expect(copied, text);
    expect(find.text('Texto copiado. É só colar no grupo.'), findsOneWidget);
  });
}
