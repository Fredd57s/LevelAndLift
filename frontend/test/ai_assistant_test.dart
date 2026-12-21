import 'dart:async';

import 'package:level_and_lift_app/core/presentation/ai_response_text.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:level_and_lift_app/core/network/api_session.dart';
import 'package:level_and_lift_app/core/network/training_api.dart';
import 'package:level_and_lift_app/features/ai_chat/data/ai_chat_repository.dart';
import 'package:level_and_lift_app/features/ai_chat/domain/ai_chat_message.dart';
import 'package:level_and_lift_app/features/ai_chat/domain/ai_conversation.dart';
import 'package:level_and_lift_app/features/ai_chat/presentation/ai_chat_provider.dart';
import 'package:level_and_lift_app/features/ai_chat/presentation/ai_chat_screen.dart';
import 'package:level_and_lift_app/features/auth/domain/user_entity.dart';
import 'package:level_and_lift_app/features/auth/presentation/providers/auth_provider.dart';
import 'package:level_and_lift_app/features/quests/data/training_repository.dart';
import 'package:provider/provider.dart';

class _Auth extends AuthProvider {
  void signIn(String id, String token) {
    currentUser = UserEntity(id: id, username: id);
    ApiSession.token = token;
    notifyListeners();
  }
}

class _ChatRepository extends AiChatRepository {
  bool deleted = false;
  Object? failure;
  Future<({String answer, String? conversationId})>? pending;
  String? lastConversationId;

  @override
  Future<List<AiConversationSummary>> listConversations({
    int offset = 0,
  }) async => [
    if (!deleted)
      AiConversationSummary(
        id: 'saved',
        title: 'Conversación guardada',
        updatedAt: DateTime.utc(2026, 12, 20),
      ),
  ];

  @override
  Future<AiConversation> loadConversation(String id) async => AiConversation(
    id: id,
    messages: [
      const AiChatMessage(role: 'user', content: 'Pregunta anterior'),
      const AiChatMessage(role: 'assistant', content: '**Respuesta anterior**'),
    ],
  );

  @override
  Future<void> deleteConversation(String id) async {
    deleted = true;
  }

  @override
  Future<({String answer, String? conversationId})> send(
    List<AiChatMessage> messages, {
    String? conversationId,
  }) async {
    lastConversationId = conversationId;
    if (failure case final error?) throw error;
    if (pending case final response?) return response;
    return (answer: 'Respuesta nueva', conversationId: conversationId ?? 'new');
  }
}

class _DraftRepository extends TrainingRepository {
  @override
  Future<Map<String, dynamic>> routineDraft(
    Map<String, dynamic> preferences,
  ) async => {
    'title': 'Rutina generada',
    'weekdays': [1, 3],
    'exercises': [
      {'name': 'Sentadilla libre', 'sets': 2, 'reps': 8, 'weightKg': 0},
    ],
  };
}

void main() {
  test('Presenta Markdown de IA como texto con párrafos y listas', () {
    final formatted = aiResponseText(
      '# Día 1\n\n**Fuerza** y _movilidad_.\n\n'
      '* Sentadillas\n* **Flexiones**\n\n'
      '1. Descansa 30–60 segundos\n2. Repite 3 × 10\n\n'
      '---\n\n> Mantén el control. [Más información](https://example.org)',
    );

    expect(
      formatted,
      'Día 1\n\nFuerza y movilidad.\n\n'
      '• Sentadillas\n• Flexiones\n\n'
      '1. Descansa 30–60 segundos\n2. Repite 3 × 10\n\n'
      'Mantén el control. Más información',
    );
  });

  tearDown(ApiSession.clear);

  test(
    'el repositorio usa el Gateway y conserva el estado de expiración',
    () async {
      ApiSession.token = 'prueba';
      final methods = <String>[];
      final repository = AiChatRepository(
        api: TrainingApi(
          client: MockClient((request) async {
            expect(request.headers['Authorization'], 'Bearer prueba');
            final path = request.url.path;
            methods.add('${request.method} $path');
            if (request.method == 'DELETE') return http.Response('', 204);
            if (path.endsWith('/conversations')) {
              expect(request.url.queryParameters, {
                'limit': '20',
                'offset': '20',
              });
              final rows = [
                {
                  'id': 'id',
                  'title': 'Rutina',
                  'updatedAt': '2026-12-20T12:00:00Z',
                },
              ];
              return http.Response(jsonEncode(rows), 200);
            }
            return http.Response('{"message":"Sesión no válida"}', 401);
          }),
        ),
      );
      expect(
        (await repository.listConversations(offset: 20)).single.title,
        'Rutina',
      );
      await repository.deleteConversation('id');
      await expectLater(
        repository.loadConversation('id'),
        throwsA(
          isA<TrainingApiException>().having(
            (error) => error.sessionExpired,
            'expiración',
            true,
          ),
        ),
      );
      expect(methods, [
        'GET /api/ai/conversations',
        'DELETE /api/ai/conversations/id',
        'GET /api/ai/conversations/id',
      ]);
    },
  );

  test(
    'cambiar la sesión invalida historial, texto y una respuesta pendiente',
    () async {
      final auth = _Auth()..signIn('atleta', 'anterior');
      final repo = _ChatRepository();
      final chat = AiChatProvider(auth, repository: repo);
      addTearDown(() {
        chat.dispose();
        auth.dispose();
      });
      await chat.loadHistory();
      await chat.openConversation('saved');
      final pending = Completer<({String answer, String? conversationId})>();
      repo.pending = pending.future;
      final send = chat.send('Pregunta en curso');
      expect(repo.lastConversationId, 'saved');
      auth.signIn('atleta', 'nueva');
      pending.complete((answer: 'Privada', conversationId: 'saved'));
      expect(await send, isFalse);
      expect(chat.messages, isEmpty);
      expect(chat.history, isEmpty);
      expect(chat.isLoading, isFalse);
    },
  );

  test(
    'un error de Ollama permite reintentar y un 401 limpia el estado',
    () async {
      final auth = _Auth()..signIn('atleta', 'token');
      final repo = _ChatRepository()
        ..failure = const TrainingApiException(
          'Ollama no disponible',
          statusCode: 503,
        );
      final chat = AiChatProvider(auth, repository: repo);
      addTearDown(() {
        chat.dispose();
        auth.dispose();
      });
      expect(await chat.send('Pregunta'), isFalse);
      expect(chat.isLoading, isFalse);
      expect(chat.canRetry, isTrue);
      repo.failure = null;
      expect(await chat.retrySend(), isTrue);
      expect(chat.messages.last.content, 'Respuesta nueva');
      repo.failure = const TrainingApiException(
        'Sesión vencida',
        statusCode: 401,
      );
      expect(await chat.send('Otra pregunta'), isFalse);
      expect(chat.sessionExpired, isTrue);
      expect(chat.messages, isEmpty);
      expect(chat.canRequest, isFalse);
    },
  );

  testWidgets(
    'desde la pestaña se consulta y borra el historial y se revisa el borrador',
    (tester) async {
      final auth = _Auth()..signIn('atleta', 'token');
      final repo = _ChatRepository();
      final chat = AiChatProvider(auth, repository: repo);
      addTearDown(() {
        chat.dispose();
        auth.dispose();
      });
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            ChangeNotifierProvider<AiChatProvider>.value(value: chat),
          ],
          child: MaterialApp(home: AiChatScreen(training: _DraftRepository())),
        ),
      );
      await tester.tap(find.byTooltip('Historial de IA'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Conversación guardada'));
      await tester.pumpAndSettle();
      expect(find.text('Respuesta anterior'), findsOneWidget);

      await tester.tap(find.byTooltip('Historial de IA'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Borrar conversación'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar'));
      await tester.pumpAndSettle();
      expect(repo.deleted, isTrue);
      expect(
        find.text('Aún no tienes conversaciones guardadas.'),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Respuesta anterior'), findsNothing);

      await tester.tap(find.text('Generar rutina con IA'));
      await tester.pumpAndSettle();
      final generate = find.text('Generar borrador').hitTestable();
      await tester.scrollUntilVisible(generate, 180);
      await tester.tap(generate);
      await tester.pumpAndSettle();
      expect(find.text('Rutina generada'), findsOneWidget);
      expect(find.text('Varias fechas'), findsOneWidget);
    },
  );
}
