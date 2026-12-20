import '../../../core/network/training_api.dart';
import '../domain/player_stats.dart';

/// All public requests use the configured Gateway and its Bearer session.
class DashboardGameRepository {
  DashboardGameRepository({TrainingApi? api}) : api = api ?? TrainingApi();
  final TrainingApi api;

  Future<PlayerStats> player(String owner) async => PlayerStats.fromJson(
    owner,
    await api.request('GET', '/player/stats') as Map<String, dynamic>,
  );

  Future<PlayerStats> recover(String owner) async => PlayerStats.fromJson(
    owner,
    await api.request('POST', '/player/recover') as Map<String, dynamic>,
  );

  Future<int> pendingRewards() async {
    final data =
        await api.request('GET', '/player/rewards') as Map<String, dynamic>;
    final count = data['pendingCount'];
    if (count is! int || count < 0) {
      throw const TrainingApiException(
        'El estado de recompensas no está disponible.',
      );
    }
    return count;
  }
}
