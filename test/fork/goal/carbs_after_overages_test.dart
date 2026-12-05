import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/fork/goal/carbs_after_overages.dart';

({double carbs, double fat}) _goals({
  double protein = 0,
  double fat = 0,
  double fatShare = 0,
}) => macroGoalsAfterOverages(
  carbsGoal: 200,
  fatGoal: 70,
  protein: protein,
  proteinGoal: 150,
  fat: fat,
  fatShare: fatShare,
);

void main() {
  test('targets met or under leave both as planned', () {
    expect(_goals(), (carbs: 200.0, fat: 70.0));
    expect(_goals(protein: 150, fat: 70), (carbs: 200.0, fat: 70.0));
  });

  test('100 g protein over takes 100 g of carbs, fat holds', () {
    expect(_goals(protein: 250), (carbs: 100.0, fat: 70.0));
  });

  test('10 g fat over takes 22.5 g of carbs', () {
    expect(_goals(fat: 80).carbs, 177.5);
  });

  test('protein and fat overages add up', () {
    expect(_goals(protein: 170, fat: 80).carbs, 200 - 20 - 22.5);
  });

  test('a shortfall in one does not offset the other', () {
    expect(_goals(protein: 50, fat: 80).carbs, 177.5);
  });

  test('carbs stop at 0', () {
    expect(_goals(protein: 450, fat: 200).carbs, 0);
  });

  test('on a bulk protein over splits by the share', () {
    // 400 kcal over: 120 from fat (13.3 g), 280 from carbs (70 g)
    final goals = _goals(protein: 250, fatShare: 0.3);
    expect(goals.carbs, closeTo(130, 1e-9));
    expect(goals.fat, closeTo(70 - 120 / 9, 1e-9));
  });

  test('on a bulk fat over still comes out of carbs only', () {
    expect(_goals(fat: 80, fatShare: 0.3), (carbs: 177.5, fat: 70.0));
  });

  test('fat stops at 0 and the rest comes out of carbs', () {
    // 4000 kcal over at share 1: fat gives its 630 kcal, carbs the 3370
    final goals = _goals(protein: 1150, fatShare: 1);
    expect(goals.fat, 0);
    expect(goals.carbs, 0);
    final small = macroGoalsAfterOverages(
      carbsGoal: 200,
      fatGoal: 10,
      protein: 200,
      proteinGoal: 150,
      fat: 0,
      fatShare: 1,
    );
    // 200 kcal over: 90 from fat, 110 from carbs
    expect(small, (carbs: 200 - 110 / 4, fat: 0.0));
  });

  test('on a bulk fat is over once it passes the lowered target', () {
    // 400 kcal protein over: 120 kcal from fat (target 56.7 g), 280 from
    // carbs; eating the planned 70 g fat is 120 kcal over the lowered target
    final goals = _goals(protein: 250, fat: 70, fatShare: 0.3);
    expect(goals.fat, closeTo(70 - 120 / 9, 1e-9));
    expect(goals.carbs, closeTo(200 - 400 / 4, 1e-9));
  });
}
