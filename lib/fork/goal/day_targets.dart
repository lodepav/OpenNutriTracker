import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_macro_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';
import 'package:opennutritracker/core/utils/calc/macro_calc.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/fork/adaptive/adaptive_service.dart'
    show forkOverageFatShare;
import 'package:opennutritracker/fork/goal/carbs_after_overages.dart';

final _log = Logger('DayTargets');

/// Whether [usecase] is the app's own, the active profile's: one a test or
/// another profile's scope builds keeps upstream's behaviour.
bool _isApps<T extends Object>(T usecase) =>
    locator.isRegistered<T>() && identical(locator<T>(), usecase);

/// A day's energy and macro targets.
typedef DayTargets = ({double kcal, double carbs, double fat, double protein});

/// The targets every page shows for a day (D83): today's are its [planned]
/// ones with carbs, and on a bulk fat, lowered by the [protein] and [fat]
/// eaten past their targets (D71, D72); any other day's are its planned.
DayTargets dayTargets({
  required DayTargets planned,
  required bool isToday,
  required double protein,
  required double fat,
  double fatShare = 0,
}) {
  if (!isToday) return planned;
  final after = macroGoalsAfterOverages(
    carbsGoal: planned.carbs,
    fatGoal: planned.fat,
    protein: protein,
    proteinGoal: planned.protein,
    fat: fat,
    fatShare: fatShare,
  );
  return (
    kcal: planned.kcal,
    carbs: after.carbs,
    fat: after.fat,
    protein: planned.protein,
  );
}

/// Today's planned targets: the live kcal goal and the user's split of it
/// (percentages, fixed grams or macro program). The locator's use cases
/// unless given.
Future<DayTargets> plannedTodayTargets({
  GetKcalGoalUsecase? kcalGoal,
  GetMacroGoalUsecase? macroGoal,
  UserEntity? user,
}) async {
  final macros = macroGoal ?? locator<GetMacroGoalUsecase>();
  final kcal = await (kcalGoal ?? locator<GetKcalGoalUsecase>()).getKcalGoal(
    userEntity: user,
  );
  return (
    kcal: kcal,
    carbs: await macros.getCarbsGoal(kcal),
    fat: await macros.getFatsGoal(kcal),
    protein: await macros.getProteinsGoal(kcal),
  );
}

/// Seam S617: [rows], read through [from], as pages show them. Logical
/// today's row gets [dayTargets] for today in place of its stored goals,
/// which can lag behind a weight, check-in or body-fat change; other rows
/// are as stored. Unreadable, they stay as stored.
Future<List<TrackedDayEntity>> forkShownTrackedDays(
  GetTrackedDayUsecase from,
  List<TrackedDayEntity> rows,
) async {
  if (rows.isEmpty || !_isApps(from)) return rows;
  try {
    final config = await locator<GetConfigUsecase>().getConfig();
    final today = DayBoundaryCalc.currentLogicalDayMinutes(
      config.dayStartOffsetTotalMinutes,
    );
    bool isToday(DateTime d) =>
        d.year == today.year && d.month == today.month && d.day == today.day;
    if (!rows.any((r) => isToday(r.day))) return rows;
    final planned = await plannedTodayTargets();
    final fatShare = await forkOverageFatShare();
    return [
      for (final row in rows)
        isToday(row.day) ? _withTargets(row, planned, fatShare) : row,
    ];
  } catch (e) {
    _log.warning('Today\'s targets unreadable, showing the stored ones: $e');
    return rows;
  }
}

TrackedDayEntity _withTargets(
  TrackedDayEntity row,
  DayTargets planned,
  double fatShare,
) {
  final shown = dayTargets(
    planned: planned,
    isToday: true,
    protein: row.proteinTracked ?? 0,
    fat: row.fatTracked ?? 0,
    fatShare: fatShare,
  );
  return TrackedDayEntity(
    day: row.day,
    calorieGoal: shown.kcal,
    caloriesTracked: row.caloriesTracked,
    carbsGoal: shown.carbs,
    carbsTracked: row.carbsTracked,
    fatGoal: shown.fat,
    fatTracked: row.fatTracked,
    proteinGoal: shown.protein,
    proteinTracked: row.proteinTracked,
    fibreGoal: row.fibreGoal,
    satFatGoal: row.satFatGoal,
    sugarsGoal: row.sugarsGoal,
    sodiumGoal: row.sodiumGoal,
    calciumGoal: row.calciumGoal,
    ironGoal: row.ironGoal,
    potassiumGoal: row.potassiumGoal,
    vitaminDGoal: row.vitaminDGoal,
    vitaminB12Goal: row.vitaminB12Goal,
    magnesiumGoal: row.magnesiumGoal,
  );
}

/// Seam S619: writes [planned] into [day]'s stored row through [via]'s
/// repository, when there is a row and it differs, so the row a day leaves
/// behind holds the targets shown on it. Under the tracked-day lock, as
/// the row's totals are written too.
Future<void> forkStoreTodayTargets(
  AddTrackedDayUsecase via,
  DateTime day,
  DayTargets planned,
) async {
  if (!_isApps(via)) return;
  try {
    final repository = locator<TrackedDayRepository>();
    await withTrackedDayLockOnProfile(() async {
      final row = await repository.getTrackedDay(day);
      if (row == null) return;
      bool differs(double? stored, double value) =>
          stored == null || (stored - value).abs() > 1e-6;
      if (!differs(row.calorieGoal, planned.kcal) &&
          !differs(row.carbsGoal, planned.carbs) &&
          !differs(row.fatGoal, planned.fat) &&
          !differs(row.proteinGoal, planned.protein)) {
        return;
      }
      await repository.updateDayCalorieGoal(day, planned.kcal);
      await repository.updateDayMacroGoal(
        day,
        carbGoal: planned.carbs,
        fatGoal: planned.fat,
        proteinGoal: planned.protein,
      );
    });
  } catch (e) {
    _log.warning('Today\'s targets not stored: $e');
  }
}

/// Seam S618: the macro goals an activity moves [day]'s row by, through
/// [from], as the user's split of the energy instead of upstream's
/// 60/25/15. [carbs],
/// [fat] and [protein] are upstream's split of the activity's energy, so
/// they add up to it; [raised] when the row's kcal goal went up by it,
/// else down. The row's kcal goal has already moved. Unreadable, upstream's
/// split stands.
Future<({double? carbs, double? fat, double? protein})> forkActivityMacros(
  AddTrackedDayUsecase from,
  DateTime day, {
  required double? carbs,
  required double? fat,
  required double? protein,
  required bool raised,
  required TrackedDayRepository repository,
}) async {
  final upstream = (carbs: carbs, fat: fat, protein: protein);
  if (!_isApps(from)) return upstream;
  try {
    final row = await repository.getTrackedDay(day);
    if (row == null) return upstream;
    final energy =
        (carbs ?? 0) * MacroCalc.carbsKcalPerGram +
        (fat ?? 0) * MacroCalc.fatKcalPerGram +
        (protein ?? 0) * MacroCalc.proteinKcalPerGram;
    final after = row.calorieGoal;
    final before = raised ? after - energy : after + energy;
    final macros = locator<GetMacroGoalUsecase>();
    Future<double> moved(Future<double> Function(double) goal) async {
      final change = await goal(after) - await goal(before);
      return raised ? change : -change;
    }

    return (
      carbs: await moved(macros.getCarbsGoal),
      fat: await moved(macros.getFatsGoal),
      protein: await moved(macros.getProteinsGoal),
    );
  } catch (e) {
    _log.warning('Activity\'s macro split unreadable, using 60/25/15: $e');
    return upstream;
  }
}
