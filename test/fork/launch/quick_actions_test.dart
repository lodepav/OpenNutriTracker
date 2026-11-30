import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:get_it/get_it.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/ai_credential_storage.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/fork/launch/quick_actions.dart';
import 'package:opennutritracker/fork/layout/arrange_screen.dart';
import 'package:opennutritracker/fork/layout/home_layout.dart';
import 'package:opennutritracker/fork/layout/layout_store.dart';
import 'package:opennutritracker/generated/l10n.dart';

class _Config extends Fake implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async => _ImperialOff();
}

class _ImperialOff extends Fake implements ConfigEntity {
  @override
  bool get usesImperialFoodUnits => false;
  @override
  Map<String, int> get mealKcalSharesPct => const {};
  @override
  BodyWeightUnit get bodyWeightUnit => BodyWeightUnit.kg;
}

class _Ai extends Fake implements AiCredentialStorage {
  bool on;
  _Ai(this.on);

  @override
  Future<bool> isEnabled() async => on;
}

/// In memory, as real Hive hangs under `testWidgets`.
class _Memory extends LayoutStore {
  _Memory(super.key);

  @override
  Future<void> save(Layout layout) async =>
      LayoutStore.current(key).value = layout;
}

void main() {
  final layout = LayoutStore.current(homeQuickActionsKey);
  tearDown(GetIt.instance.reset);
  tearDown(() => layout.value = (order: const [], hidden: const {}));

  Future<List<String>> pump(WidgetTester tester, {bool ai = false}) async {
    final opened = <String>[];
    GetIt.instance
      ..registerSingleton<GetConfigUsecase>(_Config())
      ..registerSingleton<AiCredentialStorage>(_Ai(ai));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        onGenerateRoute: (settings) {
          opened.add(settings.name!);
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const Scaffold(body: QuickActions()),
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    opened.clear();
    return opened;
  }

  testWidgets('no Photo log while AI meal assistance is off', (tester) async {
    await pump(tester);
    expect(find.text('Scan'), findsOneWidget);
    expect(find.text('Weigh in'), findsOneWidget);
    expect(find.text('Photo log'), findsNothing);
  });

  testWidgets('the tiles\' icons are one family, the rounded set', (
    tester,
  ) async {
    await pump(tester, ai: true);
    expect(find.byIcon(Icons.photo_camera_rounded), findsOneWidget);
    expect(find.byIcon(Icons.monitor_weight_rounded), findsOneWidget);
    expect(find.byIcon(Icons.photo_camera_outlined), findsNothing);
    expect(find.byIcon(Icons.monitor_weight_outlined), findsNothing);
  });

  testWidgets('Photo log while AI meal assistance is on', (tester) async {
    await pump(tester, ai: true);
    expect(find.text('Photo log'), findsOneWidget);
  });

  testWidgets('Photo log follows the setting each time Home shows again', (
    tester,
  ) async {
    final ai = _Ai(false);
    GetIt.instance
      ..registerSingleton<GetConfigUsecase>(_Config())
      ..registerSingleton<AiCredentialStorage>(ai);
    final shown = ValueNotifier(true);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: shown,
            builder: (_, on, child) => TickerMode(enabled: on, child: child!),
            child: const QuickActions(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Photo log'), findsNothing);

    // Turned on in Settings, over Home.
    shown.value = false;
    await tester.pump();
    ai.on = true;
    shown.value = true;
    await tester.pumpAndSettle();
    expect(find.text('Photo log'), findsOneWidget);

    shown.value = false;
    await tester.pump();
    ai.on = false;
    shown.value = true;
    await tester.pumpAndSettle();
    expect(find.text('Photo log'), findsNothing);
  });

  testWidgets('each opens straight away, without the + sheet', (tester) async {
    final opened = await pump(tester);
    await tester.tap(find.bySemanticsIdentifier('home-quick-scan'));
    await tester.pump();
    await tester.pump();
    expect(opened, [NavigationOptions.scannerRoute]);
  });

  testWidgets('search opens the food search', (tester) async {
    layout.value = (order: ['search'], hidden: const {});
    final opened = await pump(tester);
    await tester.tap(find.bySemanticsIdentifier('home-quick-search'));
    await tester.pump();
    await tester.pump();
    expect(opened, [NavigationOptions.addMealRoute]);
  });

  testWidgets('a fresh profile has no Search: the + sheet opens on it', (
    tester,
  ) async {
    await pump(tester);
    expect(find.bySemanticsIdentifier('home-quick-search'), findsNothing);
    expect(find.bySemanticsIdentifier('home-quick-scan'), findsOneWidget);
  });

  testWidgets('switched on in Arrange Home, Search shows; the rest as '
      'arranged', (tester) async {
    GetIt.instance
      ..registerSingleton<GetConfigUsecase>(_Config())
      ..registerSingleton<AiCredentialStorage>(_Ai(false));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        home: Builder(
          builder: (context) => ArrangeScreen(
            title: 'Arrange Home',
            lists: [
              ArrangeList(
                title: 'Quick actions',
                store: _Memory(homeQuickActionsKey),
                names: homeQuickActionNames(context, ai: false),
                optional: optionalQuickActions,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('arrange-search')));
    await tester.tap(find.byKey(const ValueKey('arrange-scan')));
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        home: const Scaffold(body: QuickActions()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsIdentifier('home-quick-search'), findsOneWidget);
    expect(find.bySemanticsIdentifier('home-quick-scan'), findsNothing);
    expect(find.bySemanticsIdentifier('home-quick-weigh-in'), findsOneWidget);
  });

  testWidgets('Measure opens Add measurements over Home', (tester) async {
    await initializeDateFormatting('en');
    await pump(tester);
    await tester.tap(find.bySemanticsIdentifier('home-quick-measure'));
    await tester.pumpAndSettle();
    expect(find.text('Add measurements'), findsOneWidget);
  });

  testWidgets('the meal plan is a tile away', (tester) async {
    await pump(tester);
    expect(find.bySemanticsIdentifier('home-quick-meal-plan'), findsOneWidget);
    expect(find.text('Meal plan'), findsOneWidget);
  });

  testWidgets('at 200% text the tiles fit', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pump(tester, ai: true);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 780),
          textScaler: TextScaler.linear(2),
        ),
        child: MaterialApp(
          localizationsDelegates: const [S.delegate],
          supportedLocales: S.supportedLocales,
          home: const Scaffold(body: QuickActions()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
