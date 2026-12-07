import 'package:flutter/material.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/custom_text_input_formatter.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/fork/add/logged_bar.dart';
import 'package:opennutritracker/fork/basket/basket_ui.dart'
    show refreshAfterLogging;
import 'package:opennutritracker/fork/display/display_prefs.dart';
import 'package:opennutritracker/fork/edit_meal/nutrition_facts.dart'
    show FactsRow;
import 'package:opennutritracker/fork/units/energy_text.dart';
import 'package:opennutritracker/fork/units/salt.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Seam S133: Quick add after the canvas's "Quick add · A". The energy as
/// one big number, or left empty for the macros to add it up; the three
/// macros side by side in the user's macro order; the meal as a chip
/// beside the title and the energy on Add.

/// The energy to log in kcal: the typed one when above 0, else what the
/// macros add up to (4, 9 and 4 kcal a gram), else null.
double? quickAddKcal({
  double? typedKcal,
  double? carbs,
  double? fat,
  double? protein,
}) {
  if (typedKcal != null && typedKcal > 0) return typedKcal;
  final sum = 4.0 * (carbs ?? 0) + 9 * (fat ?? 0) + 4 * (protein ?? 0);
  return sum > 0 ? sum : null;
}

/// Whether the macros' energy is clearly more than the typed energy (by
/// more than a fifth and 10), which no food can be: a typo, such as 50 g
/// of fat for 5. Both in the same unit.
bool quickAddMacrosOver({required double? typed, required double? macros}) =>
    typed != null && typed > 0 && macros != null && macros > typed * 1.2 + 10;

/// Says the entry was not added: the write [failed], or a profile switch
/// dropped it. A sheet closes first, as a bar under it would be hidden.
/// [stored]: the entry went in before a later step failed, so saying "not
/// added" would have it added twice.
void quickAddNotAdded(
  BuildContext context, {
  required bool failed,
  bool stored = false,
}) {
  final messenger = ScaffoldMessenger.of(context);
  final route = ModalRoute.of(context);
  if (route is PopupRoute && route.isCurrent) Navigator.of(context).pop();
  if (!stored) return showNotAdded(messenger, failed: failed);
  refreshAfterLogging();
  messenger
    ..removeCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text(quickAddStoredButFailed)));
}

const quickAddStoredButFailed =
    "Added, but the day's totals couldn't be updated.";

/// The energy field: a big centred number with its unit, hinting at what
/// the macros add up to while it is empty.
class QuickAddEnergyField extends StatelessWidget {
  final TextEditingController controller;

  /// What the macros add up to, in kcal; null when they add up to nothing.
  final double? macrosKcal;

  const QuickAddEnergyField({
    super.key,
    required this.controller,
    required this.macrosKcal,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unit = energyUnit(context);
    final big = theme.textTheme.displayMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );
    return Column(
      children: [
        Semantics(
          identifier: 'quick-add-energy',
          label: 'Energy in $unit',
          child: TextField(
            controller: controller,
            autofocus: true,
            textAlign: TextAlign.center,
            style: big,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: CustomTextInputFormatter.doubleOnly(),
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: macrosKcal == null
                  ? '0'
                  : '${energyValue(context, macrosKcal!)}',
              // Readable (A2): the macros' sum is a real figure.
              hintStyle: big?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        Text(unit, style: theme.textTheme.titleMedium),
        const SizedBox(height: Dimens.spacing4),
        if (macrosKcal != null &&
            quickAddMacrosOver(
              typed: double.tryParse(controller.text.replaceAll(',', '.')),
              macros: energyValue(context, macrosKcal!).toDouble(),
            ))
          // A live region, so TalkBack hears it as the macro is typed.
          Semantics(
            liveRegion: true,
            child: Text(
              'The macros alone come to ${energyText(context, macrosKcal!)}: '
              'check the numbers',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          )
        else
          Text(
            macrosKcal == null || controller.text.isNotEmpty
                ? 'or let the macros add it up'
                : 'added up from the macros',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// Carbs, fat and protein in grams, side by side in the macro order, each
/// labelled in its colour.
class QuickAddMacroFields extends StatelessWidget {
  final TextEditingController carbs;
  final TextEditingController fat;
  final TextEditingController protein;

  const QuickAddMacroFields({
    super.key,
    required this.carbs,
    required this.fat,
    required this.protein,
  });

  @override
  Widget build(BuildContext context) {
    final palette = paletteOf(context);
    final fields = inMacroOrder(
      carbs: ('carbs', carbs, palette.carbs),
      fat: ('fat', fat, palette.fat),
      protein: ('protein', protein, palette.protein),
    );
    // The fields line up even when one name wraps (H4).
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (i, (name, controller, color)) in fields.indexed) ...[
          if (i > 0) const SizedBox(width: Dimens.spacing8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The name above the field, so it wraps at large text
                // (A6); the colour on a dot, as small text in it is too
                // faint (A2).
                ExcludeSemantics(
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: Dimens.spacing4),
                      Flexible(
                        child: Text(
                          '${name[0].toUpperCase()}${name.substring(1)} (g)',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Dimens.spacing4),
                Semantics(
                  identifier: 'quick-add-$name',
                  label:
                      '${name[0].toUpperCase()}${name.substring(1)} in grams',
                  child: TextField(
                    controller: controller,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: CustomTextInputFormatter.doubleOnly(),
                    // An edge at 3:1 (WCAG 1.4.11): the theme's field is a
                    // fill alone, about 1.2:1 on the sheet.
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: Dimens.borderRadiusM,
                        borderSide: BorderSide(color: palette.textMuted),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// The nutrients behind Quick add's "More nutrients" (D82), in the edit
/// form's order and units.
enum QuickAddNutrient {
  saturatedFat,
  sugars,
  fiber,
  sodium,
  calcium,
  iron,
  potassium,
  magnesium,
  vitaminD,
  vitaminB12,
}

double? _amount(String text) {
  final value = double.tryParse(text.trim().replaceAll(',', '.'));
  return value == null || value < 0 ? null : value;
}

/// The entry's nutriments, per 100 g as it is logged at 100 g: the typed
/// values as they are, except salt (metric) back to sodium in mg. An empty
/// or unreadable extra stays unknown.
MealNutrimentsEntity quickAddNutriments({
  required double kcal,
  required double? carbs,
  required double? fat,
  required double? protein,
  Map<QuickAddNutrient, String> extras = const {},
  required bool imperial,
}) {
  double? of(QuickAddNutrient n) => _amount(extras[n] ?? '');
  final sodium = of(QuickAddNutrient.sodium);
  return MealNutrimentsEntity(
    energyKcal100: kcal,
    carbohydrates100: carbs,
    fat100: fat,
    proteins100: protein,
    sugars100: of(QuickAddNutrient.sugars),
    saturatedFat100: of(QuickAddNutrient.saturatedFat),
    fiber100: of(QuickAddNutrient.fiber),
    sodium100: sodium == null || imperial ? sodium : sodiumMgFromSaltG(sodium),
    calcium100: of(QuickAddNutrient.calcium),
    iron100: of(QuickAddNutrient.iron),
    potassium100: of(QuickAddNutrient.potassium),
    magnesium100: of(QuickAddNutrient.magnesium),
    vitaminD100: of(QuickAddNutrient.vitaminD),
    vitaminB12100: of(QuickAddNutrient.vitaminB12),
  );
}

/// Whether "More nutrients" is open, its fields, and whether sodium is
/// asked in mg (imperial food units, as the edit form decides it).
class QuickAddMore extends ChangeNotifier {
  final fields = {
    for (final n in QuickAddNutrient.values) n: TextEditingController(),
  };
  bool open = false;
  bool imperial = false;
  bool _loading = false;

  /// What to log: nothing while closed, as hidden values would be a
  /// surprise in the day's totals.
  Map<QuickAddNutrient, String> get typed => open
      ? {for (final e in fields.entries) e.key: e.value.text}
      : const {};

  Future<void> toggle() async {
    if (_loading) return;
    if (!open) {
      _loading = true;
      try {
        imperial = (await locator<GetConfigUsecase>().getConfig())
            .usesImperialFoodUnits;
      } finally {
        _loading = false;
      }
    }
    open = !open;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }
}

/// The "More nutrients" button and, when open, a row per nutrient with its
/// unit, as the edit form lays them out.
class QuickAddMoreFields extends StatelessWidget {
  final QuickAddMore more;

  const QuickAddMoreFields({super.key, required this.more});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return ListenableBuilder(
      listenable: more,
      builder: (context, _) {
        (String, String) labelled(QuickAddNutrient n) => switch (n) {
          QuickAddNutrient.saturatedFat => (s.saturatedFatLabel, 'g'),
          QuickAddNutrient.sugars => (s.sugarLabel, 'g'),
          QuickAddNutrient.fiber => (s.fiberLabel, 'g'),
          QuickAddNutrient.sodium =>
            more.imperial ? (s.sodiumLabel, 'mg') : ('Salt', 'g'),
          QuickAddNutrient.calcium => (s.calciumLabel, 'mg'),
          QuickAddNutrient.iron => (s.ironLabel, 'mg'),
          QuickAddNutrient.potassium => (s.potassiumLabel, 'mg'),
          QuickAddNutrient.magnesium => (s.magnesiumLabel, 'mg'),
          QuickAddNutrient.vitaminD => (s.vitaminDLabel, 'µg'),
          QuickAddNutrient.vitaminB12 => (s.vitaminB12Label, 'µg'),
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // One node, so TalkBack reads the label with its state.
            MergeSemantics(
              child: Semantics(
                identifier: 'quick-add-more',
                expanded: more.open,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: more.toggle,
                  icon: Icon(
                    more.open ? Icons.expand_less : Icons.expand_more,
                  ),
                  label: const Text('More nutrients'),
                ),
              ),
            ),
            if (more.open)
              for (final n in QuickAddNutrient.values)
                Semantics(
                  identifier: 'quick-add-${n.name}',
                  child: FactsRow(
                    label: labelled(n).$1,
                    unit: labelled(n).$2,
                    controller: more.fields[n]!,
                    maxDecimals: n == QuickAddNutrient.sodium && !more.imperial
                        ? 3
                        : 2,
                  ),
                ),
          ],
        );
      },
    );
  }
}
