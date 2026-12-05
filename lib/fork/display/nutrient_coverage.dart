import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/daily_nutrient_panel.dart';
import 'package:opennutritracker/features/meal_detail/presentation/widgets/meal_detail_nutriments_table.dart'
    show missingNutrientPlaceholder;

/// How many of the foods behind a nutrient total carry a value for it. A
/// measured 0 counts as known; only a null per-100 value is missing.
class NutrientCoverage {
  final int foods;
  final int missing;

  const NutrientCoverage({required this.foods, required this.missing});

  bool get allMissing => foods > 0 && missing == foods;

  /// [valueLabel] as a lower bound when some foods lack the value, or the
  /// placeholder when all do, so the known sum never reads as the whole.
  String value(String valueLabel) => allMissing
      ? missingNutrientPlaceholder
      : missing > 0
      ? '≥ $valueLabel'
      : valueLabel;

  /// "2 foods missing", or null when none is.
  String? get missingLine => missing == 0
      ? null
      : '$missing ${missing == 1 ? 'food' : 'foods'} missing';
}

final Map<String, double? Function(MealNutrimentsEntity n)> _per100 = {
  NutrientPanelKeys.fiber: (n) => n.fiber100,
  NutrientPanelKeys.sodium: (n) => n.sodium100,
  NutrientPanelKeys.saturatedFat: (n) => n.saturatedFat100,
  NutrientPanelKeys.sugar: (n) => n.sugars100,
  NutrientPanelKeys.calcium: (n) => n.calcium100,
  NutrientPanelKeys.iron: (n) => n.iron100,
  NutrientPanelKeys.potassium: (n) => n.potassium100,
  NutrientPanelKeys.vitaminD: (n) => n.vitaminD100,
  NutrientPanelKeys.vitaminB12: (n) => n.vitaminB12100,
  NutrientPanelKeys.magnesium: (n) => n.magnesium100,
};

// The same food logged twice is one food, as the nutrient explorer counts it.
String _foodKey(IntakeEntity i) => i.meal.code ?? i.meal.name ?? '';

/// Coverage of each [NutrientPanelKeys] nutrient over [intakes], counted in
/// distinct foods. A food with the value on any of its intakes is not missing.
Map<String, NutrientCoverage> nutrientCoverage(List<IntakeEntity> intakes) {
  final foods = {for (final i in intakes) _foodKey(i)};
  return {
    for (final MapEntry(key: key, value: pick) in _per100.entries)
      key: () {
        final known = {
          for (final i in intakes)
            if (pick(i.meal.nutriments) != null) _foodKey(i),
        };
        return NutrientCoverage(
          foods: foods.length,
          missing: foods.difference(known).length,
        );
      }(),
  };
}
