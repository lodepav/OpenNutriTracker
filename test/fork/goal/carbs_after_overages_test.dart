import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/fork/goal/carbs_after_overages.dart';

double _carbs({double protein = 0, double fat = 0}) => carbsGoalAfterOverages(
  carbsGoal: 200,
  protein: protein,
  proteinGoal: 150,
  fat: fat,
  fatGoal: 70,
);

void main() {
  test('targets met or under leave carbs as planned', () {
    expect(_carbs(), 200);
    expect(_carbs(protein: 150, fat: 70), 200);
  });

  test('100 g protein over takes 100 g of carbs', () {
    expect(_carbs(protein: 250), 100);
  });

  test('10 g fat over takes 22.5 g of carbs', () {
    expect(_carbs(fat: 80), 177.5);
  });

  test('protein and fat overages add up', () {
    expect(_carbs(protein: 170, fat: 80), 200 - 20 - 22.5);
  });

  test('a shortfall in one does not offset the other', () {
    expect(_carbs(protein: 50, fat: 80), 177.5);
  });

  test('the target stops at 0', () {
    expect(_carbs(protein: 450, fat: 200), 0);
  });
}
