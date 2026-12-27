import 'dart:math' as math;

import 'package:masarify/core/utils/balance_analytics.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:material_ui/material_ui.dart';

/// Interactive bar + trend chart comparing the same week-of-month across
/// multiple months (e.g. Week 2 in Oct, Nov, Dec).
class BalanceWeekCompareChart extends StatefulWidget {
  const BalanceWeekCompareChart({
    super.key,
    required this.points,
    required this.currencySymbol,
    required this.aggregationLabel,
    this.height = 220,
  });

  final List<WeekMonthComparisonPoint> points;
  final String currencySymbol;
  final String aggregationLabel;
  final double height;

  @override
  State<BalanceWeekCompareChart> createState() =>
      _BalanceWeekCompareChartState();
}

class _BalanceWeekCompareChartState extends State<BalanceWeekCompareChart> {
  int? _selectedIndex;

  void _selectForLocalX(double dx, double width) {
    if (widget.points.isEmpty) return;
    final slot = width / widget.points.length;
    final idx = (dx / slot).floor().clamp(0, widget.points.length - 1);
    if (idx != _selectedIndex) {
      setState(() => _selectedIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (widget.points.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: const Center(child: Text('لا توجد أشهر للمقارنة')),
      );
    }

    int defaultIdx = widget.points.lastIndexWhere((p) => p.hasData);
    if (defaultIdx < 0) defaultIdx = widget.points.length - 1;
    final safeIdx = (_selectedIndex ?? defaultIdx).clamp(0, widget.points.length - 1);
    final active = widget.points[safeIdx];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Selected month summary strip
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(12),
          ),
          child: active.hasData
              ? Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      '${active.month.labelAr} · ${active.recordedDays} أيام مسجلة',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        '${CurrencyFormatter.format(active.value, symbol: widget.currencySymbol)} (${widget.aggregationLabel})',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (active.deltaFromPrevMonth != null)
                      Text(
                        'التغير عن الشهر السابق: ${active.deltaFromPrevMonth! >= 0 ? "+" : ""}${CurrencyFormatter.formatCompact(active.deltaFromPrevMonth!)}${active.deltaPercent != null ? " (${active.deltaPercent! >= 0 ? "+" : ""}${active.deltaPercent!.toStringAsFixed(1)}%)" : ""}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: active.deltaFromPrevMonth! >= 0
                              ? const Color(0xFF16A34A)
                              : const Color(0xFFDC2626),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                )
              : Text(
                  '${active.month.labelAr}: لا توجد أيام مسجلة في هذا الأسبوع',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
        ),
        const SizedBox(height: 12),
        Directionality(
          textDirection: TextDirection.ltr,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => _selectForLocalX(d.localPosition.dx, width),
                child: SizedBox(
                  height: widget.height,
                  width: width,
                  child: CustomPaint(
                    painter: _WeekComparePainter(
                      points: widget.points,
                      selectedIndex: safeIdx,
                      primaryColor: colors.primary,
                      upColor: const Color(0xFF16A34A),
                      downColor: const Color(0xFFDC2626),
                      emptyColor: colors.surfaceContainerHighest,
                      labelColor: colors.onSurfaceVariant,
                      gridColor: colors.outlineVariant.withValues(alpha: 0.45),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _WeekComparePainter extends CustomPainter {
  _WeekComparePainter({
    required this.points,
    required this.selectedIndex,
    required this.primaryColor,
    required this.upColor,
    required this.downColor,
    required this.emptyColor,
    required this.labelColor,
    required this.gridColor,
  });

  final List<WeekMonthComparisonPoint> points;
  final int selectedIndex;
  final Color primaryColor;
  final Color upColor;
  final Color downColor;
  final Color emptyColor;
  final Color labelColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    const topPad = 24.0;
    const bottomPad = 28.0;
    final chartHeight = size.height - topPad - bottomPad;
    final count = points.length;
    if (count == 0 || chartHeight <= 0) return;

    final maxAbs = points
        .where((p) => p.hasData)
        .map((p) => p.value.abs())
        .fold<double>(0.0, math.max);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = topPad + chartHeight * (i / 2);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final slotWidth = size.width / count;
    final barWidth = math.min(34.0, math.max(10.0, slotWidth * 0.56));
    final tops = <Offset>[];

    final stride = count > 8 ? 2 : 1;

    for (var i = 0; i < count; i++) {
      final p = points[i];
      final cx = slotWidth * i + slotWidth / 2;
      final isSelected = i == selectedIndex;

      if (!p.hasData || maxAbs <= 0) {
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(cx - barWidth / 2, topPad + chartHeight - 4, barWidth, 4),
          const Radius.circular(3),
        );
        canvas.drawRRect(rect, Paint()..color = emptyColor);
      } else {
        final ratio = (p.value.abs() / maxAbs).clamp(0.0, 1.0);
        final barH = math.max(8.0, ratio * chartHeight);
        final topY = topPad + chartHeight - barH;
        tops.add(Offset(cx, topY));

        final Color barColor;
        if (p.value < 0) {
          barColor = downColor;
        } else if (p.deltaFromPrevMonth == null) {
          barColor = primaryColor;
        } else {
          barColor = p.deltaFromPrevMonth! >= 0 ? upColor : const Color(0xFFEA580C);
        }

        final rect = RRect.fromRectAndCorners(
          Rect.fromLTWH(cx - barWidth / 2, topY, barWidth, barH),
          topLeft: const Radius.circular(8),
          topRight: const Radius.circular(8),
          bottomLeft: const Radius.circular(2),
          bottomRight: const Radius.circular(2),
        );
        canvas.drawRRect(
          rect,
          Paint()..color = isSelected ? barColor : barColor.withValues(alpha: 0.72),
        );

        if (isSelected) {
          canvas.drawRRect(
            rect,
            Paint()
              ..color = primaryColor
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
        }

        if (i % stride == 0 || isSelected || i == count - 1) {
          final valTp = TextPainter(
            text: TextSpan(
              text: CurrencyFormatter.formatCompact(p.value),
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: count > 8 ? 9 : 10,
                color: isSelected ? primaryColor : labelColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
          )..layout();
          final vdx = (cx - valTp.width / 2)
              .clamp(0.0, math.max(0.0, size.width - valTp.width))
              .toDouble();
          valTp.paint(canvas, Offset(vdx, math.max(0.0, topY - valTp.height - 3)));
        }
      }

      if (i % stride == 0 || isSelected || i == count - 1) {
        final labelText = count > 8 ? '${p.month.month}' : p.month.shortLabelAr;
        final tp = TextPainter(
          text: TextSpan(
            text: labelText,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: count > 8 ? 9.5 : 10.5,
              color: isSelected ? primaryColor : labelColor,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.rtl,
          maxLines: 1,
        )..layout(maxWidth: slotWidth * (stride == 1 ? 1.15 : stride.toDouble()));
        final dx = (cx - tp.width / 2)
            .clamp(0.0, math.max(0.0, size.width - tp.width))
            .toDouble();
        tp.paint(canvas, Offset(dx, topPad + chartHeight + 6));
      }
    }

    // Trend line connecting recorded bar tops
    if (tops.length >= 2) {
      final path = Path()..moveTo(tops.first.dx, tops.first.dy);
      for (var i = 1; i < tops.length; i++) {
        path.lineTo(tops[i].dx, tops[i].dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = primaryColor.withValues(alpha: 0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
      for (final pt in tops) {
        canvas.drawCircle(pt, 3.2, Paint()..color = primaryColor);
        canvas.drawCircle(pt, 1.5, Paint()..color = Colors.white);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WeekComparePainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.primaryColor != primaryColor;
  }
}
