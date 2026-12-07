import 'dart:math' as math;

/// Whether [kcal] agrees with the macros within upstream's 5% (#213), read
/// either way a label can: carbohydrate without fibre, fibre at 2 kcal/g
/// (EU), or carbohydrate with fibre, all at 4 kcal/g (US, upstream's check).
bool energyAddsUp({
  required double kcal,
  required double carbs,
  required double protein,
  required double fat,
  double? fiber,
}) {
  bool near(double expected) {
    final ceiling = math.max(kcal.abs(), expected.abs());
    return ceiling <= 0 || (kcal - expected).abs() <= 0.05 * ceiling;
  }

  final fibreIncluded = 4 * carbs + 4 * protein + 9 * fat;
  return near(fibreIncluded) || near(fibreIncluded + 2 * (fiber ?? 0));
}

/// The energy the macros give by the EU reading, in whole kcal: what the
/// warning offers to put in the field.
int kcalFromMacros({
  required double carbs,
  required double protein,
  required double fat,
  double? fiber,
}) => (4 * carbs + 4 * protein + 9 * fat + 2 * (fiber ?? 0)).round();
