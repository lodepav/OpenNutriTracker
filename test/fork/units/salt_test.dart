import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/fork/units/salt.dart';

void main() {
  test('salt in g and sodium in mg, the way the app stores sodium', () {
    // A label's "Salt 0.01 g" is 4 mg of sodium, and back.
    expect(sodiumMgFromSaltG(0.01), closeTo(4, 1e-9));
    expect(saltGFromSodiumMg(4), closeTo(0.01, 1e-12));
    expect(saltGFromSodiumMg(480), closeTo(1.2, 1e-12));
    expect(sodiumMgFromSaltG(1.2), closeTo(480, 1e-9));
  });

  test('the salt field keeps a label\'s small amount', () {
    expect(saltFieldText(4), '0.01');
    expect(saltFieldText(480), '1.2');
    expect(saltFieldText(0), '0');
    expect(saltFieldText(3.7), '0.009');
    expect(saltFieldText(null), '');
  });

  test('the field text goes back to sodium in mg', () {
    expect(sodiumTextFromSalt('0.01'), '4');
    expect(sodiumTextFromSalt('1.2'), '480');
    // Not a number: left as typed, for the save to treat like any field.
    expect(sodiumTextFromSalt(''), '');
    expect(sodiumTextFromSalt('x'), 'x');
  });

  test('the table shows salt to 2 decimals under 1 g, never as none', () {
    expect(saltAmountText(0.01), '0.01 g');
    expect(saltAmountText(0.5), '0.5 g');
    expect(saltAmountText(0.001), '<0.01 g');
    expect(saltAmountText(1.2), '1.2 g');
    expect(saltAmountText(0), '0 g');
  });
}
