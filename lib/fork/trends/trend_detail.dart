import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/fork/layout/width_cap.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' show toBeginningOfSentenceCase;
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/trends/presentation/bloc/trends_bloc.dart';
import 'package:opennutritracker/fork/adaptive/adaptive_service.dart';
import 'package:opennutritracker/fork/adaptive/trend_points.dart';
import 'package:opennutritracker/fork/trends/balance_detail.dart';
import 'package:opennutritracker/fork/display/macro_foods.dart'
    show FoodsMetric;
import 'package:opennutritracker/fork/report/nutrient_explorer.dart'
    show IntakeLoader, intakesBetween;
import 'package:opennutritracker/fork/trends/calories_detail.dart';
import 'package:opennutritracker/fork/trends/detail_stats.dart';
import 'package:opennutritracker/fork/trends/detail_widgets.dart';
import 'package:opennutritracker/fork/trends/macro_contributors.dart';
import 'package:opennutritracker/fork/trends/expenditure_detail.dart';
import 'package:opennutritracker/fork/trends/nutrient_trends.dart';
import 'package:opennutritracker/fork/trends/trend_stats.dart';
import 'package:opennutritracker/fork/trends/trends_widgets.dart';
import 'package:opennutritracker/fork/trends/weight_detail.dart';
import 'package:opennutritracker/fork/units/energy_text.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// What the detail pages read beside the bloc's state: the expenditure
/// history the overview loads, and upstream's weight and water cards
/// (seam S120), which keep their charts and the weigh-in button.
class TrendsDeps {
  final ValueListenable<Future<List<ExpenditureDay>>> expenditure;
  final Widget Function(TrendsLoaded state) weightCard;
  final Widget Function(TrendsLoaded state) waterCard;
  final AdaptiveService? service;

  /// The intakes of a span of days, for a macro's top foods.
  final IntakeLoader loadIntakes;

  const TrendsDeps({
    required this.expenditure,
    required this.weightCard,
    required this.waterCard,
    this.service,
    this.loadIntakes = intakesBetween,
  });
}

/// "Calories", or "Energy" in kJ as upstream's card said it (S103).
String energyTitle(BuildContext context) => usesKj(context)
    ? S.of(context).mealEnergyLabel
    : S.of(context).trendsCaloriesLabel;

/// A tile's name, and its detail page's title.
String metricTitle(BuildContext context, TrendMetric m) {
  final s = S.of(context);
  return switch (m) {
    TrendMetric.calories => energyTitle(context),
    TrendMetric.weight => 'Weight trend',
    TrendMetric.expenditure => 'Expenditure',
    TrendMetric.balance => 'Energy balance',
    TrendMetric.carbs => toBeginningOfSentenceCase(s.carbsLabel),
    TrendMetric.fat => toBeginningOfSentenceCase(s.fatLabel),
    TrendMetric.protein => toBeginningOfSentenceCase(s.proteinLabel),
    TrendMetric.fibre ||
    TrendMetric.sugars ||
    TrendMetric.sodium => microLabels[m]!,
    TrendMetric.water => s.trendsWaterLabel,
  };
}

String weightUnitLabel(BuildContext context, BodyWeightUnit unit) =>
    switch (unit) {
      BodyWeightUnit.kg => S.of(context).kgLabel,
      BodyWeightUnit.lb => S.of(context).lbsLabel,
      BodyWeightUnit.st => S.of(context).stLabel,
    };

/// A macro's eaten and goal grams off a tracked day.
({
  double? Function(TrackedDayEntity) eaten,
  double? Function(TrackedDayEntity) goal,
})
macroOf(TrendMetric m) => switch (m) {
  TrendMetric.carbs => (eaten: (d) => d.carbsTracked, goal: (d) => d.carbsGoal),
  TrendMetric.fat => (eaten: (d) => d.fatTracked, goal: (d) => d.fatGoal),
  _ => (eaten: (d) => d.proteinTracked, goal: (d) => d.proteinGoal),
};

/// Opens [metric]'s page over Trends, on the same bloc, so its pills move
/// the overview's range too.
void openTrendDetail(
  BuildContext context,
  TrendMetric metric,
  TrendsDeps deps, {
  TrendsBloc? bloc,
}) {
  bloc ??= context.read<TrendsBloc>();
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider<TrendsBloc>.value(
        value: bloc!,
        child: metric == TrendMetric.calories
            ? CaloriesDetailPage(deps: deps)
            : TrendDetailPage(metric: metric, deps: deps),
      ),
    ),
  );
}

/// Variant B: a metric's average and change, the range pills, its chart.
class TrendDetailPage extends StatelessWidget {
  final TrendMetric metric;
  final TrendsDeps deps;

  const TrendDetailPage({super.key, required this.metric, required this.deps});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(metricTitle(context, metric))),
    body: BlocBuilder<TrendsBloc, TrendsState>(
      builder: (context, state) {
        if (state is! TrendsLoaded) {
          return const Center(
            child: CircularProgressIndicator(semanticsLabel: 'Loading'),
          );
        }
        return ValueListenableBuilder(
          valueListenable: deps.expenditure,
          builder: (context, future, _) => FutureBuilder(
            future: future,
            builder: (context, snapshot) => ListView(
              padding: EdgeInsets.fromLTRB(
                Dimens.spacing16 + MediaQuery.paddingOf(context).left,
                Dimens.spacing8,
                Dimens.spacing16 + MediaQuery.paddingOf(context).right,
                Dimens.spacing32 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                for (final child in _body(
                  context,
                  state,
                  snapshot.data ?? const [],
                ))
                  WidthCap(child: child),
              ],
            ),
          ),
        );
      },
    ),
  );

  List<Widget> _body(
    BuildContext context,
    TrendsLoaded state,
    List<ExpenditureDay> history,
  ) {
    final dates = windowDates(state.logicalToday, state.windowDays);
    final pills = RangePills(
      rangeDays: state.rangeDays,
      onChanged: (d) =>
          context.read<TrendsBloc>().add(LoadTrendsEvent(rangeDays: d)),
    );
    final palette = paletteOf(context);
    const gap = SizedBox(height: Dimens.spacing16);

    switch (metric) {
      case TrendMetric.weight:
        return weightDetailBody(context, state, dates, deps, pills);
      case TrendMetric.expenditure:
        return expenditureBody(
          context,
          state,
          history,
          dates: dates,
          pills: pills,
          service: deps.service,
          loadIntakes: deps.loadIntakes,
        );
      case TrendMetric.balance:
        return balanceBody(context, state, history, dates: dates, pills: pills);
      case TrendMetric.carbs || TrendMetric.fat || TrendMetric.protein:
        final macro = macroOf(metric);
        final series = nutritionSeries(state.days, dates, macro.eaten);
        final goal = goalOf(state.days, dates, macro.goal);
        final color = switch (metric) {
          TrendMetric.carbs => palette.carbs,
          TrendMetric.fat => palette.fat,
          _ => palette.protein,
        };
        return [
          _averageHeader(series, goal, 'g'),
          gap,
          pills,
          gap,
          MacroDaysAndFoods(
            metric: switch (metric) {
              TrendMetric.carbs => FoodsMetric.carbs,
              TrendMetric.fat => FoodsMetric.fat,
              _ => FoodsMetric.protein,
            },
            series: series,
            dates: dates,
            goal: goal,
            color: color,
            chartLabel: '${metricTitle(context, metric)} chart',
            load: deps.loadIntakes,
            today: state.logicalToday,
          ),
          if (dayOutcomes(
                state.days,
                dates,
                eaten: macro.eaten,
                goal: macro.goal,
                today: state.logicalToday,
              )
              case final o when o.logged > 0) ...[
            trendSection(context, 'How the days went'),
            DaysWentCard(
              outcomes: o,
              today: state.logicalToday,
              valueText: (_, g) => '${g.round()} g',
            ),
          ],
          if (metric == TrendMetric.protein && dates.isNotEmpty)
            if (proteinPerKg(state.days, dates, {
                  for (final p in trendPoints(state.weight, until: dates.last))
                    DateTime(p.date.year, p.date.month, p.date.day): p.weightKg,
                })
                case final p?) ...[
              trendSection(context, 'For your body weight'),
              TrendRows(
                rows: [
                  (
                    label: 'Eaten a day',
                    value: '${p.perKg.toStringAsFixed(1)} g/kg',
                  ),
                  if (p.goalPerKg case final g?)
                    (label: 'Your goal', value: '${g.toStringAsFixed(1)} g/kg'),
                ],
              ),
              const SizedBox(height: Dimens.spacing8),
              Text(
                'Per kg of trend weight each day. Around 1.6–2.2 g/kg is the '
                'usual aim for keeping or building muscle.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
              ),
            ],
        ];
      case TrendMetric.fibre || TrendMetric.sugars || TrendMetric.sodium:
        return [
          MicroDetail(
            metric: metric,
            state: state,
            dates: dates,
            pills: pills,
            load: deps.loadIntakes,
          ),
        ];
      case TrendMetric.water:
        final flOz = state.usesImperialFoodUnits;
        final series = waterSeries(state.waterByDay, dates, flOz: flOz);
        final goal = state.waterGoalMl.toDouble();
        return [
          _averageHeader(
            series,
            goal <= 0
                ? null
                : flOz
                ? UnitCalc.mlToFlOz(goal).roundToDouble()
                : goal,
            flOz ? 'fl oz' : 'ml',
          ),
          gap,
          pills,
          gap,
          deps.waterCard(state),
        ];
      case TrendMetric.calories:
        throw StateError('Calories open CaloriesDetailPage');
    }
  }

  /// Average, goal and change, rounded.
  static Widget _averageHeader(DaySeries series, double? goal, String unit) {
    final mean = meanOf(series);
    final change = fittedChange(series);
    return StatHeader(
      stats: [
        (
          label: 'Average',
          value: mean == null ? '–' : '${mean.round()}',
          unit: unit,
        ),
        (
          label: 'Goal',
          value: goal == null ? '–' : '${goal.round()}',
          unit: unit,
        ),
        (
          label: 'Change',
          value: change == null ? '–' : signedText(change),
          unit: unit,
        ),
      ],
    );
  }
}
