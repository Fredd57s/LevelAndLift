import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:level_and_lift_app/core/network/training_api.dart';
import 'package:level_and_lift_app/core/navigation/app_routes.dart';
import 'package:level_and_lift_app/app/app_router.dart';
import 'package:level_and_lift_app/features/auth/domain/user_entity.dart';
import 'package:level_and_lift_app/features/auth/presentation/providers/auth_provider.dart';
import 'package:level_and_lift_app/features/advanced_statistics/domain/statistics.dart';
import 'package:level_and_lift_app/features/advanced_statistics/data/statistics_repository.dart';
import 'package:level_and_lift_app/features/advanced_statistics/presentation/statistics_provider.dart';
import 'package:level_and_lift_app/features/advanced_statistics/presentation/statistics_screen.dart';
import 'package:level_and_lift_app/features/advanced_statistics/presentation/period_chart.dart';

class StatisticsAccount extends AuthProvider {
  StatisticsAccount() {
    switchTo('a');
  }
  void switchTo(String? id) {
    currentUser = id == null ? null : UserEntity(id: id, username: id);
    notifyListeners();
  }
}

StatisticsQuery query() =>
    StatisticsQuery(start: DateTime(2026, 1, 1), end: DateTime(2026, 1, 31));
Map<String, dynamic> summary({
  num? volume = 900,
  bool bodyweight = false,
  bool empty = false,
}) => {
  'hasRecords': !empty,
  'recordCount': empty ? 0 : 2,
  'completedSessions': empty ? 0 : 2,
  'loadRecordCount': bodyweight || empty ? 0 : 2,
  'bodyweightRecordCount': bodyweight ? 2 : 0,
  'maxWeightKg': bodyweight || empty ? null : 20,
  'volumeKgReps': bodyweight || empty ? null : volume,
  'bodyweightRepetitions': bodyweight ? 60 : null,
  'compliance': {
    'scope': 'ALL_SESSIONS',
    'percentage': empty ? null : 100,
    'completedDays': empty ? 0 : 2,
    'dueDays': empty ? 0 : 2,
    'plannedDays': empty ? 0 : 2,
    'missedDays': 0,
    'pendingDays': 0,
    'neutralSessions': 0,
    'coverageComplete': true,
    'unclassifiedSessions': 0,
  },
};
Map<String, dynamic> response({bool bodyweight = false, bool empty = false}) =>
    {
      'start': '2026-01-01',
      'end': '2026-01-31',
      'groupBy': 'week',
      'timeZone': 'America/Guayaquil',
      'hasRecords': !empty,
      'exercises': [
        {
          'key': 'name:press',
          'name': 'press',
          'catalogId': null,
          'historical': true,
          'metrics': ['VOLUME'],
        },
      ],
      'summary': summary(bodyweight: bodyweight, empty: empty),
      'series': [
        for (final period in [
          ('01', '04', true, 0),
          ('05', '11', false, 1),
          ('12', '18', false, 2),
          ('19', '25', false, 0),
          ('26', '31', true, 0),
        ])
          {
            'start': '2026-01-${period.$1}',
            'end': '2026-01-${period.$2}',
            'partial': period.$3,
            ...summary(
              volume: period.$4 * 300,
              bodyweight: bodyweight && !empty && period.$4 > 0,
              empty: empty || period.$4 == 0,
            ),
            if (!empty && period.$4 > 0) ...{
              'recordCount': 1,
              'completedSessions': 1,
              'loadRecordCount': bodyweight ? 0 : 1,
              'bodyweightRecordCount': bodyweight ? 1 : 0,
              'maxWeightKg': bodyweight ? null : period.$4 * 10,
              'bodyweightRepetitions': bodyweight ? 30 : null,
              'compliance': {
                ...summary()['compliance'] as Map<String, dynamic>,
                'plannedDays': 1,
                'completedDays': 1,
                'dueDays': 1,
              },
            },
          },
      ],
      'history': {
        'total': empty ? 0 : 2,
        'offset': 0,
        'limit': 50,
        'items': empty
            ? []
            : [
                for (var i = 1; i <= 2; i++)
                  {
                    'recordId': 'q$i:0',
                    'questId': 'q$i',
                    'exercise': 'press',
                    'catalogId': null,
                    'completedOn': i == 1 ? '2026-01-05' : '2026-01-12',
                    'completedAt': i == 1
                        ? '2026-01-05T17:00:00Z'
                        : '2026-01-12T17:00:00Z',
                    'scheduledDate': i == 1 ? '2026-01-05' : '2026-01-12',
                    'sets': 3,
                    'reps': 10,
                    'weightKg': bodyweight ? 0 : i * 10,
                    'metric': bodyweight ? 'REPETITIONS' : 'VOLUME',
                    'value': bodyweight ? 30 : i * 300,
                    'eligible': true,
                    'onTime': true,
                  },
              ],
      },
      'comparison': {
        'mode': 'EQUAL_LENGTH',
        'start': '2025-12-01',
        'end': '2025-12-31',
        'summary': summary(empty: true),
        'changes': {
          for (final field in [
            'maxWeightKg',
            'volumeKgReps',
            'bodyweightRepetitions',
            'compliancePercentage',
          ])
            field: {
              'current': field == 'compliancePercentage'
                  ? (summary(bodyweight: bodyweight, empty: empty)['compliance']
                        as Map)['percentage']
                  : summary(bodyweight: bodyweight, empty: empty)[field],
              'previous': null,
              'absolute': null,
              'percentage': null,
              'status':
                  empty ||
                      (bodyweight
                          ? field == 'volumeKgReps' || field == 'maxWeightKg'
                          : field == 'bodyweightRepetitions')
                  ? 'NO_CURRENT_DATA'
                  : 'NO_PREVIOUS_DATA',
            },
        },
      },
    };

class FakeStatistics extends StatisticsRepository {
  bool bodyweight = false, empty = false, fails = false;
  final calls = <StatisticsQuery>[];
  final pending = <Completer<StatisticsData>>[];
  bool delayed = false;
  @override
  Future<StatisticsData> read(StatisticsQuery query) async {
    calls.add(query);
    if (fails) throw const TrainingApiException('No disponible');
    if (delayed) {
      final c = Completer<StatisticsData>();
      pending.add(c);
      return c.future;
    }
    return StatisticsData(response(bodyweight: bodyweight, empty: empty));
  }
}

Future<void> reveal(WidgetTester tester, Finder target, double delta) =>
    tester.scrollUntilVisible(
      target,
      delta,
      scrollable: find.byType(Scrollable).first,
    );

void main() {
  test(
    'transport encodes filters and never sends an account identifier',
    () async {
      final repository = StatisticsRepository(
        api: TrainingApi(
          client: MockClient((request) async {
            expect(request.method, 'GET');
            expect(request.url.path, '/api/progression/analytics');
            expect(
              request.url.queryParameters['exercise'],
              'press & sentadilla',
            );
            expect(request.url.queryParameters, isNot(contains('userId')));
            expect(request.body, isEmpty);
            return http.Response(jsonEncode(response()), 200);
          }),
        ),
      );
      await repository.read(
        query().change(
          choice: const ExerciseChoice(
            key: 'name:press & sentadilla',
            name: 'press & sentadilla',
          ),
        ),
      );
    },
  );
  test('changing from catalogue to a legacy name clears the old selector', () {
    final catalogue = query().change(
      choice: const ExerciseChoice(
        key: 'catalog:x',
        name: 'press',
        catalogId: 'x',
      ),
    );
    final historical = catalogue.change(
      choice: const ExerciseChoice(key: 'name:press', name: 'press'),
    );
    expect(historical.catalogId, isNull);
    expect(historical.exercise, 'press');
    expect(
      historical.change(all: true).parameters,
      isNot(contains('exercise')),
    );
  });
  test(
    'late responses cannot overwrite a newer range or another account',
    () async {
      final auth = StatisticsAccount();
      final repository = FakeStatistics()..delayed = true;
      final provider = StatisticsProvider(
        auth,
        repository: repository,
        initialQuery: query(),
      );
      final first = provider.load();
      final second = provider.load(query().change(groupBy: 'month'));
      repository.pending[1].complete(StatisticsData(response(empty: true)));
      expect(await second, isTrue);
      repository.pending[0].complete(StatisticsData(response()));
      expect(await first, isFalse);
      expect(provider.data!.hasRecords, isFalse);
      final third = provider.load();
      auth.switchTo('b');
      expect(provider.data, isNull);
      expect(provider.choices, isEmpty);
      repository.pending[2].complete(StatisticsData(response()));
      expect(await third, isFalse);
      expect(provider.data, isNull);
      provider.dispose();
      auth.dispose();
    },
  );
  testWidgets(
    'chart, summary and history use the same supplied totals at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final auth = StatisticsAccount();
      final repository = FakeStatistics();
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            home: StatisticsScreen(
              repository: repository,
              initialQuery: query(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Volumen con carga: 900 kg·rep'), findsOneWidget);
      await reveal(tester, find.byType(PeriodChart), 140);
      await tester.pumpAndSettle();
      final chart = tester.widget<PeriodChart>(find.byType(PeriodChart));
      expect(
        chart.points
            .map((p) => p['volumeKgReps'] as num?)
            .whereType<num>()
            .reduce((a, b) => a + b),
        900,
      );
      expect(chart.metric, 'volumeKgReps');
      expect(chart.points[1]['start'], '2026-01-05');
      expect(chart.points[2]['start'], '2026-01-12');
      await reveal(tester, find.text('Historial de ejecuciones · 2'), 140);
      await reveal(tester, find.text('300 kg·rep'), 140);
      expect(find.text('300 kg·rep'), findsOneWidget);
      await reveal(tester, find.text('600 kg·rep'), 140);
      expect(find.text('600 kg·rep'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      auth.dispose();
    },
  );
  testWidgets(
    'bodyweight defaults to repetitions and empty periods remain explicit',
    (tester) async {
      final auth = StatisticsAccount();
      final repository = FakeStatistics()..bodyweight = true;
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            home: StatisticsScreen(
              repository: repository,
              initialQuery: query(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await reveal(tester, find.byType(PeriodChart), 160);
      final chart = tester.widget<PeriodChart>(find.byType(PeriodChart));
      expect(chart.metric, 'bodyweightRepetitions');
      expect(
        chart.points
            .map((p) => p['bodyweightRepetitions'] as num?)
            .whereType<num>()
            .reduce((a, b) => a + b),
        60,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      repository.empty = true;
      repository.bodyweight = false;
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            home: StatisticsScreen(
              repository: repository,
              initialQuery: query(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Sin registros de ejecución'), findsOneWidget);
      expect(find.text('Volumen con carga: Sin datos'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      auth.dispose();
    },
  );
  testWidgets(
    'weekly and monthly grouping and exercise selection request new data',
    (tester) async {
      final auth = StatisticsAccount();
      final repository = FakeStatistics();
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            home: StatisticsScreen(
              repository: repository,
              initialQuery: query(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Meses'));
      await tester.pumpAndSettle();
      expect(repository.calls.last.groupBy, 'month');
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('press (histórico)').last);
      await tester.pumpAndSettle();
      expect(repository.calls.last.exercise, 'press');
      await tester.pumpWidget(const SizedBox());
      auth.dispose();
    },
  );
  testWidgets('errors have retry and never display fabricated history', (
    tester,
  ) async {
    final auth = StatisticsAccount();
    final repository = FakeStatistics()..fails = true;
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          home: StatisticsScreen(repository: repository, initialQuery: query()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No disponible'), findsOneWidget);
    expect(find.byType(PeriodChart), findsNothing);
    repository.fails = false;
    await tester.tap(find.text('Reintentar estadísticas'));
    await tester.pumpAndSettle();
    expect(repository.calls.length, 2);
    expect(find.text('Volumen con carga: 900 kg·rep'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    auth.dispose();
  });
  testWidgets('advanced statistics route is protected by authentication', (
    tester,
  ) async {
    final auth = StatisticsAccount()..switchTo(null);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: Builder(
          builder: (context) => MaterialApp(
            navigatorKey: navigator,
            home: const Scaffold(),
            onGenerateRoute: (s) => AppRouter.generate(context, s),
          ),
        ),
      ),
    );
    navigator.currentState!.pushNamed(AppRoutes.advancedStatistics);
    await tester.pumpAndSettle();
    expect(find.byType(StatisticsScreen), findsNothing);
    await tester.pumpWidget(const SizedBox());
    auth.dispose();
  });
}
