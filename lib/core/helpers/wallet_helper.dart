/// Display formatting for wallet values. Use [format] for whole-unit counters.
class WalletHelper {
  WalletHelper._();

  static final _decimal = RegExp(
    r'^([+-]?)(\d*|\d{1,3}(?:,\d{3})+)(?:\.(\d*))?(?:[eE]([+-]?\d+))?$',
  );
  static final _leadingZeros = RegExp(r'^0+(?=\d)');
  static final _trailingZeros = RegExp(r'0+$');
  static final _thousands = RegExp(r'\B(?=(\d{3})+(?!\d))');

  /// Formats a decimal directly from its digits, preserving API string amounts.
  /// Whole amounts omit the fraction. Any non-zero fraction has at least two
  /// digits, including the original precision if the source has more than two.
  static String formatAmount(Object? value) {
    final source = value?.toString().trim() ?? '';
    final match = _decimal.firstMatch(source);
    if (match == null) return '0';

    var whole = match[2]!.replaceAll(',', '');
    var fraction = match[3] ?? '';
    if (whole.isEmpty && fraction.isEmpty) return '0';

    final exponent = int.tryParse(match[4] ?? '0');
    // Includes the exponent range emitted by finite Dart numbers.
    if (exponent == null || exponent < -324 || exponent > 324) return source;
    if (exponent != 0) {
      final digits = whole + fraction;
      final decimalPoint = whole.length + exponent;
      if (decimalPoint <= 0) {
        whole = '0';
        fraction = digits.padLeft(digits.length - decimalPoint, '0');
      } else if (decimalPoint >= digits.length) {
        whole = digits.padRight(decimalPoint, '0');
        fraction = '';
      } else {
        whole = digits.substring(0, decimalPoint);
        fraction = digits.substring(decimalPoint);
      }
    }

    whole = whole.isEmpty ? '0' : whole.replaceFirst(_leadingZeros, '');
    fraction = fraction.replaceFirst(_trailingZeros, '');
    final negative = match[1] == '-' && (whole != '0' || fraction.isNotEmpty);
    whole = whole.replaceAll(_thousands, ',');
    final sign = negative ? '-' : '';
    return fraction.isEmpty
        ? '$sign$whole'
        : '$sign$whole.${fraction.padRight(2, '0')}';
  }

  static String formatUsd(Object? value) {
    final amount = formatAmount(value);
    return amount.startsWith('-') ? '-\$${amount.substring(1)}' : '\$$amount';
  }

  /// Shifts the decimal point for Coin labels without rounding any digits.
  static String formatCoins(Object? value) {
    final amount = formatAmount(value);
    final match = _decimal.firstMatch(amount);
    if (match == null || match[4] != null) return amount;

    final whole = match[2]!.replaceAll(',', '');
    final (shift, suffix) = switch (whole.length) {
      >= 7 => (6, 'M'),
      >= 4 => (3, 'K'),
      _ => (0, ''),
    };
    if (shift == 0) return amount;

    final point = whole.length - shift;
    final units = whole.substring(0, point).replaceAll(_thousands, ',');
    final fraction = (whole.substring(point) + (match[3] ?? ''))
        .replaceFirst(_trailingZeros, '');
    final signedUnits = '${match[1]!}$units';
    return fraction.isEmpty
        ? '$signedUnits$suffix'
        : '$signedUnits.$fraction$suffix';
  }

  /// Presents a whole-unit counter without a decimal fraction or grouping.
  static String format(dynamic value) {
    if (value == null) return '0';
    final parsed = value is num
        ? value.toDouble()
        : double.tryParse(value.toString());
    if (parsed == null) return '0';
    return parsed.truncate().toString();
  }
}
