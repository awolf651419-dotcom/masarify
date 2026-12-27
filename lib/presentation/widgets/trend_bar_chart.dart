import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/state/expenses_provider.dart';

/// CustomPainter bar chart visualizing spending trends across the active period.
class TrendBarChart extends StatelessWidget {
  const TrendBarChart({
    super.key,
    required this.buckets,
    required this.currencySymbol,
    this.height = 170,
  });

  final List<TrendBucket> buckets;
  final String currencySymbol;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (buckets.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            'لا توجد بيانات لعرض الرسم البياني',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final maxAmount =
        buckets.map((b) => b.amount).fold<double>(0.0, math.max);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              'أعلى قيمة: ',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                CurrencyFormatter.format(maxAmount, symbol: currencySymbol),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            height: height,
            child: CustomPaint(
              painter: _TrendBarPainter(
                buckets: buckets,
                maxAmount: maxAmount,
                barColor: colors.primary,
                emptyBarColor: colors.surfaceContainerHighest,
                labelColor: colors.onSurfaceVariant,
                gridColor: colors.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TrendBarPainter extends CustomPainter {
  _TrendBarPainter({
    required this.buckets,
    required this.maxAmount,
    required this.barColor,
    required this.emptyBarColor,
    required this.labelColor,
    required this.gridColor,
  });

  final List<TrendBucket> buckets;
  final double maxAmount;
  final Color barColor;
  final Color emptyBarColor;
  final Color labelColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final labelSpace = 24.0;
    final topPadding = 8.0;
    final chartHeight = size.height - labelSpace - topPadding;
    final count = buckets.length;
    if (count == 0 || chartHeight <= 0) return;

    // Horizontal reference lines
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = topPadding + chartHeight * (i / 2);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final slotWidth = size.width / count;
    final barWidth = math.min(22.0, math.max(4.0, slotWidth * 0.58));

    // Decide label stride so labels never overlap when showing 30-31 days.
    final stride = count > 16 ? 5 : (count > 10 ? 2 : 1);

    for (var i = 0; i < count; i++) {
      final bucket = buckets[i];
      final centerX = slotWidth * i + slotWidth / 2;
      final ratio = maxAmount <= 0 ? 0.0 : (bucket.amount / maxAmount);
      final barHeight =
          bucket.amount <= 0 ? 4.0 : math.max(6.0, ratio * chartHeight);
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(
          centerX - barWidth / 2,
          topPadding + chartHeight - barHeight,
          barWidth,
          barHeight,
        ),
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
        bottomLeft: const Radius.circular(2),
        bottomRight: const Radius.circular(2),
      );
      final paint = Paint()
        ..color = bucket.amount > 0 ? barColor : emptyBarColor;
      canvas.drawRRect(rect, paint);

      if (i % stride == 0 || i == count - 1) {
        final textPainter = TextPainter(
          text: TextSpan(
            text: bucket.label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: count > 12 ? 9.5 : 10.5,
              color: labelColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.rtl,
          maxLines: 1,
        )..layout(maxWidth: slotWidth * (stride == 1 ? 1.15 : stride.toDouble()));

        final dx = (centerX - textPainter.width / 2)
            .clamp(0.0, math.max(0.0, size.width - textPainter.width))
            .toDouble();
        textPainter.paint(
          canvas,
          Offset(dx, topPadding + chartHeight + 5),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TrendBarPainter oldDelegate) {
    return oldDelegate.buckets != buckets ||
        oldDelegate.maxAmount != maxAmount ||
        oldDelegate.barColor != barColor ||
        oldDelegate.labelColor != labelColor;
  }
}
