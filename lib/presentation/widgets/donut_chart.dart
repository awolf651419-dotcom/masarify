import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:masarify/core/utils/currency_formatter.dart';
import 'package:masarify/state/expenses_provider.dart';

/// Crisp CustomPainter donut ring chart visualizing category spending shares.
class DonutChart extends StatelessWidget {
  const DonutChart({
    super.key,
    required this.items,
    required this.total,
    required this.currencySymbol,
    this.size = 190,
  });

  final List<CategoryBreakdownItem> items;
  final double total;
  final String currencySymbol;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          CustomPaint(
            size: Size.square(size),
            painter: _DonutPainter(
              items: items,
              total: total,
              trackColor: colors.surfaceContainerHighest,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(34),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  'الإجمالي',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      CurrencyFormatter.format(total, symbol: currencySymbol),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.items,
    required this.total,
    required this.trackColor,
  });

  final List<CategoryBreakdownItem> items;
  final double total;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = size.width * 0.14;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: (size.width - strokeWidth) / 2,
    );

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawArc(rect, 0, 2 * math.pi, false, trackPaint);

    if (items.isEmpty || total <= 0) return;

    final gap = items.length > 1 ? 0.04 : 0.0;
    var startAngle = -math.pi / 2;

    for (final item in items) {
      final rawSweep = (item.total / total) * 2 * math.pi;
      final sweep = math.max(0.02, rawSweep - gap);
      final paint = Paint()
        ..color = item.category.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, startAngle + gap / 2, sweep, false, paint);
      startAngle += rawSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return oldDelegate.total != total ||
        oldDelegate.items != items ||
        oldDelegate.trackColor != trackColor;
  }
}
