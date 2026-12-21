import '../../../core/network/training_api.dart';
import '../domain/achievement.dart';

class AchievementsRepository {
  final TrainingApi _api;
  AchievementsRepository({TrainingApi? api}) : _api = api ?? TrainingApi();
  Future<AchievementSummary> read() async => AchievementSummary.fromJson(
    Map<String, dynamic>.from(
      await _api.request('GET', '/player/achievements') as Map,
    ),
  );
}
