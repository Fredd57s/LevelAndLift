import '../../../core/network/training_api.dart';
import '../domain/notification.dart';

class NotificationsRepository {
  NotificationsRepository({TrainingApi? api}) : api = api ?? TrainingApi();
  final TrainingApi api;
  Future<List<AthleteNotification>> list() async =>
      (await api.request('GET', '/notifications') as List)
          .map(
            (value) =>
                AthleteNotification.fromJson(value as Map<String, dynamic>),
          )
          .toList();
  Future<int> unreadCount() async {
    final value = (await api.request(
      'GET',
      '/notifications/unread-count',
    ) as Map)['unreadCount'];
    if (value is! int || value < 0) {
      throw const FormatException('Conteo inválido');
    }
    return value;
  }

  Future<void> markRead(String id) async {
    await api.request('PUT', '/notifications/${Uri.encodeComponent(id)}/read');
  }

  Future<ReminderPreferences> preferences() async =>
      ReminderPreferences.fromJson(
        await api.request('GET', '/notifications/preferences')
            as Map<String, dynamic>,
      );
  Future<ReminderPreferences> savePreferences(
    ReminderPreferences value,
  ) async => ReminderPreferences.fromJson(
    await api.request('PUT', '/notifications/preferences', body: value.toJson())
        as Map<String, dynamic>,
  );
}
