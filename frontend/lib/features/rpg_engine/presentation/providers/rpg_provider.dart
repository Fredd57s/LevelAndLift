import 'package:flutter/material.dart';

import '../../../quests/data/quest_repository.dart';
import '../../domain/player_stats.dart';
import '../../data/player_repository.dart';

class RpgProvider extends ChangeNotifier {
  PlayerStats player = const PlayerStats(id: '', level: 1, xp: 0, hp: 100);
  final QuestRepository _quests = QuestRepository();
  final PlayerRepository _players = PlayerRepository();
  bool isLoading = false;
  String? lastMessage;
  void clear() {
    player = const PlayerStats(id: '', level: 1, xp: 0, hp: 100);
    lastMessage = null;
    notifyListeners();
  }

  Future<void> loadPlayer(String userId) async {
    player = const PlayerStats(id: '', level: 1, xp: 0, hp: 100);
    lastMessage = null;
    isLoading = true;
    notifyListeners();
    try {
      player = await _players.getStats(userId);
    } catch (e) {
      lastMessage = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> recover() async {
    if (isLoading || player.id.isEmpty) return;
    isLoading = true;
    notifyListeners();
    try {
      player = await _players.recover(player.id);
      lastMessage = 'Recuperación registrada. +25 HP (máximo 100).';
    } catch (e) {
      lastMessage = e.toString().replaceAll('Exception: ', '');
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> submitWorkout(String questId, bool isPersonalRecord) async {
    if (isLoading || player.id.isEmpty) return;
    isLoading = true;
    lastMessage = null;
    notifyListeners();
    try {
      lastMessage = await _quests.completeQuest(
        player.id,
        questId,
        isPersonalRecord,
      );
      player = await _players.getStats(player.id);
    } catch (e) {
      lastMessage = e.toString().replaceAll('Exception: ', '');
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }
}
