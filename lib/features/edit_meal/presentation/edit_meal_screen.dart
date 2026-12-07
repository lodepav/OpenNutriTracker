import 'dart:async';
// [fork] S614 energy-fibre: the check moved to energyAddsUp
// import 'dart:math' as math;
// [/fork]

// [fork] S272 meal-photo-evict: no File left here
// import 'dart:io';
// [/fork]
// [fork] S29 label-scan
import 'dart:typed_data';
// [/fork]

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:image_picker/image_picker.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/presentation/widgets/user_image_picker_tile.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/barcode_validator.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/custom_text_input_formatter.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/extensions.dart';
import 'package:opennutritracker/core/utils/food_name_validator.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/core/utils/navigation_predicates.dart';
import 'package:opennutritracker/features/add_meal/presentation/log_tray.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/edit_meal/presentation/bloc/edit_meal_bloc.dart';
import 'package:opennutritracker/features/edit_meal/presentation/widgets/default_meal_image.dart';
import 'package:opennutritracker/features/meal_detail/meal_detail_screen.dart';
// [fork] S29 label-scan
import 'package:opennutritracker/fork/label/label_scan.dart';
import 'package:opennutritracker/fork/label/label_scan_button.dart';
// [/fork]
// [fork] S33 off-contributions
import 'package:opennutritracker/fork/off/off_contribution_ui.dart';
// [/fork]
// [fork] S132 custom-food
import 'package:opennutritracker/fork/edit_meal/nutrition_facts.dart';
// [/fork]
// [fork] S272 meal-photo-evict
// S478 photo-staging: StagedPhoto evicts the photo now
// import 'package:opennutritracker/fork/display/sized_file_image.dart';
// [/fork]
// [fork] S478 photo-staging
import 'package:opennutritracker/fork/photos/staged_photo.dart';
// [/fork]
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:opennutritracker/fork/widget/toolbar_height.dart'; // [fork] S132
import 'package:opennutritracker/fork/edit_meal/simple_form.dart'; // [fork] S188
import 'package:opennutritracker/fork/scan/scanner_error.dart'; // [fork] S520
import 'package:opennutritracker/fork/custom_food/serving_mode.dart'; // [fork] S560
import 'package:opennutritracker/fork/edit_meal/energy_check.dart'; // [fork] S614
import 'package:opennutritracker/fork/units/salt.dart'; // [fork] S615

class EditMealScreen extends StatefulWidget {
  const EditMealScreen({super.key});

  @override
  State<EditMealScreen> createState() => _EditMealScreenState();
}

class _EditMealScreenState extends State<EditMealScreen> {
  final log = Logger('EditMealScreen');
  late MealEntity _mealEntity;
  late DateTime _day;
  late IntakeTypeEntity _intakeTypeEntity;
  late bool _usesImperialUnits;
  LogTray? _logTray;

  late bool _editOnly;

  late EditMealBloc _editMealBloc;

  /// Tracks the active form view (#232). Hydrated from ConfigDBO once the
  /// bloc finishes loading, and persisted back whenever the user toggles.
  CustomMealFormMode _formMode = CustomMealFormMode.simple;
  bool _formModeHydrated = false;

  final _nameTextController = TextEditingController();
  final _brandsTextController = TextEditingController();
  final _barcodeTextController = TextEditingController();
  // [fork] S29 label-scan: the label photo, in memory, for S33's offer
  Uint8List? _forkLabelPhoto;
  // [/fork]
  final _mealQuantityTextController = TextEditingController();
  final _servingQuantityTextController = TextEditingController();
  final _baseQuantityTextController = TextEditingController();
  final _kcalTextController = TextEditingController();
  final _carbsTextController = TextEditingController();
  final _fatTextController = TextEditingController();
  final _proteinTextController = TextEditingController();
  // Advanced-mode micronutrient controllers (#232 follow-up: all 10 panel nutrients)
  final _fiberTextController = TextEditingController();
  final _saturatedFatTextController = TextEditingController();
  final _sugarsTextController = TextEditingController();
  final _sodiumTextController = TextEditingController();
  // [fork] S615 salt-metric: the salt text as loaded
  String _forkSaltSeed = '';
  // [/fork]
  final _calciumTextController = TextEditingController();
  final _ironTextController = TextEditingController();
  final _potassiumTextController = TextEditingController();
  final _magnesiumTextController = TextEditingController();
  final _vitaminDTextController = TextEditingController();
  final _vitaminB12TextController = TextEditingController();

  final _units = ['g', 'ml', 'g/ml'];
  String? selectedUnit;
  bool _isTotal = false;
  // Default on so behaviour matches what existing users are used to — the
  // meal is saved to their custom list unless they actively untick the box.
  // #249 adds the *option* to skip the save; it does not change the default.
  bool _saveForLater = true;

  late List<ButtonSegment<String>> _mealUnitButtonSegment;

  // didChangeDependencies is called on every dependency change, including
  // ones triggered by Navigator pops returning from sub-pages (the barcode
  // scanner among them). Without this guard the controllers would get
  // re-seeded from _mealEntity.code on every return, wiping a value the
  // user just scanned into the field.
  bool _initialised = false;

  String baseQuantity = "100";

  /// Tracks the unit the energy field was last rendered in, so that when
  /// the user flips between kcal and kJ in Settings mid-edit we can
  /// re-display the same underlying energy in the new unit. `null` until
  /// the first build seeds the field.
  bool? _lastRenderedUsesKj;

  // #64 follow-up: user-attached photo for a custom meal. Mirrors
  // _mealEntity.localImagePath but is held separately so the picker
  // can update the on-screen preview before the parent entity is
  // rebuilt at save time.
  String? _localImagePath;
  bool _localImageCleared = false;
  // [fork] S478 photo-staging: a picked or removed photo waits for Save (H3)
  final _forkPhoto = StagedPhoto(UserImageKind.meal);
  // [/fork]

  @override
  void initState() {
    super.initState();
    // Initialize once, not during build.
    _editMealBloc = locator<EditMealBloc>();
    _editMealBloc.add(InitializeEditMealEvent());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;

    final args =
        ModalRoute.of(context)?.settings.arguments as EditMealScreenArguments;
    _mealEntity = args.mealEntity;
    _day = args.day;
    _intakeTypeEntity = args.intakeTypeEntity;
    _usesImperialUnits = args.usesImperialUnits;
    _editOnly = args.editOnly;
    _logTray = args.logTray;

    _nameTextController.text = _mealEntity.name ?? "";
    _brandsTextController.text = _mealEntity.brands ?? "";
    // MealEntity.code is dual-purpose: it carries a real product barcode for
    // OFF / FDC scans, but for custom meals MealEntity.empty() seeds it with
    // an internal UUID that the user should never see in the Barcode input.
    // Only show codes that actually look like a retail barcode (8–14 digits);
    // anything else means there isn't a user-visible barcode yet.
    final existingCode = _mealEntity.code;
    _barcodeTextController.text =
        (existingCode != null && isBarcodeFormatValid(existingCode))
            ? existingCode
            : "";
    _mealQuantityTextController.text =
        _mealEntity.mealQuantity?.withDotDecimal() ?? "";
    _servingQuantityTextController.text =
        _mealEntity.servingQuantity.toStringOrEmpty();
    // Seed the energy field in the user's currently-selected unit (#177
    // follow-up). Storage stays kcal — we only translate at the edges.
    final usesKjOnLoad =
        Provider.of<EnergyUnitProvider>(context, listen: false).usesKilojoules;
    _kcalTextController.text = _formatStoredKcalForDisplay(
      _mealEntity.nutriments.energyKcal100,
      usesKjOnLoad,
    );
    _lastRenderedUsesKj = usesKjOnLoad;
    _carbsTextController.text =
        _mealEntity.nutriments.carbohydrates100.toStringOrEmpty();
    _fatTextController.text = _mealEntity.nutriments.fat100.toStringOrEmpty();
    _proteinTextController.text =
        _mealEntity.nutriments.proteins100.toStringOrEmpty();
    _fiberTextController.text =
        _mealEntity.nutriments.fiber100.toStringOrEmpty();
    _saturatedFatTextController.text =
        _mealEntity.nutriments.saturatedFat100.toStringOrEmpty();
    _sugarsTextController.text =
        _mealEntity.nutriments.sugars100.toStringOrEmpty();
    // [fork] S615 salt-metric: metric shows salt in g, as EU labels print it
    // _sodiumTextController.text =
    //     _mealEntity.nutriments.sodium100.toStringOrEmpty();
    _sodiumTextController.text = _usesImperialUnits
        ? _mealEntity.nutriments.sodium100.toStringOrEmpty()
        : saltFieldText(_mealEntity.nutriments.sodium100);
    _forkSaltSeed = _sodiumTextController.text;
    // [/fork]
    _calciumTextController.text =
        _mealEntity.nutriments.calcium100.toStringOrEmpty();
    _ironTextController.text =
        _mealEntity.nutriments.iron100.toStringOrEmpty();
    _potassiumTextController.text =
        _mealEntity.nutriments.potassium100.toStringOrEmpty();
    _magnesiumTextController.text =
        _mealEntity.nutriments.magnesium100.toStringOrEmpty();
    _vitaminDTextController.text =
        _mealEntity.nutriments.vitaminD100.toStringOrEmpty();
    _vitaminB12TextController.text =
        _mealEntity.nutriments.vitaminB12100.toStringOrEmpty();
    _localImagePath = _mealEntity.localImagePath;
    selectedUnit = _switchButtonUnit(_mealEntity.mealUnit);

    // Convert meal size to imperial units if necessary
    if (_usesImperialUnits) {
      _mealQuantityTextController.text = _convertToImperial(
        _mealQuantityTextController.text,
        _mealEntity.mealUnit ?? "0",
      );
      _servingQuantityTextController.text = _convertToImperial(
        _servingQuantityTextController.text,
        _mealEntity.mealUnit ?? "0",
      );
    }

    _mealUnitButtonSegment = [
      ButtonSegment(
        value: _units[0],
        label: Text(
          _usesImperialUnits ? S.of(context).ozUnit : S.of(context).gramUnit,
        ),
      ),
      ButtonSegment(
        value: _units[1],
        label: Text(
          _usesImperialUnits
              ? S.of(context).flOzUnit
              : S.of(context).milliliterUnit,
        ),
      ),
      ButtonSegment(
        value: _units[2],
        label: Text(S.of(context).gramMilliliterUnit),
      ),
    ];
    // [fork] S132 custom-food: what Back compares against (H3)
    _forkSeeded = [for (final c in _forkFields) c.text];
    // canPop follows the fields, which rebuild nothing themselves
    for (final c in _forkFields) {
      c.addListener(_forkDirtyChanged);
    }
    _forkNew =
        _mealEntity.source == MealSourceEntity.custom &&
        (_mealEntity.name ?? '').isEmpty;
    // [/fork]
  }

  // [fork] S428 food-name-error: a name without a letter is an error on the
  // field, which Save scrolls to
  String? _forkNameError;
  final _forkNameKey = GlobalKey();
  // [/fork]

  // [fork] S132 custom-food: Back asks before dropping what was typed, as
  // the recipe builder does
  List<String> _forkSeeded = const [];
  bool _forkNew = false;

  List<TextEditingController> get _forkFields => [
    _nameTextController,
    _brandsTextController,
    _barcodeTextController,
    _mealQuantityTextController,
    _servingQuantityTextController,
    _baseQuantityTextController,
    _kcalTextController,
    _carbsTextController,
    _fatTextController,
    _proteinTextController,
    _fiberTextController,
    _saturatedFatTextController,
    _sugarsTextController,
    _sodiumTextController,
    _calciumTextController,
    _ironTextController,
    _potassiumTextController,
    _magnesiumTextController,
    _vitaminDTextController,
    _vitaminB12TextController,
  ];

  bool get _forkDirty =>
      _forkPhoto.pending || // S478 photo-staging: a new photo, same path
      _localImagePath != _mealEntity.localImagePath ||
      [
        for (final (i, c) in _forkFields.indexed) c.text != _forkSeeded[i],
      ].any((changed) => changed);

  Future<void> _forkOnBack() async {
    final s = S.of(context);
    final discard = !_forkDirty ||
        await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(s.discardChangesTitle),
                content: Text(s.discardChangesContent),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: Text(s.dialogCancelLabel),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: Text(s.discardChangesConfirmLabel),
                  ),
                ],
              ),
            ) ==
            true;
    if (discard && mounted) Navigator.of(context).pop();
  }

  bool _forkWasDirty = false;

  void _forkDirtyChanged() {
    final dirty = _forkDirty;
    if (dirty != _forkWasDirty && mounted) {
      setState(() => _forkWasDirty = dirty);
    }
  }
  // [/fork]

  @override
  void dispose() {
    _nameTextController.dispose();
    _brandsTextController.dispose();
    _barcodeTextController.dispose();
    _mealQuantityTextController.dispose();
    _servingQuantityTextController.dispose();
    _baseQuantityTextController.dispose();
    _kcalTextController.dispose();
    _carbsTextController.dispose();
    _fatTextController.dispose();
    _proteinTextController.dispose();
    _forkPhoto.discard(); // [fork] S478 photo-staging
    // Do not close _editMealBloc here if provided as a singleton by locator.
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Watch the energy-unit provider so the form reacts when the user
    // flips between kcal and kJ in Settings while this screen is open.
    final usesKj = context.watch<EnergyUnitProvider>().usesKilojoules;
    _maybeReinterpretKcalField(usesKj);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    // [fork] S132 custom-food: Back asks first; Save pops past this
    return PopScope(
      // canPop: false,
      // Predictive back while nothing changed (P1)
      canPop: !_forkDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _forkOnBack();
      },
      // [fork] S426 edit-meal-system-bars: a SafeArea outside the Scaffold
      // left the system bars black; the app bar and Save bar take the insets
      // child: SafeArea(
      // [/fork]
      // [/fork]
      child: Scaffold(
        backgroundColor: palette.canvas,
        appBar: AppBar(
          backgroundColor: palette.canvas,
          surfaceTintColor: Colors.transparent,
          toolbarHeight: twoLineToolbarHeight(context), // [fork] S132
          title: Text(
            // [fork] S132 custom-food: editing one is a food too (crit r4 g2)
            _forkNew ? 'New custom food' : 'Edit food',
            maxLines: 2,
            softWrap: true, // [fork] S132 AppBar titles default to no wrap
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          actions: [
            // [fork] S29 label-scan: read a nutrition label into the form
            // [fork] S132 custom-food: a custom food has the card instead
            if (_mealEntity.source != MealSourceEntity.custom)
            // [/fork]
            LabelScanButton(
              onRead: (reading, photo) {
                _forkLabelPhoto = photo;
                _fillFromLabel(reading, usesKj);
              },
            ),
            // [/fork]
          ],
        ),
        // [fork] S132 custom-food: Save at the bottom, as the builder's
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Dimens.spacing16,
              Dimens.spacing8,
              Dimens.spacing16,
              Dimens.spacing12,
            ),
            child: Semantics(
              identifier: 'edit-meal-save',
              child: FilledButton(
                onPressed: () => _onSavePressed(_usesImperialUnits),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: const StadiumBorder(),
                ),
                child: Text(S.of(context).buttonSaveLabel),
              ),
            ),
          ),
        ),
        // [/fork]
        body: BlocBuilder<EditMealBloc, EditMealState>(
          bloc: _editMealBloc,
          builder: (BuildContext context, EditMealState state) {
            if (state is EditMealLoadingState) {
              return _getLoadingContent();
            } else if (state is EditMealLoadedState) {
              if (!_formModeHydrated) {
                // [fork] S188 edit-keeps-serving: only a custom food has the
                // switch back, and the per-serving form would reset a
                // food's serving to 100
                _formMode = _mealEntity.source == MealSourceEntity.custom &&
                        simpleFormKeeps(_mealEntity)
                    ? state.formMode
                    : CustomMealFormMode.advanced;
                // [/fork]
                _formModeHydrated = true;
              }
              return _getLoadedContent(state.usesImperialUnits, usesKj);
            }
            return const SizedBox.shrink();
          },
        ),
      ),
      // [fork] S426 edit-meal-system-bars: the SafeArea's close
      // ), // [fork] S132 custom-food: PopScope
      // [/fork]
    );
  }

  /// Re-interpret whatever the user has typed in the energy field when
  /// the active energy unit changes mid-edit. The current text is
  /// interpreted as the previously-rendered unit, converted to the new
  /// unit, and written back so the displayed quantity matches the new
  /// unit suffix. We round to one decimal place to keep the field tidy.
  void _maybeReinterpretKcalField(bool usesKj) {
    if (_lastRenderedUsesKj == null || _lastRenderedUsesKj == usesKj) {
      _lastRenderedUsesKj = usesKj;
      return;
    }
    final current = double.tryParse(_kcalTextController.text);
    if (current != null) {
      final converted = usesKj
          ? UnitCalc.kcalToKj(current)
          : UnitCalc.kjToKcal(current);
      _kcalTextController.text =
          double.parse(converted.toStringAsFixed(1)).toStringOrEmpty();
    }
    _lastRenderedUsesKj = usesKj;
  }

  // [fork] S29 label-scan: what the label printed replaces the field; the
  // rest is left as typed. Label values are per 100, so the form goes to
  // advanced with base 100.
  void _fillFromLabel(LabelReading reading, bool usesKj) {
    void put(TextEditingController controller, String? text) {
      if (text != null) controller.text = text;
    }

    final per100 = reading.per100;
    setState(() {
      put(_nameTextController, reading.name);
      put(_brandsTextController, reading.brand);
      // A barcode the scanner read is kept over the model's reading of it.
      if (_barcodeTextController.text.trim().isEmpty) {
        put(_barcodeTextController, reading.barcode);
      }
      // The serving field is edited in oz or fl oz with imperial units.
      final servingGrams = reading.servingGrams?.toStringOrEmpty();
      put(
        _servingQuantityTextController,
        servingGrams == null || !_usesImperialUnits
            ? servingGrams
            : _convertToImperial(servingGrams, selectedUnit ?? 'g'),
      );
      if (per100['energyKcal'] case final kcal?) {
        _kcalTextController.text = _formatStoredKcalForDisplay(kcal, usesKj);
      }
      for (final (key, controller) in [
        ('carbs', _carbsTextController),
        ('fat', _fatTextController),
        ('protein', _proteinTextController),
        ('fiber', _fiberTextController),
        ('saturatedFat', _saturatedFatTextController),
        ('sugars', _sugarsTextController),
        ('sodium', _sodiumTextController),
        ('calcium', _calciumTextController),
        ('iron', _ironTextController),
        ('potassium', _potassiumTextController),
        ('magnesium', _magnesiumTextController),
        ('vitaminD', _vitaminDTextController),
        ('vitaminB12', _vitaminB12TextController),
      ]) {
        put(controller, per100[key]?.toStringOrEmpty());
      }
      // [fork] S615 salt-metric: the label's sodium, in mg, as salt
      if (per100['sodium'] case final sodium? when !_usesImperialUnits) {
        _sodiumTextController.text = saltFieldText(sodium);
      }
      // [/fork]
      if (per100.isNotEmpty) {
        // Per 100, not totals for the meal size.
        _isTotal = false;
        _baseQuantityTextController.text = '100';
        _formMode = CustomMealFormMode.advanced;
      }
    });
    if (per100.isNotEmpty) _editMealBloc.setFormMode(CustomMealFormMode.advanced);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Filled ${per100.length} values from the label; check them before saving')),
    );
  }
  // [/fork]

  /// Convert a stored kcal value into the string the user should see in
  /// the energy field, given the active unit. One decimal place is
  /// plenty for an input field; saving rounds back to kcal anyway.
  String _formatStoredKcalForDisplay(double? storedKcal, bool usesKj) {
    if (storedKcal == null) return "";
    final display = usesKj ? UnitCalc.kcalToKj(storedKcal) : storedKcal;
    return double.parse(display.toStringAsFixed(1)).toStringOrEmpty();
  }

  Widget _getLoadingContent() {
    return const Center(child: CircularProgressIndicator());
  }

  Widget _getLoadedContent(bool usesImperialUnits, bool usesKj) {
    final isSimple = _formMode == CustomMealFormMode.simple;
    final energyUnitSuffix =
        usesKj ? S.of(context).kjLabel : S.of(context).kcalLabel;
    // The mass unit every Advanced field is read in, following the unit
    // selector (now the first Advanced field) so the labels and the per-100
    // helper all track the user's choice (#495).
    final unitSuffix = _massUnitSuffix(context);
    // [fork] S407 edit-meal-per-100-unit: the base quantity is saved as
    // typed, in grams or ml, so its label says so even for imperial
    // final String advancedHelper = _isTotal
    //     ? S.of(context).mealNutrientsTotalLabel
    //     : S.of(context).mealNutrientsPerQtyLabel(_getDisplayQuantity(), unitSuffix);
    final baseUnitSuffix = _forkBaseUnitSuffix(context);
    final String advancedHelper = _isTotal
        ? S.of(context).mealNutrientsTotalLabel
        : S.of(context).mealNutrientsPerQtyLabel(
            _getDisplayQuantity(), baseUnitSuffix);
    // [/fork]
    // [fork] S132 custom-food: the field helpers go; the facts card's "Per"
    // says what the values are for
    // [/fork]
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // [fork] S132 custom-food: read the label first
        if (_mealEntity.source == MealSourceEntity.custom) ...[
          LabelScanButton(
            card: true,
            onRead: (reading, photo) {
              _forkLabelPhoto = photo;
              _fillFromLabel(reading, usesKj);
            },
          ),
          const SizedBox(height: Dimens.spacing8),
        ],
        // [/fork]
        // Custom meals get the same picker tile recipes use — a single
        // tappable circle with an overlay camera icon, "Add a photo"
        // text beneath, and a bottom-sheet for the action choice.
        // OFF / FDC entries keep the existing remote-image avatar:
        // they cannot have a user-attached photo, so showing the
        // picker affordance would be misleading.
        if (_mealEntity.source == MealSourceEntity.custom)
          Center(
            child: UserImagePickerTile(
              kind: UserImageKind.meal,
              // [fork] S478 photo-staging
              // imagePath: _localImagePath,
              imagePath: _forkPhoto.shown(_localImagePath),
              // [/fork]
              onPickFromGallery: () => _onPickMealImage(ImageSource.gallery),
              onTakePhoto: () => _onPickMealImage(ImageSource.camera),
              onRemove: _onRemoveMealImage,
            ),
          )
        else
          Center(child: _buildRemoteMealImage()),
        const SizedBox(height: 24),
        // [fork] S132 custom-food: the Simple / Advanced toggle (#232) is
        // the facts card's "Per" below
        // [/fork]
        TextFormField(
          controller: _nameTextController,
          // [fork] S428 food-name-error
          key: _forkNameKey,
          onChanged: (_) {
            if (_forkNameError != null) setState(() => _forkNameError = null);
          },
          // [/fork]
          decoration: InputDecoration(
            // [fork] S290 food-name-label: a food, new or edited, has a food
            // name; a meal is Breakfast, Lunch, Dinner or Snack
            // labelText: S.of(context).mealNameLabel,
            labelText: 'Food name',
            // [/fork]
            errorText: _forkNameError, // [fork] S428
            border: const OutlineInputBorder(borderRadius: Dimens.borderRadiusM),
          ),
          keyboardType: TextInputType.text,
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _brandsTextController,
          decoration: InputDecoration(
            labelText: S.of(context).mealBrandsLabel,
            border: const OutlineInputBorder(borderRadius: Dimens.borderRadiusM),
          ),
          keyboardType: TextInputType.text,
        ),
        const SizedBox(height: 16),
        // Optional barcode (#167). Lets the user attach a code to a custom
        // meal so a future scan recalls the saved version directly without
        // round-tripping through Open Food Facts.
        Semantics(
          identifier: 'edit-meal-barcode-input',
          child: TextFormField(
            controller: _barcodeTextController,
            decoration: InputDecoration(
              labelText: S.of(context).customMealBarcodeLabel,
              hintText: S.of(context).customMealBarcodeHint,
              border: const OutlineInputBorder(borderRadius: Dimens.borderRadiusM),
              suffixIcon: Semantics(
                identifier: 'edit-meal-barcode-scan',
                child: IconButton(
                  tooltip: S.of(context).customMealBarcodeScanButton,
                  icon: const Icon(Icons.barcode_reader),
                  onPressed: _scanBarcodeIntoField,
                ),
              ),
            ),
            keyboardType: TextInputType.number,
          ),
        ),
        // [fork] S132 custom-food: the nutrients as a label, the sizes folded
        const SizedBox(height: Dimens.spacing16),
        NutritionFactsCard(
          per: _forkFactsPer(isSimple, unitSuffix, advancedHelper),
          rows: [
            FactsRow(label: S.of(context).mealEnergyLabel, unit: energyUnitSuffix, controller: _kcalTextController),
            FactsRow(label: S.of(context).mealFatLabel, unit: 'g', controller: _fatTextController),
            if (!isSimple)
              FactsRow(label: S.of(context).saturatedFatLabel, unit: 'g', controller: _saturatedFatTextController, indent: true),
            FactsRow(label: S.of(context).mealCarbsLabel, unit: 'g', controller: _carbsTextController),
            if (!isSimple) ...[
              FactsRow(label: S.of(context).sugarLabel, unit: 'g', controller: _sugarsTextController, indent: true),
              FactsRow(label: S.of(context).fiberLabel, unit: 'g', controller: _fiberTextController),
            ],
            FactsRow(label: S.of(context).mealProteinLabel, unit: 'g', controller: _proteinTextController),
            if (!isSimple)
              // [fork] S615 salt-metric: salt in g on metric
              // FactsRow(label: S.of(context).sodiumLabel, unit: 'mg', controller: _sodiumTextController),
              _usesImperialUnits
                  ? FactsRow(label: S.of(context).sodiumLabel, unit: 'mg', controller: _sodiumTextController)
                  : FactsRow(label: 'Salt', unit: 'g', controller: _sodiumTextController, maxDecimals: 3),
              // [/fork]
          ],
          more: [
            if (!isSimple) ...[
              FactsRow(label: S.of(context).calciumLabel, unit: 'mg', controller: _calciumTextController),
              FactsRow(label: S.of(context).ironLabel, unit: 'mg', controller: _ironTextController),
              FactsRow(label: S.of(context).potassiumLabel, unit: 'mg', controller: _potassiumTextController),
              FactsRow(label: S.of(context).magnesiumLabel, unit: 'mg', controller: _magnesiumTextController),
              FactsRow(label: S.of(context).vitaminDLabel, unit: 'µg', controller: _vitaminDTextController),
              FactsRow(label: S.of(context).vitaminB12Label, unit: 'µg', controller: _vitaminB12TextController),
            ],
          ],
          moreOpen: [
            _calciumTextController,
            _ironTextController,
            _potassiumTextController,
            _magnesiumTextController,
            _vitaminDTextController,
            _vitaminB12TextController,
          ].any((c) => c.text.trim().isNotEmpty),
        ),
        if (!isSimple)
          ExpansionTile(
            key: const Key('edit-meal-sizes'),
            tilePadding: EdgeInsets.zero,
            title: const Text('Pack size, unit and totals'),
            childrenPadding: const EdgeInsets.only(bottom: Dimens.spacing16),
            children: [
              // Unit first: every quantity and nutrition value is entered
              // in this unit (#495).
              Semantics(
                identifier: 'edit-meal-unit-selector',
                child: SegmentedButton<String>(
                  segments: _mealUnitButtonSegment,
                  selected: {selectedUnit ?? _units[2]},
                  onSelectionChanged: (Set<String> newSelection) {
                    setState(() {
                      selectedUnit = newSelection.first;
                    });
                  },
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _mealQuantityTextController,
                inputFormatters: CustomTextInputFormatter.doubleOnly(),
                decoration: InputDecoration(
                  labelText: '${S.of(context).mealSizeLabel} ($unitSuffix)',
                  border: const OutlineInputBorder(borderRadius: Dimens.borderRadiusM),
                ),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _baseQuantityTextController,
                inputFormatters: CustomTextInputFormatter.doubleOnly(),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                    labelText: '${S.of(context).baseQuantityLabel} ($baseUnitSuffix)',
                    border: const OutlineInputBorder(borderRadius: Dimens.borderRadiusM)),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 16),
              Semantics(
                identifier: 'edit-meal-nutrients-mode',
                child: SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Text(S.of(context).mealNutrientsPerQtyLabel(
                          _getDisplayQuantity(), baseUnitSuffix)),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text(S.of(context).mealNutrientsTotalLabel),
                    ),
                  ],
                  selected: {_isTotal},
                  onSelectionChanged: (Set<bool> newSelection) {
                    setState(() {
                      _isTotal = newSelection.first;
                    });
                  },
                ),
              ),
            ],
          ),
        // [/fork]
        if (!_editOnly) ...[
          const SizedBox(height: 24),
          _SaveForLaterField(
            value: _saveForLater,
            onChanged: (newValue) {
              setState(() {
                _saveForLater = newValue;
              });
            },
          ),
        ],
      ],
    );
  }

  // [fork] S132 custom-food: what the facts are per. A custom food picks
  // one serving (Simple, #232) or per a quantity (Advanced); with Advanced
  // the serving size sits beside it.
  Widget _forkFactsPer(bool isSimple, String unitSuffix, String advancedHelper) {
    final theme = Theme.of(context);
    final perStyle = theme.textTheme.bodyMedium;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Dimens.spacing8,
      children: [
        if (_mealEntity.source == MealSourceEntity.custom)
          Semantics(
            identifier: 'edit-meal-mode-toggle',
            child: DropdownButton<CustomMealFormMode>(
              value: _formMode,
              underline: const SizedBox.shrink(),
              style: perStyle?.copyWith(fontWeight: FontWeight.w600),
              items: [
                const DropdownMenuItem(
                  value: CustomMealFormMode.simple,
                  child: Text('Per serving'),
                ),
                DropdownMenuItem(
                  value: CustomMealFormMode.advanced,
                  child: Text(advancedHelper),
                ),
              ],
              onChanged: (newMode) {
                if (newMode == null) return;
                setState(() {
                  _formMode = newMode;
                });
                _editMealBloc.setFormMode(newMode);
              },
            ),
          )
        else
          Text(advancedHelper, style: perStyle),
        if (!isSimple)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The label wraps and the field grows with the text, so a
              // large-text amount isn't cut (A6)
              Flexible(
                child: Text(
                  '· ${S.of(context).servingSizeLabelMetric}',
                  style: perStyle,
                ),
              ),
              const SizedBox(width: Dimens.spacing8),
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(96),
                child: Semantics(
                  label: '${S.of(context).servingSizeLabelMetric} in $unitSuffix',
                  child: TextField(
                    controller: _servingQuantityTextController,
                    textAlign: TextAlign.end,
                    inputFormatters: CustomTextInputFormatter.doubleOnly(),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      isDense: true,
                      suffixText: unitSuffix,
                      border: const OutlineInputBorder(borderRadius: Dimens.borderRadiusM),
                    ),
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
  // [/fork]

  /// Returns "0" for empty / whitespace-only text, otherwise the original
  /// string. Used on the Simple-mode save path so a blank macro field is
  /// stored as an explicit 0 — see the surrounding comment at the call
  /// site for why "empty means zero" is the right default in Simple mode.
  String _simpleFieldOrZero(String text) {
    return text.trim().isEmpty ? '0' : text;
  }

  String _getDisplayQuantity() {
    final text = _baseQuantityTextController.text;
    return text.isEmpty ? baseQuantity : text;
  }

  /// The unit shown in the Advanced-mode field labels and the per-100
  /// helper. It follows the unit selector (the first Advanced field) and the
  /// user's metric/imperial setting, built from the existing localized unit
  /// tokens so locales like uk/zh keep their own notation (#495).
  String _massUnitSuffix(BuildContext context) {
    final s = S.of(context);
    final unit = selectedUnit ?? _units[2];
    if (_usesImperialUnits) {
      switch (unit) {
        case 'g':
          return s.ozUnit;
        case 'ml':
          return s.flOzUnit;
        default:
          return '${s.ozUnit}/${s.flOzUnit}';
      }
    }
    switch (unit) {
      case 'g':
        return s.gramUnit;
      case 'ml':
        return s.milliliterUnit;
      default:
        return s.gramMilliliterUnit;
    }
  }

  // [fork] S407 edit-meal-per-100-unit: the unit the base quantity and the
  // per-base values are stored in, which no imperial setting converts
  String _forkBaseUnitSuffix(BuildContext context) {
    final s = S.of(context);
    return switch (selectedUnit ?? _units[2]) {
      'g' => s.gramUnit,
      'ml' => s.milliliterUnit,
      _ => s.gramMilliliterUnit,
    };
  }
  // [/fork]

  /// Set while a save runs, so a second tap on Save before the first one has
  /// navigated away does nothing. A second run would build the meal again
  /// from the same pre-edit [_mealEntity]: after a barcode clear that is a
  /// fresh internal id matching no entry, and the library got a copy.
  bool _saving = false;

  Future<void> _onSavePressed(bool usesImperialUnits) async {
    if (_saving) return;
    _saving = true;
    try {
      await _save(usesImperialUnits);
    } finally {
      _saving = false;
    }
  }

  Future<void> _save(bool usesImperialUnits) async {
    try {
      // Validate meal name: non-empty and contains at least one letter (#211, #214)
      if (!FoodNameValidator.isValid(_nameTextController.text)) {
        // [fork] S428 food-name-error: on the field, named as its label (H9)
        // ScaffoldMessenger.of(context).showSnackBar(
        //     SnackBar(content: Text(S.of(context).mealNameValidationError)));
        setState(
          () => _forkNameError = 'Food name must contain at least one letter',
        );
        final field = _forkNameKey.currentContext;
        if (field != null) unawaited(Scrollable.ensureVisible(field));
        // [/fork]
        return;
      }

      // Validate barcode shape if the user typed or scanned one (#167).
      // Empty is fine — the field is optional. 8-14 digits required;
      // EAN-13 check digit must verify for codes of that exact length.
      final rawBarcode = _barcodeTextController.text.trim();
      if (rawBarcode.isNotEmpty) {
        if (!isBarcodeFormatValid(rawBarcode)) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(S.of(context).customMealBarcodeInvalid)));
          return;
        }
        if (!isEan13CheckDigitValid(rawBarcode)) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(S.of(context).barcodeInvalidEan13CheckDigit)));
          return;
        }
      }

      final MealEntity newMealEntity;
      if (_formMode == CustomMealFormMode.simple) {
        // Simple mode (#232): the user typed totals for one serving. Convert
        // kJ → kcal if needed, then store using baseQuantity="100" so the
        // entered values land in the per-100g fields without scaling.
        // The earlier "1" here meant factorTo100g resolved to 100, which
        // silently multiplied every typed value by 100 on save — 100 kcal
        // round-tripped to 10000 kcal once the meal was reloaded.
        final usesKjOnSave =
            Provider.of<EnergyUnitProvider>(context, listen: false)
                .usesKilojoules;
        final enteredEnergyRaw = double.tryParse(_kcalTextController.text);
        final kcalTextForSimple = (enteredEnergyRaw != null && usesKjOnSave)
            ? UnitCalc.kjToKcal(enteredEnergyRaw).toStringAsFixed(1)
            : _kcalTextController.text;
        // Treat empty Simple-mode macro fields as an explicit zero rather
        // than null. A user filling out a custom meal in Simple mode is the
        // source of truth for that food — many real foods genuinely have
        // zero of one macro (oil, plain meat, egg whites) and leaving the
        // field blank should mean "this food has none", not "I don't know".
        // The previous behaviour persisted null on the per-100g slot, which
        // the meal-detail sheet's _hasRequiredProductInfoMissing() then
        // blocked at log time with a "Product missing required kcal or
        // macronutrients information" message that contradicted the on-
        // screen 0.0 display.
        newMealEntity = _editMealBloc.createNewMealEntity(
          _mealEntity,
          _nameTextController.text,
          _brandsTextController.text,
          "100",
          "100",
          "100",
          _units[2], // g/ml
          _simpleFieldOrZero(kcalTextForSimple),
          _simpleFieldOrZero(_carbsTextController.text),
          _simpleFieldOrZero(_fatTextController.text),
          _simpleFieldOrZero(_proteinTextController.text),
          barcodeOverride: rawBarcode,
          localImagePathOverride: _localImagePath,
          clearLocalImagePath: _localImageCleared && _localImagePath == null,
        );
      } else {
        // Advanced mode: validate nutritional consistency (#213).
        final baseQty =
            double.tryParse(_baseQuantityTextController.text) ?? 100.0;
        // The energy field is rendered in the user's active unit (#177
        // follow-up). Parse it as that unit and immediately fold it back
        // to kcal — every downstream check, every persisted value, and
        // every comparison expects kcal.
        final usesKjOnSave =
            Provider.of<EnergyUnitProvider>(context, listen: false)
                .usesKilojoules;
        final enteredEnergyRaw = double.tryParse(_kcalTextController.text);
        final enteredKcal = enteredEnergyRaw == null
            ? null
            : (usesKjOnSave
                ? double.parse(
                    UnitCalc.kjToKcal(enteredEnergyRaw).toStringAsFixed(1))
                : enteredEnergyRaw);
        final enteredCarbs = double.tryParse(_carbsTextController.text);
        final enteredFat = double.tryParse(_fatTextController.text);
        final enteredProtein = double.tryParse(_proteinTextController.text);

        for (final entry in {
          'Carbs': enteredCarbs,
          'Fat': enteredFat,
          'Protein': enteredProtein,
        }.entries) {
          if (entry.value != null && entry.value! > baseQty) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(
                    '${entry.key} cannot exceed base quantity (${baseQty}g/ml)')));
            return;
          }
        }

        if (enteredCarbs != null &&
            enteredFat != null &&
            enteredProtein != null) {
          final totalMacros = enteredCarbs + enteredFat + enteredProtein;
          if (totalMacros > baseQty * 1.05) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(
                    'Total macros (${totalMacros.toStringAsFixed(1)}g) exceed base quantity (${baseQty.toStringAsFixed(0)}g)')));
            return;
          }
        }

        if (enteredKcal != null && enteredKcal > baseQty * 9) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(
                  'Kcal value seems too high for ${baseQty.toStringAsFixed(0)}g/ml')));
          return;
        }

        // Atwater consistency check (#213): warn if entered kcal disagrees
        // with 4·carbs + 4·protein + 9·fat by more than 5%. Non-blocking.
        if (enteredKcal != null &&
            enteredCarbs != null &&
            enteredFat != null &&
            enteredProtein != null) {
          // [fork] S614 energy-fibre: an EU label, carbohydrate without
          // fibre and fibre at 2 kcal/g, adds up too
          // final expectedKcal =
          //     4 * enteredCarbs + 4 * enteredProtein + 9 * enteredFat;
          // final delta = (enteredKcal - expectedKcal).abs();
          // final ceiling = math.max(enteredKcal.abs(), expectedKcal.abs());
          // if (ceiling > 0 && delta > 0.05 * ceiling) {
          if (!energyAddsUp(
            kcal: enteredKcal,
            carbs: enteredCarbs,
            protein: enteredProtein,
            fat: enteredFat,
            fiber: double.tryParse(_fiberTextController.text),
          )) {
            // [/fork]
            final shouldSaveAnyway = await _showAtwaterWarningDialog();
            if (!mounted) return;
            if (shouldSaveAnyway != true) {
              return;
            }
          }
        }

        // Convert meal size back to metric units if necessary
        final mealUnitForConversion =
            selectedUnit ?? _mealEntity.mealUnit ?? '0';
        final mealQuantity = usesImperialUnits
            ? _convertToMetric(
                _mealQuantityTextController.text, mealUnitForConversion)
            : _mealQuantityTextController.text;
        // The serving quantity is loaded and edited in imperial too (see the
        // initial _convertToImperial above), so it has to fold back to metric
        // on save the same way the meal size does — otherwise an imperial
        // serving value is stored raw into a metric field and drifts further
        // on every reopen (#495).
        final servingQuantity = usesImperialUnits
            ? _convertToMetric(
                _servingQuantityTextController.text, mealUnitForConversion)
            : _servingQuantityTextController.text;

        // Convert total → per-base-qty if in total input mode. kcalText
        // uses the already-kcal-folded value so kJ entries are persisted
        // in kcal regardless of the display unit.
        String kcalText = enteredKcal == null
            ? _kcalTextController.text
            : enteredKcal.toStringOrEmpty();
        String carbsText = _carbsTextController.text;
        String fatText = _fatTextController.text;
        String proteinText = _proteinTextController.text;
        String fiberText = _fiberTextController.text;
        String saturatedFatText = _saturatedFatTextController.text;
        String sugarsText = _sugarsTextController.text;
        // [fork] S615 salt-metric: salt back to sodium in mg; an untouched
        // field keeps the stored sodium, not its 3-decimal rounding
        // String sodiumText = _sodiumTextController.text;
        String sodiumText = _usesImperialUnits
            ? _sodiumTextController.text
            : _sodiumTextController.text == _forkSaltSeed
            ? _mealEntity.nutriments.sodium100.toStringOrEmpty()
            : sodiumTextFromSalt(_sodiumTextController.text);
        // [/fork]
        String calciumText = _calciumTextController.text;
        String ironText = _ironTextController.text;
        String potassiumText = _potassiumTextController.text;
        String magnesiumText = _magnesiumTextController.text;
        String vitaminDText = _vitaminDTextController.text;
        String vitaminB12Text = _vitaminB12TextController.text;
        if (_isTotal) {
          final mealQty = double.tryParse(mealQuantity) ?? 0.0;
          final baseQtyForConversion =
              double.tryParse(_baseQuantityTextController.text) ?? 100.0;
          if (mealQty > 0) {
            String convertTotal(String text) {
              final v = double.tryParse(text);
              if (v == null) return text;
              return ((v / mealQty) * baseQtyForConversion).toString();
            }

            kcalText = convertTotal(kcalText);
            carbsText = convertTotal(carbsText);
            fatText = convertTotal(fatText);
            proteinText = convertTotal(proteinText);
            fiberText = convertTotal(fiberText);
            saturatedFatText = convertTotal(saturatedFatText);
            sugarsText = convertTotal(sugarsText);
            sodiumText = convertTotal(sodiumText);
            calciumText = convertTotal(calciumText);
            ironText = convertTotal(ironText);
            potassiumText = convertTotal(potassiumText);
            magnesiumText = convertTotal(magnesiumText);
            vitaminDText = convertTotal(vitaminDText);
            vitaminB12Text = convertTotal(vitaminB12Text);
          }
        }

        newMealEntity = _editMealBloc.createNewMealEntity(
          _mealEntity,
          _nameTextController.text,
          _brandsTextController.text,
          mealQuantity,
          servingQuantity,
          _baseQuantityTextController.text,
          selectedUnit,
          kcalText,
          carbsText,
          fatText,
          proteinText,
          fiberText: fiberText,
          saturatedFatText: saturatedFatText,
          sugarsText: sugarsText,
          sodiumText: sodiumText,
          calciumText: calciumText,
          ironText: ironText,
          potassiumText: potassiumText,
          magnesiumText: magnesiumText,
          vitaminDText: vitaminDText,
          vitaminB12Text: vitaminB12Text,
          barcodeOverride: rawBarcode,
          localImagePathOverride: _localImagePath,
          clearLocalImagePath: _localImageCleared && _localImagePath == null,
        );
      }

      // Persist custom meal template (#267). Skipped for one-off entries
      // (#249) when the user has turned off "Save for next time" — the
      // intake itself is still logged below, but no template is kept.
      final shouldPersistTemplate = _editOnly || _saveForLater;
      if (newMealEntity.source == MealSourceEntity.custom &&
          shouldPersistTemplate) {
        await _editMealBloc.saveCustomMeal(
          newMealEntity,
          previous: _mealEntity,
        );
        // [fork] S560 custom-food-per-serving: the list says per serving
        // for a food typed per serving (H2); the label updates at once and
        // the save doesn't wait on the write
        unawaited(CustomFoodModes().record(
          CustomFoodModes.keyOf(newMealEntity),
          perServing: _formMode == CustomMealFormMode.simple,
          previousKey: CustomFoodModes.keyOf(_mealEntity),
        ));
        // [/fork]
      }
      // [fork] S478 photo-staging: the photo once the food is saved; a
      // one-off entry logs it too
      if (!await _forkPhoto.commit() && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save the photo')),
        );
      }
      // [/fork]

      // [fork] S33 off-contributions: offer the saved food to Open Food Facts
      if (newMealEntity.source == MealSourceEntity.custom && mounted) {
        await offerOffUpload(
          context,
          newMealEntity,
          labelPhoto: _forkLabelPhoto,
          // Per serving, with blanks as 0: not figures for the database.
          withNutrients: _formMode != CustomMealFormMode.simple,
          // An edited OFF product offers only what the edit changed (D81).
          previous: _mealEntity.source == MealSourceEntity.off
              ? _mealEntity
              : null,
        );
      }
      // [/fork]

      if (!mounted) return;
      if (_editOnly) {
        Navigator.of(context).pop();
      } else {
        Navigator.of(context).pushNamedAndRemoveUntil(
          NavigationOptions.mealDetailRoute,
          namedRouteOrFirst(NavigationOptions.addMealRoute),
          arguments: MealDetailScreenArguments(
            newMealEntity,
            _intakeTypeEntity,
            _day,
            usesImperialUnits,
            logTray: _logTray,
          ),
        );
      }
    } catch (exception, stacktrace) {
      log.warning("Error while creating new meal entity");
      Sentry.captureException(exception, stackTrace: stacktrace);

      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(S.of(context).errorMealSave)));
    }
  }

  /// Push a lightweight `MobileScanner` page that returns the first product
  /// barcode it sees, then drop the value into the barcode TextField. The
  /// scan-time validator on the field handles bad codes (8–14 digits,
  /// EAN-13 check digit) — we don't double-validate here so the user can
  /// see and edit the raw scanned value before saving.
  Future<void> _scanBarcodeIntoField() async {
    log.fine('Opening edit-meal barcode scanner');
    final navigator = Navigator.of(context);
    final result = await navigator.push<String?>(
      MaterialPageRoute(builder: (_) => const _EditMealBarcodeScanPage()),
    );
    log.fine('Edit-meal barcode scanner returned: $result');
    if (result == null) return;
    if (!mounted) return;
    setState(() {
      _barcodeTextController.text = result;
    });
    log.fine('Barcode text controller after set: ${_barcodeTextController.text}');
  }

  Widget _buildRemoteMealImage() {
    return ClipOval(
      child: CachedNetworkImage(
        cacheManager: locator<CacheManager>(),
        width: 120,
        height: 120,
        placeholder: (context, string) => const DefaultMealImage(),
        errorWidget: (context, exception, stacktrace) =>
            const DefaultMealImage(),
        fit: BoxFit.cover,
        imageUrl: _mealEntity.mainImageUrl ?? "",
      ),
    );
  }

  Future<void> _onPickMealImage(ImageSource source) async {
    // For custom meals the entity's `code` is a stable UUID seeded at
    // MealEntity.empty() time; we use it as the photo's filename so a
    // re-edit of the same meal lands at the same on-disk slug. If the
    // user has typed a real barcode into the code field, fall back to
    // the entity's original code rather than the in-progress text — the
    // photo identity is the meal, not the barcode.
    final ownerId = _mealEntity.code;
    if (ownerId == null) return;
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: source);
      if (picked == null) return;
      // [fork] S478 photo-staging: staged; Save writes it to the stored path
      // final relative = await UserImageStorage.importFrom(
      //   kind: UserImageKind.meal,
      //   ownerId: ownerId,
      //   sourcePath: picked.path,
      // );
      final relative = await _forkPhoto.pick(
        ownerId: ownerId,
        sourcePath: picked.path,
      );
      // [/fork]
      // Bust the in-memory Image.file cache so the new picture shows up
      // immediately instead of redrawing previous bytes for this path.
      // [fork] S272 meal-photo-evict: Home's and the Diary's thumbnails too,
      // which are cached at their own size
      // FileImage(File(await UserImageStorage.absolutePath(relative))).evict();
      // S478 photo-staging: StagedPhoto evicts them on Save
      // await evictPhoto(relative);
      // [/fork]
      if (!mounted) return;
      setState(() {
        _localImagePath = relative;
        _localImageCleared = false;
      });
    } catch (e, st) {
      // Pick / encode failure is rare; surfacing a SnackBar from inside
      // the picker flow felt noisier than the failure deserves. The user
      // can simply tap the picker again.
      log.warning('Failed to pick meal image', e, st);
    }
  }

  Future<void> _onRemoveMealImage() async {
    final current = _localImagePath;
    if (current == null) return;
    // [fork] S478 photo-staging: deleted on Save
    // await UserImageStorage.delete(current);
    await _forkPhoto.remove(current);
    // [/fork]
    if (!mounted) return;
    setState(() {
      _localImagePath = null;
      _localImageCleared = true;
    });
  }

  Future<bool?> _showAtwaterWarningDialog() {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(S.of(dialogContext).inconsistentNutritionWarningTitle),
          content: Text(S.of(dialogContext).inconsistentNutritionWarningBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(S.of(dialogContext).inconsistentNutritionWarningEdit),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                S.of(dialogContext).inconsistentNutritionWarningSaveAnyway,
              ),
            ),
            // [fork] S614 energy-fibre: put the energy the macros give in
            // the field; the user saves again from the form
            if (_forkMacroKcal() case final kcal?)
              TextButton(
                key: const Key('fork-use-macro-kcal'),
                onPressed: () {
                  _kcalTextController.text = kcal.text;
                  Navigator.of(dialogContext).pop(false);
                },
                child: Text('Use ${kcal.text} ${kcal.unit}'),
              ),
            // [/fork]
          ],
        );
      },
    );
  }

  // [fork] S614 energy-fibre: the macros' energy as the field shows it
  ({String text, String unit})? _forkMacroKcal() {
    final carbs = double.tryParse(_carbsTextController.text);
    final protein = double.tryParse(_proteinTextController.text);
    final fat = double.tryParse(_fatTextController.text);
    if (carbs == null || protein == null || fat == null) return null;
    final kcal = kcalFromMacros(
      carbs: carbs,
      protein: protein,
      fat: fat,
      fiber: double.tryParse(_fiberTextController.text),
    );
    final usesKj =
        Provider.of<EnergyUnitProvider>(context, listen: false).usesKilojoules;
    return usesKj
        ? (text: UnitCalc.kcalToKj(kcal.toDouble()).round().toString(), unit: 'kJ')
        : (text: '$kcal', unit: 'kcal');
  }
  // [/fork]

  String? _switchButtonUnit(String? unit) {
    if (!_units.contains(unit)) {
      return _units[2]; // Default to g/ml
    }
    return unit;
  }

  String _convertToImperial(String value, String unit) {
    // [fork] S407 edit-meal-per-100-unit: an empty size stays empty, not 0.00
    if (value.trim().isEmpty) return value;
    // [/fork]
    final double quantityValue = double.tryParse(value) ?? 0.0;
    switch (unit) {
      case 'g':
        return (UnitCalc.gToOz(quantityValue)).toStringAsFixed(2);
      case 'ml':
        return (UnitCalc.mlToFlOz(quantityValue)).toStringAsFixed(2);
      default:
        return value;
    }
  }

  String _convertToMetric(String value, String unit) {
    // [fork] S407 edit-meal-per-100-unit: an empty size stays empty, not 0.00
    if (value.trim().isEmpty) return value;
    // [/fork]
    final double quantityValue = double.tryParse(value) ?? 0.0;
    switch (unit) {
      case 'g':
        return (UnitCalc.ozToG(quantityValue)).toStringAsFixed(2);
      case 'ml':
        return (UnitCalc.flOzToMl(quantityValue)).toStringAsFixed(2);
      default:
        return value;
    }
  }
}

class EditMealScreenArguments {
  final DateTime day;
  final MealEntity mealEntity;
  final IntakeTypeEntity intakeTypeEntity;
  final bool usesImperialUnits;
  final bool editOnly;

  /// The add-food screen's "To log" list, handed on to the detail screen a
  /// new food opens in so that it adds there instead of logging.
  final LogTray? logTray;

  EditMealScreenArguments(
    this.day,
    this.mealEntity,
    this.intakeTypeEntity,
    this.usesImperialUnits, {
    this.editOnly = false,
    this.logTray,
  });
}

/// "Save for next time" toggle shown on the create-and-log path (#249).
/// Defaults to off: the intake is logged today, and the user opts in here
/// to also keep the meal as a reusable template in the custom-meal list.
/// Leaving it off is the right call for one-off entries like a friend's
/// homemade dish or a restaurant meal that won't come back round.
class _SaveForLaterField extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SaveForLaterField({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    return AppCard(
      color: palette.surfaceMuted,
      onTap: () => onChanged(!value),
      padding: const EdgeInsets.fromLTRB(
        Dimens.spacing8,
        Dimens.spacing12,
        Dimens.spacing16,
        Dimens.spacing12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            identifier: 'edit-meal-save-for-later',
            child: Checkbox(
              value: value,
              onChanged: (newValue) => onChanged(newValue ?? false),
            ),
          ),
          const SizedBox(width: Dimens.spacing4),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: Dimens.spacing12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.recipeSaveForLaterLabel,
                    style: Theme.of(context)
                        .textTheme
                        .bodyLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: Dimens.spacing4),
                  Text(
                    s.recipeSaveForLaterDescription,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: palette.textMuted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Minimal camera page used by [_EditMealScreenState._scanBarcodeIntoField].
/// Pops itself with the first product barcode it detects, or returns null
/// when the user taps the back button. We keep this private to the edit-meal
/// flow rather than reusing the full ScannerScreen because that screen runs
/// its own lookup-and-route logic that wouldn't fit a "give me the raw
/// string" use case.
class _EditMealBarcodeScanPage extends StatefulWidget {
  const _EditMealBarcodeScanPage();

  @override
  State<_EditMealBarcodeScanPage> createState() =>
      _EditMealBarcodeScanPageState();
}

class _EditMealBarcodeScanPageState extends State<_EditMealBarcodeScanPage>
    with WidgetsBindingObserver {
  static final _log = Logger('EditMealBarcodeScan');
  final MobileScannerController _controller = MobileScannerController();
  bool _done = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_controller.value.hasCameraPermission) return;
    switch (state) {
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        unawaited(_controller.stop());
      case AppLifecycleState.resumed:
        unawaited(_controller.start());
      case AppLifecycleState.inactive:
        break;
    }
  }

  void _onDetect(BarcodeCapture capture) {
    _log.fine('onDetect: ${capture.barcodes.length} barcodes; '
        'types=${capture.barcodes.map((b) => b.type.name).toList()}; '
        'rawValues=${capture.barcodes.map((b) => b.rawValue).toList()}');
    if (_done) return;
    for (final b in capture.barcodes) {
      // Accept any non-null raw value. ML Kit's type classifier is reliable
      // for QR / data-matrix but sometimes labels a valid retail barcode as
      // `BarcodeType.unknown` depending on print quality and camera angle —
      // filtering strictly by `BarcodeType.product` was silently dropping
      // those. The save-time validator on the edit-meal screen does the
      // real "is this a valid barcode" check.
      final raw = b.rawValue;
      if (raw != null && raw.isNotEmpty) {
        _log.fine('Popping with rawValue=$raw (type=${b.type.name})');
        _done = true;
        Navigator.of(context).pop(raw);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).customMealBarcodeScanButton)),
      // [fork] S520 edit-meal-scanner-error: the fork's message, and back to
      // the code field as the way around, not the package's black box
      body: MobileScanner(
        controller: _controller,
        onDetect: _onDetect,
        errorBuilder: (context, error) => ScannerError(
          error: error,
          controller: _controller,
          onPaste: () => Navigator.of(context).pop(),
        ),
      ),
      // body: MobileScanner(controller: _controller, onDetect: _onDetect),
      // [/fork]
    );
  }
}
