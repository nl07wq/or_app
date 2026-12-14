import '../../themes/base_camp/base_camp_retro_terminal.dart';
import '../../themes/base_camp/widgets/base_camp_console.dart';

import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_spacing.dart';
import '../../body_history/theme/history_metric_color_registry.dart';
import '../services/periodic_report_presentation_formatter.dart';

class PeriodicReportChartPoint {
  const PeriodicReportChartPoint({
    required this.x,
    required this.label,
    required this.value,
  });

  final int x;
  final String label;
  final double value;
}

class PeriodicReportBarChartPoint {
  const PeriodicReportBarChartPoint({
    required this.x,
    required this.label,
    required this.value,
    required this.tooltip,
  });

  final int x;
  final String label;
  final double? value;
  final String tooltip;
}

/// Compact fixed-domain bars for discrete daily report facts.  A null value is
/// deliberately rendered as no bar, never as a fabricated zero.
class PeriodicReportBarChart extends StatelessWidget {
  const PeriodicReportBarChart({
    super.key,
    required this.title,
    required this.points,
    required this.maximumValue,
    required this.semanticLabel,
  });

  final String title;
  final List<PeriodicReportBarChartPoint> points;
  final double maximumValue;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final baseCamp = BaseCampTerminalPaletteScope.maybeOf(context) != null;
    final color = baseCamp
        ? consoleGreen
        : Theme.of(context).colorScheme.primary;
    final gridColor = Theme.of(context).colorScheme.outlineVariant;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Semantics(
        label: semanticLabel,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
            AppSpacing.gapSM,
            _chartSurface(
              baseCamp,
              SizedBox(
                height: 156,
                child: BarChart(
                  BarChartData(
                    minY: 0,
                    maxY: maximumValue,
                    alignment: BarChartAlignment.spaceAround,
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: maximumValue <= 1 ? 1 : 1,
                      getDrawingHorizontalLine: (_) => FlLine(
                        color: gridColor.withValues(alpha: .55),
                        strokeWidth: 1,
                        dashArray: baseCamp ? const [3, 3] : null,
                      ),
                    ),
                    borderData: FlBorderData(
                      show: true,
                      border: Border(bottom: BorderSide(color: gridColor)),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 26,
                          getTitlesWidget: (value, meta) {
                            final index = value.round();
                            if (index < 0 || index >= points.length) {
                              return const SizedBox.shrink();
                            }
                            return SideTitleWidget(
                              meta: meta,
                              child: Text(
                                points[index].label,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barTouchData: BarTouchData(
                      enabled: true,
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) =>
                            Theme.of(context).colorScheme.inverseSurface,
                        getTooltipItem: (group, _, rod, _) {
                          final point = points[group.x.toInt()];
                          return BarTooltipItem(
                            '${point.label}\n${point.tooltip}',
                            TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onInverseSurface,
                            ),
                          );
                        },
                      ),
                    ),
                    barGroups: [
                      for (final point in points)
                        BarChartGroupData(
                          x: point.x,
                          barRods: [
                            BarChartRodData(
                              toY: point.value ?? 0,
                              width: 14,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(3),
                              ),
                              color: point.value == null || point.value == 0
                                  ? Colors.transparent
                                  : color,
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PeriodicReportChart extends StatelessWidget {
  const PeriodicReportChart({
    super.key,
    required this.title,
    required this.unit,
    required this.points,
    required this.maximumIndex,
    this.valueFormatter,
    this.metricColorKey,
  });

  final String title;
  final String unit;
  final List<PeriodicReportChartPoint> points;
  final int maximumIndex;
  final String Function(double value)? valueFormatter;
  final HistoryMetricColorKey? metricColorKey;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const SizedBox.shrink();
    final values = points.map((point) => point.value).toList();
    final minimum = values.reduce(math.min);
    final maximum = values.reduce(math.max);
    final span = maximum - minimum;
    final padding = span == 0
        ? math.max(maximum.abs() * 0.08, 1.0)
        : span * 0.12;
    final labels = {for (final point in points) point.x: point.label};
    final segments = _segments(points);
    final baseCamp = BaseCampTerminalPaletteScope.maybeOf(context) != null;
    final color = baseCamp
        ? consoleGreen
        : metricColorKey == null
        ? Theme.of(context).colorScheme.primary
        : HistoryMetricColorRegistry.resolve(context, metricColorKey!);
    final gridColor = Theme.of(context).colorScheme.outlineVariant;

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
          AppSpacing.gapSM,
          LayoutBuilder(
            builder: (context, constraints) {
              final dense = maximumIndex > 12;
              return _chartSurface(
                baseCamp,
                SizedBox(
                  height: 190,
                  child: LineChart(
                    LineChartData(
                      minX: 0,
                      maxX: math.max(1, maximumIndex).toDouble(),
                      minY: minimum - padding,
                      maxY: maximum + padding,
                      clipData: const FlClipData.all(),
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: gridColor.withValues(alpha: 0.55),
                          strokeWidth: 1,
                          dashArray: baseCamp ? const [3, 3] : null,
                        ),
                      ),
                      borderData: FlBorderData(
                        show: true,
                        border: Border(bottom: BorderSide(color: gridColor)),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 64,
                            minIncluded: false,
                            maxIncluded: false,
                            getTitlesWidget: (value, meta) => SideTitleWidget(
                              meta: meta,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(
                                  _formatValue(value),
                                  maxLines: 1,
                                  softWrap: false,
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 32,
                            interval: 1,
                            getTitlesWidget: (value, meta) {
                              final x = value.round();
                              final label = labels[x];
                              if (label == null || !_showLabel(x)) {
                                return const SizedBox.shrink();
                              }
                              return SideTitleWidget(
                                meta: meta,
                                child: Text(
                                  label,
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      lineTouchData: LineTouchData(
                        touchTooltipData: LineTouchTooltipData(
                          fitInsideHorizontally: true,
                          fitInsideVertically: true,
                          getTooltipColor: (_) =>
                              Theme.of(context).colorScheme.inverseSurface,
                          getTooltipItems: (spots) => [
                            for (final spot in spots)
                              LineTooltipItem(
                                '${labels[spot.x.round()] ?? ''}\n'
                                '${_formatValue(spot.y)} $unit',
                                TextStyle(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onInverseSurface,
                                ),
                              ),
                          ],
                        ),
                      ),
                      lineBarsData: [
                        for (final segment in segments)
                          LineChartBarData(
                            spots: [
                              for (final point in segment)
                                FlSpot(point.x.toDouble(), point.value),
                            ],
                            isCurved: false,
                            color: color,
                            barWidth: dense ? 2 : 3,
                            dashArray: baseCamp && segment.length == 2
                                ? const [4, 3]
                                : null,
                            isStrokeCapRound: true,
                            dotData: FlDotData(
                              show: true,
                              getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                                radius: dense ? 2.5 : 4,
                                color: baseCamp ? consolePeak : color,
                                strokeWidth: 1.5,
                                strokeColor: Theme.of(
                                  context,
                                ).colorScheme.surface,
                              ),
                            ),
                            belowBarData: BarAreaData(show: false),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  bool _showLabel(int x) {
    if (maximumIndex <= 12) return true;
    return x == 0 || (x + 1) % 5 == 0;
  }

  static List<List<PeriodicReportChartPoint>> _segments(
    List<PeriodicReportChartPoint> source,
  ) {
    final sorted = [...source]..sort((a, b) => a.x.compareTo(b.x));
    final result = <List<PeriodicReportChartPoint>>[];
    for (final point in sorted) {
      if (result.isEmpty || point.x - result.last.last.x > 1) {
        result.add([point]);
      } else {
        result.last.add(point);
      }
    }
    return result;
  }

  String _formatValue(double value) =>
      valueFormatter?.call(value) ?? periodicReportNumber(value);
}

Widget _chartSurface(bool baseCamp, Widget chart) {
  if (!baseCamp) return chart;
  return Container(
    decoration: BoxDecoration(
      color: const Color(0xff061309),
      border: Border.all(color: consoleDivider),
      borderRadius: BorderRadius.circular(3),
    ),
    padding: const EdgeInsets.all(4),
    child: BaseCampVisibleReveal(
      selected: true,
      builder: (entry) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: entry,
          child: chart,
          builder: (context, child) =>
              ClipRect(clipper: _ChartReveal(entry.value), child: child),
        ),
      ),
    ),
  );
}

class _ChartReveal extends CustomClipper<Rect> {
  const _ChartReveal(this.fraction);
  final double fraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_ChartReveal oldClipper) => fraction != oldClipper.fraction;
}
