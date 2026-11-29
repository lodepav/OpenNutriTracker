import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/fork/adaptive/adaptive_service.dart';
import 'package:opennutritracker/fork/adaptive/adaptive_store.dart';
import 'package:opennutritracker/fork/adaptive/macro_program.dart';

void main() {
  const perKg = AdaptiveSettings(macroProgram: MacroProgram(bulkFatShare: 0.5));

  test('a fat-per-kg bulk gives its share', () {
    expect(overageFatShareOf(perKg, 300), 0.5);
  });

  test('a cut or maintenance keeps fat a target', () {
    expect(overageFatShareOf(perKg, 0), 0);
    expect(overageFatShareOf(perKg, -500), 0);
  });

  test('another style, a fixed target or no program keeps fat a target', () {
    const keto = AdaptiveSettings(
      macroProgram: MacroProgram(style: MacroStyle.keto, bulkFatShare: 0.5),
    );
    const fixed = AdaptiveSettings(
      fixedTarget: true,
      macroProgram: MacroProgram(bulkFatShare: 0.5),
    );
    expect(overageFatShareOf(keto, 300), 0);
    expect(overageFatShareOf(fixed, 300), 0);
    expect(overageFatShareOf(const AdaptiveSettings(), 300), 0);
  });
}
