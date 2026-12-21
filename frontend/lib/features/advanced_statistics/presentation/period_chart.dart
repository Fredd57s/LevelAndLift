import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/widgets/lift_theme.dart';
import '../domain/statistics.dart';

num? statisticsValue(Map<String, dynamic> item, String metric) =>
    metric == 'compliancePercentage'
    ? (item['compliance'] as Map)['percentage'] as num?
    : item[metric] as num?;

class PeriodChart extends StatelessWidget {
  final List<Map<String, dynamic>> points;
  final String metric, unit;
  final ValueChanged<int> onSelected;
  const PeriodChart({
    super.key,
    required this.points,
    required this.metric,
    required this.unit,
    required this.onSelected,
  });
  @override
  Widget build(BuildContext context) {
    final values = points
        .map((p) => statisticsValue(p, metric))
        .whereType<num>()
        .toList();
    final maximum = values.isEmpty ? 0.0 : values.reduce(math.max).toDouble();
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: math.max(constraints.maxWidth, points.length * 76.0),
          height: 226,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < points.length; i++)
                Expanded(child: _bar(points[i], i, maximum)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bar(Map<String, dynamic> point, int index, double maximum) {
    final value = statisticsValue(point, metric);
    final date = (point['start'] as String).substring(5);
    final label = value == null ? 'Sin datos' : '${statsNumber(value)} $unit';
    return Semantics(
      label: '${point['start']} a ${point['end']}: $label',
      button: true,
      child: InkWell(
        onTap: () => onSelected(index),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Tooltip(
                message: label,
                child: Text(
                  value == null ? '—' : statsNumber(value),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 140,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: 30,
                    height: value == null
                        ? 1
                        : value == 0
                        ? 3
                        : math.max(3, maximum == 0 ? 0 : 140 * value / maximum),
                    decoration: BoxDecoration(
                      color: value == null ? LiftTheme.line : LiftTheme.accent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                date,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
              Text(
                point['partial'] == true ? 'Parcial' : '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10, color: LiftTheme.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
