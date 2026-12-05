import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/add_meal/util/meal_relevance_ranker.dart';
import 'package:opennutritracker/fork/food/result_groups.dart';
import 'package:opennutritracker/fork/recents/history_boost.dart';

final _now = DateTime(2026, 12, 5, 12);

MealEntity _meal(String code, String name, MealSourceEntity source) =>
    MealEntity(
      code: code,
      name: name,
      url: null,
      mealQuantity: null,
      mealUnit: 'g',
      servingQuantity: null,
      servingUnit: 'g',
      servingSize: null,
      nutriments: MealNutrimentsEntity.empty(),
      source: source,
    );

IntakeEntity _log(MealEntity meal, int daysAgo) => IntakeEntity(
  id: '${meal.code}-$daysAgo',
  unit: 'g',
  amount: 100,
  type: IntakeTypeEntity.lunch,
  meal: meal,
  dateTime: _now.subtract(Duration(days: daysAgo)),
);

void main() {
  final usdaRice = _meal('fdc1', 'Rice', MealSourceEntity.fdc);
  final basmati = _meal('off1', 'Basmati rice cooked', MealSourceEntity.off);
  final brown = _meal('off2', 'Brown rice', MealSourceEntity.off);
  final wild = _meal('fdc2', 'Wild rice, cooked', MealSourceEntity.fdc);

  test('a logged match outranks a better text match from the catalogue', () {
    final merged = mergeAndRankMeals([basmati], [usdaRice], 'rice');
    expect(merged.first, usdaRice);
    final s = sectionResults(
      merged,
      basicOrder: [usdaRice],
      query: 'rice',
      logged: loggedMatches(merged, [_log(basmati, 3)], _now),
    );
    expect(s.own, [basmati]);
    expect(s.basic, [usdaRice]);
    expect(s.products, isEmpty);
  });

  test('the most logged come first, a tie to the most recent', () {
    final history = [
      _log(brown, 50),
      _log(wild, 1),
      _log(usdaRice, 10),
      _log(usdaRice, 20),
      _log(basmati, 2),
    ];
    expect(loggedMatches([usdaRice, basmati, brown, wild], history, _now), [
      usdaRice,
      wild,
      basmati,
      brown,
    ]);
  });

  test('logs older than the window count for nothing', () {
    final history = [
      _log(usdaRice, historyWindowDays),
      _log(usdaRice, historyWindowDays + 30),
      _log(basmati, historyWindowDays - 1),
    ];
    expect(loggedMatches([usdaRice, basmati], history, _now), [basmati]);
  });

  test('history that matches no result adds nothing', () {
    final other = _meal('x', 'Cake', MealSourceEntity.custom);
    expect(loggedMatches([usdaRice, basmati], [_log(other, 1)], _now), isEmpty);
    final s = sectionResults(
      [usdaRice],
      logged: loggedMatches([usdaRice], [_log(other, 1)], _now),
    );
    expect(s.own, isEmpty);
    expect(s.basic, [usdaRice]);
  });

  test('a food without a code is the same food by its name', () {
    final mine = MealEntity(
      code: null,
      name: 'Rice bowl',
      url: null,
      mealQuantity: null,
      mealUnit: 'g',
      servingQuantity: null,
      servingUnit: 'g',
      servingSize: null,
      nutriments: MealNutrimentsEntity.empty(),
      source: MealSourceEntity.custom,
    );
    expect(loggedMatches([usdaRice, mine], [_log(mine, 1)], _now), [mine]);
  });
}
