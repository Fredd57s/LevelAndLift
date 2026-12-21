import 'package:flutter/foundation.dart';

import '../../../core/network/training_api.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../data/statistics_repository.dart';
import '../domain/statistics.dart';

class StatisticsProvider extends ChangeNotifier {
  final AuthProvider _auth;
  final StatisticsRepository _repository;
  StatisticsQuery query;
  StatisticsData? data;
  List<ExerciseChoice> choices = [];
  String? error;
  bool loading = false;
  String? _owner;
  bool _disposed = false;
  int _generation = 0;
  StatisticsProvider(
    this._auth, {
    StatisticsRepository? repository,
    StatisticsQuery? initialQuery,
  }) : _repository = repository ?? StatisticsRepository(),
       query = initialQuery ?? StatisticsQuery.recent() {
    _owner = _auth.currentUser?.id;
    _auth.addListener(_accountChanged);
  }
  void _accountChanged() {
    if (_owner == _auth.currentUser?.id) return;
    _owner = _auth.currentUser?.id;
    _generation++;
    data = null;
    choices = [];
    error = null;
    loading = false;
    query = StatisticsQuery.recent();
    notifyListeners();
  }

  Future<bool> load([StatisticsQuery? next]) async {
    if (_owner == null) return false;
    final generation = ++_generation;
    query = next ?? query;
    data = null;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await _repository.read(query);
      if (_disposed || generation != _generation) return false;
      final selected = choices.where((c) => c.key == query.key).firstOrNull;
      choices = result.exercises;
      if (selected != null && !choices.any((c) => c.key == selected.key)) {
        choices = [selected, ...choices];
      }
      if (query.key != 'all' && !choices.any((c) => c.key == query.key)) {
        choices = [
          ExerciseChoice(
            key: query.key,
            name: query.exercise ?? 'Ejercicio seleccionado',
            catalogId: query.catalogId,
          ),
          ...choices,
        ];
      }
      data = result;
      return true;
    } catch (exception) {
      if (_disposed || generation != _generation) return false;
      error = exception is TrainingApiException
          ? exception.message
          : 'No se pudieron cargar las estadísticas.';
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
