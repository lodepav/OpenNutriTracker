@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/domain/entity/physical_activity_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/log_user_activity_usecase.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';
import 'package:opennutritracker/core/utils/demo/demo_seeder.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/fork/adaptive/adaptive_store.dart';
import 'package:opennutritracker/fork/adaptive/macro_program.dart';
import 'package:opennutritracker/fork/goal/day_targets.dart';
import 'package:opennutritracker/fork/startup.dart';

import '../upgrade/boot_app.dart';

const _planned = (kcal: 2000.0, carbs: 250.0, fat: 70.0, protein: 100.0);

// The owner's case of 2026-12-07: protein 2.2 g/kg, fat 1.0 g/kg, 2949 kcal.
const _ownerSettings = AdaptiveSettings(
  fixedTarget: true,
  fixedKcal: 2949,
  macroProgram: MacroProgram(proteinGPerKg: 2.2, fatGPerKg: 1.0),
);

const _ride = PhysicalActivityEntity(
  '01015',
  'Bicycling, moderate speed',
  'Bicycling at a moderate speed on flat terrain',
  8.0,
  [],
  PhysicalActivityTypeEntity.bicycling,
);

Future<DateTime> _today() async => DayBoundaryCalc.currentLogicalDayMinutes(
  (await locator<GetConfigUsecase>().getConfig()).dayStartOffsetTotalMinutes,
);

Future<void> _setWeight(double kg) async {
  final user = await locator<GetUserUsecase>().getUserData();
  user.weightKG = kg;
  user.goal = UserWeightGoalEntity.maintainWeight;
  user.weeklyWeightGoalKg = null;
  // as Health Connect's sync writes it: no profile edit, no row rewrite
  await locator<AddUserUsecase>().addUser(user);
}

void main() {
  group('dayTargets', () {
    test('a past day keeps its planned targets', () {
      expect(
        dayTargets(planned: _planned, isToday: false, protein: 160, fat: 90),
        _planned,
      );
    });

    test('today gives carbs up for protein and fat eaten past theirs', () {
      final shown = dayTargets(
        planned: _planned,
        isToday: true,
        protein: 120,
        fat: 80,
      );
      // 20 g protein over is 80 kcal, 10 g fat over 90: 42.5 g of carbs.
      expect(shown.carbs, closeTo(207.5, 1e-9));
      expect(shown.fat, 70);
      expect(shown.protein, 100);
      expect(shown.kcal, 2000);
    });
  });

  group('every page reads the one function', () {
    setUpAll(() async {
      await bootApp(Directory.systemTemp.createTempSync('day_targets'));
      await forkStartup();
      await seedDemoData(DemoSeedOptions.onboarding);
    });

    tearDown(() {
      AdaptiveStore.settings.value = const AdaptiveSettings();
    });

    test('Home and the Diary show 12-07\'s targets alike after a weigh-in '
        'the stored row missed', () async {
      AdaptiveStore.settings.value = _ownerSettings;
      final today = await _today();
      // Stored at 93.5 kg the day before: 321 / 94 / 206.
      await locator<TrackedDayRepository>().addNewTrackedDay(
        today,
        2949,
        321.175,
        93.5,
        205.7,
      );
      await _setWeight(93.1);

      final home = locator<HomeBloc>()..add(const LoadItemsEvent());
      final loaded =
          await home.stream.firstWhere((s) => s is HomeLoadedState)
              as HomeLoadedState;

      final diary = locator<CalendarDayBloc>()
        ..add(LoadCalendarDayEvent(today));
      final day =
          (await diary.stream.firstWhere((s) => s is CalendarDayLoaded)
                  as CalendarDayLoaded)
              .trackedDayEntity!;

      expect(loaded.totalCarbsGoal.round(), 323);
      expect(loaded.totalFatsGoal.round(), 93);
      expect(loaded.totalProteinsGoal.round(), 205);
      expect(day.calorieGoal, closeTo(loaded.totalKcalDaily, 1e-6));
      expect(day.carbsGoal, closeTo(loaded.totalCarbsGoal, 1e-6));
      expect(day.fatGoal, closeTo(loaded.totalFatsGoal, 1e-6));
      expect(day.proteinGoal, closeTo(loaded.totalProteinsGoal, 1e-6));

      // Home's load also keeps the stored row, which a day leaves behind.
      final stored = await locator<TrackedDayRepository>().getTrackedDay(today);
      expect(stored!.carbsGoal!.round(), 323);
      expect(stored.fatGoal!.round(), 93);
      expect(stored.proteinGoal!.round(), 205);
    });

    test(
      'the Diary shows today\'s target less protein eaten past it',
      () async {
        AdaptiveStore.settings.value = _ownerSettings;
        final today = await _today();
        await _setWeight(93.1);
        await locator<TrackedDayRepository>().addNewTrackedDay(
          today,
          2949,
          322.955,
          93.1,
          204.82,
        );
        // 20 g of protein over its 204.82 g target: 20 g of carbs fewer.
        await locator<TrackedDayRepository>().addDayMacrosTracked(
          today,
          carbsTracked: 100,
          fatTracked: 50,
          proteinTracked: 224.82,
        );

        final day = (await locator<GetTrackedDayUsecase>().getTrackedDay(
          today,
        ))!;

        expect(day.carbsGoal, closeTo(302.955, 1e-6));
        expect(day.fatGoal, closeTo(93.1, 1e-6));
        expect(day.proteinGoal, closeTo(204.82, 1e-6));

        // A past day keeps what it stored.
        final yesterday = DateTime(today.year, today.month, today.day - 1);
        await locator<TrackedDayRepository>().addNewTrackedDay(
          yesterday,
          2949,
          321.175,
          93.5,
          205.7,
        );
        await locator<TrackedDayRepository>().addDayMacrosTracked(
          yesterday,
          proteinTracked: 250,
        );
        final past = (await locator<GetTrackedDayUsecase>().getTrackedDay(
          yesterday,
        ))!;
        expect(past.carbsGoal, 321.175);
        expect(past.proteinGoal, 205.7);
      },
    );

    test(
      'an activity moves the goals by the user\'s split, not 60/25/15',
      () async {
        await locator<AddConfigUsecase>().setConfigMacroGoalPct(0.4, 0.3, 0.3);
        final today = await _today();
        final yesterday = DateTime(today.year, today.month, today.day - 1);
        await locator<TrackedDayRepository>().addNewTrackedDay(
          yesterday,
          2000,
          200,
          2000 * 0.3 / 9,
          150,
        );

        await locator<LogUserActivityUsecase>().logActivity(
          UserActivityEntity(
            'ride-day-targets',
            60,
            400,
            DateTime(yesterday.year, yesterday.month, yesterday.day, 18),
            _ride,
          ),
          day: yesterday,
        );

        final row = (await locator<TrackedDayRepository>().getTrackedDay(
          yesterday,
        ))!;
        expect(row.calorieGoal, 2400);
        // 40% of 400 kcal is 40 g of carbs, 30% is 13.3 g fat and 30 g protein.
        expect(row.carbsGoal, closeTo(240, 1e-6));
        expect(row.fatGoal, closeTo(2400 * 0.3 / 9, 1e-6));
        expect(row.proteinGoal, closeTo(180, 1e-6));
      },
    );
  });
}
