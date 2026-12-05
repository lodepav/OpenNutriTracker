import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/ai_credential_storage.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/meal_text_interpreter.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/read_meal_photo_usecase.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/read_meal_text_usecase.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/resolve_parsed_meals_usecase.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/search_products_usecase.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/bulk_add_bloc.dart';
import 'package:opennutritracker/features/add_meal/util/meal_text_parser.dart';
import 'package:opennutritracker/fork/bulk/local_first.dart';

MealEntity _meal(String name) => MealEntity(
  code: name,
  name: name,
  url: null,
  mealQuantity: null,
  mealUnit: null,
  servingQuantity: null,
  servingUnit: null,
  servingSize: null,
  source: MealSourceEntity.off,
  nutriments: MealNutrimentsEntity.empty(),
);

ResolvedMealItem _resolved(
  ParsedMealItem parsed, {
  bool found = true,
  double confidence = 1,
}) => ResolvedMealItem(
  parsed: parsed,
  candidates: found ? [_meal(parsed.query)] : const [],
  selectedIndex: 0,
  confidence: found ? confidence : 0,
);

class _Search implements SearchProductsUseCase {
  final Map<String, List<MealEntity>> results;
  final searched = <String>[];

  _Search(this.results);

  @override
  Future<SearchProductsResult> searchOFFProductsByString(
    String searchString, {
    bool skipRemote = false,
  }) async {
    searched.add(searchString);
    return SearchProductsResult(
      meals: results[searchString] ?? const [],
      remoteSourceEmpty: false,
    );
  }

  @override
  Future<SearchProductsResult> searchFDCFoodByString(
    String searchString, {
    bool skipRemote = false,
    bool forResolution = false,
  }) async => const SearchProductsResult(meals: [], remoteSourceEmpty: false);

  @override
  Future<MealEntity?> fetchFullOffRecord(MealEntity meal) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Counts its calls and keeps what it was sent; never a network.
class _CountingInterpreter implements MealTextInterpreter {
  final List<ParsedMealItem> items;
  final MealInterpreterException? failure;
  final inputs = <String>[];

  _CountingInterpreter({this.items = const [], this.failure});

  @override
  Future<MealTextParseResult> interpret(
    String input, {
    String? localeCode,
  }) async {
    inputs.add(input);
    if (failure case final failure?) throw failure;
    return MealTextParseResult(items: items, errors: const []);
  }
}

class _Storage implements FlutterSecureStorage {
  final Map<String, String> values;

  _Storage(this.values);

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => values[key];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _withKey = {
  'AiTermsAcceptedTag': 'true',
  'AiApiKeyTag.anthropic': 'sk-test',
  'AiAssistEnabledTag': 'true',
};

final _catalogue = {
  'eggs': [_meal('Egg')],
  'skyr': [_meal('Skyr')],
  'banana': [_meal('Banana')],
  'bread': [_meal('Bread')],
  'mystery mix': [_meal('Mystery Mix')],
};

BulkAddBloc _bloc(
  _CountingInterpreter interpreter, {
  Map<String, String> storage = _withKey,
  _Search? search,
}) => BulkAddBloc(
  ResolveParsedMealsUseCase(search ?? _Search(_catalogue)),
  ReadMealTextUseCase(
    AiCredentialStorage(_Storage(storage)),
    (_) => interpreter,
  ),
  ReadMealPhotoUseCase(
    AiCredentialStorage(_Storage(const {})),
    (_) => throw StateError('no photo here'),
  ),
  localFirst: true,
);

Future<BulkAddLoadedState> _parse(BulkAddBloc bloc, String text) async {
  bloc.add(ParseBulkTextEvent(text: text, usesImperialUnits: false));
  return await bloc.stream.firstWhere((s) => s is BulkAddLoadedState)
      as BulkAddLoadedState;
}

List<String?> _names(BulkAddLoadedState state) => [
  for (final row in state.rows) row.resolved.selected?.name,
];

void main() {
  group('isConfidentLine', () {
    test('a match above the floor with an amount is confident', () {
      expect(
        isConfidentLine(
          _resolved(
            const ParsedMealItem(query: 'skyr', quantity: 200, unit: 'g'),
          ),
        ),
        isTrue,
      );
    });

    test('no match is unclear', () {
      expect(
        isConfidentLine(
          _resolved(
            const ParsedMealItem(query: 'xyz', quantity: 1),
            found: false,
          ),
        ),
        isFalse,
      );
    });

    test('a match below the floor is unclear', () {
      expect(
        isConfidentLine(
          _resolved(
            const ParsedMealItem(query: 'eggs', quantity: 2),
            confidence: kResolutionConfidenceFloor - 0.01,
          ),
        ),
        isFalse,
      );
    });

    test('no amount the parser could read is unclear', () {
      expect(
        isConfidentLine(_resolved(const ParsedMealItem(query: 'a banana'))),
        isFalse,
      );
    });
  });

  group('lineText', () {
    test('writes the amount back before the food', () {
      expect(
        lineText(const ParsedMealItem(query: 'skyr', quantity: 200, unit: 'g')),
        '200 g skyr',
      );
      expect(
        lineText(const ParsedMealItem(query: 'eggs', quantity: 2)),
        '2 eggs',
      );
      expect(
        lineText(
          const ParsedMealItem(query: 'milk', quantity: 1.5, unit: 'ml'),
        ),
        '1.5 ml milk',
      );
      expect(lineText(const ParsedMealItem(query: 'a banana')), 'a banana');
    });
  });

  group('mergeInTypedOrder', () {
    test('one answer a line takes each line its place', () {
      expect(mergeInTypedOrder(['a', 'B', 'c', 'D'], [1, 3], ['b', 'd']), [
        'a',
        'b',
        'c',
        'd',
      ]);
    });

    test('any other count stands where the first unclear line was', () {
      expect(
        mergeInTypedOrder(['a', 'B', 'c', 'D'], [1, 3], ['b1', 'b2', 'd']),
        ['a', 'b1', 'b2', 'd', 'c'],
      );
      expect(mergeInTypedOrder(['a', 'B'], [1], <String>[]), ['a']);
    });

    test('nothing unclear is the offline list', () {
      expect(mergeInTypedOrder(['a', 'b'], [], ['x']), ['a', 'b']);
    });
  });

  group('typed meals resolve offline first', () {
    test('every line confident: the model is not asked', () async {
      final interpreter = _CountingInterpreter();
      final bloc = _bloc(interpreter);
      addTearDown(bloc.close);

      final state = await _parse(bloc, '2 eggs, 200 g skyr');

      expect(interpreter.inputs, isEmpty);
      expect(_names(state), ['Egg', 'Skyr']);
      expect(state.source, BulkAddReadSource.parser);
      expect(state.modelFailure, isNull);
    });

    test(
      'mixed: one call with only the unclear lines, rows in typed order',
      () async {
        final interpreter = _CountingInterpreter(
          items: const [ParsedMealItem(query: 'banana', quantity: 1)],
        );
        final bloc = _bloc(interpreter);
        addTearDown(bloc.close);

        final state = await _parse(bloc, '2 eggs, a banana, 200 g skyr');

        expect(interpreter.inputs, ['a banana']);
        expect(_names(state), ['Egg', 'Banana', 'Skyr']);
        expect(state.rows.first.amountText, '2');
        expect(state.rows.last.amountText, '200');
        expect(state.source, BulkAddReadSource.model);
      },
    );

    test(
      'unclear lines apart keep their places, amounts sent with them',
      () async {
        final interpreter = _CountingInterpreter(
          items: const [
            ParsedMealItem(query: 'bread', quantity: 2),
            ParsedMealItem(query: 'mystery mix', quantity: 100, unit: 'g'),
          ],
        );
        final bloc = _bloc(interpreter);
        addTearDown(bloc.close);

        final state = await _parse(bloc, 'bread, 2 eggs, 100 g mystery stew');

        expect(interpreter.inputs, ['bread, 100 g mystery stew']);
        expect(_names(state), ['Bread', 'Egg', 'Mystery Mix']);
      },
    );

    test('every line unclear: the text goes as typed', () async {
      final interpreter = _CountingInterpreter(
        items: const [ParsedMealItem(query: 'banana', quantity: 1)],
      );
      final bloc = _bloc(interpreter);
      addTearDown(bloc.close);

      final state = await _parse(bloc, 'a banana');

      expect(interpreter.inputs, ['a banana']);
      expect(_names(state), ['Banana']);
      expect(state.source, BulkAddReadSource.model);
    });

    test('a failed model keeps the offline rows and says why', () async {
      final interpreter = _CountingInterpreter(
        failure: const MealInterpreterException(
          'unauthorized',
          failure: MealInterpreterFailure.auth,
          statusCode: 401,
        ),
      );
      final bloc = _bloc(interpreter);
      addTearDown(bloc.close);

      final state = await _parse(bloc, '2 eggs, a banana, 200 g skyr');

      expect(interpreter.inputs, ['a banana']);
      expect(state.rows.map((r) => r.resolved.parsed.query), [
        'eggs',
        'a banana',
        'skyr',
      ]);
      expect(_names(state), ['Egg', null, 'Skyr']);
      expect(state.modelFailure, MealTextModelFailure.auth);
      expect(state.source, BulkAddReadSource.parser);
    });

    test('a bad key goes unnoticed while every line is confident', () async {
      // The cost of not asking: the notice waits for a line that needs it.
      final interpreter = _CountingInterpreter(
        failure: const MealInterpreterException(
          'unauthorized',
          failure: MealInterpreterFailure.auth,
          statusCode: 401,
        ),
      );
      final bloc = _bloc(interpreter);
      addTearDown(bloc.close);

      final state = await _parse(bloc, '100 g skyr');

      expect(interpreter.inputs, isEmpty);
      expect(state.modelFailure, isNull);
      expect(_names(state), ['Skyr']);
    });

    test('no AI selected: the parser rows, nothing built', () async {
      final interpreter = _CountingInterpreter();
      final bloc = _bloc(interpreter, storage: const {});
      addTearDown(bloc.close);

      final state = await _parse(bloc, '2 eggs, a banana, 200 g skyr');

      expect(interpreter.inputs, isEmpty);
      expect(state.rows.map((r) => r.resolved.parsed.query), [
        'eggs',
        'a banana',
        'skyr',
      ]);
      expect(state.source, BulkAddReadSource.parser);
      expect(state.modelFailure, isNull);
    });

    test('a line the parser rejected sends the text as typed', () async {
      final interpreter = _CountingInterpreter(
        items: const [
          ParsedMealItem(query: 'skyr', quantity: 200, unit: 'g'),
          ParsedMealItem(query: 'banana', quantity: 2),
        ],
      );
      final bloc = _bloc(interpreter);
      addTearDown(bloc.close);

      final state = await _parse(bloc, '200 g skyr, 🍌🍌');

      expect(interpreter.inputs, ['200 g skyr, 🍌🍌']);
      expect(_names(state), ['Skyr', 'Banana']);
      expect(state.parseErrors, isEmpty);
      expect(state.source, BulkAddReadSource.model);
    });

    test('a rejected line with no AI keeps the rows and the error', () async {
      final interpreter = _CountingInterpreter();
      final bloc = _bloc(interpreter, storage: const {});
      addTearDown(bloc.close);

      final state = await _parse(bloc, '200 g skyr, 🍌🍌');

      expect(interpreter.inputs, isEmpty);
      expect(_names(state), ['Skyr']);
      expect(state.parseErrors, hasLength(1));
      expect(state.source, BulkAddReadSource.parser);
    });

    test('a line with no amount is not searched before the model', () async {
      final search = _Search(_catalogue);
      final interpreter = _CountingInterpreter(
        items: const [ParsedMealItem(query: 'banana', quantity: 1)],
      );
      final bloc = _bloc(interpreter, search: search);
      addTearDown(bloc.close);

      final state = await _parse(bloc, '2 eggs, a banana');

      expect(interpreter.inputs, ['a banana']);
      expect(search.searched, isNot(contains('a banana')));
      expect(_names(state), ['Egg', 'Banana']);
    });

    test('no line with an amount goes straight to the model', () async {
      final search = _Search(_catalogue);
      final interpreter = _CountingInterpreter(
        items: const [
          ParsedMealItem(query: 'banana', quantity: 1),
          ParsedMealItem(query: 'bread', quantity: 2),
        ],
      );
      final bloc = _bloc(interpreter, search: search);
      addTearDown(bloc.close);

      final state = await _parse(bloc, 'a banana, bread');

      expect(interpreter.inputs, ['a banana, bread']);
      expect(search.searched, isNot(contains('a banana')));
      expect(_names(state), ['Banana', 'Bread']);
    });

    test('no amount and no AI still searches the lines', () async {
      final bloc = _bloc(_CountingInterpreter(), storage: const {});
      addTearDown(bloc.close);

      final state = await _parse(bloc, 'a banana, bread');

      expect(_names(state), [null, 'Bread']);
    });
  });
}
