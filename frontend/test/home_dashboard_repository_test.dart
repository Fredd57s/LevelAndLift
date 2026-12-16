import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:level_and_lift_app/features/rpg_engine/data/home_dashboard_repository.dart';

void main() {
  test(
    'El gráfico cuenta solo misiones completadas en la semana visible',
    () async {
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/quests')) {
          return http.Response(
            jsonEncode([
              {'status': 'COMPLETED', 'completedAt': '2026-11-02T12:00:00Z'},
              {'status': 'COMPLETED', 'completedAt': '2026-11-02T14:00:00Z'},
              {'status': 'COMPLETED', 'completedAt': '2026-11-04T12:00:00Z'},
              {'status': 'COMPLETED', 'completedAt': '2026-10-20T12:00:00Z'},
              {'status': 'PENDING', 'completedAt': '2026-11-03T12:00:00Z'},
              {'status': 'COMPLETED', 'completedAt': null},
            ]),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'stagnatedExercises': ['sentadilla'],
          }),
          200,
        );
      });
      final data = await HomeDashboardRepository(client: client)
          .load(DateTime(2026, 11, 2));
      expect(data.workoutsByDay, [2, 0, 1, 0, 0, 0, 0]);
      expect(data.stagnatedExercises, ['sentadilla']);
    },
  );
  test(
    'Un error del servidor no se transforma en un avance inventado',
    () async {
      final client = MockClient((_) async => http.Response('{}', 503));
      await expectLater(
        HomeDashboardRepository(client: client).load(DateTime(2026, 11, 2)),
        throwsException,
      );
    },
  );
}
