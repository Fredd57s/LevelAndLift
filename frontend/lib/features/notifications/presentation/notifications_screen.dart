import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/navigation/app_routes.dart';
import '../../../core/widgets/custom_nav_bar.dart';
import '../../../core/widgets/lift_theme.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/notification.dart';
import 'notifications_provider.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String? _owner;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final owner = context.watch<AuthProvider>().currentUser?.id;
    if (owner == _owner) return;
    _owner = owner;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && owner == _owner) {
        context.read<NotificationsProvider>().refreshInbox();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<NotificationsProvider>();
    return Theme(
      data: LiftTheme.data,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Bandeja de avisos'),
          actions: [
            IconButton(
              tooltip: 'Preferencias de avisos',
              icon: const Icon(Icons.tune),
              onPressed: () => Navigator.pushNamed(
                context,
                AppRoutes.notificationPreferences,
              ),
            ),
          ],
        ),
        bottomNavigationBar: const CustomNavBar(
          currentIndex: 3,
          isTopLevel: false,
        ),
        body: RefreshIndicator(
          onRefresh: state.refreshInbox,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'No leídas',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              if (state.count.loading)
                const LinearProgressIndicator(
                  semanticsLabel: 'Consultando no leídas',
                ),
              if (state.count.value case final int count)
                Text('$count avisos sin leer'),
              if (state.count.error != null)
                LiftNotice(
                  icon: Icons.cloud_off_outlined,
                  message: 'No se pudo actualizar el conteo de no leídas.',
                  onRetry: state.loadCount,
                ),
              const SizedBox(height: 12),
              const Text(
                'Se muestran hasta 100 avisos recientes. El conteo incluye toda tu bandeja.',
                style: TextStyle(color: LiftTheme.muted),
              ),
              if (state.inbox.loading)
                const LinearProgressIndicator(
                  semanticsLabel: 'Cargando bandeja',
                ),
              if (state.inbox.error != null)
                LiftNotice(
                  icon: Icons.notifications_off_outlined,
                  message: state.inbox.value == null
                      ? 'No se pudo cargar la bandeja.'
                      : 'No se pudo actualizar la bandeja. Se muestran los últimos avisos.',
                  onRetry: state.loadInbox,
                ),
              if (state.inbox.value?.isEmpty == true && !state.inbox.loading)
                const LiftNotice(
                  icon: Icons.inbox_outlined,
                  message: 'Aún no tienes avisos.',
                ),
              for (final item in state.inbox.value ?? <AthleteNotification>[])
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: LiftPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              item.read
                                  ? Icons.drafts_outlined
                                  : Icons.mark_email_unread_outlined,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                item.read ? 'Leída' : 'Sin leer',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(item.message),
                        if (item.createdAt != null)
                          Text(
                            'Fecha: ${_date(item.createdAt!)} · America/Guayaquil',
                            style: const TextStyle(
                              color: LiftTheme.muted,
                              fontSize: 12,
                            ),
                          ),
                        if (state.readErrors[item.id] case final String error)
                          Text(
                            error,
                            style: const TextStyle(color: LiftTheme.health),
                          ),
                        if (!item.read)
                          TextButton.icon(
                            onPressed: state.marking.contains(item.id)
                                ? null
                                : () => state.markRead(item),
                            icon: const Icon(Icons.mark_email_read_outlined),
                            label: Text(
                              state.marking.contains(item.id)
                                  ? 'Guardando lectura…'
                                  : 'Marcar como leída',
                            ),
                          ),
                        if (item.questId != null)
                          TextButton.icon(
                            onPressed: () => Navigator.pushNamed(
                              context,
                              item.type == 'MISSION' || item.type == 'RECORD'
                                  ? AppRoutes.history
                                  : item.type == 'LEVEL'
                                  ? AppRoutes.achievements
                                  : item.type == 'STAGNATION'
                                  ? AppRoutes.progress
                                  : AppRoutes.quests,
                            ),
                            icon: const Icon(Icons.arrow_forward),
                            label: const Text('Ver actividad relacionada'),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _date(DateTime value) {
    final local = value.toUtc().subtract(const Duration(hours: 5));
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}
