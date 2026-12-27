import 'dart:math' as math;

import 'package:masarify/core/utils/balance_analytics.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/core/utils/date_period_calculator.dart';
import 'package:material_ui/material_ui.dart';

/// Interactive CustomPainter area/line chart visualizing daily balance curves
/// with an optional dashed secondary line (e.g. without credit card debt),
/// zero baseline, and tap/drag point inspection.
class BalanceLineChart extends StatefulWidget {
  const BalanceLineChart({
    super.key,
    required this.points,
    required this.currencySymbol,
    required this.primaryLabel,
    this.secondaryLabel,
    this.primaryColor,
    this.secondaryColor = const Color(0xFF2563EB),
    this.height = 220,
  });

  final List<BalancePoint> points;
  final String currencySymbol;
  final String primaryLabel;
  final String? secondaryLabel;
  final Color? primaryColor;
  final Color secondaryColor;
  final double height;

  @override
  State<BalanceLineChart> createState() => _BalanceLineChartState();
}

class _BalanceLineChartState extends State<BalanceLineChart> {
  int? _selectedIndex;

  void _selectForLocalX(double dx, double totalWidth) {
    if (widget.points.isEmpty) return;
    const leftPad = 46.0;
    const rightPad = 12.0;
    final plotWidth = math.max(1.0, totalWidth - leftPad - rightPad);
    final count = widget.points.length;
    if (count == 1) {
      setState(() => _selectedIndex = 0);
      return;
    }
    final normalized = ((dx - leftPad) / plotWidth).clamp(0.0, 1.0);
    final idx = (normalized * (count - 1)).round().clamp(0, count - 1);
    if (idx != _selectedIndex) {
      setState(() => _selectedIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final primaryColor = widget.primaryColor ?? colors.primary;

    if (widget.points.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text(
            'لا توجد بيانات مسجلة في هذه الفترة بعد',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final safeIdx =
        (_selectedIndex ?? (widget.points.length - 1)).clamp(0, widget.points.length - 1);
    final active = widget.points[safeIdx];
    final hasSecondary =
        widget.points.any((p) => p.secondaryValue != null) &&
            widget.secondaryLabel != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Selected point callout header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                DatePeriodCalculator.formatShortDate(active.date),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      CurrencyFormatter.format(
                        active.primaryValue,
                        symbol: widget.currencySymbol,
                      ),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: primaryColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (active.deltaFromPrevious != null) ...<Widget>[
                    const SizedBox(width: 6),
                    _DeltaPill(
                      delta: active.deltaFromPrevious!,
                      currencySymbol: widget.currencySymbol,
                    ),
                  ],
                ],
              ),
              if (hasSecondary && active.secondaryValue != null)
                Text(
                  '${widget.secondaryLabel}: ${CurrencyFormatter.format(active.secondaryValue!, symbol: widget.currencySymbol)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: widget.secondaryColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Directionality(
          textDirection: TextDirection.ltr,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => _selectForLocalX(d.localPosition.dx, width),
                onHorizontalDragUpdate: (d) =>
                    _selectForLocalX(d.localPosition.dx, width),
                child: SizedBox(
                  height: widget.height,
                  width: width,
                  child: CustomPaint(
                    painter: _BalanceLinePainter(
                      points: widget.points,
                      selectedIndex: safeIdx,
                      primaryColor: primaryColor,
                      secondaryColor: widget.secondaryColor,
                      gridColor: colors.outlineVariant.withValues(alpha: 0.45),
                      zeroLineColor: colors.error.withValues(alpha: 0.55),
                      labelColor: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          runSpacing: 4,
          alignment: WrapAlignment.center,
          children: <Widget>[
            _LegendDot(color: primaryColor, label: widget.primaryLabel),
            if (hasSecondary)
              _LegendDot(
                color: widget.secondaryColor,
                label: widget.secondaryLabel!,
                dashed: true,
              ),
          ],
        ),
      ],
    );
  }
}

class _DeltaPill extends StatelessWidget {
  const _DeltaPill({required this.delta, required this.currencySymbol});

  final double delta;
  final String currencySymbol;

  @override
  Widget build(BuildContext context) {
    final isUp = delta > 0;
    final isFlat = delta.abs() < 0.01;
    final color = isFlat
        ? Theme.of(context).colorScheme.onSurfaceVariant
        : (isUp ? const Color(0xFF16A34A) : const Color(0xFFDC2626));
    final sign = isUp ? '+' : '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Text(
          '$sign${CurrencyFormatter.formatCompact(delta)}',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
    this.dashed = false,
  });

  final Color color;
  final String label;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: dashed ? 14 : 10,
          height: dashed ? 3 : 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(dashed ? 2 : 5),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }
}

class _BalanceLinePainter extends CustomPainter {
  _BalanceLinePainter({
    required this.points,
    required this.selectedIndex,
    required this.primaryColor,
    required this.secondaryColor,
    required this.gridColor,
    required this.zeroLineColor,
    required this.labelColor,
  });

  final List<BalancePoint> points;
  final int selectedIndex;
  final Color primaryColor;
  final Color secondaryColor;
  final Color gridColor;
  final Color zeroLineColor;
  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 46.0;
    const rightPad = 12.0;
    const topPad = 12.0;
    const bottomPad = 26.0;
    final plotWidth = size.width - leftPad - rightPad;
    final plotHeight = size.height - topPad - bottomPad;
    if (plotWidth <= 0 || plotHeight <= 0 || points.isEmpty) return;

    double minVal = points.first.primaryValue;
    double maxVal = points.first.primaryValue;
    for (final p in points) {
      minVal = math.min(minVal, p.primaryValue);
      maxVal = math.max(maxVal, p.primaryValue);
      if (p.secondaryValue != null) {
        minVal = math.min(minVal, p.secondaryValue!);
        maxVal = math.max(maxVal, p.secondaryValue!);
      }
    }

    if ((maxVal - minVal).abs() < 0.01) {
      final pad = maxVal.abs() < 1 ? 100.0 : maxVal.abs() * 0.15;
      minVal -= pad;
      maxVal += pad;
    } else {
      final pad = (maxVal - minVal) * 0.12;
      minVal -= pad;
      maxVal += pad;
    }
    final range = maxVal - minVal;

    double xFor(int i) {
      if (points.length == 1) return leftPad + plotWidth / 2;
      return leftPad + (i / (points.length - 1)) * plotWidth;
    }

    double yFor(double v) => topPad + plotHeight - ((v - minVal) / range) * plotHeight;

    // Horizontal grid + Y labels
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    const steps = 3;
    for (var i = 0; i <= steps; i++) {
      final frac = i / steps;
      final val = minVal + (1 - frac) * range;
      final y = topPad + frac * plotHeight;
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(size.width - rightPad, y),
        gridPaint,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: CurrencyFormatter.formatCompact(val),
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 9.5,
            color: labelColor,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: leftPad - 4);
      tp.paint(canvas, Offset(leftPad - tp.width - 6, y - tp.height / 2));
    }

    // Zero reference line if series spans positive and negative values
    if (minVal < 0 && maxVal > 0) {
      final y0 = yFor(0);
      final zeroPaint = Paint()
        ..color = zeroLineColor
        ..strokeWidth = 1.2;
      _drawDashedLine(
        canvas,
        Offset(leftPad, y0),
        Offset(size.width - rightPad, y0),
        zeroPaint,
        dash: 5,
        gap: 4,
      );
    }

    // Optional secondary dashed line
    final secondaryCoords = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      final sec = points[i].secondaryValue;
      if (sec != null) secondaryCoords.add(Offset(xFor(i), yFor(sec)));
    }
    if (secondaryCoords.length >= 2) {
      final secPaint = Paint()
        ..color = secondaryColor
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;
      for (var i = 0; i < secondaryCoords.length - 1; i++) {
        _drawDashedLine(
          canvas,
          secondaryCoords[i],
          secondaryCoords[i + 1],
          secPaint,
          dash: 6,
          gap: 4,
        );
      }
    }

    // Primary line & smooth gradient area
    final coords = <Offset>[
      for (var i = 0; i < points.length; i++)
        Offset(xFor(i), yFor(points[i].primaryValue)),
    ];
    final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
    if (coords.length >= 2) {
      for (var i = 0; i < coords.length - 1; i++) {
        final p0 = coords[i];
        final p1 = coords[i + 1];
        final midX = (p0.dx + p1.dx) / 2;
        linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
      }
    }

    if (coords.length >= 2) {
      final baseLineY = (minVal < 0 && maxVal > 0)
          ? yFor(0)
          : (topPad + plotHeight);
      final areaPath = Path.from(linePath)
        ..lineTo(coords.last.dx, baseLineY)
        ..lineTo(coords.first.dx, baseLineY)
        ..close();
      final areaPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            primaryColor.withValues(alpha: 0.28),
            primaryColor.withValues(alpha: 0.02),
          ],
        ).createShader(Rect.fromLTWH(leftPad, topPad, plotWidth, plotHeight));
      canvas.drawPath(areaPath, areaPaint);

      final strokePaint = Paint()
        ..color = primaryColor
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      canvas.drawPath(linePath, strokePaint);
    }

    // Selected vertical guide & dot
    final activeIdx = selectedIndex.clamp(0, coords.length - 1);
    final activePt = coords[activeIdx];
    final guidePaint = Paint()
      ..color = primaryColor.withValues(alpha: 0.35)
      ..strokeWidth = 1.2;
    _drawDashedLine(
      canvas,
      Offset(activePt.dx, topPad),
      Offset(activePt.dx, topPad + plotHeight),
      guidePaint,
      dash: 4,
      gap: 3,
    );

    // Data point dots (sparse when many days)
    final dotStride = coords.length > 20 ? 3 : 1;
    for (var i = 0; i < coords.length; i++) {
      if (i == activeIdx || i == 0 || i == coords.length - 1 || i % dotStride == 0) {
        final isSel = i == activeIdx;
        if (isSel) {
          canvas.drawCircle(
            coords[i],
            9,
            Paint()..color = primaryColor.withValues(alpha: 0.18),
          );
        }
        canvas.drawCircle(
          coords[i],
          isSel ? 5 : 2.8,
          Paint()..color = primaryColor,
        );
        if (isSel) {
          canvas.drawCircle(
            coords[i],
            2.2,
            Paint()..color = Colors.white,
          );
        }
      }
    }

    // X-axis date labels (auto-strided)
    final labelStride =
        points.length > 22 ? 6 : (points.length > 10 ? 3 : (points.length > 5 ? 2 : 1));
    for (var i = 0; i < points.length; i++) {
      if (i % labelStride == 0 || i == points.length - 1) {
        final d = points[i].date;
        final text = '${d.day}/${d.month}';
        final tp = TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 9.5,
              color: i == activeIdx ? primaryColor : labelColor,
              fontWeight: i == activeIdx ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        final dx = (coords[i].dx - tp.width / 2)
            .clamp(leftPad - 4, size.width - tp.width)
            .toDouble();
        tp.paint(canvas, Offset(dx, topPad + plotHeight + 6));
      }
    }
  }

  void _drawDashedLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint, {
    required double dash,
    required double gap,
  }) {
    final dx = end.dx - start.dx;
    final dy = end.dy - start.dy;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist <= 0) return;
    final ux = dx / dist;
    final uy = dy / dist;
    var walked = 0.0;
    while (walked < dist) {
      final segEnd = math.min(walked + dash, dist);
      canvas.drawLine(
        Offset(start.dx + ux * walked, start.dy + uy * walked),
        Offset(start.dx + ux * segEnd, start.dy + uy * segEnd),
        paint,
      );
      walked += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _BalanceLinePainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.primaryColor != primaryColor ||
        oldDelegate.secondaryColor != secondaryColor;
  }
}
