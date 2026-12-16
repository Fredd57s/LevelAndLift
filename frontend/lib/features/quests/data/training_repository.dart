import '../../../core/network/training_api.dart';

class TrainingRepository {
  final TrainingApi api;
  TrainingRepository({TrainingApi? api}) : api = api ?? TrainingApi();
  Future<List<Map<String, dynamic>>> list() async =>
      (await api.request('GET', '/quests') as List)
          .cast<Map<String, dynamic>>();
  Future<void> record(
    String quest,
    String exercise,
    Map<String, dynamic> values,
  ) async {
    await api.request(
      'PUT',
      '/quests/${Uri.encodeComponent(quest)}/exercises/${Uri.encodeComponent(exercise)}',
      body: values,
    );
  }

  Future<void> complete(String id) async {
    await api.request('POST', '/quests/complete', body: {'questId': id});
  }

  Future<void> schedule(Map<String, dynamic> body) async {
    await api.request('POST', '/planning/schedule', body: body);
  }

  Future<void> change(Map<String, dynamic> body) async {
    await api.request('PUT', '/planning/session', body: body);
  }

  Future<void> copyWeek(String date, int weeks, String requestKey) async {
    await api.request(
      'POST',
      '/planning/copy-week',
      body: {'sourceWeek': date, 'weeks': weeks, 'requestKey': requestKey},
      timeout: const Duration(seconds: 25),
    );
  }
}
