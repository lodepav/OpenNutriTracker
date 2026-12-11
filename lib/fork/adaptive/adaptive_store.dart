import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/fork/adaptive/auto_check_in.dart';
import 'package:opennutritracker/fork/adaptive/expenditure.dart';
import 'package:opennutritracker/fork/display/display_prefs.dart';
import 'package:opennutritracker/fork/health/steps.dart';
import 'package:opennutritracker/fork/layout/layout_store.dart';
import 'package:opennutritracker/fork/adaptive/macro_program.dart';

/// Fixed daily macros in grams; their energy is the fixed target.
class FixedMacros {
  final double proteinG;
  final double carbsG;
  final double fatG;

  const FixedMacros({
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
  });

  /// Atwater's 4, 4 and 9 kcal per gram.
  double get kcal => 4 * proteinG + 4 * carbsG + 9 * fatG;

  Map<String, double> toJson() => {
    'proteinG': proteinG,
    'carbsG': carbsG,
    'fatG': fatG,
  };

  static FixedMacros fromJson(Map<dynamic, dynamic> json) => FixedMacros(
    proteinG: (json['proteinG'] as num).toDouble(),
    carbsG: (json['carbsG'] as num).toDouble(),
    fatG: (json['fatG'] as num).toDouble(),
  );
}

/// How counted activity reaches the adaptive target (D17): not at all,
/// as the past week's mean at each check-in, or each day as it happens.
enum ActivityMode {
  off('Off'),
  weekly('Weekly'),
  daily('Each day');

  final String label;

  const ActivityMode(this.label);
}

/// The two D13 switches, the 28-day window for users with a menstrual
/// cycle (fork/research/phase3-simulation.md), the fixed target (upstream
/// #671), the per-weekday shift of the target, and the expenditure and
/// check-in settings (D17).
class AdaptiveSettings {
  /// Smoothed trend on the weight chart instead of the 7-day average.
  final bool smoothedTrend;

  /// The weekly check-in's target instead of upstream's formula.
  final bool adaptiveTarget;
  final bool cycleWindow;

  /// A target typed by the user instead of either; it wins over
  /// [adaptiveTarget] (the settings dialog keeps one of them on).
  final bool fixedTarget;
  final double fixedKcal;

  /// When set, the fixed target is their energy and the macro goals are
  /// these grams rather than upstream's percentages.
  final FixedMacros? fixedMacros;

  /// kcal added to the target on each weekday, Monday first.
  final List<double> weekdayOffsets;

  /// Macro goals from protein per kg and a diet style, in place of
  /// upstream's percentages; the fixed target's own grams win over it.
  final MacroProgram? macroProgram;

  final Responsiveness responsiveness;

  /// Activity counted into the estimate and the target: steps from the
  /// health store, logged workouts (imported ones too) at
  /// [workoutSharePct] of their calories, null for the share suggested
  /// from body composition.
  final ActivityMode activityMode;
  final bool countSteps;
  final bool countWorkouts;
  final double? workoutSharePct;

  /// The weekday check-ins fall on, Monday 1; null for a week after the
  /// last.
  final int? checkInWeekday;

  /// The most a check-in moves the target, kcal/day; null for no limit.
  final double? maxCheckInChangeKcal;

  /// A due check-in is accepted as proposed, without asking.
  final bool autoAcceptCheckIn;

  /// Every kg of change counted at [commonKcalPerKg], as most apps do,
  /// instead of from body composition (D19).
  final bool flatEnergy;

  /// The flat energy's kcal per kg.
  static const commonKcalPerKg = 7700.0;

  static const noOffsets = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0];

  const AdaptiveSettings({
    this.smoothedTrend = false,
    this.adaptiveTarget = false,
    this.cycleWindow = false,
    this.fixedTarget = false,
    this.fixedKcal = 2000,
    this.fixedMacros,
    this.weekdayOffsets = noOffsets,
    this.macroProgram,
    this.responsiveness = Responsiveness.standard,
    this.activityMode = ActivityMode.off,
    this.countSteps = true,
    this.countWorkouts = true,
    this.workoutSharePct,
    this.checkInWeekday,
    this.maxCheckInChangeKcal = defaultMaxCheckInChangeKcal,
    this.autoAcceptCheckIn = false,
    this.flatEnergy = false,
  });

  /// Ours, after MacroFactor's "a stall worth −500 gives −200 to −300".
  static const defaultMaxCheckInChangeKcal = 200.0;

  /// The estimator's weights for the chosen responsiveness and window.
  ExpenditureSettings get expenditure => ExpenditureSettings.of(
    responsiveness,
    cycleWindow: cycleWindow,
    kcalPerKg: flatEnergy ? commonKcalPerKg : null,
  );

  /// The settings an accepted target is built under, beyond the goal:
  /// what activity it holds and the kcal per kg. A target accepted under
  /// others no longer fits, so a change makes a check-in due (D20).
  String get targetBasis => [
    'activity=${activityMode.name}',
    if (activityMode != ActivityMode.off) ...[
      'steps=$countSteps',
      'workouts=$countWorkouts',
    ],
    'flat=$flatEnergy',
  ].join(';');

  /// The fixed target's daily energy before the weekday shift.
  double get fixedTargetKcal => switch (fixedMacros) {
    final macros? when macros.kcal > 0 => macros.kcal,
    _ => fixedKcal,
  };

  AdaptiveSettings copyWith({
    bool? smoothedTrend,
    bool? adaptiveTarget,
    bool? cycleWindow,
    bool? fixedTarget,
    double? fixedKcal,
    FixedMacros? Function()? fixedMacros,
    List<double>? weekdayOffsets,
    MacroProgram? Function()? macroProgram,
    Responsiveness? responsiveness,
    ActivityMode? activityMode,
    bool? countSteps,
    bool? countWorkouts,
    double? Function()? workoutSharePct,
    int? Function()? checkInWeekday,
    double? Function()? maxCheckInChangeKcal,
    bool? autoAcceptCheckIn,
    bool? flatEnergy,
  }) => AdaptiveSettings(
    smoothedTrend: smoothedTrend ?? this.smoothedTrend,
    adaptiveTarget: adaptiveTarget ?? this.adaptiveTarget,
    cycleWindow: cycleWindow ?? this.cycleWindow,
    fixedTarget: fixedTarget ?? this.fixedTarget,
    fixedKcal: fixedKcal ?? this.fixedKcal,
    fixedMacros: fixedMacros == null ? this.fixedMacros : fixedMacros(),
    weekdayOffsets: weekdayOffsets ?? this.weekdayOffsets,
    macroProgram: macroProgram == null ? this.macroProgram : macroProgram(),
    responsiveness: responsiveness ?? this.responsiveness,
    activityMode: activityMode ?? this.activityMode,
    countSteps: countSteps ?? this.countSteps,
    countWorkouts: countWorkouts ?? this.countWorkouts,
    workoutSharePct: workoutSharePct == null
        ? this.workoutSharePct
        : workoutSharePct(),
    checkInWeekday: checkInWeekday == null
        ? this.checkInWeekday
        : checkInWeekday(),
    maxCheckInChangeKcal: maxCheckInChangeKcal == null
        ? this.maxCheckInChangeKcal
        : maxCheckInChangeKcal(),
    autoAcceptCheckIn: autoAcceptCheckIn ?? this.autoAcceptCheckIn,
    flatEnergy: flatEnergy ?? this.flatEnergy,
  );

  /// As kept in the box and in `fork_adaptive.json`.
  Map<String, Object?> toJson() => {
    'smoothedTrend': smoothedTrend,
    'adaptiveTarget': adaptiveTarget,
    'cycleWindow': cycleWindow,
    'fixedTarget': fixedTarget,
    'fixedKcal': fixedKcal,
    'fixedMacros': fixedMacros?.toJson(),
    'weekdayOffsets': weekdayOffsets,
    'macroProgram': macroProgram?.toJson(),
    'responsiveness': responsiveness.name,
    'activityMode': activityMode.name,
    'countSteps': countSteps,
    'countWorkouts': countWorkouts,
    'workoutSharePct': workoutSharePct,
    'checkInWeekday': checkInWeekday,
    'maxCheckInChangeKcal': maxCheckInChangeKcal,
    'autoAcceptCheckIn': autoAcceptCheckIn,
    'flatEnergy': flatEnergy,
  };

  /// Throws on a value of the wrong type; a missing key (an older box or
  /// backup) takes the default.
  static AdaptiveSettings fromJson(Map<dynamic, dynamic> json) {
    final offsets = json['weekdayOffsets'] as List?;
    if (offsets != null && offsets.length != 7) {
      throw const FormatException('weekdayOffsets needs 7 days');
    }
    final macros = json['fixedMacros'] as Map?;
    final program = json['macroProgram'] as Map?;
    final weekday = json['checkInWeekday'] as int?;
    if (weekday != null && (weekday < 1 || weekday > 7)) {
      throw FormatException('checkInWeekday out of range', weekday);
    }
    return AdaptiveSettings(
      smoothedTrend: json['smoothedTrend'] as bool? ?? false,
      adaptiveTarget: json['adaptiveTarget'] as bool? ?? false,
      cycleWindow: json['cycleWindow'] as bool? ?? false,
      fixedTarget: json['fixedTarget'] as bool? ?? false,
      fixedKcal: (json['fixedKcal'] as num?)?.toDouble() ?? 2000,
      fixedMacros: macros == null ? null : FixedMacros.fromJson(macros),
      weekdayOffsets: offsets == null
          ? noOffsets
          : [for (final o in offsets) (o as num).toDouble()],
      macroProgram: program == null ? null : MacroProgram.fromJson(program),
      responsiveness: Responsiveness.values.byName(
        json['responsiveness'] as String? ?? Responsiveness.standard.name,
      ),
      activityMode: ActivityMode.values.byName(
        json['activityMode'] as String? ?? ActivityMode.off.name,
      ),
      countSteps: json['countSteps'] as bool? ?? true,
      countWorkouts: json['countWorkouts'] as bool? ?? true,
      workoutSharePct: (json['workoutSharePct'] as num?)?.toDouble(),
      checkInWeekday: weekday,
      // A key kept as null is "no limit"; a missing one is the default.
      maxCheckInChangeKcal: json.containsKey('maxCheckInChangeKcal')
          ? (json['maxCheckInChangeKcal'] as num?)?.toDouble()
          : defaultMaxCheckInChangeKcal,
      autoAcceptCheckIn: json['autoAcceptCheckIn'] as bool? ?? false,
      flatEnergy: json['flatEnergy'] as bool? ?? false,
    );
  }
}

/// One check-in as accepted: kept so the next one knows where the target
/// stands, and as the history phase 2's backup must carry.
class CheckInRecord {
  final DateTime date;
  final double expenditureKcal;
  final double proposedKcal;
  final double acceptedKcal;

  /// The week's counted activity in [acceptedKcal] (D17's weekly mode); 0
  /// otherwise.
  final double activityKcal;

  /// The estimate the target was built on, which the next check-in's cap
  /// holds to (D18); for an older record, the expenditure less activity.
  final double baseKcal;

  /// The goal the target was set for; null pace for an older record, which
  /// no goal change makes due.
  final double? goalRateKgPerWeek;
  final double? targetWeightKg;

  /// [AdaptiveSettings.targetBasis] when accepted; null for an older
  /// record, which no settings change makes due.
  final String? basis;

  const CheckInRecord({
    required this.date,
    required this.expenditureKcal,
    required this.proposedKcal,
    required this.acceptedKcal,
    this.activityKcal = 0,
    double? baseKcal,
    this.goalRateKgPerWeek,
    this.targetWeightKg,
    this.basis,
  }) : baseKcal = baseKcal ?? expenditureKcal - activityKcal;

  /// Whether a target accepted under [settings] would be built otherwise.
  bool basisChanged(AdaptiveSettings settings) =>
      basis != null && basis != settings.targetBasis;

  /// Whether a goal of [rateKgPerWeek] and [targetKg] differs from the one
  /// this target was set for.
  bool goalChanged(double rateKgPerWeek, double? targetKg) {
    final rate = goalRateKgPerWeek;
    if (rate == null) return false;
    final target = targetWeightKg;
    return (rate - rateKgPerWeek).abs() > 0.001 ||
        (target == null) != (targetKg == null) ||
        target != null && (target - targetKg!).abs() > 0.05;
  }

  Map<String, Object> toJson() => {
    'date': date.toIso8601String(),
    'expenditureKcal': expenditureKcal,
    'proposedKcal': proposedKcal,
    'acceptedKcal': acceptedKcal,
    'activityKcal': activityKcal,
    'baseKcal': baseKcal,
    'goalRateKgPerWeek': ?goalRateKgPerWeek,
    'targetWeightKg': ?targetWeightKg,
    'basis': ?basis,
  };

  static CheckInRecord fromJson(Map<dynamic, dynamic> json) => CheckInRecord(
    date: DateTime.parse(json['date'] as String),
    expenditureKcal: (json['expenditureKcal'] as num).toDouble(),
    proposedKcal: (json['proposedKcal'] as num).toDouble(),
    acceptedKcal: (json['acceptedKcal'] as num).toDouble(),
    activityKcal: (json['activityKcal'] as num?)?.toDouble() ?? 0,
    baseKcal: (json['baseKcal'] as num?)?.toDouble(),
    goalRateKgPerWeek: (json['goalRateKgPerWeek'] as num?)?.toDouble(),
    targetWeightKg: (json['targetWeightKg'] as num?)?.toDouble(),
    basis: json['basis'] as String?,
  );
}

/// The fork's adaptive state, in an encrypted box per profile like
/// upstream's own per-profile boxes. [settings] holds the active profile's
/// in memory so the weight chart, which builds synchronously, can read it.
class AdaptiveStore {
  static const boxName = 'ForkAdaptiveBox';

  static final settings = ValueNotifier(const AdaptiveSettings());

  final Future<Box<dynamic>> Function() _box;
  final String? _otherProfileSuffix;

  /// False for another profile's store, whose [save] leaves [settings].
  final bool _active;

  /// The active profile's store, or one over [box] in tests.
  AdaptiveStore([Future<Box<dynamic>> Function()? box])
    : _box = box ?? (() => _open(_activeSuffix())),
      _otherProfileSuffix = null,
      _active = true;

  /// Another profile's store, for a meal copied into it.
  AdaptiveStore.forProfile(HiveDBProvider db, String boxSuffix)
    : _box = (() => db.openScopedBox<dynamic>(boxName, boxSuffix)),
      _otherProfileSuffix = boxSuffix,
      _active = false;

  /// Another profile's store over [box], opened and closed by the caller
  /// (a backup of every profile).
  AdaptiveStore.otherProfile(this._box)
    : _otherProfileSuffix = null,
      _active = false;

  /// The active profile's box, which also holds the meal plan
  /// (`PlanStore`).
  static Future<Box<dynamic>> openActiveBox() => _open(_activeSuffix());

  static Future<Box<dynamic>> _open(String suffix) =>
      locator<HiveDBProvider>().openScopedBox<dynamic>(boxName, suffix);

  static String _activeSuffix() {
    final db = locator<HiveDBProvider>();
    return db.profileBox.get(db.activeProfileId)?.boxSuffix ?? '';
  }

  /// Run at start-up (seam S6): loads [settings] and reloads them when the
  /// profile switches.
  /// The box of the profile switched away from is closed, as upstream
  /// closes that profile's own.
  static Future<void> start() async {
    var suffix = _activeSuffix();
    await AdaptiveStore().load();
    locator<HiveDBProvider>().addListener(() async {
      final previous = HiveDBProvider.boxNameFor(boxName, suffix);
      final before = suffix;
      suffix = _activeSuffix();
      // the profile left accepted it, not this one
      if (suffix != before) AutoCheckIn.accepted.value = null;
      if (Hive.isBoxOpen(previous)) await Hive.box<dynamic>(previous).close();
      await AdaptiveStore().load();
    });
  }

  /// Closes another profile's box once read, as upstream closes the rest
  /// of that profile's boxes after a copy; the active profile's stays open.
  Future<void> release() async {
    final suffix = _otherProfileSuffix;
    if (suffix == null) return;
    final name = HiveDBProvider.boxNameFor(boxName, suffix);
    if (Hive.isBoxOpen(name)) await Hive.box<dynamic>(name).close();
  }

  Future<void> load() async {
    settings.value = await read();
    skipped.value = await skippedDays();
    whole.value = await wholeDays();
  }

  Future<AdaptiveSettings> read() async =>
      AdaptiveSettings.fromJson((await _box()).toMap());

  Future<void> save(AdaptiveSettings value) async {
    final box = await _box();
    await box.putAll(value.toJson());
    if (_active) settings.value = value;
  }

  /// Another fork store's value in this box (the goal start).
  Future<Object?> readKey(String key) async => (await _box()).get(key);

  Future<void> writeKey(String key, Object? value) async =>
      (await _box()).put(key, value);

  Future<List<CheckInRecord>> history() async => [
    for (final json in (await _box()).get('checkIns', defaultValue: []) as List)
      CheckInRecord.fromJson(json as Map),
  ];

  Future<CheckInRecord?> lastCheckIn() async {
    final all = await history();
    return all.isEmpty ? null : all.last;
  }

  /// Adds [records] from a backup; one on a date already here replaces it.
  Future<void> mergeCheckIns(List<CheckInRecord> records) async {
    final byDate = {
      for (final r in [...await history(), ...records])
        r.date.toIso8601String(): r,
    };
    final merged = byDate.values.toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    await (await _box()).put('checkIns', [for (final r in merged) r.toJson()]);
  }

  /// Puts [record] in place of the last one.
  Future<void> replaceLastCheckIn(CheckInRecord record) async {
    final box = await _box();
    final all = box.get('checkIns', defaultValue: []) as List;
    await box.put('checkIns', [...all.take(all.length - 1), record.toJson()]);
  }

  /// Puts [records] in place of all check-ins, as an Undo of one does.
  Future<void> restoreCheckIns(List<CheckInRecord> records) async =>
      (await _box()).put('checkIns', [for (final r in records) r.toJson()]);

  Future<void> addCheckIn(CheckInRecord record) async {
    final box = await _box();
    await box.put('checkIns', [
      ...(box.get('checkIns', defaultValue: []) as List),
      record.toJson(),
    ]);
  }

  /// Days left out of the estimate (D17): their intake is taken as not
  /// logged, their weigh-in still counts. Kept as `yyyy-MM-dd`.
  Future<Set<DateTime>> skippedDays() async => {
    for (final key in (await _box()).get(skippedKey, defaultValue: []) as List)
      DateTime.parse(key as String),
  };

  Future<void> setSkipped(DateTime day, bool skipped) async {
    final days = await skippedDays();
    final key = DateTime(day.year, day.month, day.day);
    skipped ? days.add(key) : days.remove(key);
    await _saveSkipped(days);
  }

  /// Adds [days] from a backup to those here.
  Future<void> mergeSkippedDays(Iterable<DateTime> days) async =>
      _saveSkipped({...await skippedDays(), ...days});

  Future<void> _saveSkipped(Set<DateTime> days) async {
    final sorted = days.toList()..sort();
    await (await _box()).put(skippedKey, [for (final d in sorted) _dayKey(d)]);
    if (_active) skipped.value = Set.unmodifiable(days);
  }

  /// Days that looked partly logged and were said to be whole (D65), so
  /// they are not asked about again. Kept as `yyyy-MM-dd`.
  Future<Set<DateTime>> wholeDays() async => {
    for (final key in (await _box()).get(wholeKey, defaultValue: []) as List)
      DateTime.parse(key as String),
  };

  Future<void> setWhole(DateTime day, bool isWhole) async {
    final days = await wholeDays();
    final key = DateTime(day.year, day.month, day.day);
    isWhole ? days.add(key) : days.remove(key);
    await _saveWhole(days);
  }

  /// Adds [days] another app said were logged in full, all but those left
  /// out here: the answer given here stands.
  Future<void> mergeWholeDays(Iterable<DateTime> days) async {
    final skipped = await skippedDays();
    await _saveWhole({
      ...await wholeDays(),
      for (final d in days)
        if (!skipped.contains(DateTime(d.year, d.month, d.day)))
          DateTime(d.year, d.month, d.day),
    });
  }

  Future<void> _saveWhole(Set<DateTime> days) async {
    final sorted = days.toList()..sort();
    await (await _box()).put(wholeKey, [for (final d in sorted) _dayKey(d)]);
    if (_active) whole.value = Set.unmodifiable(days);
  }

  static String _dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static const skippedKey = 'skippedDays';
  static const wholeKey = 'wholeDays';

  /// What else of this box a backup carries, as stored: step counts and
  /// their switch and goal, where the goal began and whether its phase was
  /// applied (else a restore redates the one and reapplies the other), the
  /// reminders' times, and how the app shows and arranges things.
  static const keptKeys = [
    ..._dayMaps,
    wholeKey,
    'goalStart',
    'goalStartNoTarget',
    'phaseApplied',
    'stepsOn',
    'stepGoal',
    'macroOrder',
    'diaryByHour',
    'homeShowsEaten',
    'diaryShowsEaten',
    'showWater',
    'showFasting',
    'homeTiles',
    'homeSections',
    'homeQuickActions',
    'trendsLayout',
    'trendsTiles',
    'trendsRange',
    'weighInReminder',
    'checkInReminder',
  ];

  /// By day or workout: what this box already read stays, as the newer.
  static const _dayMaps = ['steps', 'workoutSteps'];

  /// [keptKeys] this box holds, ready for JSON.
  Future<Map<String, Object?>> kept() async {
    final box = await _box();
    return {
      for (final key in keptKeys)
        if (box.get(key) case final value?)
          key: value is Map
              ? {for (final e in value.entries) '${e.key}': e.value}
              : value,
    };
  }

  /// Writes what [kept] gave; days said whole join those here, as
  /// [mergeSkippedDays] does.
  Future<void> restoreKept(Map<String, dynamic> kept) async {
    final box = await _box();
    for (final key in keptKeys) {
      if (!kept.containsKey(key)) continue;
      final value = kept[key];
      await box.put(
        key,
        _dayMaps.contains(key)
            ? {...value as Map, ...box.get(key, defaultValue: {}) as Map}
            : key == wholeKey
            ? {
                ...value as List,
                ...box.get(key, defaultValue: []) as List,
              }.toList()
            : value,
      );
    }
    if (_active) {
      whole.value = Set.unmodifiable(await wholeDays());
      StepCounts.changes.value++;
      if (locator.isRegistered<HiveDBProvider>()) {
        await DisplayPrefs.reload();
        await LayoutStore.reload();
      }
    }
  }

  /// The active profile's [skippedDays] in memory, as [settings], for the
  /// estimate, the Diary's switch and the Trends card.
  static final skipped = ValueNotifier<Set<DateTime>>(const {});

  /// The active profile's [wholeDays] in memory.
  static final whole = ValueNotifier<Set<DateTime>>(const {});
}
