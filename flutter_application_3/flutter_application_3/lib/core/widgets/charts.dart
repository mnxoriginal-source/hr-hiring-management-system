import '../i18n/tr.dart';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../theme/app_colors.dart';
import '../utils/format.dart';

/// Single-series charts. One hue (validated Electric Blue on light, #4D8DFF on dark), thin marks,
/// 4px rounded data ends anchored to the baseline, recessive grid, per-mark tooltips.
/// A single series needs no legend: the card title names it.
Color _seriesColor(BuildContext c) =>
    Theme.of(c).brightness == Brightness.dark ? AppColors.blueOnDark : AppColors.blue;

double _niceMax(double v) {
  if (v <= 4) return 4;
  final mag = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
  final step = [1, 2, 2.5, 5, 10].map((s) => s * mag).firstWhere((s) => v / s <= 5, orElse: () => 10 * mag);
  return (v / step).ceil() * step;
}

/// Vertical columns, e.g. applications per month.
class ColumnChart extends StatelessWidget {
  const ColumnChart({super.key, required this.points, this.height = 220, this.valueLabel = ''});
  final List<ChartPoint> points;
  final double height;
  final String valueLabel;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final maxV = _niceMax(points.fold<double>(0, (m, p) => math.max(m, p.value)));
    return SizedBox(
      height: height,
      child: BarChart(
        BarChartData(
          maxY: maxV,
          alignment: BarChartAlignment.spaceAround,
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: maxV / 4,
            getDrawingHorizontalLine: (_) => FlLine(color: scheme.outline.withValues(alpha: 0.6), strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 32,
                interval: maxV / 4,
                getTitlesWidget: (v, _) => Text(v.toStringAsFixed(0), style: t.labelSmall),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 26,
                getTitlesWidget: (v, _) {
                  final i = v.toInt();
                  if (i < 0 || i >= points.length) return const SizedBox.shrink();
                  return Padding(padding: const EdgeInsets.only(top: 6), child: Text(points[i].label.split(' ').first, style: t.labelSmall));
                },
              ),
            ),
          ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => AppColors.navy,
              getTooltipItem: (g, _, rod, _) => BarTooltipItem(
                tr('{0}\n{1} {2}', [points[g.x].label, rod.toY.toStringAsFixed(0), valueLabel]).trim(),
                const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < points.length; i++)
              BarChartGroupData(x: i, barRods: [
                BarChartRodData(
                  toY: points[i].value,
                  width: 18,
                  color: _seriesColor(context),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                ),
              ]),
          ],
        ),
      ),
    );
  }
}

/// Horizontal bars with category labels on the left and values at the bar end.
/// Used for ranked categories (stages, vacancies) where labels are long.
class BarList extends StatelessWidget {
  const BarList({super.key, required this.points, this.hideZero = false, this.labelFor, this.onTap});
  final List<ChartPoint> points;
  final bool hideZero;
  final String Function(String)? labelFor;
  final void Function(ChartPoint)? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final shown = hideZero ? points.where((p) => p.value > 0).toList() : points;
    if (shown.isEmpty) return Text(tr('No data yet.'), style: t.bodySmall);
    final maxV = shown.fold<double>(0, (m, p) => math.max(m, p.value));
    final color = _seriesColor(context);
    return Column(children: [
      for (final p in shown)
        Tooltip(
          message: tr('{0}: {1}', [labelFor?.call(p.label) ?? p.label, p.value.toStringAsFixed(0)]),
          child: InkWell(
            onTap: onTap == null ? null : () => onTap!(p),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                SizedBox(
                  width: 150,
                  child: Text(labelFor?.call(p.label) ?? p.label, style: t.bodySmall?.copyWith(color: t.bodyMedium?.color), overflow: TextOverflow.ellipsis),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (_, c) => Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        height: 14,
                        width: maxV == 0 ? 2 : math.max(2, c.maxWidth * p.value / maxV),
                        decoration: BoxDecoration(color: color, borderRadius: const BorderRadius.horizontal(right: Radius.circular(4))),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 40, child: Text(p.value.toStringAsFixed(0), textAlign: TextAlign.right, style: t.labelMedium?.copyWith(color: t.bodyMedium?.color))),
              ]),
            ),
          ),
        ),
    ]);
  }
}

String stageLabel(String s) => Fmt.enumLabel(s);
