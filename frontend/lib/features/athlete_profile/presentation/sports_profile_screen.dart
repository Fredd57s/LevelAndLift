import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/widgets/custom_nav_bar.dart';
import '../domain/sports_profile.dart';
import 'sports_profile_provider.dart';

class SportsProfileScreen extends StatefulWidget {
  const SportsProfileScreen({super.key});
  @override
  State<SportsProfileScreen> createState() => _SportsProfileScreenState();
}

class _SportsProfileScreenState extends State<SportsProfileScreen> {
  static const _maxAdaptationNotes = 1000;
  static const _adaptationOptions = {
    'LOW_IMPACT': 'Bajo impacto',
    'SEATED': 'Ejercicios sentado',
    'LIMITED_RANGE': 'Recorrido reducido',
    'NO_ADDED_LOAD': 'Sin peso adicional',
    'MORE_REST': 'Más descansos',
    'OTHER_ADAPTATION': 'Otra adaptación',
  };
  final _form = GlobalKey<FormState>();
  final _minutes = TextEditingController();
  final _adaptationNotes = TextEditingController();
  SportsProfile? _source;
  String? _goal;
  String? _experience;
  Set<int> _days = {};
  Set<String> _equipment = {};
  Set<String> _adaptations = {};
  Set<String> _shared = {};
  bool _dirty = false;
  String? _owner;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final owner = context.watch<SportsProfileProvider>().owner;
    if (owner == _owner) return;
    _owner = owner;
    _source = null;
    _dirty = false;
    _minutes.clear();
    _adaptationNotes.clear();
    _goal = _experience = null;
    _days = {};
    _equipment = {};
    _adaptations = {};
    _shared = {};
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && owner == _owner) {
        context.read<SportsProfileProvider>().load();
      }
    });
  }

  void _apply(SportsProfile source) {
    _source = source;
    _goal = source.goal;
    _experience = source.experience;
    _days = source.availableDays.toSet();
    _equipment = source.equipment.toSet();
    _adaptations = source.trainingAdaptations.toSet();
    _shared = source.sharedFields.toSet();
    _minutes.text = source.minutesPerSession?.toString() ?? '';
    _adaptationNotes.text = source.trainingAdaptationNotes ?? '';
    _dirty = false;
  }

  void _change(VoidCallback change) {
    setState(() {
      change();
      _dirty = true;
      if (_goal == null) _shared.remove('goal');
      if (_experience == null) _shared.remove('experience');
      if (_days.isEmpty && _minutes.text.trim().isEmpty) {
        _shared.remove('availability');
      }
      if (_equipment.isEmpty) _shared.remove('equipment');
      if (_adaptations.isEmpty) _shared.remove('trainingAdaptations');
      if (_adaptationNotes.text.trim().isEmpty) {
        _shared.remove('trainingAdaptationNotes');
      }
    });
  }

  Future<bool> _leave() async {
    if (!_dirty) return true;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Hay cambios sin guardar'),
            content: const Text('¿Quieres salir y descartar estos cambios?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Seguir editando'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Descartar'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _save(SportsProfileProvider provider) async {
    final invalidFields = _form.currentState!.validateGranularly();
    if (invalidFields.isNotEmpty) {
      await Scrollable.ensureVisible(
        invalidFields.first.context,
        alignment: 0.15,
      );
      return;
    }
    final owner = provider.owner;
    final notes = _adaptationNotes.text.trim();
    final saved = await provider.save(
      SportsProfile(
        version: _source!.version,
        goal: _goal,
        experience: _experience,
        availableDays: _days.toList()..sort(),
        minutesPerSession: int.tryParse(_minutes.text.trim()),
        equipment: _equipment.toList(),
        trainingAdaptations: _adaptations.toList(),
        trainingAdaptationNotes: notes.isEmpty ? null : notes,
        sharedFields: _shared.toList(),
      ),
    );
    if (!mounted ||
        !saved ||
        owner != provider.owner ||
        provider.profile == null) {
      return;
    }
    setState(() => _apply(provider.profile!));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Perfil guardado. Tus permisos ya están actualizados.'),
      ),
    );
  }

  Widget _consent(
    String key,
    bool enabled, {
    String label = 'Compartir este apartado con el asistente',
  }) => CheckboxListTile(
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    title: Text(label),
    value: _shared.contains(key),
    onChanged: enabled
        ? (value) => _change(() {
            if (value == true) {
              _shared.add(key);
            } else {
              _shared.remove(key);
            }
          })
        : null,
  );
  Widget _select(
    String label,
    String? value,
    Map<String, String> options,
    ValueChanged<String?> change,
  ) => DropdownButtonFormField<String>(
    key: ValueKey('$label:$value'),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      const DropdownMenuItem<String>(value: null, child: Text('Sin indicar')),
      ...options.entries.map(
        (entry) => DropdownMenuItem(value: entry.key, child: Text(entry.value)),
      ),
    ],
    onChanged: change,
  );
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SportsProfileProvider>();
    final current = provider.profile;
    if (current != null && !identical(_source, current)) _apply(current);
    // An account switch must also discard the previous owner's in-progress draft.
    if (current == null && !provider.loading) {
      _source = null;
      _dirty = false;
      _minutes.clear();
      _adaptationNotes.clear();
    }
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (!didPop && await _leave() && context.mounted) {
          setState(() => _dirty = false);
          if (context.mounted) Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Mi perfil deportivo')),
        bottomNavigationBar: CustomNavBar(
          currentIndex: 3,
          isTopLevel: false,
          beforeNavigate: _leave,
        ),
        body: current == null
            ? Center(
                child: provider.loading
                    ? const CircularProgressIndicator()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            provider.error ??
                                'Inicia sesión para editar tu perfil.',
                            textAlign: TextAlign.center,
                          ),
                          TextButton(
                            onPressed: provider.load,
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
              )
            : AbsorbPointer(
                absorbing: provider.loading,
                child: Form(
                  key: _form,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Todos los campos son opcionales. Puedes cambiarlos cuando quieras.',
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'La IA solo recibirá los apartados que autorices al guardar. Los permisos comienzan desactivados. Al guardar se reinicia el chat de este dispositivo. Retirar un permiso afecta las próximas consultas; no retira datos ya enviados.',
                        ),
                        const SizedBox(height: 20),
                        _select(
                          'Objetivo',
                          _goal,
                          profileGoals,
                          (value) => _change(() => _goal = value),
                        ),
                        _consent('goal', _goal != null),
                        _select(
                          'Experiencia',
                          _experience,
                          profileExperience,
                          (value) => _change(() => _experience = value),
                        ),
                        _consent('experience', _experience != null),
                        const SizedBox(height: 12),
                        const Text('Días disponibles'),
                        Wrap(
                          spacing: 6,
                          children: [
                            for (var day = 1; day <= 7; day++)
                              FilterChip(
                                label: Text(
                                  const [
                                    'Lun',
                                    'Mar',
                                    'Mié',
                                    'Jue',
                                    'Vie',
                                    'Sáb',
                                    'Dom',
                                  ][day - 1],
                                ),
                                selected: _days.contains(day),
                                onSelected: (selected) => _change(() {
                                  if (selected) {
                                    _days.add(day);
                                  } else {
                                    _days.remove(day);
                                  }
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _minutes,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Minutos por sesión (10–180)',
                          ),
                          onChanged: (_) => _change(() {}),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return null;
                            }
                            final minutes = int.tryParse(value.trim());
                            return minutes == null ||
                                    minutes < 10 ||
                                    minutes > 180
                                ? 'Indica un entero entre 10 y 180.'
                                : null;
                          },
                        ),
                        _consent(
                          'availability',
                          _days.isNotEmpty || _minutes.text.trim().isNotEmpty,
                        ),
                        const SizedBox(height: 12),
                        const Text('Equipamiento disponible'),
                        Wrap(
                          spacing: 6,
                          children: profileEquipment.entries
                              .map(
                                (entry) => FilterChip(
                                  label: Text(entry.value),
                                  selected: _equipment.contains(entry.key),
                                  onSelected: (selected) => _change(() {
                                    if (selected) {
                                      _equipment.add(entry.key);
                                    } else {
                                      _equipment.remove(entry.key);
                                    }
                                  }),
                                ),
                              )
                              .toList(),
                        ),
                        _consent('equipment', _equipment.isNotEmpty),
                        const SizedBox(height: 16),
                        const Text('Adaptaciones para entrenar'),
                        const SizedBox(height: 6),
                        const Text(
                          '¿Necesitas adaptar el ejercicio por una lesión, una condición de salud o una discapacidad? '
                          'Puedes elegir lo que te ayuda y dejarlo vacío si prefieres. No hace falta indicar un diagnóstico.',
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final entry in _adaptationOptions.entries)
                              FilterChip(
                                label: Text(entry.value),
                                selected: _adaptations.contains(entry.key),
                                onSelected: (selected) => _change(() {
                                  if (selected) {
                                    _adaptations.add(entry.key);
                                  } else {
                                    _adaptations.remove(entry.key);
                                  }
                                }),
                              ),
                          ],
                        ),
                        _consent(
                          'trainingAdaptations',
                          _adaptations.isNotEmpty,
                          label: 'Compartir adaptaciones con el asistente',
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _adaptationNotes,
                          keyboardType: TextInputType.multiline,
                          textCapitalization: TextCapitalization.sentences,
                          autocorrect: false,
                          enableSuggestions: false,
                          minLines: 3,
                          maxLines: 5,
                          maxLength: _maxAdaptationNotes,
                          decoration: const InputDecoration(
                            labelText: 'Describe tus limitaciones (opcional)',
                            hintText: 'Por ejemplo, debo evitar los saltos y necesito descansos más largos.',
                            alignLabelWithHint: true,
                          ),
                          onChanged: (_) => _change(() {}),
                          validator: (value) =>
                              (value?.trim().runes.length ?? 0) >
                                  _maxAdaptationNotes
                              ? 'Escribe hasta $_maxAdaptationNotes caracteres.'
                              : null,
                        ),
                        _consent(
                          'trainingAdaptationNotes',
                          _adaptationNotes.text.trim().isNotEmpty,
                          label: 'Compartir mi descripción con el asistente',
                        ),
                        if (provider.error != null)
                          Text(
                            provider.error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        if (provider.error != null)
                          TextButton(
                            onPressed: () async {
                              if (await _leave()) {
                                await provider.load();
                              }
                            },
                            child: const Text('Recargar perfil'),
                          ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: !_dirty || provider.loading
                              ? null
                              : () => _save(provider),
                          child: Text(
                            provider.loading ? 'Guardando…' : 'Guardar perfil',
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  @override
  void dispose() {
    _minutes.dispose();
    _adaptationNotes.dispose();
    super.dispose();
  }
}
