import 'package:opennutritracker/features/add_meal/domain/usecase/read_meal_text_usecase.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/resolve_parsed_meals_usecase.dart';
import 'package:opennutritracker/features/add_meal/util/meal_text_parser.dart';
import 'package:opennutritracker/fork/bulk/typed_part_counts.dart';
import 'package:opennutritracker/fork/food/dish_parts.dart';

/// Typed meals resolve offline first (S612): a line the parser read and the
/// catalogue matched with confidence is kept as it is, and only the other
/// lines go to the model. The same breakfast typed daily costs nothing.

/// Whether [item] can stay as the parser and the catalogue read it.
///
/// Unclear: no match, a match below the resolver's confidence floor, or no
/// amount the parser could read ("a banana", "bread"), which the model
/// turns into a realistic one.
bool isConfidentLine(ResolvedMealItem item) =>
    item.isResolved && !item.isLowConfidence && item.parsed.quantity != null;

/// [item] written back as a line of meal text, amount first: "200 g skyr".
String lineText(ParsedMealItem item) {
  final quantity = item.quantity;
  if (quantity == null) return item.query;
  final number = quantity == quantity.roundToDouble()
      ? quantity.toInt().toString()
      : quantity.toString();
  final unit = item.unit;
  return unit == null ? '$number ${item.query}' : '$number $unit ${item.query}';
}

/// [offline] with the lines at [unclear] replaced by [model]'s items, in
/// the order typed.
///
/// One item per unclear line takes each line's place. Any other count (the
/// model split a dish, or found no food in a line) cannot be matched back
/// to lines, so the model's items stand together where the first unclear
/// line was.
/// shortcut: the block placement can move a row when unclear lines are not
/// next to each other, upgrade if the model is asked for one answer a line.
List<T> mergeInTypedOrder<T>(
  List<T> offline,
  List<int> unclear,
  List<T> model,
) {
  if (unclear.isEmpty) return offline;
  if (model.length == unclear.length) {
    final merged = [...offline];
    for (final (i, index) in unclear.indexed) {
      merged[index] = model[i];
    }
    return merged;
  }
  final first = unclear.first;
  final unclearSet = unclear.toSet();
  return [
    for (final (i, item) in offline.indexed)
      if (i == first) ...model else if (!unclearSet.contains(i)) item,
  ];
}

/// What the typed text turned into, already resolved.
class LocalFirstReading {
  final MealTextParseResult parsed;
  final List<ResolvedMealItem> resolved;

  /// True when any row came from the model.
  final bool usedModel;
  final MealTextModelFailure? modelFailure;

  const LocalFirstReading({
    required this.parsed,
    required this.resolved,
    required this.usedModel,
    this.modelFailure,
  });
}

/// Reads [text] offline, then asks [reader] about the unclear lines only.
///
/// The text goes as typed, the reading the model had before S612, when every
/// line is unclear or the parser rejected one. Only lines with an amount are
/// searched before the model: one without is unclear whatever it matches. No
/// AI selected, or a model that failed, keeps the offline rows, with the
/// failure [reader] reported.
Future<LocalFirstReading> readLocalFirst(
  String text, {
  String? localeCode,
  required ReadMealTextUseCase reader,
  required ResolveParsedMealsUseCase resolver,
}) async {
  // S187: 3 patties are not 3 burgers here either; read() keeps the model's.
  final offline = keepPattyCounts(text, parseMealText(text));
  final items = offline.items;
  final counted = [
    for (final (i, item) in items.indexed)
      if (item.quantity != null) i,
  ];
  final resolved = List<ResolvedMealItem?>.filled(items.length, null);
  if (offline.errors.isEmpty && counted.isNotEmpty) {
    final found = await resolver.resolve([for (final i in counted) items[i]]);
    for (final (n, i) in counted.indexed) {
      resolved[i] = found[n];
    }
  }
  final unclear = [
    for (final (i, item) in resolved.indexed)
      if (item == null || !isConfidentLine(item)) i,
  ];
  if (items.isNotEmpty && unclear.isEmpty) {
    return LocalFirstReading(
      parsed: offline,
      resolved: [for (final item in resolved) item!],
      usedModel: false,
    );
  }

  final asTyped = offline.errors.isNotEmpty || unclear.length == items.length;
  final reading = await reader.read(
    asTyped ? text : [for (final i in unclear) lineText(items[i])].join(', '),
    localeCode: localeCode,
  );
  if (!reading.usedModel) {
    final missing = [
      for (final (i, item) in resolved.indexed)
        if (item == null) i,
    ];
    final found = await resolver.resolve([for (final i in missing) items[i]]);
    for (final (n, i) in missing.indexed) {
      resolved[i] = found[n];
    }
    return LocalFirstReading(
      parsed: offline,
      resolved: [for (final item in resolved) item!],
      usedModel: false,
      modelFailure: reading.modelFailure,
    );
  }

  // A model's foods are named as eaten, in English (S196, S204), and it
  // lists a dish, then what it sees of it (S206).
  final fromModel = withoutDishParts(
    await resolver.resolve(reading.result.items, fromPhoto: true),
  );
  final merged = asTyped
      ? fromModel
      : [
          // only unclear places were left empty, and the model's items fill them
          for (final item in mergeInTypedOrder(resolved, unclear, fromModel))
            item!,
        ];
  return LocalFirstReading(
    parsed: MealTextParseResult(
      items: [for (final item in merged) item.parsed],
      // Offline errors always send the text as typed, so these are all.
      errors: reading.result.errors,
    ),
    resolved: merged,
    usedModel: true,
  );
}
