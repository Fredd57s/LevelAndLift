import 'dart:async';

import 'package:level_and_lift_app/core/network/training_api.dart';
import 'package:level_and_lift_app/features/auth/presentation/providers/auth_provider.dart';
import 'package:level_and_lift_app/features/notifications/data/notifications_repository.dart';
import 'package:level_and_lift_app/features/notifications/domain/notification.dart';
import 'package:level_and_lift_app/features/rpg_engine/domain/player_stats.dart';
import 'package:level_and_lift_app/features/athlete_profile/data/sports_profile_repository.dart';
import 'package:level_and_lift_app/features/athlete_profile/domain/sports_profile.dart';
import 'package:level_and_lift_app/features/achievements/data/achievements_repository.dart';
import 'package:level_and_lift_app/features/achievements/domain/achievement.dart';

import 'dashboard_fixture.dart';

const preferences22 = ReminderPreferences(
  missionAlerts: true,
  recordAlerts: true,
  levelAlerts: true,
  stagnationAlerts: true,
  remindersEnabled: true,
  reminderTime: '08:00',
);
final today22 = DateTime.utc(2026, 12, 20, 12);

class RecoveryGame22 extends DashboardGameFixture {
  final values = <String, PlayerStats>{};
  Completer<PlayerStats>? delayedRecovery;
  int posts = 0;
  bool failAfterCommit = false;
  @override
  Future<PlayerStats> player(String owner) async {
    if (playerResponse != null) return playerResponse!;
    return values[owner] ?? PlayerStats(id: owner, level: 1, xp: 100, hp: 90);
  }

  @override
  Future<PlayerStats> recover(String owner) async {
    posts++;
    if (delayedRecovery != null) return delayedRecovery!.future;
    final previous = await player(owner);
    final next = PlayerStats(
      id: owner,
      level: previous.level,
      xp: previous.xp,
      hp: (previous.hp + 25).clamp(0, 100),
      lastRecoveryDate: '2026-12-20',
    );
    values[owner] = next;
    if (failAfterCommit) {
      throw const TrainingApiException(
        'La respuesta tardó demasiado. Actualiza el estado.',
      );
    }
    return next;
  }
}

class MemoryNotifications22 extends NotificationsRepository {
  MemoryNotifications22(this.auth);
  final AuthProvider auth;
  String get owner => auth.currentUser!.id;
  final records = <String, List<AthleteNotification>>{};
  final settings = <String, ReminderPreferences>{};
  bool failList = false, failCount = false, failSave = false, failRead = false;
  int writes = 0, saves = 0;
  Future<List<AthleteNotification>>? delayedList;
  Future<int>? delayedCount;
  Completer<void>? delayedRead;
  Completer<ReminderPreferences>? delayedSave;
  List<AthleteNotification> owned(String id) => records[id] ?? [];
  @override
  Future<List<AthleteNotification>> list() async {
    if (failList) {
      throw const TrainingApiException('Bandeja temporalmente fuera de línea');
    }
    return delayedList ?? owned(owner).take(100).toList();
  }

  @override
  Future<int> unreadCount() async {
    if (failCount) {
      throw const TrainingApiException('Conteo temporalmente fuera de línea');
    }
    return delayedCount ?? owned(owner).where((m) => !m.read).length;
  }

  @override
  Future<void> markRead(String id) async {
    final user = owner;
    writes++;
    if (delayedRead != null) await delayedRead!.future;
    if (failRead) {
      throw const TrainingApiException('No se pudo guardar la lectura.');
    }
    records[user] = owned(user)
        .map((m) => m.id == id ? m.asRead() : m)
        .toList();
  }

  @override
  Future<ReminderPreferences> preferences() async =>
      settings[owner] ?? preferences22;
  @override
  Future<ReminderPreferences> savePreferences(ReminderPreferences value) async {
    final user = owner;
    saves++;
    if (failSave) {
      throw const TrainingApiException(
        'No se pudieron guardar las preferencias.',
      );
    }
    final result = delayedSave == null ? value : await delayedSave!.future;
    settings[user] = result;
    return result;
  }
}

class Profiles22 extends SportsProfileRepository {
  Profiles22(this.auth);
  final AuthProvider auth;
  final values = <String, SportsProfile>{};
  @override
  Future<SportsProfile> read() async =>
      values[auth.currentUser!.id] ?? const SportsProfile();
  @override
  Future<SportsProfile> save(SportsProfile value) async {
    final saved = SportsProfile.fromJson({
      ...value.toJson(),
      'version': value.version + 1,
    });
    values[auth.currentUser!.id] = saved;
    return saved;
  }
}

class Achievements22 extends AchievementsRepository {
  @override
  Future<AchievementSummary> read() async => const AchievementSummary(
    unlocked: 0,
    total: 4,
    percentage: 0,
    timeZone: 'America/Guayaquil',
    achievements: [],
  );
}

AthleteNotification message22(String id, {bool read = false}) =>
    AthleteNotification(
      id: id,
      message: 'Aviso $id',
      read: read,
      type: 'MISSION',
      createdAt: DateTime.utc(2026, 12, 20, 12),
    );
