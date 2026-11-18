import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_fut/features/cards/domain/player_attributes.dart';
import 'package:where_is_fut/features/groups/domain/group_ranking.dart';
import 'package:where_is_fut/features/groups/domain/group_repository.dart';

void main() {
  test(
    'classificar top 3 por categoria restrito aos integrantes ativos e partidas do grupo',
    () {
      const members = [
        GroupMember(
          uid: 'dono',
          name: 'Dono Ala',
          position: 'ala',
          role: GroupRole.proprietario,
        ),
        GroupMember(
          uid: 'artilheiro',
          name: 'Matador Pivô',
          position: 'pivo',
          role: GroupRole.jogador,
        ),
        GroupMember(
          uid: 'garcom',
          name: 'Maestro Fixo',
          position: 'fixo',
          role: GroupRole.administrador,
        ),
        GroupMember(
          uid: 'goleiro-a',
          name: 'Muralha A',
          position: 'goleiro',
          role: GroupRole.jogador,
        ),
        GroupMember(
          uid: 'goleiro-b',
          name: 'Muralha B',
          position: 'goleiro',
          role: GroupRole.jogador,
        ),
      ];

      final attributesByUid = {
        'dono': const PlayerAttributes(
          rit: 86,
          fin: 80,
          pas: 84,
          dri: 86,
          def: 65,
          fis: 70,
        ),
        'artilheiro': const PlayerAttributes(
          rit: 88,
          fin: 92,
          pas: 75,
          dri: 86,
          def: 60,
          fis: 72,
        ),
        'garcom': const PlayerAttributes(
          rit: 68,
          fin: 62,
          pas: 78,
          dri: 68,
          def: 76,
          fis: 74,
        ),
        'goleiro-a': const PlayerAttributes(
          rit: 74,
          fin: 60,
          pas: 72,
          dri: 62,
          def: 86,
          fis: 78,
        ),
        'goleiro-b': const PlayerAttributes(),
      };

      final matches = [
        const GroupMatchRecord(
          matchId: 'partida-1',
          scoreA: 3,
          scoreB: 0,
          players: [
            GroupMatchPlayerRecord(
              uid: 'artilheiro',
              position: 'pivo',
              team: 'A',
              goals: 2,
              assists: 1,
              saves: 0,
            ),
            GroupMatchPlayerRecord(
              uid: 'garcom',
              position: 'fixo',
              team: 'A',
              goals: 1,
              assists: 2,
              saves: 2,
            ),
            GroupMatchPlayerRecord(
              uid: 'goleiro-a',
              position: 'goleiro',
              team: 'A',
              goals: 0,
              assists: 0,
              saves: 5,
              // Team A conceded 0 (scoreB == 0) -> 1 clean sheet
            ),
            GroupMatchPlayerRecord(
              uid: 'dono',
              position: 'ala',
              team: 'B',
              goals: 0,
              assists: 0,
              saves: 1,
            ),
            GroupMatchPlayerRecord(
              uid: 'goleiro-b',
              position: 'goleiro',
              team: 'B',
              goals: 0,
              assists: 0,
              saves: 3,
            ),
            // Jogador removido não está em `members` e deve ser ignorado
            GroupMatchPlayerRecord(
              uid: 'inativo-removido',
              position: 'pivo',
              team: 'B',
              goals: 10,
              assists: 10,
              saves: 10,
            ),
          ],
        ),
        const GroupMatchRecord(
          matchId: 'partida-2',
          scoreA: 2,
          scoreB: 1,
          players: [
            GroupMatchPlayerRecord(
              uid: 'dono',
              position: 'ala',
              team: 'A',
              goals: 2,
              assists: 1,
              saves: 0,
            ),
            GroupMatchPlayerRecord(
              uid: 'garcom',
              position: 'fixo',
              team: 'A',
              goals: 0,
              assists: 2,
              saves: 1,
            ),
            GroupMatchPlayerRecord(
              uid: 'artilheiro',
              position: 'pivo',
              team: 'B',
              goals: 1,
              assists: 0,
              saves: 0,
            ),
            GroupMatchPlayerRecord(
              uid: 'goleiro-a',
              position: 'goleiro',
              team: 'A',
              goals: 0,
              assists: 0,
              saves: 2,
            ),
          ],
        ),
      ];

      final ranking = GroupRanking.calculate(
        members: members,
        attributesByUid: attributesByUid,
        matches: matches,
      );

      expect(ranking.completedMatches, 2);
      expect(
        ranking.topOverall.map((e) => e.uid).toList(),
        ['artilheiro', 'dono', 'goleiro-a'],
      );
      expect(
        ranking.topScorers.map((e) => (e.uid, e.goals)).toList(),
        [('artilheiro', 3), ('dono', 2), ('garcom', 1)],
      );
      expect(
        ranking.topAssists.map((e) => (e.uid, e.assists)).toList(),
        [('garcom', 4), ('artilheiro', 1), ('dono', 1)],
      );
      expect(
        ranking.topGoalkeepers
            .map((e) => (e.uid, e.saves, e.cleanSheets))
            .toList(),
        [('goleiro-a', 7, 1), ('goleiro-b', 3, 0)],
      );
    },
  );

  test(
    'rejeitar partidas duplicadas, placar negativo ou jogador repetido na mesma partida',
    () {
      const members = [
        GroupMember(
          uid: 'u1',
          name: 'Jogador 1',
          position: 'ala',
          role: GroupRole.proprietario,
        ),
      ];
      expect(
        () => GroupRanking.calculate(
          members: members,
          attributesByUid: const {},
          matches: const [
            GroupMatchRecord(matchId: 'm1', scoreA: -1, scoreB: 0, players: []),
          ],
        ),
        throwsFormatException,
      );
      expect(
        () => GroupRanking.calculate(
          members: members,
          attributesByUid: const {},
          matches: const [
            GroupMatchRecord(matchId: 'm1', scoreA: 1, scoreB: 0, players: []),
            GroupMatchRecord(matchId: 'm1', scoreA: 2, scoreB: 1, players: []),
          ],
        ),
        throwsFormatException,
      );
      expect(
        () => GroupRanking.calculate(
          members: members,
          attributesByUid: const {},
          matches: const [
            GroupMatchRecord(
              matchId: 'm1',
              scoreA: 1,
              scoreB: 0,
              players: [
                GroupMatchPlayerRecord(
                  uid: 'u1',
                  position: 'ala',
                  team: 'A',
                  goals: 1,
                  assists: 0,
                  saves: 0,
                ),
                GroupMatchPlayerRecord(
                  uid: 'u1',
                  position: 'ala',
                  team: 'B',
                  goals: 0,
                  assists: 0,
                  saves: 0,
                ),
              ],
            ),
          ],
        ),
        throwsFormatException,
      );
    },
  );
}
