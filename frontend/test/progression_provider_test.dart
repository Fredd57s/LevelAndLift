import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:level_and_lift_app/features/rpg_engine/data/progression_repository.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/providers/progression_provider.dart';

class ProgressFixture extends ProgressionRepository {
  bool failOverview = false;
  Future<List<Map<String, dynamic>>>? inboxResponse;

  @override
  Future<Map<String, dynamic>> overview() async {
    if (failOverview) throw StateError('Progreso fuera de línea');
    return {
      'compliance': {'currentDays': 3},
    };
  }

  @override
  Future<List<Map<String, dynamic>>> quests() async => [
    {'questId': 'q1', 'title': 'Piernas'},
  ];

  @override
  Future<List<Map<String, dynamic>>> messages() async =>
      inboxResponse ?? <Map<String, dynamic>>[];
}

void main() {
  test(
    'Un error en Avisos conserva Progreso y Misiones y permite reintentar',
    () async {
      final lateInbox = Completer<List<Map<String, dynamic>>>();
      final repo = ProgressFixture()..inboxResponse = lateInbox.future;
      final state = ProgressionProvider(repo);
      addTearDown(state.dispose);
      final inboxLoad = state.loadMessages();
      await state.loadSummary();

      expect(state.data['compliance']['currentDays'], 3);
      expect(state.quests.single['questId'], 'q1');
      expect(state.inbox.loading, true);
      lateInbox.completeError(StateError('Servicio no disponible'));
      await inboxLoad;
      expect(state.inbox.problem, contains('Servicio no disponible'));
      expect(state.overview.problem, isNull);

      repo.inboxResponse = Future.value([
        {'id': 'm1', 'message': 'Entrenamiento completado'},
      ]);
      await state.loadMessages();
      expect(state.messages.single['id'], 'm1');
      expect(state.inbox.problem, isNull);
    },
  );

  test(
    'Conserva los últimos datos válidos si falla una actualización',
    () async {
      final repo = ProgressFixture();
      final state = ProgressionProvider(repo);
      addTearDown(state.dispose);
      await state.loadSummary();
      repo.failOverview = true;
      await state.loadSummary();
      expect(state.overview.problem, isNotNull);
      expect(state.data['compliance']['currentDays'], 3);
      expect(state.quests.single['questId'], 'q1');
    },
  );
}
