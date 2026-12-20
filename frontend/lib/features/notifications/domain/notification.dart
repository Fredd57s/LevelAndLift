class AthleteNotification {
  const AthleteNotification({
    required this.id,
    required this.message,
    required this.read,
    this.type = 'NOTICE',
    this.createdAt,
    this.questId,
  });
  final String id, message, type;
  final bool read;
  final DateTime? createdAt;
  final String? questId;
  factory AthleteNotification.fromJson(Map<String, dynamic> json) {
    if (json['id'] is! String ||
        json['message'] is! String ||
        json['read'] is! bool) {
      throw const FormatException('Aviso inválido');
    }
    return AthleteNotification(
      id: json['id'] as String,
      message: json['message'] as String,
      read: json['read'] as bool,
      type: json['type'] as String? ?? 'NOTICE',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      questId: json['questId'] as String?,
    );
  }
  AthleteNotification asRead() => AthleteNotification(
    id: id,
    message: message,
    read: true,
    type: type,
    createdAt: createdAt,
    questId: questId,
  );
}

class ReminderPreferences {
  const ReminderPreferences({
    required this.missionAlerts,
    required this.recordAlerts,
    required this.levelAlerts,
    required this.stagnationAlerts,
    required this.remindersEnabled,
    required this.reminderTime,
  });
  final bool missionAlerts,
      recordAlerts,
      levelAlerts,
      stagnationAlerts,
      remindersEnabled;
  final String reminderTime;
  static const timeZone = 'America/Guayaquil';
  factory ReminderPreferences.fromJson(Map<String, dynamic> json) {
    for (final key in [
      'missionAlerts',
      'recordAlerts',
      'levelAlerts',
      'stagnationAlerts',
      'remindersEnabled',
    ]) {
      if (json[key] is! bool) {
        throw const FormatException('Preferencias incompletas');
      }
    }
    final time = json['reminderTime'];
    if (time is! String || !validTime(time) || json['timeZone'] != timeZone) {
      throw const FormatException('Hora o zona de recordatorios inválida');
    }
    return ReminderPreferences(
      missionAlerts: json['missionAlerts'] as bool,
      recordAlerts: json['recordAlerts'] as bool,
      levelAlerts: json['levelAlerts'] as bool,
      stagnationAlerts: json['stagnationAlerts'] as bool,
      remindersEnabled: json['remindersEnabled'] as bool,
      reminderTime: time,
    );
  }
  static bool validTime(String value) =>
      RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(value);
  Map<String, dynamic> toJson() => {
    'missionAlerts': missionAlerts,
    'recordAlerts': recordAlerts,
    'levelAlerts': levelAlerts,
    'stagnationAlerts': stagnationAlerts,
    'remindersEnabled': remindersEnabled,
    'reminderTime': reminderTime,
    'timeZone': timeZone,
  };
}
