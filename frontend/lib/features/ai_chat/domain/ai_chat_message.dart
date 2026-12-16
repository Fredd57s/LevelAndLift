class AiChatMessage {
  final String role;
  final String content;

  const AiChatMessage({
    required this.role,
    required this.content,
  });

  bool get isUser => role == 'user';

  Map<String, String> toJson() => {
    'role': role,
    'content': content,
  };
}