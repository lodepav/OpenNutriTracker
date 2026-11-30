// The + sheet as the fork has it (S131): upstream's add_item_bottom_sheet
// tests, rewritten for the fork's AddSheet.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/utils/ai_credential_storage.dart';
import 'package:opennutritracker/fork/screens/add_meal/bulk_add_screen.dart';
import 'package:opennutritracker/fork/add/add_sheet.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/favourite_toggle_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_screen.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
// the add sheet's rows are the fork's card (D23)
// import 'package:opennutritracker/features/add_meal/presentation/widgets/meal_item_card.dart';
import 'package:opennutritracker/fork/screens/add_meal/meal_item_card.dart';
import '../../helpers/fake_favourites.dart';
import '../../helpers/test_l10n.dart';
import '../../helpers/ux_checks.dart' show cutText, pumpOnPhone;

Widget _wrapWithMaterial(Widget child) {
  return MaterialApp(
    localizationsDelegates: const [S.delegate],
    supportedLocales: S.supportedLocales,
    home: Scaffold(body: child),
  );
}

class _FakeGetIntakeUsecase implements GetIntakeUsecase {
  @override
  Future<List<IntakeEntity>> getRecentIntake() async => [
    for (var i = 0; i < 2; i++)
      IntakeEntity(
        id: 'recent-$i',
        unit: 'g',
        amount: 100,
        type: IntakeTypeEntity.lunch,
        meal: MealEntity(
          code: 'recent-$i',
          name: 'Recent $i',
          url: null,
          mealQuantity: '100',
          mealUnit: 'g',
          servingQuantity: null,
          servingUnit: null,
          servingSize: null,
          nutriments: MealNutrimentsEntity.empty(),
          source: MealSourceEntity.custom,
        ),
        dateTime: DateTime(2026, 1, 1),
      ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('Unexpected call: ${invocation.memberName}');
}

class _AiCredentials implements AiCredentialStorage {
  final bool enabled;

  _AiCredentials(this.enabled);

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Config extends Fake implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async => _Kg();
}

class _Kg extends Fake implements ConfigEntity {
  @override
  bool get usesImperialFoodUnits => false;
  @override
  Map<String, int> get mealKcalSharesPct => const {};
  @override
  BodyWeightUnit get bodyWeightUnit => BodyWeightUnit.kg;
}

Finder _withIdentifier(String identifier) => find.byWidgetPredicate(
  (widget) => widget is Semantics && widget.properties.identifier == identifier,
);

void main() {
  testWidgets('Measurements in place of Activity, the meals still there', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrapWithMaterial(AddSheet(day: DateTime(2026, 1, 1))),
    );
    await tester.pumpAndSettle();

    expect(find.text('Measurements'), findsOneWidget);
    expect(find.text(l10nEn.activityLabel), findsNothing);
    expect(find.text(l10nEn.breakfastLabel), findsOneWidget);
  });

  testWidgets('Measurements closes the sheet and opens Add measurements', (
    tester,
  ) async {
    final getIt = GetIt.instance;
    await getIt.reset();
    getIt.registerSingleton<GetConfigUsecase>(_Config());
    await initializeDateFormatting('en');
    await tester.pumpWidget(
      _wrapWithMaterial(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => AddSheet(day: DateTime(2026, 1, 1)),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Measurements'));
    await tester.pumpAndSettle();

    expect(find.byType(AddSheet), findsNothing);
    expect(find.text('Add measurements'), findsOneWidget);
    await getIt.reset();
  });

  testWidgets('recent card stars have unique identifiers', (tester) async {
    final getIt = GetIt.instance;
    await getIt.reset();
    final favourites = FakeFavourites();
    getIt.registerSingleton<GetIntakeUsecase>(_FakeGetIntakeUsecase());
    getIt.registerFactory<FavouriteToggleBloc>(
      () => FavouriteToggleBloc(favourites.get, favourites.toggle),
    );
    final handle = tester.ensureSemantics();

    await tester.pumpWidget(
      _wrapWithMaterial(AddSheet(day: DateTime(2026, 1, 1))),
    );
    await tester.pumpAndSettle();

    expect(_withIdentifier('add-item-recent-favourite-1'), findsOneWidget);
    expect(_withIdentifier('add-item-recent-favourite-2'), findsOneWidget);
    handle.dispose();
    await getIt.reset();
    await favourites.dispose();
  });

  testWidgets('at 2x with recents nothing is cut or overflows', (tester) async {
    final getIt = GetIt.instance;
    await getIt.reset();
    final favourites = FakeFavourites();
    getIt.registerSingleton<GetIntakeUsecase>(_FakeGetIntakeUsecase());
    getIt.registerFactory<FavouriteToggleBloc>(
      () => FavouriteToggleBloc(favourites.get, favourites.toggle),
    );

    await pumpOnPhone(tester, AddSheet(day: DateTime(2026, 1, 1)));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Search foods'), findsOneWidget);
    expect(cutText(tester), isEmpty);
    await getIt.reset();
    await favourites.dispose();
  });

  // the suggestion is the meal chip picked, and
  // the recent foods follow the chip
  bool selected(WidgetTester tester, String label) => tester
      .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label))
      .selected;

  testWidgets('picks the suggested meal, and only it', (tester) async {
    await tester.pumpWidget(
      _wrapWithMaterial(
        AddSheet(
          day: DateTime(2026, 1, 1),
          suggestedType: IntakeTypeEntity.lunch,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(selected(tester, l10nEn.lunchLabel), isTrue);
    for (final other in [
      l10nEn.breakfastLabel,
      l10nEn.dinnerLabel,
      l10nEn.snackLabel,
    ]) {
      expect(selected(tester, other), isFalse);
    }
    await tester.tap(find.text(l10nEn.dinnerLabel));
    await tester.pump();
    expect(selected(tester, l10nEn.dinnerLabel), isTrue);
    expect(selected(tester, l10nEn.lunchLabel), isFalse);
  });

  testWidgets('without a suggestion, one meal is still picked', (tester) async {
    await tester.pumpWidget(
      _wrapWithMaterial(AddSheet(day: DateTime(2026, 1, 1))),
    );
    await tester.pumpAndSettle();

    expect(
      tester
          .widgetList<ChoiceChip>(find.byType(ChoiceChip))
          .where((chip) => chip.selected),
      hasLength(1),
    );
  });

  testWidgets('the recent foods are the picked meal\'s, else any meal\'s', (
    tester,
  ) async {
    final getIt = GetIt.instance;
    await getIt.reset();
    final favourites = FakeFavourites();
    getIt.registerSingleton<GetIntakeUsecase>(_FakeGetIntakeUsecase());
    getIt.registerFactory<FavouriteToggleBloc>(
      () => FavouriteToggleBloc(favourites.get, favourites.toggle),
    );

    await tester.pumpWidget(
      _wrapWithMaterial(
        AddSheet(
          day: DateTime(2026, 1, 1),
          suggestedType: IntakeTypeEntity.lunch,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Recent for ${l10nEn.lunchLabel}'), findsOneWidget);
    MealItemCard first() =>
        tester.widget<MealItemCard>(find.byType(MealItemCard).first);
    expect(first().mealEntity.name, 'Recent 0');
    expect(first().addMealType, AddMealType.lunchType);

    await tester.tap(find.text(l10nEn.snackLabel));
    await tester.pumpAndSettle();
    expect(find.text(l10nEn.recentlyAddedLabel), findsOneWidget);
    // Logged with lunch, the foods now go to the snack.
    expect(first().mealEntity.name, 'Recent 0');
    expect(first().addMealType, AddMealType.snackType);

    await getIt.reset();
    await favourites.dispose();
  });

  testWidgets('search opens the food search for the picked meal', (
    tester,
  ) async {
    final pushed = <RouteSettings>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        onGenerateRoute: (settings) {
          if (settings.name != '/') pushed.add(settings);
          return MaterialPageRoute(
            settings: settings,
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => AddSheet(
                    day: DateTime(2026, 1, 1),
                    suggestedType: IntakeTypeEntity.lunch,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          );
        },
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10nEn.dinnerLabel));
    await tester.pump();
    // A button named for what it opens, read with the meal it adds to.
    expect(
      tester.getSemantics(find.bySemanticsIdentifier('add-item-search')),
      isSemantics(
        label: 'Search foods for Dinner',
        isButton: true,
        hasTapAction: true,
      ),
    );
    await tester.tap(find.text('Search foods'));
    await tester.pumpAndSettle();

    expect(pushed.single.name, NavigationOptions.addMealRoute);
    final args = pushed.single.arguments as AddMealScreenArguments;
    expect(args.mealType, AddMealType.dinnerType);
    expect(args.day, DateTime(2026, 1, 1));
    expect(find.text(l10nEn.dinnerLabel), findsNothing, reason: 'closed');
  });

  testWidgets('offers search, Quick add, Scan, Recipes and Measurements', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrapWithMaterial(AddSheet(day: DateTime(2026, 1, 1))),
    );
    await tester.pumpAndSettle();

    for (final id in [
      'add-item-search',
      'add-item-quick-add',
      'add-item-scan',
      'add-item-recipes',
      'add-item-measurements',
    ]) {
      expect(_withIdentifier(id), findsOneWidget, reason: id);
    }
  });

  testWidgets('no "Log with AI" while AI meal assistance is off', (
    tester,
  ) async {
    final getIt = GetIt.instance;
    await getIt.reset();
    getIt.registerSingleton<AiCredentialStorage>(_AiCredentials(false));
    await tester.pumpWidget(
      _wrapWithMaterial(AddSheet(day: DateTime(2026, 1, 1))),
    );
    await tester.pumpAndSettle();

    expect(find.text('Log with AI'), findsNothing);
    await getIt.reset();
  });

  testWidgets('"Log with AI" opens Add several items for the picked meal', (
    tester,
  ) async {
    final getIt = GetIt.instance;
    await getIt.reset();
    getIt.registerSingleton<AiCredentialStorage>(_AiCredentials(true));
    final pushed = <RouteSettings>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        onGenerateRoute: (settings) {
          if (settings.name != '/') pushed.add(settings);
          return MaterialPageRoute(
            settings: settings,
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => AddSheet(
                    day: DateTime(2026, 1, 1),
                    usesImperialUnits: true,
                    suggestedType: IntakeTypeEntity.lunch,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          );
        },
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10nEn.dinnerLabel));
    await tester.pump();
    await tester.tap(find.text('Log with AI'));
    await tester.pumpAndSettle();

    expect(pushed.single.name, NavigationOptions.bulkAddRoute);
    final args = pushed.single.arguments as BulkAddScreenArguments;
    expect(args.intakeTypeEntity, IntakeTypeEntity.dinner);
    expect(args.day, DateTime(2026, 1, 1));
    expect(args.usesImperialUnits, isTrue);
    await getIt.reset();
  });

  group('the day it adds to, opened from the centre +', () {
    final today = DateTime(2026, 11, 15, 9, 30);
    setUpAll(initializeDateFormatting);

    test('nothing said while the Diary is on today, or is not shown', () {
      expect(
        addsToTodayLine(diaryDay: DateTime(2026, 11, 15), today: today),
        isNull,
      );
      expect(addsToTodayLine(diaryDay: null, today: today), isNull);
    });

    test('the Diary on another day: the line names today', () {
      expect(
        addsToTodayLine(
          diaryDay: DateTime(2026, 11, 12),
          today: today,
          locale: 'en',
        ),
        'Adds to today, Sunday, November 15',
      );
    });

    testWidgets('the sheet shows the line under its title', (tester) async {
      await tester.pumpWidget(
        _wrapWithMaterial(
          AddSheet(day: today, diaryDay: DateTime(2026, 11, 12)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Adds to today, Sunday, November 15'), findsOneWidget);
    });

    testWidgets('a sheet opened for a day of its own says nothing', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapWithMaterial(AddSheet(day: DateTime(2026, 11, 12))),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add-item-day')), findsNothing);
    });
  });
}
