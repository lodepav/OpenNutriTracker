import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/fork/edit_meal/energy_check.dart';

void main() {
  test('an EU label adds up once fibre counts at 2 kcal/g', () {
    // 4750020001605: carbohydrate printed without fibre.
    expect(
      energyAddsUp(kcal: 336, carbs: 61, protein: 10, fat: 3.3, fiber: 12),
      isTrue,
    );
    // Without fibre the same label is 313.7, more than 5% off.
    expect(energyAddsUp(kcal: 336, carbs: 61, protein: 10, fat: 3.3), isFalse);
  });

  test('a US label, carbohydrate with fibre at 4 kcal/g, still adds up', () {
    expect(
      energyAddsUp(kcal: 362, carbs: 73, protein: 10, fat: 3.3, fiber: 12),
      isTrue,
    );
  });

  test('the 5% tolerance is unchanged', () {
    // expected 100: 105 is in, 106 is out.
    expect(energyAddsUp(kcal: 105, carbs: 25, protein: 0, fat: 0), isTrue);
    expect(energyAddsUp(kcal: 106, carbs: 25, protein: 0, fat: 0), isFalse);
    expect(energyAddsUp(kcal: 0, carbs: 0, protein: 0, fat: 0), isTrue);
  });

  test('the kcal from the macros uses the EU reading, whole kcal', () {
    expect(kcalFromMacros(carbs: 61, protein: 10, fat: 3.3, fiber: 12), 338);
    expect(kcalFromMacros(carbs: 61, protein: 10, fat: 3.3), 314);
  });
}
