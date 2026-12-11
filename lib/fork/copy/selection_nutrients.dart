import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/fork/display/nutrient_coverage.dart';
import 'package:opennutritracker/fork/layout/width_cap.dart';
import 'package:opennutritracker/fork/report/nutrient_explorer.dart';
import 'package:opennutritracker/fork/units/energy_text.dart';

/// A nutrient summed over the Diary's picked entries, for the amounts eaten.
class SelectionNutrient {
  final ExplorerNutrient nutrient;

  /// In [nutrient]'s unit; energy in kcal. The known entries only.
  final double amount;

  /// Entries, not distinct foods: a food picked twice counts twice.
  final NutrientCoverage coverage;

  const SelectionNutrient(this.nutrient, this.amount, this.coverage);
}

// The nutrients the explorer lacks: no goal, so no day goal either.
ExplorerNutrient _extra(
  String label,
  String unit,
  double? Function(MealNutrimentsEntity n) per100,
) => ExplorerNutrient(label, unit, per100, (_) => null);

final _mono = _extra(
  'Monounsaturated fat',
  'g',
  (n) => n.monounsaturatedFat100,
);
final _poly = _extra(
  'Polyunsaturated fat',
  'g',
  (n) => n.polyunsaturatedFat100,
);
final _trans = _extra('Trans fat', 'g', (n) => n.transFat100);
final _cholesterol = _extra('Cholesterol', 'mg', (n) => n.cholesterol100);
final _zinc = _extra('Zinc', 'mg', (n) => n.zinc100);
final _phosphorus = _extra('Phosphorus', 'mg', (n) => n.phosphorus100);
final _vitaminA = _extra('Vitamin A', 'µg', (n) => n.vitaminA100);
final _vitaminC = _extra('Vitamin C', 'mg', (n) => n.vitaminC100);
final _vitaminB6 = _extra('Vitamin B6', 'mg', (n) => n.vitaminB6100);
final _niacin = _extra('Niacin', 'mg', (n) => n.niacin100);

/// Energy, the macros in the user's order, then every other nutrient a food
/// keeps, the fats, minerals and vitamins each together; sodium as salt, as
/// the fork shows it everywhere.
List<ExplorerNutrient> get selectionNutrientList {
  final explorer = explorerNutrients;
  ExplorerNutrient named(String label) =>
      explorer.firstWhere((n) => n.label == label);
  return [
    ...explorer.take(4),
    named('Fibre'),
    named('Sugars'),
    named('Saturated fat'),
    _mono,
    _poly,
    _trans,
    _cholesterol,
    named('Salt'),
    named('Potassium'),
    named('Calcium'),
    named('Iron'),
    named('Magnesium'),
    _zinc,
    _phosphorus,
    _vitaminA,
    _vitaminC,
    named('Vitamin D'),
    _vitaminB6,
    named('Vitamin B12'),
    _niacin,
  ];
}

/// Each nutrient over [intakes] as eaten (amount times per 100 / 100, as
/// [ExplorerNutrient.of] and upstream's totals do), leaving out those no
/// entry has a value for. A measured 0 counts as known.
List<SelectionNutrient> selectionNutrients(List<IntakeEntity> intakes) => [
  for (final nutrient in selectionNutrientList) ?_sum(nutrient, intakes),
];

SelectionNutrient? _sum(ExplorerNutrient nutrient, List<IntakeEntity> intakes) {
  final known = [for (final intake in intakes) ?nutrient.of(intake)];
  if (known.isEmpty) return null;
  return SelectionNutrient(
    nutrient,
    known.fold(0.0, (sum, value) => sum + value),
    NutrientCoverage(
      foods: intakes.length,
      missing: intakes.length - known.length,
    ),
  );
}

/// The nutrients of [intakes] in a sheet; the selection stays as it was.
Future<void> showSelectionNutrients(
  BuildContext context,
  List<IntakeEntity> intakes,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  // a tall sheet (large text) stops below the status bar
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => SelectionNutrientsSheet(intakes: intakes),
);

/// One column of what the picked entries add up to, eaten amounts only.
class SelectionNutrientsSheet extends StatelessWidget {
  final List<IntakeEntity> intakes;

  const SelectionNutrientsSheet({super.key, required this.intakes});

  @override
  Widget build(BuildContext context) {
    final title = intakes.length == 1
        ? intakes.single.meal.name ?? 'Food'
        : '${intakes.length} foods';
    final rows = selectionNutrients(intakes);
    return SafeArea(
      child: WidthCap(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              if (rows.isEmpty)
                const Text('No nutrient values for these foods.')
              else
                for (final row in rows) _row(context, row),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, SelectionNutrient row) {
    final nutrient = row.nutrient;
    final text = nutrient.unit == 'kcal'
        ? energyText(context, row.amount)
        : '${amountText(row.amount, nutrient)} ${nutrient.unit}';
    final coverage = row.coverage;
    final missing = coverage.missingLine;
    return Semantics(
      // "≥" reads poorly aloud
      label: [
        nutrient.label,
        missing == null ? text : 'at least $text',
        ?missing,
      ].join(', '),
      excludeSemantics: true,
      child: ListTile(
        key: Key('fork-selection-nutrient-${nutrient.label}'),
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(nutrient.label),
        subtitle: missing == null ? null : Text(missing),
        trailing: Text(
          coverage.value(text),
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }
}

/// [value] with one decimal under 10, as the Diary's nutrient panel shows
/// its references, or [nutrient]'s own when it asks for more (salt).
String amountText(double value, ExplorerNutrient nutrient) {
  final decimals = value < 10 ? 1 : 0;
  return value.toStringAsFixed(
    nutrient.decimals > decimals ? nutrient.decimals : decimals,
  );
}
