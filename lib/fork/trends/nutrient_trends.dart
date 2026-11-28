import 'package:flutter/material.dart';
import 'package:opennutritracker/fork/display/contrast.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/trends/presentation/bloc/trends_bloc.dart';
import 'package:opennutritracker/fork/report/nutrient_explorer.dart';
import 'package:opennutritracker/fork/trends/detail_stats.dart';
import 'package:opennutritracker/fork/trends/detail_widgets.dart';
import 'package:opennutritracker/fork/trends/trend_stats.dart';
import 'package:opennutritracker/fork/trends/trends_widgets.dart';

/// The micronutrients Trends gives a tile and a page, by their names in
/// [explorerNutrients].
const microLabels = {
  TrendMetric.fibre: 'Fibre',
  TrendMetric.sugars: 'Sugars',
  TrendMetric.sodium: 'Salt',
};

ExplorerNutrient microNutrient(TrendMetric m) =>
    explorerNutrients.firstWhere((n) => n.label == microLabels[m]);

/// The window's intakes, with what reads them as the Diary does, and
/// their summaries over the tracked days they were loaded for.
typedef MicroData = ({
  List<IntakeEntity> intakes,
  int dayStartMinutes,
  UserEntity? user,
  List<TrackedDayEntity>? goalHistory,
  List<NutrientSummary>? summaries,
});

/// [dates]' intakes through [load]; null without a database, in widget
/// tests. Given the tracked [days], their summaries are worked out here,
/// once, rather than on each build.
Future<MicroData?> loadMicros(
  IntakeLoader load,
  List<DateTime> dates, {
  List<TrackedDayEntity>? days,
}) async {
  if (dates.isEmpty) return null;
  try {
    final intakes = await load(dates.first, dates.last);
    final start = await dayStartMinutes();
    final user = await loadUser();
    final goalHistory = await allTrackedDays();
    return (
      intakes: intakes,
      dayStartMinutes: start,
      user: user,
      goalHistory: goalHistory,
      summaries: days == null
          ? null
          : summarizeMicros(
              intakes,
              days,
              user,
              dayStartMinutes: start,
              goalHistory: goalHistory,
            ),
    );
  } catch (_) {
    return null;
  }
}

/// What works out the micro summaries; tests count its runs.
@visibleForTesting
var summarizeMicros = summarizeNutrients;

/// [m] each day of [dates], and its summary over them: the goal or limit,
/// and the foods it came from; [data]'s own summaries when it has them,
/// which are over [days].
({DaySeries series, NutrientSummary summary}) microOf(
  MicroData data,
  List<TrackedDayEntity> days,
  List<DateTime> dates,
  TrendMetric m,
) {
  final nutrient = microNutrient(m);
  return (
    series: nutrientByDay(
      data.intakes,
      dates,
      nutrient,
      dayStartMinutes: data.dayStartMinutes,
    ),
    summary:
        (data.summaries ??
                summarizeMicros(
                  data.intakes,
                  days,
                  data.user,
                  dayStartMinutes: data.dayStartMinutes,
                  goalHistory: data.goalHistory,
                ))
            .firstWhere((s) => s.nutrient == nutrient),
  );
}

/// The average a tile and a page show: the explorer's mean a logged day, so
/// the three agree; null while nothing logged has a figure.
double? microMean(({DaySeries series, NutrientSummary summary}) micro) =>
    micro.series.any((v) => v != null) ? micro.summary.perDay : null;

/// The foods a page lists before "Show all".
const microTopFoods = 5;

/// A micronutrient's page: its average against the goal or limit, the
/// range, each day's bar, how the days went, and the foods it came from.
class MicroDetail extends StatefulWidget {
  final TrendMetric metric;
  final TrendsLoaded state;
  final List<DateTime> dates;
  final Widget pills;
  final IntakeLoader load;

  const MicroDetail({
    super.key,
    required this.metric,
    required this.state,
    required this.dates,
    required this.pills,
    required this.load,
  });

  @override
  State<MicroDetail> createState() => _MicroDetailState();
}

class _MicroDetailState extends State<MicroDetail> {
  late Future<MicroData?> _data = _load();

  Future<MicroData?> _load() =>
      loadMicros(widget.load, widget.dates, days: widget.state.days);
  var _allFoods = false;

  @override
  void didUpdateWidget(MicroDetail old) {
    super.didUpdateWidget(old);
    if (old.dates.first != widget.dates.first || old.state != widget.state) {
      _data = _load();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _data,
    builder: (context, snapshot) {
      const gap = SizedBox(height: Dimens.spacing16);
      final palette = paletteOf(context);
      final muted = Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(color: palette.textMuted);
      final nutrient = microNutrient(widget.metric);
      final unit = nutrient.unit;
      final data = snapshot.data;
      final micro = data == null
          ? null
          : microOf(data, widget.state.days, widget.dates, widget.metric);
      final series = micro?.series ?? [for (final _ in widget.dates) null];
      final mean = micro == null ? null : microMean(micro);
      final goal = micro?.summary.goal;
      final known = series.whereType<double>().toList();
      // Today is not over yet, so it is not counted as met or short.
      final counted = [
        for (final (i, v) in series.indexed)
          if (v != null && widget.dates[i] != widget.state.logicalToday) v,
      ];
      final good = goal == null || counted.isEmpty
          ? null
          : counted
                .where((v) => nutrient.isLimit ? v <= goal : v >= goal)
                .length;
      final locale = Localizations.localeOf(context).toLanguageTag();
      ({double v, DateTime on})? high;
      for (final (i, v) in series.indexed) {
        if (v != null && (high == null || v > high.v)) {
          high = (v: v, on: widget.dates[i]);
        }
      }
      final foods = micro?.summary.foods ?? const [];
      final without = micro?.summary.foodsWithout ?? 0;
      final shown = _allFoods ? foods : foods.take(microTopFoods).toList();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatHeader(
            stats: [
              (
                label: 'Average',
                value: mean == null ? '–' : nutrient.text(mean),
                unit: unit,
              ),
              (
                label: nutrient.isLimit ? 'Limit' : 'Goal',
                value: goal == null ? '–' : nutrient.text(goal),
                unit: unit,
              ),
              (
                label: nutrient.isLimit ? 'Under it' : 'Met',
                value: good == null ? '–' : '$good',
                unit: counted.isEmpty ? '' : 'of ${days(counted.length)}',
              ),
            ],
          ),
          // The header's third has no room for "finished": said under it.
          if (good != null && counted.length < known.length) ...[
            const SizedBox(height: Dimens.spacing4),
            Text(
              'Counted over ${finishedDays(counted.length)}; today is not '
              'over yet.',
              style: muted,
            ),
          ],
          gap,
          widget.pills,
          gap,
          AppCard(
            padding: const EdgeInsets.all(Dimens.spacing16),
            child: DailyBarChart(
              values: series,
              dates: widget.dates,
              today: widget.state.logicalToday,
              color: chartAccent(context),
              goal: goal,
              goalLabel: nutrient.isLimit ? 'Limit' : 'Goal',
              unit: unit,
              format: nutrient.text,
              label: '${nutrient.label} chart',
            ),
          ),
          if (snapshot.connectionState == ConnectionState.done &&
              known.isEmpty) ...[
            const SizedBox(height: Dimens.spacing8),
            Text(
              'Nothing logged in this range has a figure for '
              '${nutrient.label.toLowerCase()}.',
              style: muted,
            ),
          ],
          if (known.isNotEmpty) ...[
            trendSection(context, 'How the days went'),
            TrendRows(
              rows: [
                if (good != null)
                  (
                    label: nutrient.isLimit
                        ? 'Over the limit'
                        : 'Short of the goal',
                    value: days(counted.length - good),
                  ),
                if (high != null)
                  (
                    label: 'Highest',
                    value: dayValueText(
                      '${nutrient.text(high.v)} $unit',
                      high.on,
                      today: widget.state.logicalToday,
                      locale: locale,
                    ),
                  ),
              ],
            ),
          ],
          if (foods.isNotEmpty) ...[
            trendSection(context, 'Where it came from'),
            TrendRows(
              rows: [
                for (final f in shown)
                  (label: f.name, value: '${nutrient.text(f.amount)} $unit'),
              ],
            ),
            if (foods.length > microTopFoods)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => setState(() => _allFoods = !_allFoods),
                  child: Text(
                    _allFoods ? 'Show fewer' : 'Show all ${foods.length}',
                  ),
                ),
              ),
          ],
          if (without > 0) ...[
            const SizedBox(height: Dimens.spacing8),
            Text(
              without == 1
                  ? '1 food logged here has no figure for '
                        '${nutrient.label.toLowerCase()}, so the real amount '
                        'may be higher.'
                  : '$without foods logged here have no figure for '
                        '${nutrient.label.toLowerCase()}, so the real amount '
                        'may be higher.',
              style: muted,
            ),
          ],
        ],
      );
    },
  );
}
