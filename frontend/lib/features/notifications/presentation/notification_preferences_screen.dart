import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/widgets/custom_nav_bar.dart';
import '../../../core/widgets/lift_theme.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/notification.dart';
import 'notifications_provider.dart';

class NotificationPreferencesScreen extends StatefulWidget {
  const NotificationPreferencesScreen({super.key});
  @override
  State<NotificationPreferencesScreen> createState() =>
      _NotificationPreferencesScreenState();
}

class _NotificationPreferencesScreenState
    extends State<NotificationPreferencesScreen> {
  final _form = GlobalKey<FormState>(), _time = TextEditingController();
  String? _owner;
  ReminderPreferences? _source;
  bool _mission = false,
      _record = false,
      _level = false,
      _stagnation = false,
      _reminders = false,
      _dirty = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final owner = context.watch<AuthProvider>().currentUser?.id;
    if (owner == _owner) return;
    _owner = owner;
    _source = null;
    _dirty = false;
    _time.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && owner == _owner) {
        context.read<NotificationsProvider>().loadPreferences();
      }
    });
  }

  void _apply(ReminderPreferences value) {
    _source = value;
    _mission = value.missionAlerts;
    _record = value.recordAlerts;
    _level = value.levelAlerts;
    _stagnation = value.stagnationAlerts;
    _reminders = value.remindersEnabled;
    _time.text = value.reminderTime;
    _dirty = false;
  }

  Future<bool> _leave() async {
    if (!_dirty) return true;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Hay cambios sin guardar'),
            content: const Text(
              '¿Quieres descartar las preferencias editadas?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Seguir editando'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Descartar'),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<NotificationsProvider>(),
        value = state.preferences.value;
    if (value != null && !identical(value, _source)) _apply(value);
    final busy = state.savingPreferences || state.preferences.loading;
    return PopScope(
      canPop: !_dirty && !state.savingPreferences,
      onPopInvokedWithResult: (didPop, result) async {
        if (!didPop && !state.savingPreferences && await _leave() && mounted) {
          setState(() => _dirty = false);
          if (context.mounted) Navigator.pop(context);
        }
      },
      child: Theme(
        data: LiftTheme.data,
        child: Scaffold(
          appBar: AppBar(title: const Text('Preferencias de avisos')),
          bottomNavigationBar: CustomNavBar(
            currentIndex: 3,
            isTopLevel: false,
            beforeNavigate: () async =>
                !state.savingPreferences && await _leave(),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (state.preferences.loading) const LinearProgressIndicator(),
              if (state.preferences.error != null)
                LiftNotice(
                  icon: Icons.cloud_off_outlined,
                  message: 'No se pudieron cargar las preferencias.',
                  onRetry: state.loadPreferences,
                ),
              if (value != null)
                Form(
                  key: _form,
                  child: AbsorbPointer(
                    absorbing: busy,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Avisos en tu bandeja',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Text(
                          'Los recordatorios aparecen dentro de la aplicación. No requieren permisos de notificaciones del teléfono.',
                        ),
                        _toggle(
                          'Misiones completadas',
                          _mission,
                          (v) => _mission = v,
                        ),
                        _toggle(
                          'Récords personales',
                          _record,
                          (v) => _record = v,
                        ),
                        _toggle('Cambios de nivel', _level, (v) => _level = v),
                        _toggle(
                          'Estancamiento',
                          _stagnation,
                          (v) => _stagnation = v,
                        ),
                        const Divider(),
                        _toggle(
                          'Recordatorios de entrenamientos',
                          _reminders,
                          (v) => _reminders = v,
                        ),
                        TextFormField(
                          controller: _time,
                          decoration: const InputDecoration(
                            labelText: 'Hora del recordatorio (HH:mm)',
                            helperText: 'Zona: America/Guayaquil (UTC−5)',
                          ),
                          onChanged: (_) => setState(() => _dirty = true),
                          validator: (text) =>
                              ReminderPreferences.validTime(text?.trim() ?? '')
                              ? null
                              : 'Usa una hora entre 00:00 y 23:59.',
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Los avisos pendientes se ajustan al guardar. Completar, cancelar, reprogramar o pausar una sesión cancela sus recordatorios pendientes.',
                        ),
                        if (state.saveError case final String error)
                          Text(
                            error,
                            style: const TextStyle(color: LiftTheme.health),
                          ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: busy || !_dirty
                              ? null
                              : () async {
                                  if (!_form.currentState!.validate()) return;
                                  final owner = state.owner;
                                  final saved = await state.savePreferences(
                                    ReminderPreferences(
                                      missionAlerts: _mission,
                                      recordAlerts: _record,
                                      levelAlerts: _level,
                                      stagnationAlerts: _stagnation,
                                      remindersEnabled: _reminders,
                                      reminderTime: _time.text.trim(),
                                    ),
                                  );
                                  if (!context.mounted ||
                                      !saved ||
                                      owner != state.owner ||
                                      state.preferences.value == null) {
                                    return;
                                  }
                                  setState(
                                    () => _apply(state.preferences.value!),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Preferencias guardadas.'),
                                    ),
                                  );
                                },
                          child: Text(
                            state.savingPreferences
                                ? 'Guardando…'
                                : 'Guardar preferencias',
                          ),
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

  Widget _toggle(String label, bool value, ValueChanged<bool> change) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: value,
        onChanged: (v) => setState(() {
          change(v);
          _dirty = true;
        }),
      );
}
