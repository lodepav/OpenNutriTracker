import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/meal_type_suggester.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_screen.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/quick_add_bottom_sheet.dart';
import 'package:opennutritracker/features/home/presentation/widgets/quick_weight_widget.dart';
import 'package:opennutritracker/features/scanner/scanner_screen.dart';
import 'package:opennutritracker/fork/adaptive/auto_check_in.dart';
import 'package:opennutritracker/fork/basket/basket_ui.dart'
    show refreshAfterLogging;
import 'package:opennutritracker/fork/body/body_card.dart' show addMeasurements;
import 'package:opennutritracker/fork/body/measurement_store.dart'
    show BodyMetric;
import 'package:opennutritracker/fork/plan/plan_screen.dart';
import 'package:opennutritracker/fork/screens/add_meal/bulk_add_screen.dart';
import 'package:opennutritracker/fork/screens/profile/weight_history_screen.dart';

/// What a launcher shortcut or a share asks of the app (S167).
sealed class LaunchAction {
  const LaunchAction();

  /// From the Android side's map; null for a kind this build doesn't know.
  static LaunchAction? parse(Map<Object?, Object?>? payload) {
    final path = payload?['path'];
    final text = payload?['text'];
    return switch (payload?['kind']) {
      'scan' => const ScanAction(),
      'photo' => const PhotoAction(),
      'quickAdd' => const QuickAddAction(),
      'weighIn' => const WeighInAction(),
      'sharedPhoto' when path is String => SharedPhotoAction(path),
      'sharedText' when text is String && text.trim().isNotEmpty =>
        SharedTextAction(text.trim()),
      _ => null,
    };
  }
}

/// Food search, from Home's quick actions.
class SearchAction extends LaunchAction {
  const SearchAction();
}

/// The meal plan, from Home's quick actions.
class PlanAction extends LaunchAction {
  const PlanAction();
}

class ScanAction extends LaunchAction {
  const ScanAction();
}

class PhotoAction extends LaunchAction {
  const PhotoAction();
}

class QuickAddAction extends LaunchAction {
  const QuickAddAction();
}

class WeighInAction extends LaunchAction {
  const WeighInAction();
}

/// The weigh-in dialog over the screen showing, as the weight tile's +
/// opens it: Home's Weigh in tile and the weigh-in reminder's tap.
class WeighInDialogAction extends LaunchAction {
  const WeighInDialogAction();
}

/// The Add measurements dialog over the screen showing: Home's Measure
/// tile and the + sheet's Measurements.
class MeasureAction extends LaunchAction {
  const MeasureAction();
}

/// An image shared from another app, copied into the cache.
class SharedPhotoAction extends LaunchAction {
  final String path;

  const SharedPhotoAction(this.path);
}

/// Text shared from another app: a meal to read, or a recipe link.
class SharedTextAction extends LaunchAction {
  final String text;

  const SharedTextAction(this.text);
}

/// Seam S167: around the main screen, opens what a shortcut or a share
/// asked for, once on mounting (a cold start) and whenever Android says
/// another arrived. Below the main screen, so only an onboarded profile
/// gets one. Taps from inside the app's own Dart (a notification's) come
/// through [deliver]. It also runs automatic check-ins on mounting and on
/// each resume, Home's card being hideable.
class LaunchActionHost extends StatefulWidget {
  final Widget child;

  const LaunchActionHost({super.key, required this.child});

  /// Kept until a host is up, so a tap that started the app waits for the
  /// main screen.
  static final _pending = ValueNotifier<LaunchAction?>(null);

  /// Opens [action] once the main screen is up, or now when it is.
  static void deliver(LaunchAction action) => _pending.value = action;

  @override
  State<LaunchActionHost> createState() => _LaunchActionHostState();
}

class _LaunchActionHostState extends State<LaunchActionHost> {
  static const _channel = MethodChannel('openbite/launch');
  static final _log = Logger('LaunchActions');
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    AutoCheckIn.run();
    _lifecycle = AppLifecycleListener(onResume: AutoCheckIn.run);
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'launch') await _consume();
    });
    _consume();
    LaunchActionHost._pending.addListener(_openPending);
    _openPending();
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    _lifecycle.dispose();
    LaunchActionHost._pending.removeListener(_openPending);
    super.dispose();
  }

  void _openPending() {
    final action = LaunchActionHost._pending.value;
    if (action == null) return;
    LaunchActionHost._pending.value = null;
    openLaunchAction(context, action);
  }

  Future<void> _consume() async {
    Map<Object?, Object?>? payload;
    try {
      payload = await _channel.invokeMethod<Map<Object?, Object?>>('consume');
    } on MissingPluginException {
      return; // tests, and platforms without the channel
    } catch (e) {
      _log.info('No launch action read: $e');
      return;
    }
    final action = LaunchAction.parse(payload);
    if (action == null || !mounted) return;
    await openLaunchAction(context, action);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Opens what [action] asks for, for today and the time's meal: a shortcut,
/// a share, or one of Home's quick actions.
Future<void> openLaunchAction(BuildContext context, LaunchAction action) async {
  final now = DateTime.now();
  final config = await locator<GetConfigUsecase>().getConfig();
  final type = MealTypeSuggester.suggestFromTime(
    now,
    mealSharesPct: config.mealKcalSharesPct,
  );
  final imperial = config.usesImperialFoodUnits;
  if (!context.mounted) return;
  final navigator = Navigator.of(context);
  BulkAddScreenArguments bulk({
    bool startWithPhoto = false,
    String? photoPath,
    String? text,
  }) => BulkAddScreenArguments(
    type,
    now,
    imperial,
    startWithPhoto: startWithPhoto,
    sharedPhotoPath: photoPath,
    sharedText: text,
  );
  switch (action) {
    case SearchAction():
      navigator.pushNamed(
        NavigationOptions.addMealRoute,
        arguments: AddMealScreenArguments(
          AddMealExtension.fromIntakeTypeEntity(type),
          now,
        ),
      );
    case PlanAction():
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const MealPlanScreen()),
      );
    case ScanAction():
      navigator.pushNamed(
        NavigationOptions.scannerRoute,
        arguments: ScannerScreenArguments(now, type),
      );
    case PhotoAction():
      navigator.pushNamed(
        NavigationOptions.bulkAddRoute,
        arguments: bulk(startWithPhoto: true),
      );
    case QuickAddAction():
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        // only the sheet closes, back on the screen it opened over, not a
        // fresh Home
        builder: (_) =>
            QuickAddBottomSheet(intakeType: type, day: now, onAdded: () {}),
      );
    case WeighInAction():
      navigator.pushNamed(
        NavigationOptions.weightHistoryRoute,
        arguments: const WeighInOnOpen(),
      );
    case WeighInDialogAction():
      // Home's weight, as HomeBloc reads it.
      final user = await locator<GetUserUsecase>().getUserData();
      if (!context.mounted) return;
      await QuickWeightWidget.showWeightDialog(
        context,
        weightKg: user.weightKG,
        bodyWeightUnit: config.bodyWeightUnit,
      );
    case MeasureAction():
      // Lengths in inches with pounds or stone, as on Trends.
      final saved = await addMeasurements(
        context,
        imperial: config.bodyWeightUnit != BodyWeightUnit.kg,
      );
      // Body fat moves lean-mass protein and adaptive targets Home shows.
      if (saved?.contains(BodyMetric.bodyFat) ?? false) refreshAfterLogging();
    case SharedPhotoAction(:final path):
      navigator.pushNamed(
        NavigationOptions.bulkAddRoute,
        arguments: bulk(photoPath: path),
      );
    case SharedTextAction(:final text):
      navigator.pushNamed(
        NavigationOptions.bulkAddRoute,
        arguments: bulk(text: text),
      );
  }
}
