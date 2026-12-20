String statsDay(DateTime value) => value.toIso8601String().substring(0, 10);
String statsNumber(num? value) {
  if (value == null) return 'Sin datos';
  return value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(2);
}

class StatisticsQuery {
  final DateTime start, end;
  final String groupBy;
  final String? exercise, catalogId;
  final int offset, limit;
  const StatisticsQuery({
    required this.start,
    required this.end,
    this.groupBy = 'week',
    this.exercise,
    this.catalogId,
    this.offset = 0,
    this.limit = 50,
  });
  factory StatisticsQuery.recent() {
    final now = DateTime.now().toUtc().subtract(const Duration(hours: 5));
    final end = DateTime(now.year, now.month, now.day);
    return StatisticsQuery(
      start: end.subtract(const Duration(days: 27)),
      end: end,
    );
  }
  String get key => catalogId != null
      ? 'catalog:$catalogId'
      : exercise != null
      ? 'name:$exercise'
      : 'all';
  Map<String, String> get parameters => {
    'start': statsDay(start),
    'end': statsDay(end),
    'groupBy': groupBy,
    'exercise': ?exercise,
    'catalogId': ?catalogId,
    'limit': '$limit',
    'offset': '$offset',
  };
  StatisticsQuery change({
    DateTime? start,
    DateTime? end,
    String? groupBy,
    ExerciseChoice? choice,
    bool all = false,
    int offset = 0,
  }) => StatisticsQuery(
    start: start ?? this.start,
    end: end ?? this.end,
    groupBy: groupBy ?? this.groupBy,
    exercise: all
        ? null
        : choice != null
        ? (choice.catalogId == null ? choice.name : null)
        : exercise,
    catalogId: all
        ? null
        : choice != null
        ? choice.catalogId
        : catalogId,
    offset: offset,
    limit: limit,
  );
}

class ExerciseChoice {
  final String key, name;
  final String? catalogId;
  const ExerciseChoice({required this.key, required this.name, this.catalogId});
  factory ExerciseChoice.fromJson(Map<String, dynamic> value) => ExerciseChoice(
    key: value['key'] as String,
    name: value['name'] as String,
    catalogId: value['catalogId'] as String?,
  );
  String get label => catalogId == null ? '$name (histórico)' : name;
}

class StatisticsData {
  final Map<String, dynamic> raw;
  const StatisticsData(this.raw);
  Map<String, dynamic> get summary =>
      Map<String, dynamic>.from(raw['summary'] as Map);
  List<Map<String, dynamic>> get series => (raw['series'] as List)
      .map((p) => Map<String, dynamic>.from(p as Map))
      .toList();
  List<ExerciseChoice> get exercises => (raw['exercises'] as List)
      .map((e) => ExerciseChoice.fromJson(Map<String, dynamic>.from(e as Map)))
      .toList();
  Map<String, dynamic> get history =>
      Map<String, dynamic>.from(raw['history'] as Map);
  List<Map<String, dynamic>> get records => (history['items'] as List)
      .map((p) => Map<String, dynamic>.from(p as Map))
      .toList();
  Map<String, dynamic> get comparison =>
      Map<String, dynamic>.from(raw['comparison'] as Map);
  bool get hasRecords => raw['hasRecords'] as bool;
}
