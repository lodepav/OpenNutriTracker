import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/fork/display/week_bars.dart';
import 'package:opennutritracker/fork/display/display_prefs.dart';
import 'package:opennutritracker/fork/screens/home/dashboard_widget.dart'
    show homeRingFill;
import 'package:opennutritracker/fork/trends/trends_widgets.dart'
    show keepUnits;
import 'package:opennutritracker/fork/units/energy_text.dart';

/// The Diary's day at a glance (seam S118, MacroFactor's diary header):
/// how many meals and foods, then the energy and each macro against its
/// goal, side by side (one a line at a large font), each with a bar; or,
/// switched to Left, what is left of each goal with a draining bar.
class DayTotalsCard extends StatelessWidget {
  final List<IntakeEntity> intakes;
  final TrackedDayEntity trackedDay;

  const DayTotalsCard({
    super.key,
    required this.intakes,
    required this.trackedDay,
  });

  double _sum(double Function(IntakeEntity) of) =>
      intakes.fold(0.0, (sum, i) => sum + of(i));

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: DisplayPrefs.diaryShowsEaten,
    builder: (context, showsEaten, _) => _card(context, showsEaten),
  );

  Widget _card(BuildContext context, bool showsEaten) {
    final palette = paletteOf(context);
    final textTheme = Theme.of(context).textTheme;
    final meals = {for (final i in intakes) i.type}.length;
    final kcal = _sum((i) => i.totalKcal).clamp(0.0, double.infinity);
    final totals = [
      _Total(
        value: energyValue(context, kcal),
        goal: energyValue(context, trackedDay.calorieGoal),
        name: 'Energy',
        showsEaten: showsEaten,
        unit: energyUnit(context),
        // the picked accent as Home's and the food page's energy bars draw it
        color: weekBarColors(
          Theme.of(context).colorScheme.primary,
          palette.surfaceMuted,
        ).today,
      ),
      ...inMacroOrder(
        carbs: _Total(
          value: _sum((i) => i.totalCarbsGram),
          goal: trackedDay.carbsGoal ?? 0,
          name: 'Carbs',
          showsEaten: showsEaten,
          unit: 'g',
          color: palette.carbsColor,
        ),
        fat: _Total(
          value: _sum((i) => i.totalFatsGram),
          goal: trackedDay.fatGoal ?? 0,
          name: 'Fat',
          showsEaten: showsEaten,
          unit: 'g',
          color: palette.fatColor,
        ),
        protein: _Total(
          value: _sum((i) => i.totalProteinsGram),
          goal: trackedDay.proteinGoal ?? 0,
          name: 'Protein',
          showsEaten: showsEaten,
          unit: 'g',
          color: palette.proteinColor,
        ),
      ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Dimens.spacing16),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(
          Dimens.spacing12,
          Dimens.spacing12,
          Dimens.spacing12,
          Dimens.spacing12,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$meals ${meals == 1 ? 'meal' : 'meals'} · '
                    '${intakes.length} '
                    '${intakes.length == 1 ? 'food' : 'foods'}',
                    style: textTheme.labelMedium?.copyWith(
                      color: palette.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: Dimens.spacing8),
                Semantics(
                  container: true,
                  label: 'Totals show',
                  // Home's Left/Eaten switch, with the Diary's own setting
                  child: SegmentedButton<bool>(
                    key: const ValueKey('diary-totals-mode'),
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      tapTargetSize: MaterialTapTargetSize.padded,
                    ),
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Left', maxLines: 1),
                        ),
                      ),
                      ButtonSegment(
                        value: true,
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Eaten', maxLines: 1),
                        ),
                      ),
                    ],
                    selected: {showsEaten},
                    onSelectionChanged: (picked) =>
                        DisplayPrefs.setDiaryShowsEaten(picked.first),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Dimens.spacing8),
            // Above 1.5x text, as on Home and Trends, one figure a line.
            if (MediaQuery.textScalerOf(context).scale(10) > 15)
              for (final (i, total) in totals.indexed) ...[
                if (i > 0) const SizedBox(height: Dimens.spacing8),
                total,
              ]
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Energy carries the longest figure; a wider column keeps
                  // it at the macros' size on a 360-412 dp phone.
                  for (final (i, total) in totals.indexed)
                    Expanded(flex: i == 0 ? 5 : 4, child: total),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Total extends StatelessWidget {
  // unrounded, so Left counts as Home does
  final num value;
  final num goal;
  final String name;
  final String unit;
  final Color color;
  final bool showsEaten;

  const _Total({
    required this.value,
    required this.goal,
    required this.name,
    required this.unit,
    required this.color,
    required this.showsEaten,
  });

  @override
  Widget build(BuildContext context) {
    final palette = paletteOf(context);
    final textTheme = Theme.of(context).textTheme;
    final nameText = Text(
      name,
      style: textTheme.labelSmall?.copyWith(color: palette.textMuted),
    );
    // One line, smaller if it must: "12124 / 12960" in kJ broke
    // in two and pushed its bar below the others (JC8).
    final figure = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text.rich(
        maxLines: 1,
        TextSpan(
          // A target, not a limit: passing it is not coloured,
          // as on Home and Trends.
          children: [
            for (final (text, bold) in dayTotalParts(
              value: value,
              goal: goal,
              unit: unit,
              showsEaten: showsEaten,
            ))
              TextSpan(
                text: keepUnits(text),
                style: bold
                    ? TextStyle(
                        fontWeight: FontWeight.w700,
                        color: palette.textStrong,
                      )
                    : null,
              ),
          ],
        ),
        style: textTheme.bodySmall?.copyWith(color: palette.textMuted),
      ),
    );
    final bar = ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: LinearProgressIndicator(
        // Home's ring fill: filling on Eaten, draining on Left
        value: homeRingFill(
          goal: goal.toDouble(),
          left: (goal - value).toDouble(),
          showsEaten: showsEaten,
        ),
        minHeight: 5,
        color: color,
        backgroundColor: palette.surfaceMuted,
      ),
    );
    // Stacked, a name under its bar read as the label of the figure below.
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 15;
    return Semantics(
      label: dayTotalLabel(
        name: name,
        value: value,
        goal: goal,
        unit: unit,
        showsEaten: showsEaten,
      ),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Dimens.spacing4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: stacked
              ? [
                  Row(
                    children: [
                      nameText,
                      const SizedBox(width: Dimens.spacing8),
                      Expanded(child: figure),
                    ],
                  ),
                  const SizedBox(height: Dimens.spacing4),
                  bar,
                ]
              : [
                  figure,
                  const SizedBox(height: Dimens.spacing4),
                  bar,
                  const SizedBox(height: Dimens.spacing4),
                  nameText,
                ],
        ),
      ),
    );
  }
}

/// A day's total in words, "Fat 96 of 86 g, 10 g over", or on Left
/// "Fat 10 g over" and "Carbs 52 g left"; with no goal "Fat 96 g".
String dayTotalLabel({
  required String name,
  required num value,
  required num goal,
  required String unit,
  bool showsEaten = true,
}) {
  final (v, g) = (value.round(), goal.round());
  if (g <= 0) return '$name $v $unit';
  if (!showsEaten) {
    return '$name ${_leftOf(value, goal)} $unit ${v > g ? 'over' : 'left'}';
  }
  final over = v > g ? ', ${v - g} $unit over' : '';
  return '$name $v of $g $unit$over';
}

/// Home's count (dashboard_widget's _MacroLeft): the unrounded goal less the
/// unrounded total, rounded once.
int _leftOf(num value, num goal) => (goal - value).abs().round();

/// A day's total as shown, in (text, bold) parts: "96" " / 86 g", on Left
/// "52 g" " left" or "10 g" " over"; with no goal nothing is left to count,
/// so "96" " g" either way.
List<(String, bool)> dayTotalParts({
  required num value,
  required num goal,
  required String unit,
  required bool showsEaten,
}) {
  final (v, g) = (value.round(), goal.round());
  if (g <= 0) return [('$v', true), (' $unit', false)];
  if (showsEaten) return [('$v', true), (' / $g $unit', false)];
  return [
    ('${_leftOf(value, goal)} $unit', true),
    (v > g ? ' over' : ' left', false),
  ];
}
