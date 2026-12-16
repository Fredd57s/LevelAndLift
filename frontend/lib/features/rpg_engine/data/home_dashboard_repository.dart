import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/network/api_config.dart';
import '../../../core/network/api_session.dart';

class HomeDashboardData {
  final List<int> workoutsByDay;
  final List<String> stagnatedExercises;
  const HomeDashboardData({
    this.workoutsByDay = const [0, 0, 0, 0, 0, 0, 0],
    this.stagnatedExercises = const [],
  });
}

class HomeDashboardRepository {
  final http.Client? client;
  HomeDashboardRepository({this.client});
  Future<HomeDashboardData> load(DateTime weekStart) async {
    final transport = client ?? http.Client();
    try {
      final results = await Future.wait([
        transport.get(
          Uri.parse('${ApiConfig.baseUrl}/quests'),
          headers: ApiSession.headers,
        ),
        transport.get(
          Uri.parse('${ApiConfig.baseUrl}/progression'),
          headers: ApiSession.headers,
        ),
      ]).timeout(const Duration(seconds: 10));
      if (results.any((r) => r.statusCode != 200)) {
        throw Exception('No se pudo actualizar el resumen semanal.');
      }
      final counts = List<int>.filled(7, 0);
      for (final raw in jsonDecode(results[0].body) as List<dynamic>) {
        final quest = raw as Map<String, dynamic>;
        if (quest['status'] != 'COMPLETED' || quest['completedAt'] == null) {
          continue;
        }
        final completed = DateTime.tryParse(quest['completedAt'] as String)
            ?.toLocal();
        if (completed == null) continue;
        final day = DateTime(completed.year, completed.month, completed.day);
        // Calendar dates rather than duration avoid daylight-saving day lengths.
        final offset = DateTime.utc(day.year, day.month, day.day)
            .difference(
              DateTime.utc(weekStart.year, weekStart.month, weekStart.day),
            )
            .inDays;
        if (offset >= 0 && offset < 7) counts[offset]++;
      }
      final progression = jsonDecode(results[1].body) as Map<String, dynamic>;
      return HomeDashboardData(
        workoutsByDay: counts,
        stagnatedExercises: (progression['stagnatedExercises'] as List<dynamic>)
            .cast<String>(),
      );
    } finally {
      if (client == null) transport.close();
    }
  }
}
