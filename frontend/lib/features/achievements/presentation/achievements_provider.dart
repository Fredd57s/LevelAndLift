import 'package:flutter/foundation.dart';

import '../../../core/network/training_api.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../data/achievements_repository.dart';
import '../domain/achievement.dart';

class AchievementsProvider extends ChangeNotifier {
  final AuthProvider _auth;
  final AchievementsRepository _repository;
  String? _owner;
  int _generation = 0;
  bool _disposed = false;
  AchievementSummary? summary;
  String? error;
  bool loading = false;
  AchievementsProvider(this._auth, {AchievementsRepository? repository})
    : _repository = repository ?? AchievementsRepository() {
    _owner = _auth.currentUser?.id;
    _auth.addListener(_accountChanged);
  }
  void _accountChanged() {
    if (_owner == _auth.currentUser?.id) return;
    _owner = _auth.currentUser?.id;
    _generation++;
    summary = null;
    error = null;
    loading = false;
    notifyListeners();
  }

  Future<bool> load() async {
    if (loading || _owner == null) return false;
    final generation = _generation;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final value = await _repository.read();
      if (_disposed || generation != _generation) return false;
      summary = value;
      return true;
    } catch (exception) {
      if (_disposed || generation != _generation) return false;
      error = exception is TrainingApiException
          ? exception.message
          : 'No se pudieron cargar tus logros.';
      return false;
    } finally {
      if (!_disposed && generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _auth.removeListener(_accountChanged);
    super.dispose();
  }
}
