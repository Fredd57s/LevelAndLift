import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/presentation/ai_response_text.dart';
import '../../../core/widgets/custom_nav_bar.dart';
import '../../../core/navigation/app_routes.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../../quests/data/training_repository.dart';
import '../../quests/presentation/create_quest_screen.dart';
import '../../quests/presentation/routine_draft_screen.dart';
import 'ai_chat_provider.dart';
import 'ai_history_screen.dart';

class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key, this.training});

  final TrainingRepository? training;

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  final _input = TextEditingController();
  late final AiChatProvider _chat;
  late int _contextVersion;
  late final TrainingRepository _training =
      widget.training ?? TrainingRepository();

  static const _background = Color(0xFF1E1E2C);
  static const _surface = Color(0xFF2D2D44);
  static const _accent = Color(0xFF9747FF);

  @override
  void initState() {
    super.initState();
    _chat = context.read<AiChatProvider>();
    _contextVersion = _chat.contextVersion;
    _chat.addListener(_syncContext);
  }

  void _syncContext() {
    if (_contextVersion == _chat.contextVersion) return;
    _contextVersion = _chat.contextVersion;
    _input.clear();
  }

  Future<void> _history() async {
    final opened = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AiHistoryScreen()),
    );
    if (mounted && opened == true) _input.clear();
  }

  Future<void> _draft() async {
    final version = _chat.contextVersion;
    final draft = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => RoutineDraftScreen(
          repository: _training,
          onSessionExpired: () {
            if (mounted && version == _chat.contextVersion) {
              _chat.markSessionExpired();
            }
          },
        ),
      ),
    );
    if (!mounted || draft == null || version != _chat.contextVersion) return;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CreateQuestScreen(repository: _training, initialDraft: draft),
      ),
    );
    if (mounted && saved == true && version == _chat.contextVersion) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Rutina programada')));
    }
  }

  void _signIn() {
    context.read<AuthProvider>().clearExpiredSession();
    Navigator.pushNamedAndRemoveUntil(context, AppRoutes.login, (_) => false);
  }

  Future<void> _send([String? suggestion]) async {
    if (!_chat.canRequest) return;
    final version = _chat.contextVersion;

    final question = (suggestion ?? _input.text).trim();
    if (question.isEmpty) return;

    _input.clear();
    FocusScope.of(context).unfocus();

    final success = await _chat.send(question);

    if (!mounted || version != _chat.contextVersion) return;

    if (!success && _input.text.isEmpty) {
      _input.text = question;
    }
  }

  @override
  void dispose() {
    _chat.removeListener(_syncContext);
    _input.dispose();
    super.dispose();
  }

  Widget _suggestion(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: _accent),
          padding: const EdgeInsets.all(14),
        ),
        onPressed: _chat.canRequest ? () => _send(text) : null,
        child: Text(text, textAlign: TextAlign.center),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<AiChatProvider>();

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _surface,
        foregroundColor: Colors.white,
        title: const Text('Asistente IA'),
        actions: [
          IconButton(
            tooltip: 'Historial de IA',
            onPressed: chat.canRequest ? _history : null,
            icon: const Icon(Icons.history),
          ),
          IconButton(
            tooltip: 'Nueva conversación',
            onPressed: chat.canRequest
                ? () {
                    chat.clearConversation();
                  }
                : null,
            icon: const Icon(Icons.add_comment_outlined),
          ),
        ],
      ),
      bottomNavigationBar: const CustomNavBar(currentIndex: 4),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              color: _surface,
              padding: const EdgeInsets.all(12),
              child: const Text(
                'Orientación general sobre entrenamiento. '
                'La IA puede equivocarse y no sustituye una valoración '
                'profesional de lesiones o enfermedades.',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
            Expanded(
              child: chat.messages.isEmpty && !chat.isLoading
                  ? ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        const Icon(
                          Icons.auto_awesome,
                          color: _accent,
                          size: 48,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          '¿En qué te puedo orientar?',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 24),
                        _suggestion(
                          '¿Qué necesitas saber para ayudarme '
                          'a organizar una rutina?',
                        ),
                        _suggestion(
                          'Explícame cómo organizar tres días '
                          'de entrenamiento a la semana.',
                        ),
                        _suggestion(
                          '¿Qué límites tiene una IA para orientar '
                          'sobre una lesión?',
                        ),
                      ],
                    )
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.all(16),
                      itemCount: chat.messages.length,
                      itemBuilder: (context, index) {
                        final message =
                            chat.messages[chat.messages.length - 1 - index];

                        return Align(
                          alignment: message.isUser
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.sizeOf(context).width * 0.86,
                            ),
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: message.isUser
                                  ? const Color(0xFF60419B)
                                  : _surface,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  message.isUser ? 'Tú' : 'Asistente IA',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                SelectableText(
                                  message.isUser
                                      ? message.content
                                      : aiResponseText(message.content),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            TextButton.icon(
              onPressed: chat.canRequest ? _draft : null,
              icon: const Icon(Icons.auto_awesome_outlined, color: _accent),
              label: const Text(
                'Generar rutina con IA',
                style: TextStyle(color: Colors.white),
              ),
            ),
            if (chat.operation == AiChatOperation.sending)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _accent,
                      ),
                    ),
                    SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        'Preparando respuesta. La primera consulta '
                        'puede tardar más.',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                  ],
                ),
              ),
            if (chat.sessionExpired)
              FilledButton(
                onPressed: _signIn,
                child: const Text('Volver a iniciar sesión'),
              ),
            if (chat.error != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Text(
                  chat.error!,
                  style: const TextStyle(color: Colors.orangeAccent),
                ),
              ),
            if (chat.canRetry)
              TextButton(
                onPressed: () async {
                  final previous = _chat.contextVersion;
                  final question = _chat.retryQuestion;
                  if (await _chat.retrySend() &&
                      mounted &&
                      previous == _chat.contextVersion &&
                      _input.text == question) {
                    _input.clear();
                  }
                },
                child: const Text('Reintentar pregunta'),
              ),
            if (chat.outcomeUncertain && chat.error != null && chat.canRequest)
              TextButton(
                onPressed: _history,
                child: const Text('Consultar historial'),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      enabled: chat.canRequest,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1500,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Escribe tu pregunta...',
                        hintStyle: const TextStyle(color: Colors.white54),
                        filled: true,
                        fillColor: _surface,
                        counterStyle: const TextStyle(color: Colors.white54),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 22),
                    child: IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: Colors.white,
                      ),
                      tooltip: 'Enviar pregunta',
                      onPressed: chat.canRequest ? () => _send() : null,
                      icon: const Icon(Icons.send),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
