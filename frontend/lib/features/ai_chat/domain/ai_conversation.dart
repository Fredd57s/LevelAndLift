import 'ai_chat_message.dart';

class AiConversationSummary {
  const AiConversationSummary({
    required this.id,
    required this.title,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final DateTime updatedAt;

  factory AiConversationSummary.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String;
    final title = (json['title'] as String).trim();
    if (id.isEmpty || title.isEmpty) {
      throw const FormatException('Conversación inválida');
    }
    return AiConversationSummary(
      id: id,
      title: title,
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }
}

class AiConversation {
  AiConversation({required this.id, required List<AiChatMessage> messages})
    : messages = List.unmodifiable(messages);

  final String id;
  final List<AiChatMessage> messages;

  factory AiConversation.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String;
    final rows = json['messages'] as List;
    if (id.isEmpty || rows.length.isOdd) {
      throw const FormatException('Conversación inválida');
    }
    final messages = <AiChatMessage>[];
    for (final row in rows.cast<Map<String, dynamic>>()) {
      final role = row['role'] as String;
      final content = row['content'] as String;
      if (content.trim().isEmpty ||
          role != (messages.length.isEven ? 'user' : 'assistant')) {
        throw const FormatException('Mensaje inválido');
      }
      messages.add(AiChatMessage(role: role, content: content));
    }
    return AiConversation(id: id, messages: messages);
  }
}
