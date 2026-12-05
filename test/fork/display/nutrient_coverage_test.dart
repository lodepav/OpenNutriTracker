import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/daily_nutrient_panel.dart';
import 'package:opennutritracker/fork/display/nutrient_coverage.dart';
import 'package:opennutritracker/generated/l10n.dart';

IntakeEntity _intake(String code, {double? fiber, double amount = 100}) =>
    IntakeEntity(
      id: '$code-$amount',
      unit: 'g',
      amount: amount,
      type: IntakeTypeEntity.breakfast,
      dateTime: DateTime(2026, 1, 1),
      meal: MealEntity(
        code: code,
        name: code,
        url: null,
        mealQuantity: null,
        mealUnit: 'g',
        servingQuantity: null,
        servingUnit: 'g',
        servingSize: null,
        source: MealSourceEntity.custom,
        nutriments: MealNutrimentsEntity(
          energyKcal100: 100,
          carbohydrates100: 0,
          fat100: 0,
          proteins100: 0,
          sugars100: 0,
          saturatedFat100: null,
          fiber100: fiber,
        ),
      ),
    );

void main() {
  test('a measured 0 is known, a null is missing', () {
    final c = nutrientCoverage([
      _intake('oats', fiber: 18),
      _intake('water', fiber: 0),
      _intake('shake'),
      _intake('bar'),
    ])[NutrientPanelKeys.fiber]!;
    expect((c.foods, c.missing), (4, 2));
    expect(c.value('18'), '≥ 18');
    expect(c.missingLine, '2 foods missing');
  });

  test('one food missing reads singular', () {
    final c = nutrientCoverage([
      _intake('oats', fiber: 4),
      _intake('shake'),
    ])[NutrientPanelKeys.fiber]!;
    expect(c.missingLine, '1 food missing');
  });

  test('the same food logged twice is one food', () {
    final c = nutrientCoverage([
      _intake('shake'),
      _intake('shake', amount: 200),
      _intake('oats', fiber: 4),
    ])[NutrientPanelKeys.fiber]!;
    expect(c.missing, 1);
  });

  test('every food missing shows the placeholder', () {
    final c = nutrientCoverage([
      _intake('shake'),
      _intake('bar'),
    ])[NutrientPanelKeys.fiber]!;
    expect(c.allMissing, isTrue);
    expect(c.value('0.0'), '—');
  });

  test('no food missing leaves the value as it is', () {
    final c = nutrientCoverage([
      _intake('oats', fiber: 4),
      _intake('water', fiber: 0),
    ])[NutrientPanelKeys.fiber]!;
    expect(c.value('4.0'), '4.0');
    expect(c.missingLine, isNull);
  });

  test('an empty day has nothing missing', () {
    final c = nutrientCoverage(const [])[NutrientPanelKeys.fiber]!;
    expect(c.allMissing, isFalse);
    expect(c.value('0.0'), '0.0');
  });

  testWidgets('the panel shows a lower bound and the foods missing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: DailyNutrientPanel(
              intakes: [
                _intake('oats', fiber: 18),
                _intake('shake'),
                _intake('bar'),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ExpansionTile));
    await tester.pumpAndSettle();
    expect(find.textContaining('≥ 18 / '), findsOneWidget);
    // Fibre misses 2 foods; saturated fat, null on all three, shows the dash.
    expect(find.text('2 foods missing'), findsOneWidget);
    expect(find.textContaining('— / '), findsWidgets);
    expect(find.text('3 foods missing'), findsWidgets);
    // Sugar, a measured 0 on every food, is a plain total.
    expect(find.textContaining('0.0 / '), findsWidgets);
  });
}
