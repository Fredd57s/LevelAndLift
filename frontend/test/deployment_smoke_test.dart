import 'package:flutter_test/flutter_test.dart';
import 'package:level_and_lift_app/core/network/api_config.dart';
import 'package:level_and_lift_app/core/network/training_api.dart';
import 'package:level_and_lift_app/features/ai_chat/data/ai_chat_repository.dart';
import 'package:level_and_lift_app/features/ai_chat/domain/ai_chat_message.dart';
import 'package:level_and_lift_app/features/auth/data/auth_repository.dart';
import 'package:level_and_lift_app/features/quests/data/training_repository.dart';
import 'package:level_and_lift_app/features/rpg_engine/data/player_repository.dart';
import 'package:level_and_lift_app/features/rpg_engine/data/progression_repository.dart';

const enabled = bool.fromEnvironment('LEVEL_DEPLOYMENT_SMOKE');

Future<T> eventually<T>(
  Future<T> Function() read,
  bool Function(T) ready,
) async {
  final limit = DateTime.now().add(const Duration(seconds: 30));
  do {
    final value = await read();
    if (ready(value)) return value;
    await Future<void>.delayed(const Duration(seconds: 1));
  } while (DateTime.now().isBefore(limit));
  fail('Los servicios no confirmaron el cambio antes del límite.');
}

void main() {
  test(
    'los repositorios Flutter completan una misión y consultan IA vía Gateway',
    () async {
      final url = Uri.parse(ApiConfig.baseUrl);
      expect(const bool.hasEnvironment('API_BASE_URL'), isTrue);
      expect(url.scheme, 'http');
      expect(url.host, '127.0.0.1');
      expect(url.hasPort && url.path == '/api', isTrue);

      final auth = AuthRepository();
      final training = TrainingRepository();
      final progress = ProgressionRepository();
      final player = PlayerRepository();
      final chat = AiChatRepository();
      final id = DateTime.now().microsecondsSinceEpoch;
      final username = 'flutter_$id';
      final password = 'Test-$id-${newRequestKey()}';
      final registered = await auth.login(username, password, register: true);
      try {
        final athlete = await auth.login(username, password);
        expect(athlete.id, registered.id);
        final api = TrainingApi();
        await eventually(() async {
          try {
            await api.request('GET', '/player/stats');
            return true;
          } on TrainingApiException catch (error) {
            if (error.statusCode != 503) rethrow;
            return false;
          }
        }, (ready) => ready);
        final before = await player.getStats(athlete.id);
        final localDay = DateTime.now().toUtc().subtract(
          const Duration(hours: 5),
        );
        final date = localDay.toIso8601String().substring(0, 10);
        const title = 'Misión de humo Flutter';
        await training.schedule({
          'requestKey': newRequestKey(),
          'title': title,
          'dates': [date],
          'exercises': [
            {'name': 'Press de prueba', 'sets': 2, 'reps': 8, 'weightKg': 0},
          ],
        });
        final mission = (await training.list()).singleWhere(
          (q) => q['title'] == title,
        );
        final questId = mission['questId'] as String;
        final exercise = (mission['exercises'] as List<dynamic>).single as Map;
        await training.record(questId, exercise['id'] as String, {
          'sets': 2,
          'reps': 8,
          'weightKg': 0,
        });
        await training.complete(questId);
        await eventually(
          () => player.getStats(athlete.id),
          (after) => after.level > before.level || after.xp > before.xp,
        );
        await eventually(
          progress.overview,
          (view) => view['compliance']['currentDays'] == 1,
        );
        final messages = await eventually(
          progress.messages,
          (rows) => rows.any(
            (row) => row['type'] == 'MISSION' && row['questId'] == questId,
          ),
        );
        final notice = messages.singleWhere(
          (row) => row['type'] == 'MISSION' && row['questId'] == questId,
        );
        await progress.read(notice['id'] as String);

        final answer = await chat.send([
          const AiChatMessage(
            role: 'user',
            content: 'Da un consejo de ejercicio en diez palabras.',
          ),
        ]);
        expect(answer.answer, isNotEmpty);
        expect(answer.conversationId, isNotNull);
        expect(
          (await chat.loadConversation(answer.conversationId!)).messages,
          hasLength(2),
        );
      } finally {
        await auth.logout();
      }
      await expectLater(
        training.list(),
        throwsA(
          isA<TrainingApiException>().having(
            (error) => error.statusCode,
            'HTTP',
            401,
          ),
        ),
      );
    },
    timeout: const Timeout(Duration(minutes: 4)),
    skip: enabled
        ? false
        : 'Requiere el entorno desechable de verify-deployment.ps1.',
  );
}
