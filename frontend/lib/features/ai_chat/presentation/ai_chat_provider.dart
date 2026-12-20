import 'package:flutter/foundation.dart';

import '../../../core/network/api_session.dart';
import '../../../core/network/training_api.dart';
import '../../athlete_profile/presentation/sports_profile_provider.dart';
import '../../auth/domain/user_entity.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../data/ai_chat_repository.dart';
import '../domain/ai_chat_message.dart';
import '../domain/ai_conversation.dart';

enum AiChatOperation { sending, history, opening, deleting }

class AiChatProvider extends ChangeNotifier {
  final AuthProvider _auth;
  final SportsProfileProvider? profiles;
  final AiChatRepository _repository;
  final List<AiChatMessage> _messages = [];
  final List<AiConversationSummary> _history = [];

  UserEntity? _account;
  String? _token;
  String? _conversationId;
  String? _retryQuestion;
  int _contextEpoch = 0;
  int _generation = 0;
  int _historyOffset = 0;
  bool _disposed = false;

  AiChatOperation? operation;
  String? error;
  bool sessionExpired = false;
  bool outcomeUncertain = false;
  bool hasMoreHistory = false;

  AiChatProvider(this._auth, {AiChatRepository? repository, this.profiles})
    : _repository = repository ?? AiChatRepository() {
    _account = _auth.currentUser;
    _token = ApiSession.token;
    _contextEpoch = profiles?.contextEpoch ?? 0;
    _auth.addListener(_onAuthChanged);
    profiles?.addListener(_onProfileChanged);
  }

  List<AiChatMessage> get messages => List.unmodifiable(_messages);
  List<AiConversationSummary> get history => List.unmodifiable(_history);
  bool get isLoading => operation != null;
  bool get canRequest => _account != null && !sessionExpired && !isLoading;
  bool get canRetry =>
      _retryQuestion != null && !outcomeUncertain && canRequest;
  String? get retryQuestion => _retryQuestion;
  int get contextVersion => _generation;

  void _onAuthChanged() {
    if (identical(_account, _auth.currentUser) && _token == ApiSession.token) {
      return;
    }
    _account = _auth.currentUser;
    _token = ApiSession.token;
    sessionExpired = false;
    _reset();
    notifyListeners();
  }

  void _onProfileChanged() {
    if (_contextEpoch == profiles?.contextEpoch) return;
    _contextEpoch = profiles?.contextEpoch ?? 0;
    _reset();
    notifyListeners();
  }

  void _reset() {
    _generation++;
    _clearConversation();
    _history.clear();
    _historyOffset = 0;
    hasMoreHistory = false;
    operation = null;
  }

  void _clearConversation() {
    _conversationId = null;
    _messages.clear();
    _retryQuestion = null;
    outcomeUncertain = false;
    error = null;
  }

  void clearConversation() {
    if (!canRequest) return;
    _generation++;
    _clearConversation();
    notifyListeners();
  }

  void markSessionExpired() {
    _reset();
    sessionExpired = true;
    error = 'Tu sesión venció. Vuelve a iniciar sesión.';
    notifyListeners();
  }

  Future<bool> loadHistory({bool loadMore = false}) {
    if (loadMore && !hasMoreHistory) return Future.value(false);
    final offset = loadMore ? _historyOffset : 0;
    return _run(
      AiChatOperation.history,
      () => _repository.listConversations(offset: offset),
      (List<AiConversationSummary> rows) {
        if (!loadMore) _history.clear();
        final seen = _history.map((item) => item.id).toSet();
        _history.addAll(rows.where((item) => seen.add(item.id)));
        _historyOffset = offset + rows.length;
        hasMoreHistory = rows.length == AiChatRepository.historyPageSize;
      },
    );
  }

  Future<bool> openConversation(String id) => _run(
    AiChatOperation.opening,
    () => _repository.loadConversation(id),
    (AiConversation conversation) {
      _clearConversation();
      _conversationId = conversation.id;
      _messages.addAll(conversation.messages);
    },
  );

  Future<bool> deleteConversation(String id) => _run(
    AiChatOperation.deleting,
    () async {
      await _repository.deleteConversation(id);
      return id;
    },
    (String deleted) {
      final previousLength = _history.length;
      _history.removeWhere((item) => item.id == deleted);
      _historyOffset -= previousLength - _history.length;
      if (_conversationId == deleted) _clearConversation();
    },
  );

  List<AiChatMessage> _requestMessages(String question) {
    final selected = <AiChatMessage>[];
    var characterBudget = question.length;
    for (
      var index = _messages.length - 2;
      index >= 0 && selected.length < 10;
      index -= 2
    ) {
      final user = _messages[index];
      final assistant = _messages[index + 1];
      final pairLength = user.content.length + assistant.content.length;
      if (characterBudget + pairLength > 8000) break;
      selected.insertAll(0, [user, assistant]);
      characterBudget += pairLength;
    }
    return [...selected, AiChatMessage(role: 'user', content: question)];
  }

  Future<bool> retrySend() {
    if (!canRetry) return Future.value(false);
    return send(_retryQuestion!);
  }

  Future<bool> send(String value) {
    if (!canRequest) return Future.value(false);
    final question = value.trim();
    if (question.isEmpty || question.length > 1500) {
      error = 'Escribe una pregunta de hasta 1500 caracteres.';
      notifyListeners();
      return Future.value(false);
    }

    final request = _requestMessages(question);
    final conversationId = _conversationId;
    _messages.add(request.last);
    _retryQuestion = null;
    outcomeUncertain = false;
    return _run(
      AiChatOperation.sending,
      () => _repository.send(request, conversationId: conversationId),
      (reply) {
        _conversationId = reply.conversationId;
        _messages.add(AiChatMessage(role: 'assistant', content: reply.answer));
        if (_messages.length > 100) _messages.removeRange(0, 2);
      },
      onError: (exception) {
        _messages.removeLast();
        _retryQuestion = question;
        outcomeUncertain =
            exception is TrainingApiException && exception.resultUncertain;
      },
    );
  }

  Future<bool> _run<T>(
    AiChatOperation action,
    Future<T> Function() task,
    void Function(T) apply, {
    void Function(Object)? onError,
  }) async {
    if (!canRequest) return false;
    final generation = _generation;
    operation = action;
    error = null;
    notifyListeners();
    try {
      if (_disposed || generation != _generation) return false;
      final result = await task();
      if (_disposed || generation != _generation) return false;
      apply(result);
      return true;
    } catch (exception) {
      if (_disposed || generation != _generation) return false;
      if (exception is TrainingApiException && exception.sessionExpired) {
        markSessionExpired();
      } else {
        onError?.call(exception);
        error = exception.toString().replaceFirst('Exception: ', '');
      }
      return false;
    } finally {
      if (!_disposed && generation == _generation) {
        operation = null;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _auth.removeListener(_onAuthChanged);
    profiles?.removeListener(_onProfileChanged);
    super.dispose();
  }
}
