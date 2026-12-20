class AchievementBadge {
  final String id, code, title, description, condition;
  final bool unlocked;
  final String? unlockedOn;
  final int current, target;
  const AchievementBadge({
    required this.id,
    required this.code,
    required this.title,
    required this.description,
    required this.condition,
    required this.unlocked,
    this.unlockedOn,
    required this.current,
    required this.target,
  });
  factory AchievementBadge.fromJson(Map<String, dynamic> json) =>
      AchievementBadge(
        id: json['id'] as String,
        code: json['code'] as String,
        title: json['title'] as String,
        description: json['description'] as String,
        condition: json['condition'] as String,
        unlocked: json['unlocked'] as bool,
        unlockedOn: json['unlockedOn'] as String?,
        current: json['current'] as int,
        target: json['target'] as int,
      );
  double get progress =>
      target == 0 ? 0 : (current / target).clamp(0, 1).toDouble();
  String get dateLabel {
    if (unlockedOn == null) return 'Pendiente';
    final date = unlockedOn!.split('-');
    return date.length == 3 ? '${date[2]}/${date[1]}/${date[0]}' : unlockedOn!;
  }
}

class AchievementSummary {
  final int unlocked, total, percentage;
  final String timeZone;
  final List<AchievementBadge> achievements;
  const AchievementSummary({
    required this.unlocked,
    required this.total,
    required this.percentage,
    required this.timeZone,
    required this.achievements,
  });
  factory AchievementSummary.fromJson(Map<String, dynamic> json) =>
      AchievementSummary(
        unlocked: json['unlocked'] as int,
        total: json['total'] as int,
        percentage: json['percentage'] as int,
        timeZone: json['timeZone'] as String,
        achievements: (json['achievements'] as List)
            .map(
              (item) => AchievementBadge.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList(),
      );
}
