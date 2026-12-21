import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/dashboard_game_repository.dart';
import '../../data/progression_repository.dart';
import '../../domain/player_stats.dart';
import 'progression_provider.dart';

/// Independent requests, account-scoped results and bounded eventual-consistency refreshes.
class SportsDashboardProvider extends ChangeNotifier
    with WidgetsBindingObserver {
  SportsDashboardProvider(
    this.auth, {
    ProgressionRepository? progressionRepository,
    DashboardGameRepository? gameRepository,
    this.retryDelays = const [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 10),
    ],
  }) : progress = ProgressionProvider(
         progressionRepository ?? ProgressionRepository(),
       ),
       game = gameRepository ?? DashboardGameRepository() {
    _owner = auth.currentUser?.id;
    auth.addListener(_accountChanged);
    progress.addListener(_notify);
    WidgetsBinding.instance.addObserver(this);
  }

  final AuthProvider auth;
  final ProgressionProvider progress;
  final DashboardGameRepository game;
  final List<Duration> retryDelays;
  final player = ProgressSection<PlayerStats>();
  final rewards = ProgressSection<int>();
  String? _owner;
  int _generation = 0, _attempt = 0, _playerRevision = 0, _accountRevision = 0;
  Timer? _retry;
  bool recovering = false;
  String? recoveryMessage, recoveryError;
  bool _disposed = false, _afterMutation = false, _foreground = true;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _accountChanged() {
    final next = auth.currentUser?.id;
    if (next == _owner) return;
    _owner = next;
    _generation++;
    _accountRevision++;
    _retry?.cancel();
    _afterMutation = false;
    _attempt = 0;
    recovering = false;
    recoveryMessage = recoveryError = null;
    _clear(player);
    _clear(rewards);
    progress.reset();
    _notify();
    if (next != null) {
      scheduleMicrotask(() {
        if (!_disposed) refresh();
      });
    }
  }

  void _clear<T>(ProgressSection<T> section) {
    section.value = null;
    section.problem = null;
    section.loading = false;
    section.pending = null;
  }

  Future<void> _load<T>(
    ProgressSection<T> section,
    Future<T> Function() fetch,
  ) {
    if (_disposed || _owner == null) return Future.value();
    if (section.loading) return section.pending ?? Future.value();
    final generation = _generation, revision = _playerRevision;
    bool current() =>
        !_disposed &&
        generation == _generation &&
        (!identical(section, player) || revision == _playerRevision);
    section.loading = true;
    section.problem = null;
    _notify();
    return section.pending = (() async {
      try {
        final result = await fetch();
        if (current()) section.value = result;
      } catch (error) {
        if (current()) section.problem = '$error';
      } finally {
        if (current()) {
          section.loading = false;
          section.pending = null;
          _notify();
        }
      }
    })();
  }

  Future<bool> recover({DateTime? now}) async {
    final owner = _owner, previous = player.value;
    if (_disposed ||
        owner == null ||
        recovering ||
        previous == null ||
        !previous.canRecover(now ?? DateTime.now())) {
      return false;
    }
    final account = _accountRevision;
    recovering = true;
    recoveryMessage = recoveryError = null;
    _notify();
    try {
      final result = await game.recover(owner);
      if (_disposed || account != _accountRevision) return false;
      // Discard a stats response started before this authoritative POST.
      _playerRevision++;
      player.loading = false;
      player.pending = null;
      player.value = result;
      player.problem = null;
      recoveryMessage =
          'Recuperación registrada. Salud actual: ${result.hp}/100 HP.';
      return true;
    } catch (error) {
      if (!_disposed && account == _accountRevision) {
        recoveryError = '$error';
        _playerRevision++;
        player.loading = false;
        player.pending = null;
        await loadPlayer();
      }
      return false;
    } finally {
      if (!_disposed && account == _accountRevision) {
        recovering = false;
        _notify();
      }
    }
  }

  Future<void> loadPlayer() => _load(player, () => game.player(_owner!));
  Future<void> loadRewards() => _load(rewards, game.pendingRewards);

  Future<void> refresh({
    bool afterMutation = false,
    bool automatic = false,
  }) async {
    if (_disposed || _owner == null) return;
    if (!automatic) {
      _retry?.cancel();
      _retry = null;
      _attempt = 0;
      _afterMutation = afterMutation;
    }
    if (afterMutation) {
      _generation++;
      _retry?.cancel();
      _attempt = 0;
      _afterMutation = true;
      progress.invalidate();
      player.loading = rewards.loading = false;
      player.pending = rewards.pending = null;
    }
    final generation = _generation;
    await Future.wait([progress.loadSummary(), loadPlayer(), loadRewards()]);
    if (_disposed || generation != _generation) return;
    _schedule();
  }

  void _schedule() {
    if (!_foreground ||
        _retry?.isActive == true ||
        _attempt >= retryDelays.length ||
        (!_afterMutation && (rewards.value ?? 0) == 0)) {
      return;
    }
    final delay = retryDelays[_attempt++];
    _retry = Timer(delay, () {
      _retry = null;
      refresh(automatic: true);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      _retry?.cancel();
      _retry = null;
    } else {
      _attempt = 0;
      refresh();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _retry?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    auth.removeListener(_accountChanged);
    progress.removeListener(_notify);
    progress.dispose();
    super.dispose();
  }
}
