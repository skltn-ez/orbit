/// Calculator-style expression for the wallet amount field.
///
/// The input is a token list driven by key presses — digits, one dot per
/// number, `+ - × ÷` and backspace. `×`/`÷` bind tighter than `+`/`-`
/// (left to right inside a level). A second operator in a row replaces the
/// last one, a leading operator is ignored and a trailing operator is
/// ignored for the result. Pure Dart: no eval, no packages.
library;

import '../../core/money/paisa.dart';

/// The four binary operators, stored between number tokens.
enum CalcOp { add, subtract, multiply, divide }

const Map<CalcOp, String> _opGlyphs = {
  CalcOp.add: '+',
  CalcOp.subtract: '−',
  CalcOp.multiply: '×',
  CalcOp.divide: '÷',
};

/// Beyond this the double math is meaningless for money anyway (the save
/// cap is [maxTransactionPaisa]); keeps `.round()` inside int64.
const double _maxSafePaisa = 9e17;

class AmountExpr {
  AmountExpr();

  /// Seeds the expression with a stored amount as a plain number — the
  /// edit sheet starts here.
  AmountExpr.seedPaisa(int paisa) {
    final rupees = paisa ~/ 100;
    final frac = paisa % 100;
    _tokens.add(
      frac == 0 ? '$rupees' : '$rupees.${frac.toString().padLeft(2, '0')}',
    );
  }

  /// Numbers are their raw text ('450', '12.5', '0.'); operators are
  /// [CalcOp].
  final List<Object> _tokens = [];

  bool get isEmpty => _tokens.isEmpty;

  /// Any operator token present.
  bool get hasOperator => _tokens.any((t) => t is CalcOp);

  /// Any number token contains a dot — drives whether the big number
  /// shows its fraction even when it rounds to whole rupees.
  bool get hasDecimal =>
      _tokens.any((t) => t is String && t.contains('.'));

  /// The expression as typed, e.g. "450 + 120 × 2".
  String get exprText => _tokens
      .map((t) => t is CalcOp ? _opGlyphs[t]! : t as String)
      .join(' ');

  /// The evaluated result in integer paisa (2 decimals, half-up), or null
  /// when there is nothing to evaluate, a division by zero occurs or the
  /// magnitude leaves the safe double range. Negative and over-cap results
  /// still return their value — [isValid] decides whether they may be
  /// saved. The expression is evaluated in rupees; only the final result
  /// is converted to paisa, so `×`/`÷` never square the unit.
  int? get resultPaisa {
    // A trailing operator is ignored for the result.
    final t = List<Object>.of(_tokens);
    while (t.isNotEmpty && t.last is CalcOp) {
      t.removeLast();
    }
    if (t.isEmpty) return null;

    final values = <double>[];
    final ops = <CalcOp>[];
    for (final tok in t) {
      if (tok is String) {
        values.add(_numberValue(tok));
      } else {
        ops.add(tok as CalcOp);
      }
    }

    // First level: × and ÷, left to right.
    var i = 0;
    while (i < ops.length) {
      final op = ops[i];
      if (op == CalcOp.multiply || op == CalcOp.divide) {
        final b = values[i + 1];
        if (op == CalcOp.divide && b == 0) return null;
        values[i] = op == CalcOp.multiply
            ? values[i] * b
            : values[i] / b;
        values.removeAt(i + 1);
        ops.removeAt(i);
      } else {
        i++;
      }
    }

    // Second level: + and −, left to right.
    var acc = values[0];
    for (var j = 0; j < ops.length; j++) {
      acc = ops[j] == CalcOp.add ? acc + values[j + 1] : acc - values[j + 1];
    }
    final paisa = acc * 100;
    if (!paisa.isFinite || paisa.abs() > _maxSafePaisa) return null;
    return paisa.round();
  }

  /// Saveable: a positive result within the transaction cap.
  bool get isValid {
    final r = resultPaisa;
    return r != null && r > 0 && r <= maxTransactionPaisa;
  }

  /// One key press. [key] is a digit, '.', an operator glyph or ASCII
  /// ('+', '-', '*', '/', '×', '÷', '−') or 'backspace'.
  void press(String key) {
    final code = key.codeUnitAt(0);
    if (key.length == 1 && code >= 0x30 && code <= 0x39) {
      _digit(key);
      return;
    }
    switch (key) {
      case '.':
        _dot();
      case '+':
        _operator(CalcOp.add);
      case '-':
      case '−':
        _operator(CalcOp.subtract);
      case '*':
      case '×':
        _operator(CalcOp.multiply);
      case '/':
      case '÷':
        _operator(CalcOp.divide);
      case 'backspace':
        _backspace();
    }
  }

  /// Long-press on backspace: drop everything.
  void clear() => _tokens.clear();

  void _digit(String d) {
    if (_tokens.isNotEmpty && _tokens.last is String) {
      final num = _tokens.last as String;
      if (!_canAppendDigit(num)) return;
      _tokens[_tokens.length - 1] = num + d;
    } else {
      _tokens.add(d);
    }
  }

  /// At most 9 digits before the dot and 2 decimals after it.
  bool _canAppendDigit(String num) {
    final dot = num.indexOf('.');
    if (dot == -1) return num.length < 9;
    return num.length - dot - 1 < 2;
  }

  void _dot() {
    if (_tokens.isNotEmpty && _tokens.last is String) {
      final num = _tokens.last as String;
      if (num.contains('.')) return;
      _tokens[_tokens.length - 1] = '$num.';
    } else {
      _tokens.add('0.');
    }
  }

  void _operator(CalcOp op) {
    if (_tokens.isEmpty) return; // a leading operator is ignored
    if (_tokens.last is CalcOp) {
      _tokens[_tokens.length - 1] = op; // second op replaces the last
      return;
    }
    _tokens.add(op);
  }

  void _backspace() {
    if (_tokens.isEmpty) return;
    final last = _tokens.last;
    if (last is CalcOp) {
      _tokens.removeLast();
      return;
    }
    final num = last as String;
    if (num.length <= 1) {
      _tokens.removeLast();
    } else {
      _tokens[_tokens.length - 1] = num.substring(0, num.length - 1);
    }
  }

  /// A typed number in rupees. '450' -> 450.0, '12.5' -> 12.5, '0.' -> 0.
  /// Built from integer hundredths so common inputs stay exact.
  static double _numberValue(String num) {
    final dot = num.indexOf('.');
    if (dot == -1) return int.parse(num).toDouble();
    final intPart = num.substring(0, dot);
    var frac = num.substring(dot + 1);
    if (frac.isEmpty) frac = '0';
    frac = frac.padRight(2, '0');
    final rupees = intPart.isEmpty ? 0 : int.parse(intPart);
    return (rupees * 100 + int.parse(frac)) / 100.0;
  }
}

/// Indian (lakh) grouping of a typed amount, as the user types:
/// '125000' -> '1,25,000', '125000.5' -> '1,25,000.5'. Decimals are kept
/// as typed. Commas are display-only: parsePaisa() strips them.
String groupAmountText(String raw) {
  final dot = raw.indexOf('.');
  final head = dot == -1 ? raw : raw.substring(0, dot);
  final tail = dot == -1 ? '' : raw.substring(dot);
  final digits = head.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final fromEnd = digits.length - i;
    if (i > 0 && fromEnd >= 3 && (fromEnd - 3) % 2 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return '$buffer$tail';
}

/// en-IN grouped rupee text for an int [paisa] result — '69000' -> '690',
/// '12345650' -> '1,23,456.50'. The fraction is shown when it is non-zero
/// or when [decimals] is set (the user typed a dot).
String formatCalcPaisa(int paisa, {bool decimals = false}) {
  final negative = paisa < 0;
  final abs = paisa.abs();
  final rupees = abs ~/ 100;
  final frac = abs % 100;
  final showFrac = frac != 0 || decimals;
  final raw = showFrac
      ? '$rupees.${frac.toString().padLeft(2, '0')}'
      : '$rupees';
  final grouped = groupAmountText(raw);
  return negative ? '-$grouped' : grouped;
}
