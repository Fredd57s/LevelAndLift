import '../../../core/network/training_api.dart';
import '../domain/ai_chat_message.dart';

class AiChatRepository {
  final TrainingApi _api;

  AiChatRepository({TrainingApi? api}) : _api = api ?? TrainingApi();

  Future<String> send(List<AiChatMessage> messages) async {
    final response = await _api.request(
      'POST',
      '/ai/chat',
      body: {
        'messages': messages.map((message) => message.toJson()).toList(),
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

    return (response['answer'] as String).trim();
  }
}