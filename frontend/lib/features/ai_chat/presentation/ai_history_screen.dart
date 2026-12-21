import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/widgets/lift_theme.dart';
import '../domain/ai_conversation.dart';
import 'ai_chat_provider.dart';

class AiHistoryScreen extends StatefulWidget {
  const AiHistoryScreen({super.key});

  @override
  State<AiHistoryScreen> createState() => _AiHistoryScreenState();
}

class _AiHistoryScreenState extends State<AiHistoryScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) context.read<AiChatProvider>().loadHistory();
    });
  }

  Future<void> _open(AiConversationSummary item) async {
    if (await context.read<AiChatProvider>().openConversation(item.id) &&
        mounted) {
      Navigator.pop(context, true);
    }
  }

  Future<void> _delete(AiConversationSummary item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('¿Borrar conversación?'),
        content: Text(item.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await context.read<AiChatProvider>().deleteConversation(item.id);
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<AiChatProvider>();
    return Theme(
      data: LiftTheme.data,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Historial de IA'),
          actions: [
            IconButton(
              tooltip: 'Actualizar historial',
              onPressed: chat.canRequest ? () => chat.loadHistory() : null,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (chat.isLoading) const LinearProgressIndicator(),
            if (chat.sessionExpired)
              const LiftNotice(
                icon: Icons.lock_outline,
                message: 'Tu sesión venció. Vuelve al asistente para iniciar sesión.',
              )
            else if (chat.error != null)
              LiftNotice(
                icon: Icons.cloud_off_outlined,
                message: chat.error!,
                onRetry: chat.canRequest ? chat.loadHistory : null,
              )
            else if (chat.history.isEmpty && !chat.isLoading)
              const LiftNotice(
                icon: Icons.history,
                message: 'Aún no tienes conversaciones guardadas.',
              ),
            for (final item in chat.history)
              ListTile(
                title: Text(item.title),
                subtitle: Text(LiftTheme.date(item.updatedAt.toLocal())),
                onTap: chat.canRequest ? () => _open(item) : null,
                trailing: IconButton(
                  tooltip: 'Borrar conversación',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: chat.canRequest ? () => _delete(item) : null,
                ),
              ),
            if (chat.hasMoreHistory)
              TextButton(
                onPressed: chat.canRequest
                    ? () => chat.loadHistory(loadMore: true)
                    : null,
                child: const Text('Ver más conversaciones'),
              ),
          ],
        ),
      ),
    );
  }
}
