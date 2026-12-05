import 'dart:math';

import 'package:opennutritracker/core/utils/calc/macro_calc.dart';

/// Today's carb and fat targets once protein and fat eaten past their
/// targets have taken their calories (D71). Fat over the target as
/// lowered comes out of carbs.
/// Protein over comes out of carbs, and by [fatShare] out of fat where fat
/// is no target, as on a bulk (D72). Being under never adds, and neither
/// target goes below 0.
({double carbs, double fat}) macroGoalsAfterOverages({
  required double carbsGoal,
  required double fatGoal,
  required double protein,
  required double proteinGoal,
  required double fat,
  double fatShare = 0,
}) {
  final proteinOverKcal =
      max(0.0, protein - proteinGoal) * MacroCalc.proteinKcalPerGram;
  final fromFat = min(
    proteinOverKcal * fatShare,
    max(0.0, fatGoal) * MacroCalc.fatKcalPerGram,
  );
  // Over the target as lowered, or the day ends over its energy on a bulk.
  final fatOverKcal = max(
    0.0,
    fat * MacroCalc.fatKcalPerGram -
        (max(0.0, fatGoal) * MacroCalc.fatKcalPerGram - fromFat),
  );
  final fromCarbs = proteinOverKcal - fromFat + fatOverKcal;
  return (
    carbs: max(0.0, carbsGoal - fromCarbs / MacroCalc.carbsKcalPerGram),
    fat: max(0.0, fatGoal - fromFat / MacroCalc.fatKcalPerGram),
  );
}
