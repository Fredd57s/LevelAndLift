/// Dates use the default training business zone, America/Guayaquil (UTC-05).
DateTime trainingToday([DateTime? now]) {
  final date = (now ?? DateTime.now()).toUtc().subtract(
    const Duration(hours: 5),
  );
  return DateTime(date.year, date.month, date.day);
}

DateTime lastTrainingDate(DateTime today) {
  final year = today.year + 1;
  final lastDay = DateTime(year, today.month + 1, 0).day;
  return DateTime(year, today.month, today.day > lastDay ? lastDay : today.day);
}

DateTime clampTrainingDate(DateTime date, DateTime first, DateTime last) {
  if (date.isBefore(first)) return first;
  if (date.isAfter(last)) return last;
  return date;
}

String trainingDateKey(DateTime date) =>
    date.toIso8601String().substring(0, 10);

String missionStatusLabel(String? status) => switch (status) {
  'COMPLETED' => 'Completada',
  'PAUSED' => 'Pausada',
  'CANCELLED' => 'Cancelada',
  'IN_PROGRESS' => 'En progreso',
  'FAILED' => 'Incumplida',
  'PARTIAL' => 'Parcial',
  _ => 'Pendiente',
};

bool exerciseGoalReached(Map<String, dynamic> exercise) {
  final target = exercise['targetSets'] as num? ?? 0;
  return target > 0 && (exercise['completedSets'] as num? ?? 0) >= target;
}

int requiredExercises(int total) => (total * 4 + 4) ~/ 5;

int recurringSessionCount(
  DateTime start,
  DateTime end,
  Set<int> weekdays,
  int interval,
) {
  var count = 0;
  var offset = start.weekday - 1;
  for (
    var day = start;
    !day.isAfter(end);
    day = DateTime(day.year, day.month, day.day + 1)
  ) {
    if ((offset ~/ 7) % interval == 0 && weekdays.contains(day.weekday)) {
      count++;
    }
    offset++;
  }
  return count;
}
