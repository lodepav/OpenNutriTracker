import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/fork/copy/diary_selection.dart';
import 'package:opennutritracker/fork/copy/selection_nutrients.dart';
import 'package:opennutritracker/generated/l10n.dart';

final _day = DateTime(2026, 12, 11);

IntakeEntity _intake(
  String name,
  double grams, {
  double? kcal100 = 100,
  double? protein100 = 10,
  double? iron100,
}) => IntakeEntity(
  id: name,
  unit: 'g',
  amount: grams,
  type: IntakeTypeEntity.lunch,
  meal: MealEntity(
    code: name,
    name: name,
    url: null,
    mealQuantity: null,
    mealUnit: 'g',
    servingQuantity: null,
    servingUnit: null,
    servingSize: null,
    nutriments: MealNutrimentsEntity(
      energyKcal100: kcal100,
      carbohydrates100: null,
      fat100: null,
      proteins100: protein100,
      sugars100: null,
      saturatedFat100: null,
      fiber100: null,
      iron100: iron100,
    ),
    source: MealSourceEntity.custom,
  ),
  dateTime: _day,
);

SelectionNutrient? _of(List<SelectionNutrient> rows, String label) =>
    rows.where((r) => r.nutrient.label == label).firstOrNull;

void main() {
  test('one entry is scaled by the amount eaten', () {
    final rows = selectionNutrients([_intake('Rice', 250)]);
    expect(_of(rows, 'Energy')!.amount, closeTo(250, 1e-9));
    expect(_of(rows, 'Protein')!.amount, closeTo(25, 1e-9));
    expect(_of(rows, 'Protein')!.coverage.missing, 0);
  });

  test('two entries are summed', () {
    final rows = selectionNutrients([
      _intake('Rice', 250),
      _intake('Beans', 50, kcal100: 300, protein100: 20),
    ]);
    expect(_of(rows, 'Energy')!.amount, closeTo(400, 1e-9));
    expect(_of(rows, 'Protein')!.amount, closeTo(35, 1e-9));
  });

  test('a nutrient no entry has is left out', () {
    final rows = selectionNutrients([
      _intake('Rice', 250),
      _intake('Beans', 50),
    ]);
    expect(_of(rows, 'Iron'), isNull);
    expect(_of(rows, 'Carbs'), isNull);
  });

  test('a nutrient one entry lacks sums the known and is partial', () {
    final rows = selectionNutrients([
      _intake('Rice', 200, iron100: 2),
      _intake('Beans', 50),
    ]);
    final iron = _of(rows, 'Iron')!;
    expect(iron.amount, closeTo(4, 1e-9));
    expect(iron.coverage.missing, 1);
    expect(iron.coverage.value('4.0 mg'), '≥ 4.0 mg');
    // a measured 0 is known, not missing
    expect(_of(rows, 'Protein')!.coverage.missing, 0);
  });

  testWidgets('Nutrients under More shows the picked foods\' sum and keeps '
      'the selection', (tester) async {
    final selection = DiarySelection()
      ..toggleAll([
        _intake('Rice', 250),
        _intake('Beans', 50, kcal100: 300, iron100: 2),
      ]);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          bottomNavigationBar: DiarySelectionBar(
            selection: selection,
            day: _day,
            onDelete: (_, _) {},
            onEdit: (_, _) {},
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('fork-selection-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fork-selection-nutrients')));
    await tester.pumpAndSettle();

    expect(find.byType(SelectionNutrientsSheet), findsOneWidget);
    expect(find.text('2 foods'), findsOneWidget);
    expect(find.text('400 kcal'), findsOneWidget);
    expect(find.text('≥ 1.0 mg'), findsOneWidget);
    expect(find.text('1 food missing'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Iron, at least 1.0 mg, 1 food missing'),
      findsOneWidget,
    );
    expect(selection.active, isTrue);
    expect(selection.count, 2);
  });
}
