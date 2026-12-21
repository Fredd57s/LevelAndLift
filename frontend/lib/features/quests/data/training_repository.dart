import '../../../core/network/training_api.dart';

class ExerciseCatalogItem {
  final String id;
  final String name;
  final String muscleGroup;
  final String equipment;
  final String type;
  final bool custom;

  ExerciseCatalogItem.fromJson(Map<String, dynamic> data)
    : id = data['id'] as String,
      name = data['name'] as String,
      muscleGroup = data['muscleGroup'] as String,
      equipment = data['equipment'] as String,
      type = data['type'] as String,
      custom = data['custom'] as bool;
}

class TrainingRepository {
  final TrainingApi api;
  TrainingRepository({TrainingApi? api}) : api = api ?? TrainingApi();

  Future<List<ExerciseCatalogItem>> searchExercises({
    required String query,
    String? muscleGroup,
    String? equipment,
    String? type,
  }) async {
    final path = Uri(
      path: '/exercises',
      queryParameters: {
        if (query.isNotEmpty) 'q': query,
        'muscleGroup': ?muscleGroup,
        'equipment': ?equipment,
        'type': ?type,
      },
    );
    final result = await api.request('GET', path.toString()) as List;
    return result
        .map(
          (item) => ExerciseCatalogItem.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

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

  Future<Map<String, dynamic>> routineDraft(
    Map<String, dynamic> preferences,
  ) async => await api.request(
    'POST',
    '/ai/routine-draft',
    body: preferences,
    timeout: const Duration(seconds: 110),
  ) as Map<String, dynamic>;

  Future<List<Map<String, dynamic>>> templates() async =>
      (await api.request('GET', '/routine-templates') as List)
          .cast<Map<String, dynamic>>();

  Future<void> createTemplate(Map<String, dynamic> body) async {
    await api.request('POST', '/routine-templates', body: body);
  }

  Future<void> editTemplate(String id, Map<String, dynamic> body) async {
    await api.request(
      'PUT',
      '/routine-templates/${Uri.encodeComponent(id)}',
      body: body,
    );
  }

  Future<void> scheduleTemplate(String id, Map<String, dynamic> body) async {
    await api.request(
      'POST',
      '/routine-templates/${Uri.encodeComponent(id)}/schedule',
      body: body,
    );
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
