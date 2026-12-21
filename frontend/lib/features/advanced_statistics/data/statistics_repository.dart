import '../../../core/network/training_api.dart';
import '../domain/statistics.dart';

class StatisticsRepository {
  final TrainingApi _api;
  StatisticsRepository({TrainingApi? api}) : _api = api ?? TrainingApi();
  Future<StatisticsData> read(StatisticsQuery query) async {
    final suffix = Uri(queryParameters: query.parameters).query;
    return StatisticsData(
      Map<String, dynamic>.from(
        await _api.request('GET', '/progression/analytics?$suffix') as Map,
      ),
    );
  }
}
