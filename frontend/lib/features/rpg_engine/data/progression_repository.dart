import '../../../core/network/training_api.dart';

class ProgressionRepository {
  final TrainingApi api;
  ProgressionRepository({TrainingApi? api}) : api = api ?? TrainingApi();
  Future<Map<String, dynamic>> overview() async =>
      (await api.request('GET', '/progression')) as Map<String, dynamic>;
  Future<List<Map<String, dynamic>>> quests() async =>
      (await api.request('GET', '/quests') as List)
          .cast<Map<String, dynamic>>();
  Future<List<Map<String, dynamic>>> messages() async =>
      (await api.request('GET', '/notifications') as List)
          .cast<Map<String, dynamic>>();
  Future<Map<String, dynamic>> recommend({
    String? questId,
    String? exercise,
  }) async => await api.request(
    'POST',
    '/progression/recommendation',
    body: {'questId': questId, 'exercise': exercise},
    timeout: const Duration(seconds: 35),
  ) as Map<String, dynamic>;
  Future<void> pause(String? end, String reason) async {
    await api.request(
      'POST',
      '/planning/pause',
      body: {'end': end, 'reason': reason},
    );
  }

  Future<void> resume() async {
    await api.request('POST', '/planning/resume');
  }

  Future<void> read(String id) async {
    await api.request('PUT', '/notifications/${Uri.encodeComponent(id)}/read');
  }
}
