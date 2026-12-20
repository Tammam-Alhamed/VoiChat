/// Shortens social counts for profile headers, always rounding down.
String formatProfileCount(int count) {
  if (count < 1000) return count.toString();

  final (unit, suffix) = count >= 1000000 ? (1000000, 'M') : (1000, 'K');
  final whole = count ~/ unit;
  final tenths = (count % unit) ~/ (unit ~/ 10);

  // Show a decimal only when the scaled count has one whole digit.
  return whole < 10 && tenths != 0 ? '$whole.$tenths$suffix' : '$whole$suffix';
}
