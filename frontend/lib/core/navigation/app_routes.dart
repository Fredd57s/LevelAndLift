class AppRoutes {
  AppRoutes._();

  static const login = '/login';
  static const home = '/home';
  static const quests = '/quests';
  static const progress = '/progress';
  static const athlete = '/athlete';
  static const aiChat = '/ai-chat';

  static const createQuest = '/quests/create';
  static const advancedStatistics = '/progress/advanced';
  static const achievements = '/athlete/achievements';
  static const sportsProfile = '/athlete/profile';
  static const notifications = '/athlete/notifications';
  static const notificationPreferences = '/athlete/notifications/preferences';
  static const history = '/athlete/history';

  static const tabs = [home, quests, progress, athlete, aiChat];
}
