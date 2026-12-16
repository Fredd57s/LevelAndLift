import '../../../core/network/training_api.dart';
import '../domain/ai_chat_message.dart';

class AiChatRepository {
  final TrainingApi _api;

  AiChatRepository({TrainingApi? api}) : _api = api ?? TrainingApi();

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
      timeout: const Duration(seconds: 110),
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
