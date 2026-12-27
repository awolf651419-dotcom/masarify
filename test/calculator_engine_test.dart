import 'package:flutter_test/flutter_test.dart';
import 'package:masarify/core/utils/calculator_engine.dart';

void main() {
  group('CalculatorEngine', () {
    test('evaluates basic addition, subtraction, multiplication, division', () {
      expect(CalculatorEngine.evaluateExpression('25+15+10').value, 50);
      expect(CalculatorEngine.evaluateExpression('100-35').value, 65);
      expect(CalculatorEngine.evaluateExpression('12×4').value, 48);
      expect(CalculatorEngine.evaluateExpression('90÷4').value, 22.5);
    });

    test('respects operator precedence (×/÷ before +/-)', () {
      expect(CalculatorEngine.evaluateExpression('10+5×4').value, 30);
      expect(CalculatorEngine.evaluateExpression('50-20÷4+3').value, 48);
      expect(CalculatorEngine.evaluateExpression('2×3+4×5').value, 26);
    });

    test('handles decimals without floating-point noise', () {
      expect(CalculatorEngine.evaluateExpression('0.1+0.2').value, 0.3);
      expect(CalculatorEngine.formatValue(0.1 + 0.2), '0.3');
      expect(CalculatorEngine.formatValue(50.00), '50');
    });

    test('handles interactive key sequence with trailing operator preview', () {
      final engine = CalculatorEngine();
      engine.appendDigit('2');
      engine.appendDigit('5');
      engine.appendOperator('+');
      expect(engine.evaluate(ignoreTrailingOperator: true).value, 25);
      engine.appendDigit('1');
      engine.appendDigit('5');
      engine.appendOperator('+');
      engine.appendDigit('1');
      engine.appendDigit('0');
      expect(engine.formattedExpression, '25 + 15 + 10');
      expect(engine.evaluate().value, 50);
      expect(CalculatorEngine.hasOperation(engine.expression), isTrue);

      final committed = engine.commitEquals();
      expect(committed.value, 50);
      expect(engine.expression, '50');
      expect(CalculatorEngine.hasOperation(engine.expression), isFalse);
    });

    test('replaces trailing operator and prevents duplicate decimals', () {
      final engine = CalculatorEngine();
      engine.appendDecimal();
      expect(engine.expression, '0.');
      engine.appendDecimal();
      expect(engine.expression, '0.');
      engine.appendDigit('5');
      engine.appendOperator('+');
      engine.appendOperator('×');
      expect(engine.expression, '0.5×');
      engine.appendDigit('4');
      expect(engine.evaluate().value, 2);
    });

    test('supports backspace and clear cleanly', () {
      final engine = CalculatorEngine(initialExpression: '125+50');
      engine.backspace();
      expect(engine.expression, '125+5');
      engine.clear();
      expect(engine.isEmpty, isTrue);
      expect(engine.evaluate().value, isNull);
    });

    test('returns Arabic error on division by zero', () {
      final result = CalculatorEngine.evaluateExpression('100÷0');
      expect(result.hasError, isTrue);
      expect(result.error, CalculatorEngine.divisionByZeroMessage);
    });

    test('supports Arabic-Indic digits and ASCII operators', () {
      final result = CalculatorEngine.evaluateExpression('٢٥ + ١٥ * ٢');
      expect(result.value, 55);
    });
  });
}
