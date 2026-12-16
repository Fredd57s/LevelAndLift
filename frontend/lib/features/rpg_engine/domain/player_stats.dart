class PlayerStats {
  final String id;
  final int level;
  final int xp;
  final int hp;
  final String rank;
  final int streakDays;
  final int totalPersonalRecords;
  final int bestStreakDays;
  final int streakWeeks;
  final int bestStreakWeeks;
  const PlayerStats({
    required this.id,
    required this.level,
    required this.xp,
    required this.hp,
    this.rank = 'NOVICE',
    this.streakDays = 0,
    this.totalPersonalRecords = 0,
    this.bestStreakDays = 0,
    this.streakWeeks = 0,
    this.bestStreakWeeks = 0,
  });
  factory PlayerStats.fromJson(
    String id,
    Map<String, dynamic> json,
  ) => PlayerStats(
    id: id,
    level: (json['level'] as num).toInt(),
    xp: (json['xp'] as num).toInt(),
    hp: (json['hp'] as num).toInt(),
    rank: json['rank'] as String? ?? 'NOVICE',
    streakDays: (json['streakDays'] as num?)?.toInt() ?? 0,
    totalPersonalRecords: (json['totalPersonalRecords'] as num?)?.toInt() ?? 0,
    bestStreakDays: (json['compliance']?['bestDays'] as num?)?.toInt() ?? 0,
    streakWeeks: (json['compliance']?['currentWeeks'] as num?)?.toInt() ?? 0,
    bestStreakWeeks: (json['compliance']?['bestWeeks'] as num?)?.toInt() ?? 0,
  );
}
