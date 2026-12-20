import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../../../core/network/training_api.dart';
import '../data/notifications_repository.dart';
import '../domain/notification.dart';

class NotificationSection<T> {
  T? value;
  String? error;
  bool loading = false;
  int revision = 0;
  Future<void>? pending;
  void invalidate({bool clear = false}) {
    revision++;
    loading = false;
    pending = null;
    if (clear) {
      value = null;
      error = null;
    }
  }
}

class NotificationsProvider extends ChangeNotifier {
  NotificationsProvider(this.auth, {NotificationsRepository? repository})
    : repository = repository ?? NotificationsRepository() {
    _owner = auth.currentUser?.id;
    auth.addListener(_accountChanged);
  }
  final AuthProvider auth;
  final NotificationsRepository repository;
  final inbox = NotificationSection<List<AthleteNotification>>();
  final count = NotificationSection<int>();
  final preferences = NotificationSection<ReminderPreferences>();
  final Set<String> marking = {};
  final Map<String, String> readErrors = {};
  bool savingPreferences = false, _disposed = false;
  String? saveError, _owner;
  int _generation = 0;
  String? get owner => _owner;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _accountChanged() {
    if (_owner == auth.currentUser?.id) return;
    _owner = auth.currentUser?.id;
    _generation++;
    inbox.invalidate(clear: true);
    count.invalidate(clear: true);
    preferences.invalidate(clear: true);
    marking.clear();
    readErrors.clear();
    saveError = null;
    savingPreferences = false;
    _notify();
    if (_owner != null) {
      scheduleMicrotask(() {
        if (!_disposed) loadCount();
      });
    }
  }

  String _message(Object error) => error is TrainingApiException
      ? error.message
      : 'No se pudo consultar Notificaciones. Intenta de nuevo.';
  Future<void> _load<T>(
    NotificationSection<T> section,
    Future<T> Function() fetch,
  ) {
    if (_disposed || _owner == null) return Future.value();
    if (section.loading) return section.pending ?? Future.value();
    final generation = _generation, revision = section.revision;
    bool current() =>
        !_disposed && generation == _generation && revision == section.revision;
    section.loading = true;
    section.error = null;
    _notify();
    return section.pending = (() async {
      try {
        final value = await fetch();
        if (current()) section.value = value;
      } catch (error) {
        if (current()) section.error = _message(error);
      } finally {
        if (current()) {
          section.loading = false;
          section.pending = null;
          _notify();
        }
      }
    })();
  }

  Future<void> loadInbox() => _load(inbox, repository.list);
  Future<void> loadCount() => _load(count, repository.unreadCount);
  Future<void> loadPreferences() => _load(preferences, repository.preferences);
  Future<void> refreshInbox() async {
    await Future.wait([loadInbox(), loadCount()]);
  }

  Future<void> markRead(AthleteNotification item) async {
    if (_disposed || _owner == null || item.read || !marking.add(item.id)) {
      return;
    }
    final generation = _generation;
    readErrors.remove(item.id);
    _notify();
    try {
      await repository.markRead(item.id);
      if (_disposed || generation != _generation) return;
      // A confirmed PUT wins over older list/count requests. Never infer the global count from the 100 visible items.
      inbox.invalidate();
      count.invalidate(clear: true);
      inbox.value = inbox.value
          ?.map((value) => value.id == item.id ? value.asRead() : value)
          .toList();
      _notify();
      await loadCount();
    } catch (error) {
      if (!_disposed && generation == _generation) {
        readErrors[item.id] = _message(error);
      }
    } finally {
      if (!_disposed && generation == _generation) {
        marking.remove(item.id);
        _notify();
      }
    }
  }

  Future<bool> savePreferences(ReminderPreferences value) async {
    if (_disposed || _owner == null || savingPreferences) return false;
    final generation = _generation;
    savingPreferences = true;
    saveError = null;
    preferences.invalidate();
    _notify();
    try {
      final result = await repository.savePreferences(value);
      if (_disposed || generation != _generation) return false;
      preferences.invalidate();
      preferences.value = result;
      preferences.error = null;
      return true;
    } catch (error) {
      if (!_disposed && generation == _generation) saveError = _message(error);
      return false;
    } finally {
      if (!_disposed && generation == _generation) {
        savingPreferences = false;
        _notify();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    auth.removeListener(_accountChanged);
    super.dispose();
  }
}
