import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/widgets/custom_nav_bar.dart';
import '../../../core/widgets/lift_theme.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../data/statistics_repository.dart';
import '../domain/statistics.dart';
import 'statistics_provider.dart';
import 'period_chart.dart';

const _metrics = <String, (String, String)>{
  'volumeKgReps': ('Volumen con carga', 'kg·rep'),
  'maxWeightKg': ('Máximo peso registrado', 'kg'),
  'bodyweightRepetitions': ('Repeticiones sin carga', 'rep'),
  'compliancePercentage': ('Cumplimiento', '%'),
};

class StatisticsScreen extends StatefulWidget {
  final StatisticsRepository? repository;
  final StatisticsQuery? initialQuery;
  const StatisticsScreen({super.key, this.repository, this.initialQuery});
  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  StatisticsProvider? _provider;
  String? _metric;
  int? _selected;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _provider ??= StatisticsProvider(
      context.read<AuthProvider>(),
      repository: widget.repository,
      initialQuery: widget.initialQuery,
    )..load();
  }

  @override
  void dispose() {
    _provider?.dispose();
    super.dispose();
  }

  Future<void> _range(StatisticsProvider provider) async {
    final now = DateTime.now().toUtc().subtract(const Duration(hours: 5));
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: DateTimeRange(
        start: provider.query.start,
        end: provider.query.end,
      ),
    );
    if (picked == null || !mounted) return;
    if (picked.end.difference(picked.start).inDays >= 366) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecciona como máximo 366 días.')),
      );
      return;
    }
    _selected = null;
    await provider.load(
      provider.query.change(start: picked.start, end: picked.end),
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: LiftTheme.data,
    child: Scaffold(
      appBar: AppBar(title: const Text('Estadísticas avanzadas')),
      bottomNavigationBar: const CustomNavBar(
        currentIndex: 2,
        isTopLevel: false,
      ),
      body: ListenableBuilder(
        listenable: _provider!,
        builder: (context, _) {
          final provider = _provider!;
          final data = provider.data;
          final metric =
              _metric ??
              (data != null &&
                      (data.summary['loadRecordCount'] as int) == 0 &&
                      (data.summary['bodyweightRecordCount'] as int) > 0
                  ? 'bodyweightRepetitions'
                  : 'volumeKgReps');
          final unit = _metrics[metric]!.$2;
          final choices = provider.choices;
          final selectedKey = choices.any((c) => c.key == provider.query.key)
              ? provider.query.key
              : 'all';
          return RefreshIndicator(
            onRefresh: provider.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                OutlinedButton.icon(
                  onPressed: () => _range(provider),
                  icon: const Icon(Icons.date_range),
                  label: Text(
                    '${statsDay(provider.query.start)} → ${statsDay(provider.query.end)}',
                  ),
                ),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 'week', label: Text('Semanas')),
                    ButtonSegment(value: 'month', label: Text('Meses')),
                  ],
                  selected: {provider.query.groupBy},
                  onSelectionChanged: (value) {
                    _selected = null;
                    provider.load(provider.query.change(groupBy: value.single));
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('exercise:$selectedKey:${choices.length}'),
                  initialValue: selectedKey,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Ejercicio'),
                  items: [
                    const DropdownMenuItem(
                      value: 'all',
                      child: Text('Todos los ejercicios'),
                    ),
                    ...choices.map(
                      (c) => DropdownMenuItem(
                        value: c.key,
                        child: Text(c.label, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    _selected = null;
                    provider.load(
                      value == 'all'
                          ? provider.query.change(all: true)
                          : provider.query.change(
                              choice: choices.firstWhere((c) => c.key == value),
                            ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                if (provider.loading) const LinearProgressIndicator(),
                if (provider.error != null) ...[
                  Text(provider.error!),
                  TextButton(
                    onPressed: provider.load,
                    child: const Text('Reintentar estadísticas'),
                  ),
                ],
                if (data != null) ...[
                  const Text(
                    'Fechas en America/Guayaquil. La evolución usa el día de ejecución; el cumplimiento usa el día programado.',
                    style: TextStyle(color: LiftTheme.muted),
                  ),
                  if (!data.hasRecords)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Sin registros de ejecución para este rango y ejercicio. Un periodo vacío no equivale a cero.',
                      ),
                    ),
                  const SizedBox(height: 14),
                  _summary(data.summary),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    key: ValueKey('metric:$metric'),
                    initialValue: metric,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Métrica del gráfico',
                    ),
                    items: _metrics.entries
                        .map(
                          (e) => DropdownMenuItem(
                            value: e.key,
                            child: Text('${e.value.$1} (${e.value.$2})'),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setState(() => _metric = value),
                  ),
                  const SizedBox(height: 14),
                  LiftPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _metrics[metric]!.$1,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        PeriodChart(
                          points: data.series,
                          metric: metric,
                          unit: unit,
                          onSelected: (index) =>
                              setState(() => _selected = index),
                        ),
                        const Text(
                          '— Sin datos · 0 Valor registrado · Toca una barra para ver el periodo.',
                          style: TextStyle(color: LiftTheme.muted),
                        ),
                      ],
                    ),
                  ),
                  if (_selected != null && _selected! < data.series.length) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Periodo ${data.series[_selected!]['start']} → ${data.series[_selected!]['end']}',
                    ),
                    _summary(data.series[_selected!]),
                  ],
                  const SizedBox(height: 16),
                  _comparison(data, metric, unit),
                  const SizedBox(height: 16),
                  Text(
                    'Historial de ejecuciones · ${data.history['total']}',
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Text(
                    'Se muestran ejecuciones de misiones completadas. El resumen y el gráfico usan todo el rango, aunque el historial tenga varias páginas.',
                    style: TextStyle(color: LiftTheme.muted),
                  ),
                  ...data.records.map(
                    (record) => Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: LiftPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${record['exercise']} · ${record['completedOn']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '${record['sets']} series × ${record['reps']} repeticiones · ${record['weightKg']} kg adicionales',
                            ),
                            Text(
                              '${statsNumber(record['value'] as num?)} ${record['metric'] == 'VOLUME' ? 'kg·rep' : 'rep'}',
                            ),
                            if (record['eligible'] == false)
                              const Text(
                                'Objetivo de series incompleto',
                                style: TextStyle(color: LiftTheme.muted),
                              ),
                            if (record['onTime'] == false)
                              const Text(
                                'Cierre fuera del día programado',
                                style: TextStyle(color: LiftTheme.muted),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton(
                        onPressed: provider.query.offset == 0
                            ? null
                            : () => provider.load(
                                provider.query.change(
                                  offset:
                                      (provider.query.offset -
                                              provider.query.limit)
                                          .clamp(0, 1000000),
                                ),
                              ),
                        child: const Text('Anterior'),
                      ),
                      Text(
                        'Página ${provider.query.offset ~/ provider.query.limit + 1}',
                      ),
                      TextButton(
                        onPressed:
                            provider.query.offset + provider.query.limit >=
                                (data.history['total'] as int)
                            ? null
                            : () => provider.load(
                                provider.query.change(
                                  offset:
                                      provider.query.offset +
                                      provider.query.limit,
                                ),
                              ),
                        child: const Text('Siguiente'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 24),
              ],
            ),
          );
        },
      ),
    ),
  );
  Widget _summary(Map<String, dynamic> summary) {
    final c = summary['compliance'] as Map;
    return LiftPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${summary['recordCount']} registros · ${summary['completedSessions']} sesiones completadas',
          ),
          Text(
            'Máximo peso registrado: ${statsNumber(summary['maxWeightKg'] as num?)}${summary['maxWeightKg'] == null ? '' : ' kg'}',
          ),
          Text(
            'Volumen con carga: ${statsNumber(summary['volumeKgReps'] as num?)}${summary['volumeKgReps'] == null ? '' : ' kg·rep'}',
          ),
          Text(
            'Sin carga adicional: ${statsNumber(summary['bodyweightRepetitions'] as num?)}${summary['bodyweightRepetitions'] == null ? '' : ' rep'}',
          ),
          const Divider(),
          Text(
            'Cumplimiento: ${statsNumber(c['percentage'] as num?)}${c['percentage'] == null ? '' : '%'}',
          ),
          Text(
            '${c['completedDays']} días cumplidos de ${c['dueDays']} evaluables · ${c['pendingDays']} pendientes',
          ),
          Text(
            '${c['neutralSessions']} sesiones pausadas o canceladas (neutras)',
            style: const TextStyle(color: LiftTheme.muted),
          ),
          if (c['coverageComplete'] == false)
            const Text(
              'No se puede calcular el porcentaje por ejercicio: hay sesiones históricas sin detalle de ejercicios.',
            ),
        ],
      ),
    );
  }

  Widget _comparison(StatisticsData data, String metric, String unit) {
    final comparison = data.comparison;
    final change = (comparison['changes'] as Map)[metric] as Map;
    final current = change['current'] as num?,
        previous = change['previous'] as num?;
    final status = change['status'];
    return LiftPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Comparativa con el periodo anterior',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          Text(
            '${comparison['start']} → ${comparison['end']} (${comparison['mode'] == 'CALENDAR_PERIOD' ? 'periodo de calendario anterior' : 'igual número de días'})',
          ),
          Text(
            'Actual: ${statsNumber(current)}${current == null ? '' : ' $unit'} · Anterior: ${statsNumber(previous)}${previous == null ? '' : ' $unit'}',
          ),
          if (status == 'COMPARABLE' || status == 'ZERO_BASELINE')
            Text(
              'Cambio: ${statsNumber(change['absolute'] as num?)} ${metric == 'compliancePercentage' ? 'puntos porcentuales' : unit}',
            ),
          if (status == 'COMPARABLE' && metric != 'compliancePercentage')
            Text('Variación: ${statsNumber(change['percentage'] as num?)}%'),
          if (status == 'ZERO_BASELINE')
            const Text(
              'La base anterior es cero; no se calcula variación porcentual.',
            ),
          if (status == 'NO_PREVIOUS_DATA')
            const Text('Sin datos comparables en el periodo anterior.'),
          if (status == 'NO_CURRENT_DATA')
            const Text('Sin datos comparables en el periodo actual.'),
        ],
      ),
    );
  }
}
