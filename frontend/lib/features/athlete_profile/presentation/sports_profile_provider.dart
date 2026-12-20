import 'package:flutter/foundation.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../data/sports_profile_repository.dart';
import '../domain/sports_profile.dart';

class SportsProfileProvider extends ChangeNotifier {
  final AuthProvider _auth;
  final SportsProfileRepository _repository;
  String? _owner;
  int _generation = 0;
  bool _disposed = false;
  SportsProfile? profile;
  String? error;
  bool loading = false;
  int contextEpoch = 0;
  String? get owner => _owner;
  SportsProfileProvider(this._auth, {SportsProfileRepository? repository})
    : _repository = repository ?? SportsProfileRepository() {
    _owner = _auth.currentUser?.id;
    _auth.addListener(_accountChanged);
  }
  void _accountChanged() {
    if (_owner == _auth.currentUser?.id) return;
    _owner = _auth.currentUser?.id;
    _generation++;
    profile = null;
    error = null;
    loading = false;
    notifyListeners();
  }

  Future<bool> load() => _run(() => _repository.read(), saving: false);
  Future<bool> save(SportsProfile draft) =>
      _run(() => _repository.save(draft), saving: true);
  Future<bool> _run(
    Future<SportsProfile> Function() operation, {
    required bool saving,
  }) async {
    if (loading || _owner == null) return false;
    final generation = _generation;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await operation();
      if (_disposed || generation != _generation) return false;
      profile = result;
      if (saving) contextEpoch++;
      return true;
    } catch (exception) {
      if (_disposed || generation != _generation) return false;
      error = exception.toString().replaceFirst('Exception: ', '');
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
