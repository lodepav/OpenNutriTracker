import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/fork/meal_detail/nutrients_table.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

// D81: the food page gives salt in g on metric, as EU labels print it;
// imperial keeps sodium in mg.
final _crispbread = MealEntity(
  code: '4750020001605',
  name: 'Buckwheat crispbread',
  url: null,
  mealQuantity: null,
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: const MealNutrimentsEntity(
    energyKcal100: 336,
    carbohydrates100: 61,
    fat100: 3.3,
    proteins100: 10,
    sugars100: 0.7,
    saturatedFat100: 0.4,
    fiber100: 12,
    sodium100: 4,
  ),
  source: MealSourceEntity.custom,
);

Future<void> _pump(WidgetTester tester, {required bool imperial}) =>
    tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => EnergyUnitProvider(usesKilojoules: false),
        child: MaterialApp(
          localizationsDelegates: const [S.delegate],
          supportedLocales: S.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodNutrientsTable(
                product: _crispbread,
                usesImperialUnits: imperial,
                showMicronutrients: true,
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('metric shows the label\'s salt, 0.01 g', (tester) async {
    await _pump(tester, imperial: false);
    await tester.pumpAndSettle();
    expect(find.text('Salt'), findsOneWidget);
    expect(find.text('0.01 g'), findsOneWidget);
    expect(find.text('Sodium'), findsNothing);
  });

  testWidgets('imperial keeps sodium in mg', (tester) async {
    await _pump(tester, imperial: true);
    await tester.pumpAndSettle();
    expect(find.text('Sodium'), findsOneWidget);
    expect(find.text('4 mg'), findsOneWidget);
    expect(find.text('Salt'), findsNothing);
  });
}
