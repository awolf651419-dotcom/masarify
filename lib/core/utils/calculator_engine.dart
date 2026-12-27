/// Result of evaluating a calculator expression.
class CalcResult {
  const CalcResult({this.value, this.error});

  final double? value;
  final String? error;

  bool get hasError => error != null;
  bool get hasValue => value != null && error == null;
}

/// Pure-Dart inline calculator state and arithmetic evaluator.
///
/// Supports `+`, `-`, `×`, `÷` with standard operator precedence (`×`/`÷`
/// evaluated before `+`/`-`), decimal numbers, trailing-operator live preview,
/// and Arabic error messaging.
class CalculatorEngine {
  CalculatorEngine({String initialExpression = ''}) : _expression = initialExpression;

  static const Set<String> operators = <String>{'+', '-', '×', '÷'};
  static const String divisionByZeroMessage = 'لا يمكن القسمة على صفر';
  static const String invalidExpressionMessage = 'صيغة غير صالحة';

  String _expression;

  String get expression => _expression;

  bool get isEmpty => _expression.trim().isEmpty;

  /// Returns a spaced, readable expression string (e.g. `25 + 15 × 2`).
  String get formattedExpression {
    if (_expression.isEmpty) return '0';
    final buffer = StringBuffer();
    for (var i = 0; i < _expression.length; i++) {
      final ch = _expression[i];
      if (operators.contains(ch)) {
        final isLeadingUnaryMinus = ch == '-' &&
            (i == 0 || operators.contains(_expression[i - 1]));
        if (isLeadingUnaryMinus) {
          buffer.write('-');
        } else {
          buffer.write(' $ch ');
        }
      } else {
        buffer.write(ch);
      }
    }
    return buffer.toString().trim();
  }

  /// Appends a digit sequence (`0`-`9` or `00`).
  void appendDigit(String digits) {
    final cleaned = digits.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleaned.isEmpty) return;

    final current = _currentNumberSegment();
    if (current == '0' && !current.contains('.')) {
      if (cleaned == '0' || cleaned == '00') return;
      _expression = _expression.substring(0, _expression.length - 1) + cleaned;
      return;
    }
    if (current.isEmpty && cleaned == '00') {
      _expression += '0';
      return;
    }
    _expression += cleaned;
  }

  /// Appends a decimal point, prepending `0` if starting a new number.
  void appendDecimal() {
    final current = _currentNumberSegment();
    if (current.contains('.')) return;
    if (current.isEmpty || current == '-') {
      _expression += '0.';
    } else {
      _expression += '.';
    }
  }

  /// Appends an operator (`+`, `-`, `×`, `÷`), replacing any trailing operator.
  void appendOperator(String op) {
    final normalized = _normalizeOperator(op);
    if (!operators.contains(normalized)) return;

    if (_expression.isEmpty) {
      if (normalized == '-') {
        _expression = '-';
      }
      return;
    }

    if (_expression == '-') {
      if (normalized != '-') {
        _expression = '';
      }
      return;
    }

    final lastChar = _expression[_expression.length - 1];
    if (operators.contains(lastChar)) {
      _expression =
          _expression.substring(0, _expression.length - 1) + normalized;
      return;
    }

    // Drop a lone trailing decimal point before appending an operator.
    if (lastChar == '.') {
      _expression = _expression.substring(0, _expression.length - 1);
      if (_expression.isEmpty) return;
    }

    _expression += normalized;
  }

  /// Deletes the last character from the expression.
  void backspace() {
    if (_expression.isEmpty) return;
    _expression = _expression.substring(0, _expression.length - 1);
  }

  /// Clears the expression.
  void clear() {
    _expression = '';
  }

  /// Loads an existing expense amount (and optional stored expression).
  void setInitialAmount(double amount, {String? existingExpression}) {
    if (existingExpression != null && existingExpression.trim().isNotEmpty) {
      _expression = _sanitizeInput(existingExpression);
      return;
    }
    if (amount > 0) {
      _expression = formatValue(amount);
    } else {
      _expression = '';
    }
  }

  /// Evaluates the expression and replaces it with the formatted result.
  CalcResult commitEquals() {
    final result = evaluate(ignoreTrailingOperator: true);
    if (result.hasValue) {
      _expression = formatValue(result.value!);
    }
    return result;
  }

  /// Evaluates the current expression using proper operator precedence.
  CalcResult evaluate({bool ignoreTrailingOperator = true}) {
    var expr = _expression.trim();
    if (expr.isEmpty) return const CalcResult();

    if (ignoreTrailingOperator) {
      while (expr.isNotEmpty &&
          (operators.contains(expr[expr.length - 1]) ||
              expr[expr.length - 1] == '.')) {
        expr = expr.substring(0, expr.length - 1);
      }
    }
    if (expr.isEmpty) return const CalcResult();

    return evaluateExpression(expr);
  }

  /// Pure static evaluator for any arithmetic expression string.
  static CalcResult evaluateExpression(String raw) {
    final expr = _sanitizeInput(raw);
    if (expr.isEmpty) return const CalcResult();

    final numbers = <double>[];
    final ops = <String>[];

    var i = 0;
    var expectNumber = true;

    while (i < expr.length) {
      final ch = expr[i];
      if (expectNumber) {
        final start = i;
        if (ch == '-') {
          i++;
          if (i >= expr.length) {
            return const CalcResult(error: invalidExpressionMessage);
          }
        }
        var hasDigit = false;
        var hasDot = false;
        while (i < expr.length) {
          final c = expr[i];
          if (c.codeUnitAt(0) >= 0x30 && c.codeUnitAt(0) <= 0x39) {
            hasDigit = true;
            i++;
          } else if (c == '.' && !hasDot) {
            hasDot = true;
            i++;
          } else {
            break;
          }
        }
        if (!hasDigit) {
          return const CalcResult(error: invalidExpressionMessage);
        }
        final token = expr.substring(start, i);
        final parsed = double.tryParse(token);
        if (parsed == null || parsed.isNaN || parsed.isInfinite) {
          return const CalcResult(error: invalidExpressionMessage);
        }
        numbers.add(parsed);
        expectNumber = false;
      } else {
        if (!operators.contains(ch)) {
          return const CalcResult(error: invalidExpressionMessage);
        }
        ops.add(ch);
        i++;
        expectNumber = true;
      }
    }

    if (numbers.isEmpty || expectNumber) {
      return const CalcResult(error: invalidExpressionMessage);
    }

    // Pass 1: multiplication and division (left to right).
    final reducedNumbers = <double>[numbers[0]];
    final reducedOps = <String>[];

    for (var idx = 0; idx < ops.length; idx++) {
      final op = ops[idx];
      final rhs = numbers[idx + 1];
      if (op == '×') {
        reducedNumbers[reducedNumbers.length - 1] *= rhs;
      } else if (op == '÷') {
        if (rhs == 0) {
          return const CalcResult(error: divisionByZeroMessage);
        }
        reducedNumbers[reducedNumbers.length - 1] /= rhs;
      } else {
        reducedOps.add(op);
        reducedNumbers.add(rhs);
      }
    }

    // Pass 2: addition and subtraction (left to right).
    var total = reducedNumbers[0];
    for (var idx = 0; idx < reducedOps.length; idx++) {
      final op = reducedOps[idx];
      final rhs = reducedNumbers[idx + 1];
      if (op == '+') {
        total += rhs;
      } else if (op == '-') {
        total -= rhs;
      }
    }

    if (total.isNaN || total.isInfinite) {
      return const CalcResult(error: invalidExpressionMessage);
    }

    final rounded = roundClean(total);
    return CalcResult(value: rounded == 0 ? 0 : rounded);
  }

  /// Rounds floating-point noise (e.g. `0.1 + 0.2 = 0.30000000000000004`).
  static double roundClean(double value) {
    final fixed = value.toStringAsFixed(6);
    return double.parse(fixed);
  }

  /// Formats a numeric value cleanly without trailing zeros or `.0`.
  static String formatValue(double value) {
    final rounded = roundClean(value);
    if (rounded == 0) return '0';
    if (rounded == rounded.truncateToDouble()) {
      return rounded.toInt().toString();
    }
    var text = rounded.toStringAsFixed(6);
    text = text.replaceFirst(RegExp(r'0+$'), '');
    text = text.replaceFirst(RegExp(r'\.$'), '');
    return text;
  }

  /// Whether the expression contains at least one binary operator (i.e. worth
  /// persisting as a saved calculation breakdown).
  static bool hasOperation(String? expr) {
    if (expr == null) return false;
    final cleaned = _sanitizeInput(expr);
    if (cleaned.isEmpty) return false;
    for (var i = 1; i < cleaned.length; i++) {
      if (operators.contains(cleaned[i])) return true;
    }
    return false;
  }

  String _currentNumberSegment() {
    var idx = _expression.length - 1;
    while (idx >= 0 && !operators.contains(_expression[idx])) {
      idx--;
    }
    return _expression.substring(idx + 1);
  }

  static String _normalizeOperator(String op) {
    switch (op) {
      case '*':
      case 'x':
      case 'X':
        return '×';
      case '/':
        return '÷';
      case '−':
        return '-';
      default:
        return op;
    }
  }

  static String _sanitizeInput(String raw) {
    final buffer = StringBuffer();
    for (final rune in raw.runes) {
      final ch = String.fromCharCode(rune);
      if (ch == ' ' || ch == '\t' || ch == '\n') continue;
      if (rune >= 0x0660 && rune <= 0x0669) {
        buffer.writeCharCode(0x30 + (rune - 0x0660));
      } else if (rune >= 0x06F0 && rune <= 0x06F9) {
        buffer.writeCharCode(0x30 + (rune - 0x06F0));
      } else {
        buffer.write(_normalizeOperator(ch));
      }
    }
    return buffer.toString();
  }
}
