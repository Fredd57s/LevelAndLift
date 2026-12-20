import 'package:level_and_lift_app/features/auth/domain/user_entity.dart';
import 'package:level_and_lift_app/features/auth/presentation/providers/auth_provider.dart';
import 'package:level_and_lift_app/features/rpg_engine/data/dashboard_game_repository.dart';
import 'package:level_and_lift_app/features/rpg_engine/data/progression_repository.dart';
import 'package:level_and_lift_app/features/rpg_engine/domain/player_stats.dart';

class DashboardAccount extends AuthProvider {
  DashboardAccount() {
    switchTo('fixture');
  }
  void switchTo(String? id) {
    currentUser = id == null ? null : UserEntity(id: id, username: 'Freddy');
    notifyListeners();
  }
}

class DashboardGameFixture extends DashboardGameRepository {
  int xp = 100, hp = 90, pending = 0, reads = 0, rewardReads = 0;
  bool failPlayer = false, failRewards = false;
  Future<PlayerStats>? playerResponse;
  @override
  Future<PlayerStats> player(String owner) async {
    reads++;
    if (failPlayer) throw StateError('Gamificación fuera de línea');
    return playerResponse ?? PlayerStats(id: owner, level: 1, xp: xp, hp: hp);
  }

  @override
  Future<int> pendingRewards() async {
    rewardReads++;
    if (failRewards) throw StateError('Recompensas fuera de línea');
    return pending;
  }
}

class DashboardProgressFixture extends ProgressionRepository {
  bool failOverview = false, failQuests = false, paused = false, empty = false;
  int reads = 0, questReads = 0, pauseCalls = 0, resumeCalls = 0;
  Future<Map<String, dynamic>>? overviewResponse;
  Future<List<Map<String, dynamic>>>? questsResponse;
  @override
  Future<Map<String, dynamic>> overview() async {
    reads++;
    if (failOverview) throw StateError('Progreso fuera de línea');
    return overviewResponse ??
        {
          'today': '2026-11-02',
          'compliance': {
            'currentDays': empty ? 0 : 6,
            'bestDays': 6,
            'currentWeeks': empty ? 0 : 2,
            'bestWeeks': 2,
            'completedDaysThisWeek': empty ? 0 : 1,
            'plannedDaysThisWeek': empty
                ? 0
                : paused
                ? 1
                : 2,
          },
          'pauses': [
            if (paused) {'start': '2026-11-02', 'end': null},
          ],
          'suggestions': [],
          'aiAvailable': true,
        };
  }

  @override
  Future<List<Map<String, dynamic>>> quests() async {
    questReads++;
    if (failQuests) throw StateError('Entrenamientos fuera de línea');
    return questsResponse ??
        (empty
            ? []
            : [
                {
                  'questId': 'q1',
                  'title': 'Press',
                  'status': 'COMPLETED',
                  'scheduledDate': '2026-11-02',
                  'exercises': [],
                },
                {
                  'questId': 'q2',
                  'title': 'Piernas',
                  'status': paused ? 'PAUSED' : 'PENDING',
                  'scheduledDate': '2026-11-03',
                  'exercises': [],
                },
                {
                  'questId': 'q3',
                  'title': 'Descanso',
                  'status': 'PAUSED',
                  'scheduledDate': '2026-11-04',
                  'exercises': [],
                },
              ]);
  }

  @override
  Future<void> pause(String? end, String reason) async {
    pauseCalls++;
    paused = true;
  }

  @override
  Future<void> resume() async {
    resumeCalls++;
    paused = false;
  }
}
