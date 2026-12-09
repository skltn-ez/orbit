/// Groups an integer with comma separators for display: 1500 -> '1,500'.
///
/// The one formatter for plain (non-money) counts on Today and the Fuel
/// tab — kcal, steps and the like. Money keeps its own lakh grouping in
/// `core/money/paisa.dart`.
String formatGroupedInt(int value) {
  final negative = value < 0;
  final digits = (negative ? -value : value).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return negative ? '-$digits' : digits;
}
