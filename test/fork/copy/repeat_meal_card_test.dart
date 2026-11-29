import 'dart:async';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:get_it/get_it.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/meal_type_suggester.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/fork/copy/copy_entries.dart';
import 'package:opennutritracker/fork/copy/repeat_meal_card.dart';
import 'package:opennutritracker/fork/plan/plan_store.dart';
import 'package:opennutritracker/generated/l10n.dart';

import '../../fixture/meal_entity_fixtures.dart';

const _shares = {
  ConfigEntity.mealKeyBreakfast: 25,
  ConfigEntity.mealKeyLunch: 25,
  ConfigEntity.mealKeyDinner: 25,
  ConfigEntity.mealKeySnack: 25,
};

class _Config extends Fake implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async => _Settings();
}

class _Settings extends Fake implements ConfigEntity {
  @override
  bool get usesImperialFoodUnits => false;
  @override
  Map<String, int> get mealKcalSharesPct => _shares;
}

class _Copier extends Fake implements CopyEntries {
  final List<IntakeEntity> yesterday;
  final asked = <DateTime>[];
  final placed = <(List<IntakeEntity>, IntakeTypeEntity?)>[];

  /// What undoPlace answers: false as after a profile switch.
  bool undoes = true;

  _Copier(this.yesterday);

  @override
  Future<bool> undoPlace(
    Placed placed, {
    required ProfileStamp startedOn,
    List<IntakeEntity>? moved,
    DateTime? from,
  }) async => undoes;

  @override
  Future<List<IntakeEntity>> intakesOf(DateTime day) async {
    asked.add(day);
    return yesterday;
  }

  @override
  Future<Placed?> placeIntakes(
    List<IntakeEntity> intakes,
    CopyMoment moment, {
    IntakeTypeEntity? type,
    DateTime? movedFrom,
  }) async {
    placed.add((intakes, type));
    return (day: DateTime(2026, 11, 1), written: intakes);
  }
}

class _Plans extends Fake implements PlanStore {
  final List<PlannedFood> planned;
  final askedDays = <DateTime>[];
  final removed = <String>[];
  final putBackFoods = <PlannedFood>[];

  _Plans([this.planned = const []]);

  @override
  Future<List<PlannedFood>> forDay(DateTime day) async {
    askedDays.add(day);
    return planned;
  }

  @override
  Future<void> remove(String id) async => removed.add(id);

  @override
  Future<void> putBack(PlannedFood food) async => putBackFoods.add(food);
}

PlannedFood _planned(
  String id,
  IntakeTypeEntity type,
  MealEntity meal, {
  String amountText = '100',
}) => PlannedFood(
  id: id,
  day: DateTime(2026, 11, 1),
  type: type,
  meal: meal,
  unit: 'g',
  amountText: amountText,
  kcal: 100,
);

/// What a history import writes for a day's totals.
MealEntity _totals(String code) => MealEntity(
  code: code,
  name: 'Day logged in MacroFactor',
  url: null,
  mealQuantity: null,
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: MealNutrimentsEntity.empty(),
  source: MealSourceEntity.custom,
);

IntakeEntity _intake(String id, IntakeTypeEntity type, {String? code}) =>
    IntakeEntity(
      id: id,
      unit: 'g',
      amount: 100,
      type: type,
      meal: code == null ? MealEntityFixtures.mealOne : _totals(code),
      dateTime: DateTime(2026, 10, 31, 12),
    );

/// A meal other than [meal].
IntakeTypeEntity _other(IntakeTypeEntity meal) =>
    IntakeTypeEntity.values[(meal.index + 1) % 4];

void main() {
  final meal = MealTypeSuggester.suggestFromTime(
    DateTime.now(),
    mealSharesPct: _shares,
  );

  setUp(() => GetIt.instance.registerSingleton<GetConfigUsecase>(_Config()));
  tearDown(GetIt.instance.reset);

  Future<void> pump(
    WidgetTester tester,
    _Copier copier, {
    List<IntakeEntity> today = const [],
    DateTime? day,
    Stream<Object?>? homeLoads,
    _Plans? plans,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          S.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: RepeatMealCard(
            day: day ?? DateTime(2026, 11, 1),
            today: today,
            copier: copier,
            plans: plans ?? _Plans(),
            homeLoads: homeLoads,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final log = find.byKey(const ValueKey('home-repeat-meal-log'));

  testWidgets('offers yesterday\'s meal of this time and logs only that', (
    tester,
  ) async {
    final same = _intake('a', meal);
    final copier = _Copier([same, _intake('b', _other(meal))]);
    await pump(tester, copier);

    expect(copier.asked.first, DateTime(2026, 10, 31));
    expect(find.textContaining('as yesterday'), findsOneWidget);
    expect(find.textContaining('1 food'), findsOneWidget);
    // Home's one card surface (AppCard), as its other sections
    expect(find.byType(AppCard), findsOneWidget);
    expect(find.byType(Card), findsNothing);

    await tester.tap(log);
    await tester.pumpAndSettle();
    expect(copier.placed.single.$1, [same]);
    expect(copier.placed.single.$2, meal);
    expect(find.text('Undo'), findsOneWidget);
  });

  testWidgets('a rebuild of Home reads yesterday once; a Home load or a new '
      'day reads it again', (tester) async {
    final copier = _Copier([_intake('a', meal)]);
    final loads = StreamController<Object?>.broadcast();
    addTearDown(loads.close);
    await pump(tester, copier, homeLoads: loads.stream);
    // the same figures, as a drag on Home rebuilds it
    await pump(tester, copier, today: [], homeLoads: loads.stream);
    expect(copier.asked, hasLength(1));

    // Yesterday may have changed on the Diary.
    loads.add(null);
    await tester.pumpAndSettle();
    expect(copier.asked, hasLength(2));

    await pump(
      tester,
      copier,
      day: DateTime(2026, 11, 2),
      homeLoads: loads.stream,
    );
    expect(copier.asked.last, DateTime(2026, 11, 1));
  });

  testWidgets('not once something is logged to that meal today', (
    tester,
  ) async {
    await pump(
      tester,
      _Copier([_intake('a', meal)]),
      today: [_intake('t', meal)],
    );
    expect(log, findsNothing);
  });

  testWidgets('another meal logged today does not hide it', (tester) async {
    await pump(
      tester,
      _Copier([_intake('a', meal)]),
      today: [_intake('t', _other(meal))],
    );
    expect(log, findsOneWidget);
  });

  testWidgets('never a day\'s imported totals, as if they were a food', (
    tester,
  ) async {
    await pump(tester, _Copier([_intake('h', meal, code: 'history-day')]));
    expect(log, findsNothing);
  });

  testWidgets('not when yesterday had nothing for that meal', (tester) async {
    await pump(tester, _Copier([_intake('a', _other(meal))]));
    expect(log, findsNothing);
  });

  testWidgets('the tap takes today\'s same foods of that meal off the plan', (
    tester,
  ) async {
    final plans = _Plans([
      _planned('same', meal, MealEntityFixtures.mealOne, amountText: '250'),
      _planned('other food', meal, MealEntityFixtures.mealTwo),
      _planned('other meal', _other(meal), MealEntityFixtures.mealOne),
    ]);
    await pump(
      tester,
      _Copier([_intake('a', meal)]),
      day: DateTime(2026, 11, 1),
      plans: plans,
    );
    expect(plans.removed, isEmpty);

    await tester.tap(log);
    await tester.pumpAndSettle();
    expect(plans.askedDays, [DateTime(2026, 11, 1)]);
    expect(plans.removed, ['same']);
  });

  for (final undoes in [true, false]) {
    testWidgets(
      undoes
          ? 'Undo puts the dropped planned foods back'
          : 'a failed Undo leaves them off the plan',
      (tester) async {
        final same = _planned('same', meal, MealEntityFixtures.mealOne);
        final kept = _planned('other food', meal, MealEntityFixtures.mealTwo);
        final plans = _Plans([same, kept]);
        final copier = _Copier([_intake('a', meal)])..undoes = undoes;
        await pump(tester, copier, plans: plans);

        await tester.tap(log);
        await tester.pumpAndSettle();
        expect(plans.putBackFoods, isEmpty);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(plans.putBackFoods, undoes ? [same] : isEmpty);
      },
    );
  }

  group('plannedFoodsRepeated', () {
    final one = MealEntityFixtures.mealOne;
    const breakfast = IntakeTypeEntity.breakfast;
    final logged = [_intake('a', breakfast)];

    test('a planned food of that meal that is the same food, at another '
        'amount, goes', () {
      final same = _planned('p', breakfast, one, amountText: '42');
      expect(plannedFoodsRepeated([same], logged, breakfast), [same]);
    });

    test('another food planned for that meal stays', () {
      expect(
        plannedFoodsRepeated(
          [_planned('p', breakfast, MealEntityFixtures.mealTwo)],
          logged,
          breakfast,
        ),
        isEmpty,
      );
    });

    test('the same food planned for another meal stays', () {
      expect(
        plannedFoodsRepeated(
          [_planned('p', IntakeTypeEntity.lunch, one)],
          logged,
          breakfast,
        ),
        isEmpty,
      );
    });

    test('a food without a code is matched by name; one without either '
        'matches nothing', () {
      MealEntity named(String? name) => MealEntity(
        code: null,
        name: name,
        url: null,
        mealQuantity: null,
        mealUnit: 'g',
        servingQuantity: null,
        servingUnit: 'g',
        servingSize: null,
        nutriments: MealNutrimentsEntity.empty(),
        source: MealSourceEntity.custom,
      );
      IntakeEntity eaten(MealEntity m) => IntakeEntity(
        id: 'e',
        unit: 'g',
        amount: 100,
        type: breakfast,
        meal: m,
        dateTime: DateTime(2026, 10, 31, 8),
      );
      final oats = _planned('oats', breakfast, named('Oats'));
      expect(
        plannedFoodsRepeated(
          [
            oats,
            _planned('nameless', breakfast, named(null)),
            _planned('egg', breakfast, named('Egg')),
          ],
          [eaten(named('Oats')), eaten(named(null))],
          breakfast,
        ),
        [oats],
      );
    });

    group('with a repeating planned food', () {
      late Directory dir;
      late PlanStore store;

      setUp(() async {
        dir = await Directory.systemTemp.createTemp('repeat-plan');
        Hive.init(dir.path);
        store = PlanStore(() => Hive.openBox<dynamic>('plan'));
      });

      tearDown(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });

      test('only today\'s day of it is dropped', () async {
        final today = DateTime(2026, 11, 1);
        await store.add(
          [(meal: one, unit: 'g', amountText: '80', kcal: 200)],
          breakfast,
          DateTime(2026, 10, 1),
          weekdays: {1, 2, 3, 4, 5, 6, 7},
        );
        final dropped = plannedFoodsRepeated(
          await store.forDay(today),
          logged,
          breakfast,
        );
        expect(dropped, hasLength(1));
        for (final food in dropped) {
          await store.remove(food.id);
        }
        expect(await store.forDay(today), isEmpty);
        expect(await store.forDay(DateTime(2026, 11, 2)), hasLength(1));
        expect(await store.forDay(DateTime(2026, 10, 31)), hasLength(1));
      });
    });
  });
}
