import 'package:flutter/foundation.dart';

import '../../athlete_profile/presentation/sports_profile_provider.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../data/ai_chat_repository.dart';
import '../domain/ai_chat_message.dart';

class AiChatProvider extends ChangeNotifier {
  final AuthProvider _auth;
  final SportsProfileProvider? profiles;
  int _contextEpoch = 0;
  final AiChatRepository _repository;

  final List<AiChatMessage> _messages = [];

  String? _userId;
  String? _conversationId;
  String? error;
  bool isLoading = false;

  bool _disposed = false;
  int _generation = 0;

  AiChatProvider(this._auth, {AiChatRepository? repository, this.profiles})
    : _repository = repository ?? AiChatRepository() {
    _userId = _auth.currentUser?.id;
    _auth.addListener(_onAuthChanged);
    _contextEpoch = profiles?.contextEpoch ?? 0;
    profiles?.addListener(_onProfileChanged);
  }

  List<AiChatMessage> get messages => List.unmodifiable(_messages);

  void _onAuthChanged() {
    final nextUserId = _auth.currentUser?.id;

    if (nextUserId == _userId) return;

    _userId = nextUserId;
    _conversationId = null;
    _generation++;
    _messages.clear();
    error = null;
    isLoading = false;
    notifyListeners();
  }

  void _onProfileChanged() {
    if (_contextEpoch == profiles?.contextEpoch) return;
    _contextEpoch = profiles?.contextEpoch ?? 0;
    _conversationId = null;
    _generation++;
    _messages.clear();
    error = null;
    isLoading = false;
    notifyListeners();
  }

  void clearConversation() {
    if (isLoading) return;

    _generation++;
    _conversationId = null;
    _messages.clear();
    error = null;
    notifyListeners();
  }

  List<AiChatMessage> _requestMessages(String question) {
    // Selecciona hasta cinco intercambios completos recientes.
    // Conserva siempre el orden usuario/asistente.
    final selected = <AiChatMessage>[];
    var characterBudget = question.length;

    for (var i = _messages.length - 2; i >= 0; i -= 2) {
      if (selected.length >= 10) break;

      final user = _messages[i];
      final assistant = _messages[i + 1];
      final pairLength = user.content.length + assistant.content.length;

      if (characterBudget + pairLength > 8000) break;

      selected.insertAll(0, [user, assistant]);
      characterBudget += pairLength;
    }

    selected.add(AiChatMessage(role: 'user', content: question));
    return selected;
  }

  Future<bool> send(String value) async {
    if (isLoading) return false;

    final question = value.trim();

    if (_userId == null) {
      error = 'Debes iniciar sesión para utilizar el chat.';
      notifyListeners();
      return false;
    }

    if (question.isEmpty || question.length > 1500) {
      error = 'Escribe una pregunta de hasta 1500 caracteres.';
      notifyListeners();
      return false;
    }

    final request = _requestMessages(question);
    final currentGeneration = _generation;

    _messages.add(AiChatMessage(role: 'user', content: question));
    error = null;
    isLoading = true;
    notifyListeners();

    try {
      final reply = await _repository.send(
        request,
        conversationId: _conversationId,
      );

      if (_disposed || currentGeneration != _generation) return false;

      _conversationId = reply.conversationId;
      _messages.add(AiChatMessage(role: 'assistant', content: reply.answer));

      // Mantiene como máximo veinte intercambios visibles.
      while (_messages.length > 40) {
        _messages.removeRange(0, 2);
      }

      return true;
    } catch (exception) {
      if (_disposed || currentGeneration != _generation) return false;

      // Elimina la pregunta fallida para mantener un historial válido.
      if (_messages.isNotEmpty && _messages.last.isUser) {
        _messages.removeLast();
      }

      error = exception.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      if (!_disposed && currentGeneration == _generation) {
        isLoading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _auth.removeListener(_onAuthChanged);
    profiles?.removeListener(_onProfileChanged);
    super.dispose();
  }
}
