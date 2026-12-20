import '../../../core/network/training_api.dart';
import '../domain/ai_chat_message.dart';
import '../domain/ai_conversation.dart';

class AiChatRepository {
  final TrainingApi _api;

  AiChatRepository({TrainingApi? api}) : _api = api ?? TrainingApi();

  static const historyPageSize = 20;
  static const generationTimeout = Duration(seconds: 110);

  Future<List<AiConversationSummary>> listConversations({
    int offset = 0,
  }) async {
    final response = await _api.request(
      'GET',
      '/ai/conversations?limit=$historyPageSize&offset=$offset',
    );
    return _decode(
      () => (response as List)
          .map(
            (row) =>
                AiConversationSummary.fromJson(row as Map<String, dynamic>),
          )
          .toList(),
    );
  }

  Future<AiConversation> loadConversation(String id) async {
    final response = await _api.request('GET', _conversationPath(id));
    return _decode(() {
      final conversation = AiConversation.fromJson(
        response as Map<String, dynamic>,
      );
      if (conversation.id != id) {
        throw const FormatException('Identificador inválido');
      }
      return conversation;
    });
  }

  Future<void> deleteConversation(String id) async {
    await _api.request('DELETE', _conversationPath(id));
  }

  String _conversationPath(String id) =>
      '/ai/conversations/${Uri.encodeComponent(id)}';

  T _decode<T>(T Function() parse) {
    try {
      return parse();
    } on FormatException {
      throw const TrainingApiException(
        'El historial de IA devolvió datos inválidos.',
      );
    } on TypeError {
      throw const TrainingApiException(
        'El historial de IA devolvió datos inválidos.',
      );
    }
  }

  Future<({String answer, String? conversationId})> send(
    List<AiChatMessage> messages, {
    String? conversationId,
  }) async {
    final response = await _api.request(
      'POST',
      '/ai/chat',
      body: {
        'messages': messages.map((message) => message.toJson()).toList(),
        'conversationId': ?conversationId,
      },
      timeout: generationTimeout,
    );

    if (response is! Map ||
        response['answer'] is! String ||
        (response['answer'] as String).trim().isEmpty) {
      throw const TrainingApiException(
        'El servidor devolvió una respuesta de IA inválida.',
      );
    }

    final id = response['conversationId'];
    return (
      answer: (response['answer'] as String).trim(),
      conversationId: id is String && id.isNotEmpty ? id : null,
    );
  }
}
