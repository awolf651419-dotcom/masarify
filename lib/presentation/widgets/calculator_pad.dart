import 'package:material_ui/material_ui.dart';
import 'package:masarify/core/utils/calculator_engine.dart';
import 'package:masarify/core/utils/currency_formatter.dart';

/// Tactile inline arithmetic calculator pad for summing multiple expenses
/// inside a single transaction.
///
/// Always laid out LTR so expressions (`25 + 15 + 10`) and numeric keys read
/// naturally inside an RTL Arabic app.
class CalculatorPad extends StatelessWidget {
  const CalculatorPad({
    super.key,
    required this.engine,
    required this.currencySymbol,
    required this.onChanged,
    required this.onApply,
  });

  final CalculatorEngine engine;
  final String currencySymbol;
  final VoidCallback onChanged;
  final ValueChanged<({double amount, String? expression})> onApply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final preview = engine.evaluate(ignoreTrailingOperator: true);
    final hasError = preview.hasError;
    final previewText = hasError
        ? preview.error!
        : (preview.hasValue
            ? '= ${CurrencyFormatter.format(preview.value!, symbol: currencySymbol)}'
            : '');

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        key: const Key('calculator_pad'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Expression + live preview display
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: hasError
                      ? colors.error.withValues(alpha: 0.7)
                      : colors.outlineVariant.withValues(alpha: 0.8),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Text(
                      engine.formattedExpression,
                      key: const Key('calculator_expression'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    previewText.isEmpty ? ' ' : previewText,
                    key: const Key('calculator_preview'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: hasError ? colors.error : colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // 4 x 5 Keypad
            _buildRow(context, <Widget>[
              _actionKey(
                context,
                label: 'C',
                keyName: 'calc_key_C',
                color: colors.error,
                onTap: () {
                  engine.clear();
                  onChanged();
                },
              ),
              _iconKey(
                context,
                icon: Icons.backspace_outlined,
                keyName: 'calc_key_backspace',
                onTap: () {
                  engine.backspace();
                  onChanged();
                },
              ),
              _opKey(context, '÷'),
              _opKey(context, '×'),
            ]),
            const SizedBox(height: 8),
            _buildRow(context, <Widget>[
              _digitKey(context, '7'),
              _digitKey(context, '8'),
              _digitKey(context, '9'),
              _opKey(context, '-'),
            ]),
            const SizedBox(height: 8),
            _buildRow(context, <Widget>[
              _digitKey(context, '4'),
              _digitKey(context, '5'),
              _digitKey(context, '6'),
              _opKey(context, '+'),
            ]),
            const SizedBox(height: 8),
            _buildRow(context, <Widget>[
              _digitKey(context, '1'),
              _digitKey(context, '2'),
              _digitKey(context, '3'),
              _actionKey(
                context,
                label: '=',
                keyName: 'calc_key_equals',
                filled: true,
                onTap: () {
                  engine.commitEquals();
                  onChanged();
                },
              ),
            ]),
            const SizedBox(height: 8),
            _buildRow(context, <Widget>[
              _digitKey(context, '0'),
              _digitKey(context, '00'),
              _actionKey(
                context,
                label: '.',
                keyName: 'calc_key_dot',
                onTap: () {
                  engine.appendDecimal();
                  onChanged();
                },
              ),
              _applyKey(context, preview),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(BuildContext context, List<Widget> children) {
    return Row(
      children: <Widget>[
        for (var i = 0; i < children.length; i++) ...<Widget>[
          Expanded(child: children[i]),
          if (i < children.length - 1) const SizedBox(width: 8),
        ],
      ],
    );
  }

  Widget _digitKey(BuildContext context, String digit) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return _baseKey(
      key: Key('calc_key_$digit'),
      background: colors.surface,
      foreground: colors.onSurface,
      borderColor: colors.outlineVariant.withValues(alpha: 0.7),
      onTap: () {
        engine.appendDigit(digit);
        onChanged();
      },
      child: Text(
        digit,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _opKey(BuildContext context, String op) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return _baseKey(
      key: Key('calc_key_$op'),
      background: colors.primary.withValues(alpha: 0.14),
      foreground: colors.primary,
      borderColor: colors.primary.withValues(alpha: 0.25),
      onTap: () {
        engine.appendOperator(op);
        onChanged();
      },
      child: Text(
        op,
        style: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: colors.primary,
        ),
      ),
    );
  }

  Widget _actionKey(
    BuildContext context, {
    required String label,
    required String keyName,
    Color? color,
    bool filled = false,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fg = filled ? colors.onPrimary : (color ?? colors.onSurface);
    final bg = filled ? colors.primary : colors.surface;
    return _baseKey(
      key: Key(keyName),
      background: bg,
      foreground: fg,
      borderColor: filled
          ? colors.primary
          : colors.outlineVariant.withValues(alpha: 0.7),
      onTap: onTap,
      child: Text(
        label,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }

  Widget _iconKey(
    BuildContext context, {
    required IconData icon,
    required String keyName,
    required VoidCallback onTap,
  }) {
    final colors = Theme.of(context).colorScheme;
    return _baseKey(
      key: Key(keyName),
      background: colors.surface,
      foreground: colors.onSurfaceVariant,
      borderColor: colors.outlineVariant.withValues(alpha: 0.7),
      onTap: onTap,
      child: Icon(icon, size: 20, color: colors.onSurfaceVariant),
    );
  }

  Widget _applyKey(BuildContext context, CalcResult preview) {
    final colors = Theme.of(context).colorScheme;
    final canApply = preview.hasValue && preview.value! > 0;
    return _baseKey(
      key: const Key('calc_key_apply'),
      background: canApply
          ? const Color(0xFF16A34A)
          : colors.surfaceContainerHighest,
      foreground: canApply ? Colors.white : colors.onSurfaceVariant,
      borderColor:
          canApply ? const Color(0xFF16A34A) : colors.outlineVariant,
      onTap: () {
        if (!canApply) return;
        final expr = CalculatorEngine.hasOperation(engine.expression)
            ? engine.formattedExpression
            : null;
        onApply((amount: preview.value!, expression: expr));
      },
      child: Text(
        'تطبيق',
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: canApply ? Colors.white : colors.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _baseKey({
    required Key key,
    required Color background,
    required Color foreground,
    required Color borderColor,
    required VoidCallback onTap,
    required Widget child,
  }) {
    return Material(
      key: key,
      color: background,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: child,
        ),
      ),
    );
  }
}
