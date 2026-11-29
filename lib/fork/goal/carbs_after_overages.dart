import 'dart:math';

import 'package:opennutritracker/core/utils/calc/macro_calc.dart';

/// Today's carb target once protein and fat eaten past their targets have
/// taken their calories out of it (D71). Being under either target never
/// adds carbs, and the target stops at 0.
double carbsGoalAfterOverages({
  required double carbsGoal,
  required double protein,
  required double proteinGoal,
  required double fat,
  required double fatGoal,
}) {
  final overKcal =
      max(0.0, protein - proteinGoal) * MacroCalc.proteinKcalPerGram +
      max(0.0, fat - fatGoal) * MacroCalc.fatKcalPerGram;
  return max(0.0, carbsGoal - overKcal / MacroCalc.carbsKcalPerGram);
}
