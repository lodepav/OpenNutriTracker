import 'package:flutter/material.dart';
import 'package:opennutritracker/core/data/data_source/intake_data_source.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/daily_nutrient_panel.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/nutrient_goals_screen.dart';
import 'package:opennutritracker/fork/display/display_prefs.dart';
import 'package:opennutritracker/fork/report/goal_standing.dart';
import 'package:opennutritracker/fork/units/amount_text.dart' show spokenUnit;
import 'package:opennutritracker/fork/units/energy_text.dart';

/// One nutrient the explorer follows.
class ExplorerNutrient {
  final String label;

  /// 'kcal' for energy, else 'g', 'mg' or 'µg'.
  final String unit;
  final double? Function(MealNutrimentsEntity n) per100;

  /// The day's own goal, when the tracked day keeps one.
  final double? Function(TrackedDayEntity d) dayGoal;

  /// Upstream's diary panel key for its DRI table, with that panel's
  /// default when the table has no row.
  final String? driKey;
  final double? fallbackGoal;

  /// A limit rather than a target: above it is the miss.
  final bool isLimit;

  /// Shown as [per100], its goal and its DRI times this: salt is the
  /// stored sodium (mg) times 2.5 / 1000, in g.
  final double scale;

  /// Decimals its amounts show with: salt's few grams need one.
  final int decimals;

  /// A goal to land near, not just reach: energy, carbs or fat over its
  /// band is over.
  final bool isBand;

  /// Energy and the macros follow a plan that may be under or over on
  /// purpose, so their bars are not marked as missed.
  bool get marksMiss => fallbackGoal != null;

  const ExplorerNutrient(
    this.label,
    this.unit,
    this.per100,
    this.dayGoal, {
    this.driKey,
    this.fallbackGoal,
    this.isLimit = false,
    this.scale = 1,
    this.decimals = 0,
    this.isBand = false,
  });

  /// Upstream's own sum (`NutrientPanelTotals`): amount times per 100 / 100.
  double? of(IntakeEntity intake) {
    final value = per100(intake.meal.nutriments);
    return value == null ? null : intake.amount * value / 100 * scale;
  }

  /// The goal [d] keeps, in the unit shown.
  double? goalOf(TrackedDayEntity d) {
    final goal = dayGoal(d);
    return goal == null ? null : goal * scale;
  }

  /// [value] as its amounts show.
  String text(double value) => value.toStringAsFixed(decimals);
}

final _energy = ExplorerNutrient(
  'Energy',
  'kcal',
  (n) => n.energyKcal100,
  (d) => d.calorieGoal,
  isBand: true,
);
final _carbs = ExplorerNutrient(
  'Carbs',
  'g',
  (n) => n.carbohydrates100,
  (d) => d.carbsGoal,
  isBand: true,
);
// Home says fat and carbs past their goal are over, so they are bands too.
final _fat = ExplorerNutrient(
  'Fat',
  'g',
  (n) => n.fat100,
  (d) => d.fatGoal,
  isBand: true,
);
final _protein = ExplorerNutrient(
  'Protein',
  'g',
  (n) => n.proteins100,
  (d) => d.proteinGoal,
);
final _others = [
  ExplorerNutrient(
    'Fibre',
    'g',
    (n) => n.fiber100,
    (d) => d.fibreGoal,
    driKey: NutrientPanelKeys.fiber,
    fallbackGoal: DailyNutrientPanel.defaultFibreRefG,
  ),
  ExplorerNutrient(
    'Sugars',
    'g',
    (n) => n.sugars100,
    (d) => d.sugarsGoal,
    fallbackGoal: DailyNutrientPanel.defaultSugarRefG,
    isLimit: true,
  ),
  ExplorerNutrient(
    'Saturated fat',
    'g',
    (n) => n.saturatedFat100,
    (d) => d.satFatGoal,
    fallbackGoal: DailyNutrientPanel.defaultSaturatedFatRefG,
    isLimit: true,
  ),
  // Salt, as labels in Europe give it, from the stored sodium (the user,
  // 2026-10-31).
  ExplorerNutrient(
    'Salt',
    'g',
    (n) => n.sodium100,
    (d) => d.sodiumGoal,
    driKey: NutrientPanelKeys.sodium,
    fallbackGoal: DailyNutrientPanel.defaultSodiumRefMg,
    isLimit: true,
    scale: 2.5 / 1000,
    decimals: 1,
  ),
  ExplorerNutrient(
    'Potassium',
    'mg',
    (n) => n.potassium100,
    (d) => d.potassiumGoal,
    driKey: NutrientPanelKeys.potassium,
    fallbackGoal: DailyNutrientPanel.defaultPotassiumRefMg,
  ),
  ExplorerNutrient(
    'Calcium',
    'mg',
    (n) => n.calcium100,
    (d) => d.calciumGoal,
    driKey: NutrientPanelKeys.calcium,
    fallbackGoal: DailyNutrientPanel.defaultCalciumRefMg,
  ),
  ExplorerNutrient(
    'Iron',
    'mg',
    (n) => n.iron100,
    (d) => d.ironGoal,
    driKey: NutrientPanelKeys.iron,
    fallbackGoal: 14, // the panel's own figure between 8 and 18
  ),
  ExplorerNutrient(
    'Magnesium',
    'mg',
    (n) => n.magnesium100,
    (d) => d.magnesiumGoal,
    driKey: NutrientPanelKeys.magnesium,
    fallbackGoal: DailyNutrientPanel.defaultMagnesiumRefMg,
  ),
  ExplorerNutrient(
    'Vitamin D',
    'µg',
    (n) => n.vitaminD100,
    (d) => d.vitaminDGoal,
    driKey: NutrientPanelKeys.vitaminD,
    fallbackGoal: DailyNutrientPanel.defaultVitaminDRefUg,
  ),
  ExplorerNutrient(
    'Vitamin B12',
    'µg',
    (n) => n.vitaminB12100,
    (d) => d.vitaminB12Goal,
    driKey: NutrientPanelKeys.vitaminB12,
    fallbackGoal: DailyNutrientPanel.defaultVitaminB12RefUg,
  ),
];

/// Energy, the macros in the user's order, and the nutrients of upstream's
/// diary panel. The same objects each time: nutrient trends compares them.
List<ExplorerNutrient> get explorerNutrients => [
  _energy,
  ...inMacroOrder(carbs: _carbs, fat: _fat, protein: _protein),
  ..._others,
];

/// A food's part of a nutrient over the range.
typedef FoodShare = ({String name, double amount});

/// A nutrient over a range of days.
class NutrientSummary {
  final ExplorerNutrient nutrient;

  /// The mean a logged day.
  final double perDay;

  /// The mean of the logged days' goals; null when there is none.
  final double? goal;

  /// Every food that supplied it, the most first.
  final List<FoodShare> foods;

  /// Foods logged in the range with no figure for it, so [perDay] is a
  /// floor (Open Food Facts often lacks the micronutrients).
  final int foodsWithout;

  /// The days in the range with anything logged, which [perDay] is over.
  final int daysLogged;

  const NutrientSummary({
    required this.nutrient,
    required this.perDay,
    required this.goal,
    required this.foods,
    required this.foodsWithout,
    required this.daysLogged,
  });

  /// [foods] less those that added none of it, as the by-food list shows.
  List<FoodShare> get foodsGiving => [
    for (final f in foods)
      if (f.amount > 0) f,
  ];
}

String _foodKey(IntakeEntity i) => i.meal.code ?? i.meal.name ?? '';

/// Each of [explorerNutrients] over [intakes]: a mean over the days with
/// something logged (an empty day is not a day of eating nothing), against
/// those days' goals in [days]. Upstream's Nutrient goals keeps a goal on
/// the day it was set, so a day keeping none takes the latest goal set in
/// [goalHistory] (all the tracked days, so the range does not change it;
/// [days] without one), else the DRI for [user]. Each intake counts on the
/// logical day the Diary lists it under, for a day starting [dayStartMinutes]
/// after midnight.
List<NutrientSummary> summarizeNutrients(
  List<IntakeEntity> intakes,
  List<TrackedDayEntity> days,
  UserEntity? user, {
  int dayStartMinutes = 0,
  List<TrackedDayEntity>? goalHistory,
}) {
  final newest = [...(goalHistory ?? days)]
    ..sort((a, b) => b.day.compareTo(a.day));
  final logged = {
    for (final i in intakes)
      DayBoundaryCalc.dayKeyOf(i.dateTime, dayStartMinutes),
  };
  final goalDays = [
    for (final d in days)
      if (logged.contains(DayBoundaryCalc.dayKeyOf(d.day, dayStartMinutes))) d,
  ];

  NutrientSummary summarize(ExplorerNutrient nutrient) {
    final byFood = <String, ({String name, double amount})>{};
    final without = <String>{};
    for (final intake in intakes) {
      final key = _foodKey(intake);
      final amount = nutrient.of(intake);
      if (amount == null) {
        without.add(key);
        continue;
      }
      final before = byFood[key]?.amount ?? 0;
      byFood[key] = (name: intake.meal.name ?? '?', amount: before + amount);
    }
    without.removeAll(byFood.keys);
    final total = byFood.values.fold<double>(0, (s, f) => s + f.amount);

    final latestSet = newest
        .map(nutrient.goalOf)
        .whereType<double>()
        .firstOrNull;
    double? fallback() => latestSet != null && nutrient.marksMiss
        ? latestSet
        : nutrient.fallbackGoal == null
        ? null
        : nutrient.scale *
              (nutrient.driKey == null
                  ? nutrient.fallbackGoal!
                  : DailyNutrientPanel.defaultReferenceFor(
                      nutrient.driKey!,
                      user,
                      nutrient.fallbackGoal!,
                    ));
    final goals = [
      for (final d in goalDays) nutrient.goalOf(d) ?? fallback(),
    ].whereType<double>().toList();
    final goal = goals.isNotEmpty
        ? goals.reduce((a, b) => a + b) / goals.length
        : fallback();

    return NutrientSummary(
      nutrient: nutrient,
      perDay: logged.isEmpty ? 0 : total / logged.length,
      goal: goal,
      foods: byFood.values.toList()
        ..sort((a, b) => b.amount.compareTo(a.amount)),
      foodsWithout: without.length,
      daysLogged: logged.length,
    );
  }

  return [for (final n in explorerNutrients) summarize(n)];
}

/// The intakes from [first] to [last], both whole logical days.
typedef IntakeLoader =
    Future<List<IntakeEntity>> Function(DateTime first, DateTime last);

/// Every intake from [first] to [last], as the Diary days them.
Future<List<IntakeEntity>> intakesBetween(DateTime first, DateTime last) async {
  final offset = await dayStartMinutes();
  String key(DateTime d) =>
      DayBoundaryCalc.dayKeyOf(DateTime(d.year, d.month, d.day), offset);
  final from = key(first);
  final to = key(last);
  return [
    for (final dbo in await locator<IntakeDataSource>().getAllIntakes())
      if (DayBoundaryCalc.dayKeyOf(dbo.dateTime, offset) case final day
          when day.compareTo(from) >= 0 && day.compareTo(to) <= 0)
        IntakeEntity.fromIntakeDBO(dbo),
  ];
}

/// The range's end for a tracked-day read: a row from the Diary is labelled
/// at UTC midnight, later than local midnight east of Greenwich, so the end
/// takes in the whole of [day].
DateTime endOfDay(DateTime day) =>
    DateTime(day.year, day.month, day.day, 23, 59, 59);

/// Every tracked day, for the latest goal set; null without a database, in
/// widget tests.
Future<List<TrackedDayEntity>?> allTrackedDays() async {
  try {
    return [
      for (final dbo
          in await locator<TrackedDayRepository>().getAllTrackedDaysDBO())
        TrackedDayEntity.fromTrackedDayDBO(dbo),
    ];
  } catch (_) {
    return null;
  }
}

Future<int> dayStartMinutes() async => locator.isRegistered<GetConfigUsecase>()
    ? (await locator<GetConfigUsecase>().getConfig()).dayStartOffsetTotalMinutes
    : 0;

Future<UserEntity?> loadUser() async {
  try {
    return await locator<GetUserUsecase>().getUserData();
  } catch (_) {
    return null;
  }
}

/// MacroFactor's nutrient explorer, from the weekly report: each nutrient's
/// mean a logged day over the Trends range against its goal; a nutrient
/// opens the foods it came from.
class NutrientExplorerScreen extends StatefulWidget {
  final List<TrackedDayEntity> days;
  final DateTime first;
  final DateTime last;
  final IntakeLoader? load;
  final Future<UserEntity?> Function() user;
  final Future<List<TrackedDayEntity>?> Function() goalHistory;

  /// Opens upstream's Nutrient goals and returns the range's tracked days
  /// read again after it closes.
  final Future<List<TrackedDayEntity>?> Function(
    BuildContext context,
    DateTime first,
    DateTime last,
  )
  editGoals;

  const NutrientExplorerScreen({
    super.key,
    required this.days,
    required this.first,
    required this.last,
    this.load,
    this.user = loadUser,
    this.goalHistory = allTrackedDays,
    this.editGoals = _openNutrientGoals,
  });

  static Future<List<TrackedDayEntity>?> _openNutrientGoals(
    BuildContext context,
    DateTime first,
    DateTime last,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => NutrientGoalsScreen(
          settingsBloc: locator(),
          profileBloc: locator(),
          diaryBloc: locator(),
          calendarDayBloc: locator(),
          homeBloc: locator(),
        ),
      ),
    );
    // today's row with its shown targets, as the report read it (D83)
    return locator<GetTrackedDayUsecase>().getTrackedDaysByRange(
      first,
      endOfDay(last),
    );
  }

  @override
  State<NutrientExplorerScreen> createState() => _NutrientExplorerScreenState();
}

class _NutrientExplorerScreenState extends State<NutrientExplorerScreen> {
  late List<TrackedDayEntity> _days = widget.days;
  late Future<List<NutrientSummary>> _summaries = _summarize();

  Future<List<NutrientSummary>> _summarize() async => summarizeNutrients(
    await (widget.load ?? intakesBetween)(widget.first, widget.last),
    _days,
    await widget.user(),
    dayStartMinutes: await dayStartMinutes(),
    goalHistory: await widget.goalHistory(),
  );

  Future<void> _editGoals() async {
    final days = await widget.editGoals(context, widget.first, widget.last);
    if (days == null || !mounted) return;
    setState(() {
      _days = days;
      _summaries = _summarize();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Nutrients'),
      actions: [
        TextButton(
          key: const ValueKey('nutrient-goals'),
          onPressed: _editGoals,
          child: const Text('Edit goals'),
        ),
      ],
    ),
    body: FutureBuilder<List<NutrientSummary>>(
      future: _summaries,
      builder: (context, snapshot) {
        final all = snapshot.data;
        if (all == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (all.first.foods.isEmpty) {
          return const Center(child: Text('Nothing logged in this range.'));
        }
        return ListView(
          children: [
            _RangeLine(widget.first, widget.last, all.first.daysLogged),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                'Daily average on logged days. $goalStandingKey',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            for (final s in all) _NutrientTile(s, widget.first, widget.last),
          ],
        );
      },
    ),
  );
}

/// The row's name: salt says where it comes from, as the editor and the
/// Nutrients list call it Sodium.
String goalRowLabel(ExplorerNutrient n) =>
    n.driKey == NutrientPanelKeys.sodium ? '${n.label} (from sodium)' : n.label;

String _amount(BuildContext context, ExplorerNutrient n, double value) =>
    n.unit == 'kcal'
    ? energyText(context, value)
    : '${value < 10 ? value.toStringAsFixed(1) : value.round()} ${n.unit}';

/// [_amount] as a screen reader should say it: "12.0 micrograms" (A5).
String _spokenAmount(BuildContext context, ExplorerNutrient n, double value) {
  final text = _amount(context, n, value);
  final cut = text.lastIndexOf(' ');
  return '${text.substring(0, cut)} ${spokenUnit(text.substring(cut + 1))}';
}

/// The dated range a page averages over, under its title.
class _RangeLine extends StatelessWidget {
  final DateTime first;
  final DateTime last;
  final int logged;

  const _RangeLine(this.first, this.last, this.logged);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    child: Text(
      nutrientRangeLine(
        first,
        last,
        logged,
        locale: Localizations.localeOf(context).toLanguageTag(),
      ),
      style: Theme.of(context).textTheme.bodyMedium,
    ),
  );
}

class _NutrientTile extends StatelessWidget {
  final NutrientSummary summary;
  final DateTime first;
  final DateTime last;

  const _NutrientTile(this.summary, this.first, this.last);

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final n = s.nutrient;
    final goal = s.goal;
    final share = goal == null || goal == 0 ? null : s.perDay / goal;
    final palette = paletteOf(context);
    final standing = goalStanding(
      isLimit: n.isLimit,
      perDay: s.perDay,
      goal: goal,
      isBand: n.isBand,
    );
    final color = goalStandingColor(
      standing,
      palette,
      Theme.of(context).colorScheme,
    );
    final word = goalStandingWord(
      standing,
      isLimit: n.isLimit,
      isBand: n.isBand,
    );
    final foods = s.foodsGiving;
    return ListTile(
      key: ValueKey('nutrient-${n.label}'),
      // The share sits in the title row, not trailing: a wider trailing
      // narrowed that row's bar, so a full bar stopped short of the others.
      title: Row(
        children: [
          Expanded(child: Text(goalRowLabel(n))),
          if (share != null) Text('${(share * 100).round()}%'),
          // In the title row too, so a row that opens its foods keeps its bar
          // as wide as one that doesn't.
          if (foods.isNotEmpty)
            const Icon(Icons.chevron_right_rounded, key: ValueKey('opens')),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              '${_amount(context, n, s.perDay)} a day',
              if (goal != null)
                '${n.isLimit ? 'limit' : 'goal'} ${_amount(context, n, goal)}',
              ?word,
            ].join(' · '),
            semanticsLabel: [
              '${_spokenAmount(context, n, s.perDay)} a day',
              if (goal != null)
                '${n.isLimit ? 'limit' : 'goal'} '
                    '${_spokenAmount(context, n, goal)}',
              ?word,
            ].join(', '),
          ),
          if (share != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              // The row's text says the amount and goal; the bar's own value
              // would be read first.
              child: ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: share.clamp(0.0, 1.0),
                  color: color,
                  backgroundColor: palette.surfaceMuted,
                ),
              ),
            ),
          if (s.foodsWithout > 0)
            Text(
              '${s.foodsWithout} food${s.foodsWithout == 1 ? '' : 's'} '
              'without a figure',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
      onTap: foods.isEmpty
          ? null
          : () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => _FoodsScreen(s, first, last),
              ),
            ),
    );
  }
}

/// [label] inside a sentence: only its first letter lowers ("vitamin D").
String _inLine(String label) => label[0].toLowerCase() + label.substring(1);

class _FoodsScreen extends StatelessWidget {
  final NutrientSummary summary;
  final DateTime first;
  final DateTime last;

  const _FoodsScreen(this.summary, this.first, this.last);

  @override
  Widget build(BuildContext context) {
    final n = summary.nutrient;
    final label = goalRowLabel(n);
    final total = summary.foods.fold<double>(0, (s, f) => s + f.amount);
    final foods = summary.foodsGiving;
    final days = summary.daysLogged;
    return Scaffold(
      appBar: AppBar(title: Text('$label by food')),
      body: ListView(
        children: [
          _RangeLine(first, last, summary.daysLogged),
          for (final f in foods)
            ListTile(
              title: Text(f.name),
              // Over the days logged, as the explorer's "a day", so the
              // foods add up to its figure.
              subtitle: Text(
                [
                  '${_amount(context, n, days == 0 ? 0 : f.amount / days)} '
                      'a day',
                  if (total > 0)
                    '${(f.amount / total * 100).round()}% of the '
                        '${_inLine(label)} logged',
                ].join(' · '),
                semanticsLabel: [
                  '${_spokenAmount(context, n, days == 0 ? 0 : f.amount / days)} '
                      'a day',
                  if (total > 0)
                    '${(f.amount / total * 100).round()}% of the '
                        '${_inLine(label)} logged',
                ].join(', '),
              ),
            ),
        ],
      ),
    );
  }
}
