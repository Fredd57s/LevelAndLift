import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:level_and_lift_app/core/network/training_api.dart';
import 'package:level_and_lift_app/features/auth/domain/user_entity.dart';
import 'package:level_and_lift_app/features/auth/presentation/providers/auth_provider.dart';
import 'package:level_and_lift_app/features/athlete_profile/data/sports_profile_repository.dart';
import 'package:level_and_lift_app/features/athlete_profile/domain/sports_profile.dart';
import 'package:level_and_lift_app/features/athlete_profile/presentation/sports_profile_provider.dart';
import 'package:level_and_lift_app/features/athlete_profile/presentation/sports_profile_screen.dart';
import 'package:level_and_lift_app/features/ai_chat/presentation/ai_chat_provider.dart';
import 'package:level_and_lift_app/features/ai_chat/data/ai_chat_repository.dart';
import 'package:level_and_lift_app/features/ai_chat/domain/ai_chat_message.dart';
import 'package:level_and_lift_app/app/app_router.dart';
import 'package:level_and_lift_app/core/navigation/app_routes.dart';

class Account extends AuthProvider {
  Account() {
    switchTo('a');
  }
  void switchTo(String? id) {
    currentUser = id == null ? null : UserEntity(id: id, username: id);
    notifyListeners();
  }
}

class MemoryProfiles extends SportsProfileRepository {
  SportsProfile value = const SportsProfile();
  Completer<SportsProfile>? pending;
  int saves = 0;
  @override
  Future<SportsProfile> read() async =>
      pending == null ? value : await pending!.future;
  @override
  Future<SportsProfile> save(SportsProfile draft) async {
    saves++;
    value = SportsProfile.fromJson({
      ...draft.toJson(),
      'version': draft.version + 1,
    });
    return value;
  }
}

class PendingAi extends AiChatRepository {
  final pending = Completer<({String answer, String? conversationId})>();
  @override
  Future<({String answer, String? conversationId})> send(
    List<AiChatMessage> messages, {
    String? conversationId,
  }) => pending.future;
}

void main() {
  test(
    'transport uses owner endpoint and never sends owner identifiers',
    () async {
      final requests = <http.Request>[];
      final repository = SportsProfileRepository(
        api: TrainingApi(
          client: MockClient((request) async {
            requests.add(request);
            return http.Response(
              jsonEncode(const SportsProfile(version: 1).toJson()),
              200,
            );
          }),
        ),
      );
      await repository.read();
      await repository.save(
        const SportsProfile(goal: 'STRENGTH', sharedFields: ['goal']),
      );
      expect(requests.map((r) => r.method), ['GET', 'PUT']);
      expect(
        requests.every((r) => r.url.path == '/api/athlete/profile'),
        isTrue,
      );
      expect(jsonDecode(requests.last.body), isNot(contains('ownerId')));
      expect(jsonDecode(requests.last.body)['sharedFields'], ['goal']);
    },
  );
  test('switching accounts drops cached profile and ignores delayed previous response', () async {
    final auth = Account();
    final repo = MemoryProfiles();
    final provider = SportsProfileProvider(auth, repository: repo);
    repo.pending = Completer<SportsProfile>();
    final load = provider.load();
    auth.switchTo('b');
    repo.pending!.complete(
      const SportsProfile(goal: 'STRENGTH', sharedFields: ['goal']),
    );
    expect(await load, isFalse);
    expect(provider.profile, isNull);
    expect(provider.loading, isFalse);
    repo.pending = null;
    expect(await provider.load(), isTrue);
    expect(provider.profile!.goal, isNull);
    provider.dispose();
    auth.dispose();
  });
  test('successful consent changes invalidate local AI conversation including pending requests', () async {
    final auth = Account();
    final repo = MemoryProfiles();
    final provider = SportsProfileProvider(auth, repository: repo);
    final aiRepository = PendingAi();
    final ai = AiChatProvider(
      auth,
      profiles: provider,
      repository: aiRepository,
    );
    await provider.load();
    final sending = ai.send('Quiero una rutina');
    expect(ai.messages, hasLength(1));
    expect(ai.isLoading, isTrue);
    final epoch = provider.contextEpoch;
    expect(await provider.save(const SportsProfile(goal: 'STRENGTH')), isTrue);
    expect(provider.contextEpoch, epoch + 1);
    expect(ai.isLoading, isFalse);
    expect(ai.messages, isEmpty);
    aiRepository.pending.complete((
      answer: 'Una respuesta con datos anteriores',
      conversationId: 'old-chat',
    ));
    expect(await sending, isFalse);
    expect(ai.messages, isEmpty);
    ai.dispose();
    provider.dispose();
    auth.dispose();
  });
  testWidgets(
    'real router protects profile and opens it for the logged-in owner',
    (tester) async {
      final auth = Account();
      final provider = SportsProfileProvider(
        auth,
        repository: MemoryProfiles(),
      );
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            ChangeNotifierProvider<SportsProfileProvider>.value(
              value: provider,
            ),
          ],
          child: Builder(
            builder: (context) => MaterialApp(
              navigatorKey: navigator,
              home: const Scaffold(body: Text('Start')),
              onGenerateRoute: (settings) =>
                  AppRouter.generate(context, settings),
            ),
          ),
        ),
      );
      navigator.currentState!.pushNamed(AppRoutes.sportsProfile);
      await tester.pumpAndSettle();
      expect(find.byType(SportsProfileScreen), findsOneWidget);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      auth.switchTo(null);
      navigator.currentState!.pushNamed(AppRoutes.sportsProfile);
      await tester.pumpAndSettle();
      expect(find.byType(SportsProfileScreen), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      provider.dispose();
      auth.dispose();
    },
  );
  testWidgets(
    'optional form validates, persists chosen consent and reloads at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final auth = Account();
      final repo = MemoryProfiles();
      final provider = SportsProfileProvider(auth, repository: repo);
      Future<void> open() async {
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: provider,
            child: const MaterialApp(home: SportsProfileScreen()),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> reveal(Finder target) async {
        final scrollable = find.byType(Scrollable).first;
        tester.state<ScrollableState>(scrollable).position.jumpTo(0);
        await tester.pump();
        await tester.scrollUntilVisible(target, 150, scrollable: scrollable);
      }

      await open();
      expect(find.text('Mi perfil deportivo'), findsOneWidget);
      expect(
        tester
            .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
            .every((w) => !w.value!),
        isTrue,
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fuerza').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile).first);
      await tester.pumpAndSettle();
      final minutes = find.widgetWithText(
        TextFormField,
        'Minutos por sesión (10–180)',
      );
      await reveal(minutes);
      await tester.enterText(minutes, '5');
      await reveal(find.text('Guardar perfil'));
      await tester.tap(find.text('Guardar perfil'));
      await tester.pumpAndSettle();
      expect(repo.saves, 0);
      expect(find.text('Indica un entero entre 10 y 180.'), findsOneWidget);
      await reveal(minutes);
      await tester.enterText(minutes, '45');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final lowImpact = find.widgetWithText(FilterChip, 'Bajo impacto');
      final adaptationConsent = find.widgetWithText(
        CheckboxListTile,
        'Compartir adaptaciones con el asistente',
      );
      await reveal(lowImpact);
      await tester.tap(lowImpact);
      await tester.pumpAndSettle();
      await reveal(adaptationConsent);
      expect(tester.widget<CheckboxListTile>(adaptationConsent).value, isFalse);
      await tester.tap(adaptationConsent);
      await tester.pumpAndSettle();
      final notes = find.widgetWithText(
        TextFormField,
        'Describe tus limitaciones (opcional)',
      );
      final notesConsent = find.widgetWithText(
        CheckboxListTile,
        'Compartir mi descripción con el asistente',
      );
      await reveal(notes);
      await tester.enterText(
        notes,
        '  Prefiero evitar los saltos.\nNecesito pausas.  ',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await reveal(notesConsent);
      expect(tester.widget<CheckboxListTile>(notesConsent).value, isFalse);
      await tester.tap(notesConsent);
      await tester.pumpAndSettle();
      await reveal(find.text('Guardar perfil'));
      await tester.tap(find.text('Guardar perfil'));
      await tester.pumpAndSettle();
      expect(repo.saves, 1);
      expect(repo.value.goal, 'STRENGTH');
      expect(repo.value.minutesPerSession, 45);
      expect(repo.value.trainingAdaptations, ['LOW_IMPACT']);
      const savedNotes = 'Prefiero evitar los saltos.\nNecesito pausas.';
      expect(repo.value.trainingAdaptationNotes, savedNotes);
      expect(repo.value.sharedFields, [
        'goal',
        'trainingAdaptations',
        'trainingAdaptationNotes',
      ]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await open();
      expect(find.text('Fuerza'), findsOneWidget);
      expect(
        tester
            .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
            .first
            .value,
        isTrue,
      );
      await reveal(lowImpact);
      expect(tester.widget<FilterChip>(lowImpact).selected, isTrue);
      await reveal(adaptationConsent);
      expect(tester.widget<CheckboxListTile>(adaptationConsent).value, isTrue);
      await reveal(notes);
      expect(tester.widget<TextFormField>(notes).controller!.text, savedNotes);
      await tester.enterText(notes, '');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await reveal(notesConsent);
      expect(tester.widget<CheckboxListTile>(notesConsent).value, isFalse);
      expect(tester.widget<CheckboxListTile>(notesConsent).onChanged, isNull);
      await reveal(find.text('Guardar perfil'));
      await tester.tap(find.text('Guardar perfil'));
      await tester.pumpAndSettle();
      expect(repo.value.trainingAdaptationNotes, isNull);
      expect(repo.value.sharedFields, ['goal', 'trainingAdaptations']);
      await tester.pumpWidget(const SizedBox());
      provider.dispose();
      auth.dispose();
    },
  );
}
