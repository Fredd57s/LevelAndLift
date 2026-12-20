import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/network/api_config.dart';
import '../../../core/network/api_session.dart';

class WeeklyDay {
  const WeeklyDay({
    this.planned = 0,
    this.completed = 0,
    this.paused = 0,
    this.cancelled = 0,
  });

  final int planned;
  final int completed;
  final int paused;
  final int cancelled;

  WeeklyDay withSession(String? status) => switch (status) {
    'COMPLETED' => WeeklyDay(
      planned: planned + 1,
      completed: completed + 1,
      paused: paused,
      cancelled: cancelled,
    ),
    'PAUSED' => WeeklyDay(
      planned: planned,
      completed: completed,
      paused: paused + 1,
      cancelled: cancelled,
    ),
    'CANCELLED' => WeeklyDay(
      planned: planned,
      completed: completed,
      paused: paused,
      cancelled: cancelled + 1,
    ),
    _ => WeeklyDay(
      planned: planned + 1,
      completed: completed,
      paused: paused,
      cancelled: cancelled,
    ),
  };
}

class HomeDashboardData {
  const HomeDashboardData({
    required this.days,
    this.suggestions,
    this.suggestionsUnavailable = false,
  });

  final List<WeeklyDay> days;
  final List<Map<String, dynamic>>? suggestions;
  final bool suggestionsUnavailable;

  static HomeDashboardData fromQuests(
    List<Map<String, dynamic>> quests,
    DateTime weekStart,
  ) {
    final days = List<WeeklyDay>.filled(7, const WeeklyDay());
    for (final quest in quests) {
      final scheduled = DateTime.tryParse(
        quest['scheduledDate'] as String? ?? '',
      );
      final completed = DateTime.tryParse(quest['completedAt'] as String? ?? '')
          ?.toUtc()
          .subtract(const Duration(hours: 5));
      final day =
          scheduled ?? (quest['status'] == 'COMPLETED' ? completed : null);
      if (day == null) continue;
      final offset = DateTime.utc(day.year, day.month, day.day)
          .difference(
            DateTime.utc(weekStart.year, weekStart.month, weekStart.day),
          )
          .inDays;
      if (offset >= 0 && offset < 7) {
        days[offset] = days[offset].withSession(quest['status'] as String?);
      }
    }
    return HomeDashboardData(days: days);
  }

  int get completed => days.fold(0, (sum, day) => sum + day.completed);
  int get planned => days.fold(0, (sum, day) => sum + day.planned);
}

class HomeDashboardRepository {
  HomeDashboardRepository({this.client});

  final http.Client? client;

  Future<HomeDashboardData> load(DateTime weekStart) async {
    final transport = client ?? http.Client();
    try {
      final requests = await Future.wait([
        _get('/quests', transport),
        _get(
          '/progression',
          transport,
        ).then<Object?>((value) => value, onError: (Object _) => null),
      ]);
      final calendar = HomeDashboardData.fromQuests(
        (requests[0] as List).cast<Map<String, dynamic>>(),
        weekStart,
      );
      final progression = requests[1] as Map<String, dynamic>?;
      return HomeDashboardData(
        days: calendar.days,
        suggestions: (progression?['suggestions'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .toList(),
        suggestionsUnavailable:
            progression == null || progression['aiAvailable'] == false,
      );
    } finally {
      if (client == null) transport.close();
    }
  }

  Future<Object?> _get(String path, http.Client transport) async {
    final response = await transport
        .get(
          Uri.parse('${ApiConfig.baseUrl}$path'),
          headers: ApiSession.headers,
        )
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw StateError('No se pudo actualizar el resumen semanal.');
    }
    return jsonDecode(response.body);
  }
}
