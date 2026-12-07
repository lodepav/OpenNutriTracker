import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/favourite_meal_repository.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/edit_meal/presentation/bloc/edit_meal_bloc.dart';
import 'package:opennutritracker/features/edit_meal/presentation/edit_meal_screen.dart';
import 'package:opennutritracker/fork/off/off_contribution.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../helpers/test_l10n.dart';

// S613, S614 (D81): an Open Food Facts product edited from an EU label
// adds up with its fibre, is saved as the user's own food, and a kcal that
// does not add up can take the macros' value from the warning.
void main() {
  final getIt = GetIt.instance;
  late _Library library;

  setUp(() {
    library = _Library();
    getIt.registerFactory<EditMealBloc>(
      () => EditMealBloc(
        _Config(),
        library,
        _ConfigRepository(),
        _Favourites(),
        _Intakes(),
      ),
    );
    // The product's picture slot asks for the image cache.
    getIt.registerSingleton<CacheManager>(_NoCache());
  });
  tearDown(() => getIt.reset());

  // 4750020001605 as its label reads, per 100 g.
  MealEntity product({required double kcal}) => MealEntity(
    code: '4750020001605',
    name: 'Buckwheat crispbread',
    url: null,
    mealQuantity: null,
    mealUnit: 'g',
    servingQuantity: null,
    servingUnit: 'g',
    servingSize: null,
    nutriments: MealNutrimentsEntity(
      energyKcal100: kcal,
      carbohydrates100: 61,
      fat100: 3.3,
      proteins100: 10,
      sugars100: 0.7,
      saturatedFat100: 0.4,
      fiber100: 12,
      // Salt shows "0.013", which is 5.2 mg: an untouched field keeps 5.
      sodium100: 5,
    ),
    source: MealSourceEntity.off,
  );

  Future<void> pump(
    WidgetTester tester,
    MealEntity meal, {
    bool kilojoules = false,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<EnergyUnitProvider>(
        create: (_) => EnergyUnitProvider(usesKilojoules: kilojoules),
        child: MaterialApp(
          localizationsDelegates: const [S.delegate],
          supportedLocales: S.supportedLocales,
          onGenerateInitialRoutes: (_) => [
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('food page')),
            ),
            MaterialPageRoute<void>(
              settings: RouteSettings(
                arguments: EditMealScreenArguments(
                  DateTime(2026, 12, 7),
                  meal,
                  IntakeTypeEntity.lunch,
                  false,
                  editOnly: true,
                ),
              ),
              builder: (_) => const EditMealScreen(),
            ),
          ],
          onGenerateRoute: (_) => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, l10nEn.buttonSaveLabel));
    await tester.pumpAndSettle();
  }

  testWidgets('the EU label saves without a warning, as the user\'s food', (
    tester,
  ) async {
    await pump(tester, product(kcal: 336));
    await save(tester);

    expect(find.text(l10nEn.inconsistentNutritionWarningTitle), findsNothing);
    final saved = MealEntity.fromMealDBO(library.saves.single);
    expect(saved.source, MealSourceEntity.custom);
    expect(saved.code, '4750020001605');
    expect(saved.nutriments.energyKcal100, 336);
    expect(saved.nutriments.fiber100, 12);
    expect(saved.nutriments.sodium100, 5);
  });

  testWidgets('metric edits salt in g; sodium is stored in mg', (
    tester,
  ) async {
    await pump(tester, product(kcal: 336));
    expect(find.text('Salt'), findsOneWidget);
    final salt = find.widgetWithText(TextField, '0.013');
    expect(salt, findsOneWidget);

    // 3 decimals, as the field shows them.
    await tester.enterText(salt, '0.005');
    await save(tester);
    final saved = MealEntity.fromMealDBO(library.saves.single);
    expect(saved.nutriments.sodium100, 2);
  });

  testWidgets('the warning offers the macros\' kcal, and Save takes it', (
    tester,
  ) async {
    await pump(tester, product(kcal: 400));
    await save(tester);

    expect(find.text(l10nEn.inconsistentNutritionWarningTitle), findsOneWidget);
    await tester.tap(find.text('Use 338 kcal'));
    await tester.pumpAndSettle();
    expect(library.saves, isEmpty);
    expect(find.widgetWithText(TextField, '338'), findsOneWidget);

    await save(tester);
    expect(find.text(l10nEn.inconsistentNutritionWarningTitle), findsNothing);
    final saved = MealEntity.fromMealDBO(library.saves.single);
    expect(saved.nutriments.energyKcal100, 338);
  });

  testWidgets('in kJ the warning offers the macros\' kJ', (tester) async {
    await pump(tester, product(kcal: 400), kilojoules: true);
    await save(tester);

    expect(find.text(l10nEn.inconsistentNutritionWarningTitle), findsOneWidget);
    // 338 kcal is 1414 kJ.
    await tester.tap(find.text('Use 1414 kJ'));
    await tester.pumpAndSettle();
    expect(library.saves, isEmpty);
    expect(find.widgetWithText(TextField, '1414'), findsOneWidget);
  });

  testWidgets('a value the edit left alone is no correction for Open Food '
      'Facts', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    await OffAccountStore(const FlutterSecureStorage()).save(
      const OffAccount(enabled: true, userId: 'me', password: 'pw'),
    );
    PackageInfo.setMockInitialValues(
      appName: 'OpenBite',
      packageName: 'test',
      version: '1.0',
      buildNumber: '1',
      buildSignature: '',
    );
    // Open Food Facts has the label, but fat at 3.0 where the cached
    // product the user opened says 3.3.
    getIt.registerSingleton<http.Client>(
      MockClient((request) async {
        if (request.method != 'GET') return http.Response('{}', 500);
        return http.Response(
          jsonEncode({
            'product': {
              'product_name': 'Buckwheat crispbread',
              'nutriments': {
                'energy-kcal_100g': 336,
                'carbohydrates_100g': 61,
                'fat_100g': 3.0,
                'proteins_100g': 10,
                'sugars_100g': 0.7,
                'saturated-fat_100g': 0.4,
                'fiber_100g': 12,
                'salt_100g': 0.0125,
              },
            },
          }),
          200,
        );
      }),
    );
    await pump(tester, product(kcal: 336));
    await save(tester);

    expect(library.saves, hasLength(1));
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Open Food Facts already has this product'),
        findsOneWidget);
  });
}

class _NoCache extends Fake implements CacheManager {}

class _Library implements CustomMealDataSource {
  final saves = <MealDBO>[];
  final meals = <MealDBO>[];

  @override
  List<MealDBO> getAllCustomMeals() => meals;

  @override
  Future<void> saveCustomMeal(MealDBO mealDBO, {MealDBO? previous}) async {
    saves.add(mealDBO);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _Intakes implements IntakeRepository {
  @override
  Future<int> moveCustomMealInEveryProfile({
    required String fromMealKey,
    required MealDBO toMeal,
  }) async => 0;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _Config implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async =>
      const ConfigEntity(
        true,
        true,
        true,
        AppThemeEntity.system,
        usesImperialUnits: false,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _ConfigRepository implements ConfigRepository {
  @override
  Future<String?> getCustomMealFormMode() async =>
      CustomMealFormMode.advanced.name;

  @override
  Future<void> setCustomMealFormMode(String mode) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _Favourites implements FavouriteMealRepository {
  @override
  Future<void> moveFavourite(MealEntity previous, MealEntity updated) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}
