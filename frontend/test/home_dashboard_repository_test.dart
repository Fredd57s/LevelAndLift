import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:level_and_lift_app/features/rpg_engine/data/home_dashboard_repository.dart';

void main() {
  test(
    'El calendario separa sesiones activas, completadas, en pausa y canceladas',
    () async {
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/quests')) {
          return http.Response(
            jsonEncode([
              {
                'status': 'COMPLETED',
                'scheduledDate': '2026-11-02',
                'completedAt': '2026-11-03T12:00:00Z',
              },
              {'status': 'COMPLETED', 'completedAt': '2026-11-02T14:00:00Z'},
              {'status': 'COMPLETED', 'scheduledDate': '2026-10-20'},
              {'status': 'PENDING', 'scheduledDate': '2026-11-03'},
              {'status': 'PAUSED', 'scheduledDate': '2026-11-04'},
              {'status': 'CANCELLED', 'scheduledDate': '2026-11-05'},
              {'status': 'COMPLETED', 'completedAt': null},
            ]),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'suggestions': [
              {'title': 'Ajusta tu ritmo'},
            ],
          }),
          200,
        );
      });
      final data = await HomeDashboardRepository(client: client)
          .load(DateTime(2026, 11, 2));
      expect(data.days.map((day) => day.completed), [2, 0, 0, 0, 0, 0, 0]);
      expect(data.days.map((day) => day.planned), [2, 1, 0, 0, 0, 0, 0]);
      expect(data.days[2].paused, 1);
      expect(data.days[3].cancelled, 1);
      expect(data.completed, 2);
      expect(data.planned, 3);
      expect(data.suggestions?.single['title'], 'Ajusta tu ritmo');
    },
  );

  test(
    'La planificación se mantiene aunque falle la sección de sugerencias',
    () async {
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/progression')) {
          return http.Response('{}', 503);
        }
        return http.Response(
          '[{"status":"PENDING","scheduledDate":"2026-11-02"}]',
          200,
        );
      });
      final data = await HomeDashboardRepository(client: client)
          .load(DateTime(2026, 11, 2));
      expect(data.planned, 1);
      expect(data.suggestionsUnavailable, isTrue);
    },
  );

  test(
    'Un error de Misiones no se transforma en un avance inventado',
    () async {
      final client = MockClient((_) async => http.Response('{}', 503));
      await expectLater(
        HomeDashboardRepository(client: client).load(DateTime(2026, 11, 2)),
        throwsStateError,
      );
    },
  );
}
