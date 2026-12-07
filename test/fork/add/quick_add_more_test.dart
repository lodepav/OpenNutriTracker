import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/quick_add_bottom_sheet.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/fork/add/quick_add.dart';
import 'package:opennutritracker/generated/l10n.dart';

class _FakeAdd extends Fake implements AddIntakeUsecase {
  IntakeEntity? added;

  @override
  Future<void> addIntake(IntakeEntity intake) async => added = intake;
}

class _SavedTracked implements AddTrackedDayUsecase {
  @override
  Future<bool> hasTrackedDay(DateTime day) async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _Config extends Fake implements GetConfigUsecase {
  final bool imperial;

  _Config(this.imperial);

  @override
  Future<ConfigEntity> getConfig() async => ConfigEntity(
    true,
    true,
    false,
    AppThemeEntity.system,
    usesImperialFoodUnits: imperial,
  );
}

class _Home extends Fake implements HomeBloc {
  @override
  void add(HomeEvent event) {}
}

class _Diary extends Fake implements DiaryBloc {
  @override
  void add(DiaryEvent event) {}
}

class _Calendar extends Fake implements CalendarDayBloc {
  @override
  void add(CalendarDayEvent event) {}
}

_FakeAdd _register({bool imperial = false}) {
  final add = _FakeAdd();
  GetIt.I
    ..registerSingleton<AddIntakeUsecase>(add)
    ..registerSingleton<AddTrackedDayUsecase>(_SavedTracked())
    ..registerSingleton<GetConfigUsecase>(_Config(imperial))
    ..registerSingleton<HomeBloc>(_Home())
    ..registerSingleton<DiaryBloc>(_Diary())
    ..registerSingleton<CalendarDayBloc>(_Calendar());
  addTearDown(GetIt.I.reset);
  return add;
}

/// On a small phone, as Home's + sheet opens it.
Future<void> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(720, 1280);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              showDragHandle: true,
              builder: (_) => QuickAddBottomSheet(
                intakeType: IntakeTypeEntity.dinner,
                day: DateTime(2026, 12, 7),
                onAdded: () {},
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Finder _field(String id) => find.descendant(
  of: find.bySemanticsIdentifier(id),
  matching: find.byType(TextField),
);

Finder _more() => find.bySemanticsIdentifier('quick-add-more');

Future<void> _enter(WidgetTester tester, String id, String text) async {
  await tester.ensureVisible(_field(id));
  await tester.enterText(_field(id), text);
}

Future<void> _submit(WidgetTester tester) async {
  final submit = find.descendant(
    of: find.bySemanticsIdentifier('quick-add-submit'),
    matching: find.byType(FilledButton),
  );
  await tester.ensureVisible(submit);
  await tester.pumpAndSettle();
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

void main() {
  test('salt in g goes back to sodium in mg; empty stays unknown', () {
    final metric = quickAddNutriments(
      kcal: 200,
      carbs: 20,
      fat: null,
      protein: null,
      extras: {
        QuickAddNutrient.fiber: '3,5',
        QuickAddNutrient.sodium: '1.5',
        QuickAddNutrient.iron: '',
        QuickAddNutrient.calcium: 'x',
      },
      imperial: false,
    );
    expect(metric.energyKcal100, 200);
    expect(metric.carbohydrates100, 20);
    expect(metric.fat100, isNull);
    expect(metric.fiber100, 3.5);
    expect(metric.sodium100, closeTo(600, 1e-9));
    expect(metric.iron100, isNull);
    expect(metric.calcium100, isNull);
    expect(metric.sugars100, isNull);

    final imperial = quickAddNutriments(
      kcal: 200,
      carbs: null,
      fat: null,
      protein: null,
      extras: {QuickAddNutrient.sodium: '600'},
      imperial: true,
    );
    expect(imperial.sodium100, 600);
  });

  testWidgets('more nutrients open, and what is typed is logged', (
    tester,
  ) async {
    final add = _register();
    final semantics = tester.ensureSemantics();
    await _open(tester);

    expect(_field('quick-add-fiber'), findsNothing);
    expect(
      tester.getSemantics(_more()),
      isSemantics(
        label: 'More nutrients',
        isButton: true,
        hasExpandedState: true,
        isExpanded: false,
      ),
    );

    await tester.enterText(_field('quick-add-energy'), '300');
    await tester.tap(_more());
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(_more()),
      isSemantics(hasExpandedState: true, isExpanded: true),
    );
    expect(find.text('Salt'), findsOneWidget);

    await _enter(tester, 'quick-add-saturatedFat', '2');
    await _enter(tester, 'quick-add-sugars', '12');
    await _enter(tester, 'quick-add-fiber', '4');
    // Salt takes 3 decimals, as the edit form shows it.
    await _enter(tester, 'quick-add-sodium', '1.205');
    await _enter(tester, 'quick-add-calcium', '120');
    await _enter(tester, 'quick-add-iron', '2.5');
    await _enter(tester, 'quick-add-potassium', '300');
    await _enter(tester, 'quick-add-magnesium', '40');
    await _enter(tester, 'quick-add-vitaminD', '1.5');
    await _enter(tester, 'quick-add-vitaminB12', '0.8');
    await _submit(tester);

    final n = add.added!.meal.nutriments;
    expect(add.added!.totalKcal, closeTo(300, 1e-9));
    expect(n.saturatedFat100, 2);
    expect(n.sugars100, 12);
    expect(n.fiber100, 4);
    expect(n.sodium100, closeTo(482, 1e-9));
    expect(n.calcium100, 120);
    expect(n.iron100, 2.5);
    expect(n.potassium100, 300);
    expect(n.magnesium100, 40);
    expect(n.vitaminD100, 1.5);
    expect(n.vitaminB12100, 0.8);
    semantics.dispose();
  });

  testWidgets('imperial food units ask for sodium in mg', (tester) async {
    final add = _register(imperial: true);
    await _open(tester);
    await tester.enterText(_field('quick-add-energy'), '300');
    await tester.tap(_more());
    await tester.pumpAndSettle();
    expect(find.text('Salt'), findsNothing);
    expect(find.text('Sodium'), findsOneWidget);
    await _enter(tester, 'quick-add-sodium', '480');
    await _submit(tester);
    expect(add.added!.meal.nutriments.sodium100, 480);
  });

  testWidgets('left closed, or open and empty, the extras stay unknown', (
    tester,
  ) async {
    for (final opened in [false, true]) {
      final add = _register();
      await _open(tester);
      await tester.enterText(_field('quick-add-energy'), '300');
      if (opened) {
        await tester.tap(_more());
        await tester.pumpAndSettle();
      }
      await _submit(tester);
      final n = add.added!.meal.nutriments;
      expect(
        [
          n.saturatedFat100,
          n.sugars100,
          n.fiber100,
          n.sodium100,
          n.calcium100,
          n.iron100,
          n.potassium100,
          n.magnesium100,
          n.vitaminD100,
          n.vitaminB12100,
        ],
        everyElement(isNull),
        reason: opened ? 'opened' : 'closed',
      );
      await GetIt.I.reset();
    }
  });

  testWidgets('open, the sheet scrolls to Add over the keyboard', (
    tester,
  ) async {
    final add = _register();
    await _open(tester);
    // A 300 dp keyboard on a 640 dp phone.
    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    await tester.pumpAndSettle();
    await tester.enterText(_field('quick-add-energy'), '300');
    // The caret's own scroll first, which would undo the next one.
    await tester.pumpAndSettle();
    await tester.ensureVisible(_more());
    await tester.pumpAndSettle();
    await tester.tap(_more());
    await tester.pumpAndSettle();
    await _enter(tester, 'quick-add-vitaminB12', '0.8');
    await _submit(tester);
    expect(tester.takeException(), isNull);
    expect(add.added!.meal.nutriments.vitaminB12100, 0.8);
  });

  testWidgets('closed again, what was typed is not logged', (tester) async {
    final add = _register();
    await _open(tester);
    await tester.enterText(_field('quick-add-energy'), '300');
    await tester.tap(_more());
    await tester.pumpAndSettle();
    await _enter(tester, 'quick-add-fiber', '4');
    await tester.ensureVisible(_more());
    await tester.tap(_more());
    await tester.pumpAndSettle();
    expect(_field('quick-add-fiber'), findsNothing);
    await _submit(tester);
    expect(add.added!.meal.nutriments.fiber100, isNull);
  });
}
