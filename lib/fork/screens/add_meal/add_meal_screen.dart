// Fork-owned copy of lib/features/add_meal/presentation/add_meal_screen.dart (D23); upstream's later changes to it
// are ported by hand: fork/tools/upstream-copies.sh.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/data/data_source/intake_data_source.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/empty_hint.dart';
import 'package:opennutritracker/core/presentation/widgets/error_dialog.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/add_meal_bloc.dart';
// Upstream's arguments, so upstream's callers open this screen too.
import 'package:opennutritracker/features/add_meal/presentation/add_meal_screen.dart'
    show AddMealScreenArguments;
export 'package:opennutritracker/features/add_meal/presentation/add_meal_screen.dart'
    show AddMealScreenArguments;
import 'package:opennutritracker/fork/screens/add_meal/bulk_add_screen.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/favourite_meal_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/food_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/recent_meal_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/search_debounce.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/default_results_widget.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/meal_search_bar.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/no_results_widget.dart';
import 'package:opennutritracker/fork/screens/add_meal/meal_item_card.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/partial_results_notice.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/quick_add_bottom_sheet.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/products_bloc.dart';
import 'package:opennutritracker/features/add_meal/util/meal_relevance_ranker.dart';
import 'package:opennutritracker/features/edit_meal/presentation/edit_meal_screen.dart';
import 'package:opennutritracker/features/scanner/scanner_screen.dart';
import 'package:opennutritracker/features/scanner/util/barcode_check_digit.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:opennutritracker/fork/basket/basket.dart';
import 'package:opennutritracker/fork/basket/basket_ui.dart';
import 'package:opennutritracker/fork/screens/add_meal/result_sections.dart';
import 'package:opennutritracker/fork/bulk/ai_add.dart';
import 'package:opennutritracker/fork/suggest/fits_left.dart';
import 'package:opennutritracker/fork/recents/history_boost.dart';
import 'package:opennutritracker/fork/recents/search_sections.dart';
import 'package:opennutritracker/fork/widget/meal_picker_chip.dart';
import 'package:opennutritracker/fork/add/chosen_chips.dart';
import 'package:opennutritracker/fork/layout/width_cap.dart';
import 'package:opennutritracker/fork/widget/toolbar_height.dart';

/// The meal plan's search title: the meal and the day it plans for, since
/// the search may be for a day other than the one on screen behind it. Two
/// lines, so the day is never the part cut off.
({String meal, String day}) planningTitle(
  String meal,
  DateTime day,
  String locale,
) => (
  meal: 'Planning ${meal.toLowerCase()}',
  day: DateFormat.MMMEd(locale).format(day),
);

class AddMealScreen extends StatefulWidget {
  const AddMealScreen({super.key});

  @override
  State<AddMealScreen> createState() => _AddMealScreenState();
}

class _AddMealScreenState extends State<AddMealScreen> {
  final ValueNotifier<String> _searchStringListener = ValueNotifier('');

  late AddMealType _openedFor;
  // the app bar's chip; everything added here goes to it
  AddMealType? _chosenMeal;
  AddMealType get _mealType => _chosenMeal ?? _openedFor;
  late DateTime _day;

  late ProductsBloc _productsBloc;
  late FoodBloc _foodBloc;
  late RecentMealBloc _recentMealBloc;
  late FavouriteMealBloc _favouriteMealBloc;

  // one bloc for the app bar and AI add, both need the units
  final _addMealBloc = locator<AddMealBloc>()..add(InitializeAddMealEvent());

  // AI add replaces the list icon while AI meal assistance is on
  final _aiAdd = aiAddEnabled();

  // Single smart search: one field, one results list, and source-filter chips.
  // Opens on Recent (fast re-logging); typing searches Products by default,
  // with Food / Recent a chip away.
  _SearchSource _source = _SearchSource.recent;

  // #576: once the user explicitly taps the Recent chip, typing should keep
  // filtering Recent instead of silently jumping to All (the default-Recent
  // case still upgrades to All on first keystroke, matching existing
  // behavior for someone who never touched the chips).
  bool _stickOnRecent = false;

  bool get _planning => FoodBasket.instance.planning != null;

  // the recents are asked for once, not from a builder on each rebuild
  bool _loadsStarted = false;

  // The logs that put a typed search's foods the user eats first. The
  // recents' forkIntakes hold one log per food, not how often it was eaten.
  // shortcut: read once per screen, so a food logged from this screen counts
  // on the next visit; reload on log if that shows.
  List<IntakeEntity> _history = const [];

  @override
  void initState() {
    _productsBloc = locator<ProductsBloc>();
    _foodBloc = locator<FoodBloc>();
    _recentMealBloc = locator<RecentMealBloc>();
    _favouriteMealBloc = locator<FavouriteMealBloc>();
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final since = DateTime.now().subtract(
        const Duration(days: historyWindowDays),
      );
      final history = [
        for (final dbo in await locator<IntakeDataSource>().getAllIntakes())
          if (dbo.dateTime.isAfter(since)) IntakeEntity.fromIntakeDBO(dbo),
      ];
      if (mounted) setState(() => _history = history);
    } catch (_) {
      // Without the history the search ranks by text alone, as before.
    }
  }

  @override
  void didChangeDependencies() {
    final args =
        ModalRoute.of(context)?.settings.arguments as AddMealScreenArguments;
    _openedFor = args.mealType;
    _day = args.day;
    // the recents put this meal's usual foods first
    _recentMealBloc.forkMeal = _mealType.getIntakeType();
    if (!_loadsStarted && _recentMealBloc.state is RecentMealInitial) {
      _recentMealBloc.add(const LoadRecentMealEvent(searchString: ""));
    }
    _loadsStarted = true;
    super.didChangeDependencies();
  }

  void _onMealChanged(IntakeTypeEntity type) {
    setState(() => _chosenMeal = AddMealExtension.fromIntakeTypeEntity(type));
    _recentMealBloc
      ..forkMeal = type
      ..add(LoadRecentMealEvent(searchString: _searchStringListener.value));
  }

  @override
  void dispose() {
    _searchStringListener.dispose();
    _favouriteMealBloc.close();
    _addMealBloc.close();
    super.dispose();
  }

  /// While planning, what was picked is not planned until reviewed: Back
  /// says so before it goes.
  Future<void> _leavePlanning() async {
    final count = FoodBasket.instance.items.length;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Leave without planning?'),
        content: Text(
          count == 1
              ? 'The food you picked is not planned yet and will be dropped.'
              : 'The $count foods you picked are not planned yet and will be '
                    'dropped.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay'),
          ),
          TextButton(
            key: const ValueKey('plan-leave'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: FoodBasket.instance,
    builder: (context, child) => PopScope(
      canPop: !_planning || FoodBasket.instance.items.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leavePlanning();
      },
      child: child!,
    ),
    child: _screen(context),
  );

  Widget _screen(BuildContext context) {
    final palette = paletteOf(context);
    // The bar rides on the keyboard as the results clear it: moved, not
    // laid out higher, so the body keeps its full height (#165). The
    // Scaffold still pads it over the gesture bar the keyboard covers.
    final keyboard = Offset(
      0,
      -math.max(
        0.0,
        MediaQuery.viewInsetsOf(context).bottom -
            MediaQuery.viewPaddingOf(context).bottom,
      ),
    );
    return Scaffold(
      // Let the keyboard overlay the results rather than compress the body.
      // In landscape the space above the keyboard is shorter than the pinned
      // search bar + tab bar, which otherwise overflows (issue #165 testing).
      resizeToAvoidBottomInset: false,
      // the foods picked so far, and "Log all"
      bottomNavigationBar: Transform.translate(
        offset: keyboard,
        child: BasketBar(type: _mealType.getIntakeType(), day: _day),
      ),
      // While planning (the meal plan's search) nothing here may log.
      floatingActionButton: _planning ? null : _aiAddFab(),
      appBar: AppBar(
        toolbarHeight: _planning ? twoLineToolbarHeight(context) : null,
        // the meal is the chip under it, so the title does not repeat it
        title: _planning ? _planningTitle(context) : const Text('Add food'),
        // A plan's search stays on the meal it plans.
        bottom: _planning
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(56),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 16,
                      bottom: 8,
                    ),
                    // the chip's size as on the food page, not the title's
                    child: DefaultTextStyle.merge(
                      style: Theme.of(context).textTheme.labelLarge,
                      child: MealPickerChip(
                        key: const ValueKey('add-meal-meal'),
                        type: _mealType.getIntakeType(),
                        onChanged: _onMealChanged,
                      ),
                    ),
                  ),
                ),
              ),
        // One named menu, not three bare icons (H6, as the Diary's Day menu).
        actions: [
          BlocBuilder<AddMealBloc, AddMealState>(
            bloc: _addMealBloc,
            builder: (context, state) => FutureBuilder<bool>(
              future: _aiAdd,
              builder: (context, ai) => _addMenu(
                context,
                state is AddMealLoadedState ? state.usesImperialUnits : null,
                // Log with AI takes its place while AI meal assistance is on
                bulk: ai.data == false,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Dimens.spacing16),
          child: Column(
            children: [
              const SizedBox(height: Dimens.spacing8),
              // in the rows' column on a wide window
              WidthCap(
                child: MealSearchBar(
                  searchStringListener: _searchStringListener,
                  onSearchSubmit: _onSearchSubmit,
                  onSearchChanged: _onSearchChanged,
                  onBarcodePressed: _onBarcodeIconPressed,
                  // opened to search, so the keyboard is up
                  autofocus: true,
                  // the search button beside the field is the one magnifier
                  showSearchIcon: false,
                ),
              ),
              const SizedBox(height: Dimens.spacing12),
              WidthCap(child: _buildSourceChips(context, palette)),
              const SizedBox(height: Dimens.spacing12),
              // Rebuild on every keystroke so the empty-state logic can tell
              // "no results for this query" apart from "a newer query is
              // still debouncing/searching" — the latter shows a spinner.
              Expanded(
                // the lists scroll their last row clear of AI add
                child: FutureBuilder<bool>(
                  future: _aiAdd,
                  builder: (context, ai) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      padding: MediaQuery.paddingOf(context).copyWith(
                        // and clear of the keyboard, which the body is not
                        // resized for
                        bottom:
                            MediaQuery.viewInsetsOf(context).bottom +
                            // the button, its margin, the inset under it, a gap
                            (ai.data == true
                                ? 56 +
                                      kFloatingActionButtonMargin +
                                      MediaQuery.viewPaddingOf(context).bottom +
                                      Dimens.spacing16
                                : 0),
                      ),
                    ),
                    // a drag through the results puts the keyboard away
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                      ),
                      child: ValueListenableBuilder<String>(
                        valueListenable: _searchStringListener,
                        builder: (context, query, _) =>
                            _buildResults(context, palette, query),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Quick add, Add several items and New custom food, in one menu;
  /// nothing that logs while planning, nothing that needs the units until
  /// they are read.
  Widget _addMenu(BuildContext context, bool? imperial, {required bool bulk}) {
    final s = S.of(context);
    final items = [
      if (!_planning)
        (
          _AddAction.quick,
          'add-meal-quick-add',
          Icons.bolt_rounded,
          s.quickAddCardLabel,
        ),
      if (bulk && !_planning && imperial != null)
        (
          _AddAction.bulk,
          'add-meal-bulk-add',
          Icons.playlist_add_rounded,
          s.bulkAddTitle,
        ),
      if (imperial != null)
        (
          _AddAction.custom,
          'add-meal-custom-add',
          Icons.add_circle_outline_rounded,
          s.newCustomMealLabel,
        ),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    // One node: the identifier with the button and its name.
    return MergeSemantics(
      child: Semantics(
        identifier: 'add-meal-menu',
        child: PopupMenuButton<_AddAction>(
          key: const ValueKey('add-meal-menu'),
          tooltip: 'More ways to add',
          icon: const Icon(Icons.more_vert_rounded),
          shape: Dimens.shapeM,
          onSelected: (action) => switch (action) {
            _AddAction.quick => _onQuickAddPressed(),
            _AddAction.bulk => _onBulkAddPressed(imperial ?? false),
            _AddAction.custom => _onCustomAddButtonPressed(imperial ?? false),
          },
          itemBuilder: (context) => [
            for (final (action, id, icon, label) in items)
              PopupMenuItem(
                value: action,
                child: Semantics(
                  identifier: id,
                  child: Row(
                    children: [
                      Icon(icon),
                      const SizedBox(width: Dimens.spacing12),
                      Flexible(child: Text(label)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _onProductsRefreshButtonPressed() {
    _productsBloc.add(const RefreshProductsEvent());
  }

  void _onFoodRefreshButtonPressed() {
    _foodBloc.add(const RefreshFoodEvent());
  }

  void _onAllSourcesRefreshButtonPressed() {
    _onProductsRefreshButtonPressed();
    _onFoodRefreshButtonPressed();
  }

  void _onRecentMealsRefreshButtonPressed() {
    _recentMealBloc.add(const LoadRecentMealEvent(searchString: ""));
  }

  void _onFavouritesRefreshButtonPressed() {
    _favouriteMealBloc.add(
      LoadFavouriteMealEvent(searchString: _searchStringListener.value),
    );
  }

  /// Resolves the source to search for a query: an empty query always returns
  /// to Recent; a non-empty query searches Products by default, unless the user
  /// has explicitly chosen Food. Keeps the chip selection and the results in sync.
  /// Favourites is the exception — a chosen list the query filters, so typing
  /// or clearing the field keeps the user on it.
  _SearchSource _resolveSource(String trimmed) {
    if (_source == _SearchSource.favourites) return _SearchSource.favourites;
    if (trimmed.isEmpty) return _SearchSource.recent;
    if (_source == _SearchSource.recent) {
      // Typing searches every source at once (All) by default — unless the
      // user explicitly chose the Recent chip, in which case it stays put
      // and filters recent history instead (#576).
      return _stickOnRecent ? _SearchSource.recent : _SearchSource.all;
    }
    // An explicit Products / Food choice narrows that merged list.
    return _source;
  }

  bool _searchesProducts(_SearchSource s) =>
      s == _SearchSource.all || s == _SearchSource.products;
  bool _searchesFood(_SearchSource s) =>
      s == _SearchSource.all || s == _SearchSource.food;

  void _onSearchSubmit(String inputText) {
    final trimmed = inputText.trim();
    final source = _resolveSource(trimmed);
    if (source != _source) setState(() => _source = source);
    // A scannable barcode jumps straight to the scanner (product sources only).
    if (_searchesProducts(source) && isValidBarcodeCheckDigit(trimmed)) {
      Navigator.of(context).pushNamed(
        NavigationOptions.scannerRoute,
        arguments: ScannerScreenArguments(
          _day,
          _mealType.getIntakeType(),
          initialBarcode: trimmed,
        ),
      );
      return;
    }
    if (_searchesProducts(source)) {
      _productsBloc.add(LoadProductsEvent(searchString: inputText));
    }
    if (_searchesFood(source)) {
      _foodBloc.add(LoadFoodEvent(searchString: inputText));
    }
    if (source == _SearchSource.recent) {
      _recentMealBloc.add(LoadRecentMealEvent(searchString: inputText));
    }
    if (source == _SearchSource.favourites) {
      _favouriteMealBloc.add(LoadFavouriteMealEvent(searchString: inputText));
    }
  }

  /// Debounced search-as-you-type. Recent filters local intake history; the
  /// remote sources debounce via their own *InputChanged events. "All" searches
  /// products and food together into one merged list.
  void _onSearchChanged(String inputText) {
    final trimmed = inputText.trim();
    final source = _resolveSource(trimmed);
    if (source != _source) setState(() => _source = source);
    if (_searchesProducts(source)) {
      _productsBloc.add(SearchInputChangedEvent(searchString: inputText));
    }
    if (_searchesFood(source)) {
      _foodBloc.add(SearchFoodInputChangedEvent(searchString: inputText));
    }
    if (source == _SearchSource.recent) {
      // Filters the history already in memory rather than re-reading the
      // whole intake box on every keystroke.
      _recentMealBloc.add(
        RecentMealSearchChangedEvent(searchString: inputText),
      );
    }
    if (source == _SearchSource.favourites) {
      _favouriteMealBloc.add(LoadFavouriteMealEvent(searchString: inputText));
    }
  }

  void _selectSource(_SearchSource source) {
    setState(() {
      _source = source;
      _stickOnRecent = source == _SearchSource.recent;
    });
    final query = _searchStringListener.value;
    if (_searchesProducts(source)) {
      _productsBloc.add(LoadProductsEvent(searchString: query));
    }
    if (_searchesFood(source)) {
      _foodBloc.add(LoadFoodEvent(searchString: query));
    }
    if (source == _SearchSource.recent) {
      _recentMealBloc.add(LoadRecentMealEvent(searchString: query));
    }
    if (source == _SearchSource.favourites) {
      _favouriteMealBloc.add(LoadFavouriteMealEvent(searchString: query));
    }
  }

  // #576: "Search all" CTA on an empty filtered-Recent result — switches to
  // the All chip without the user having to find and tap it themselves.
  void _onSearchAllPressed() => _selectSource(_SearchSource.all);

  Widget _buildSourceChips(BuildContext context, AppPalette palette) {
    Widget chip(_SearchSource source, String label) => Padding(
      padding: const EdgeInsets.only(right: Dimens.spacing8),
      child: ChoiceChip(
        label: Text(label),
        // the check marks the chosen source; colour alone is too faint
        selected: _source == source,
        onSelected: (_) => _selectSource(source),
      ),
    );
    final chips = [
      chip(_SearchSource.recent, S.of(context).recentlyAddedLabel),
      Semantics(
        identifier: 'add-meal-source-favourites',
        child: chip(_SearchSource.favourites, S.of(context).favouritesLabel),
      ),
      chip(_SearchSource.all, S.of(context).allItemsLabel),
      chip(_SearchSource.products, S.of(context).searchProductsPage),
      chip(_SearchSource.food, S.of(context).searchFoodPage),
    ];
    // Above 1.5x a scrolling row hides chips past the edge with no cue.
    if (MediaQuery.textScalerOf(context).scale(10) > 15) {
      return chosenChips(
        context,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Wrap(runSpacing: Dimens.spacing8, children: chips),
        ),
      );
    }
    return chosenChips(
      context,
      child: Align(
        alignment: Alignment.centerLeft,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: chips),
        ),
      ),
    );
  }

  Widget _resultsHeader(BuildContext context, AppPalette palette) => WidthCap(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: Dimens.spacing4),
      alignment: Alignment.centerLeft,
      child: Semantics(
        header: true,
        child: Text(
          S.of(context).searchResultsLabel,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: palette.textMuted,
          ),
        ),
      ),
    ),
  );

  /// True while the results carried by [state] lag behind [query]: the
  /// search for the current input is still debouncing or in flight. Empty
  /// views show a spinner in that window instead of a premature "no
  /// results". Sub-threshold input never searches, so it is never pending;
  /// failed states return false so the error stays visible.
  static bool _productsPending(ProductsState state, String query) {
    if (state is ProductsLoadingState) return true;
    if (query.trim().length < minQueryLength) return false;
    if (state is ProductsInitial) return true;
    if (state is ProductsLoadedState) return state.query != query;
    return false;
  }

  static bool _foodPending(FoodState state, String query) {
    if (state is FoodLoadingState) return true;
    if (query.trim().length < minQueryLength) return false;
    if (state is FoodInitial) return true;
    if (state is FoodLoadedState) return state.query != query;
    return false;
  }

  // Fixed-size and top-aligned: the "All" view returns this inside an
  // Expanded, whose tight constraints would otherwise stretch the
  // indicator across the whole results area.
  static const _pendingSpinner = Align(
    alignment: Alignment.topCenter,
    child: Padding(
      padding: EdgeInsets.only(top: 32),
      child: SizedBox(
        width: 36,
        height: 36,
        child: CircularProgressIndicator(semanticsLabel: 'Loading'),
      ),
    ),
  );

  Widget _buildResults(BuildContext context, AppPalette palette, String query) {
    switch (_source) {
      case _SearchSource.all:
        // One merged list across product sources; each card already shows its
        // own brand/source, so provenance stays clear.
        return Column(
          children: [
            _resultsHeader(context, palette),
            Expanded(
              child: BlocBuilder<ProductsBloc, ProductsState>(
                bloc: _productsBloc,
                builder: (context, ps) {
                  return BlocBuilder<FoodBloc, FoodState>(
                    bloc: _foodBloc,
                    builder: (context, fs) {
                      // Wait for BOTH sources (OFF and the Supabase backend)
                      // before rendering the merged list — showing whichever
                      // lands first would make results pop in and shift when
                      // the second source arrives. A failed source counts as
                      // answered so one outage doesn't block the other's
                      // results, but it is tracked separately from a genuine
                      // zero-result answer so the two never look the same.
                      if (_productsPending(ps, query) ||
                          _foodPending(fs, query)) {
                        return _pendingSpinner;
                      }
                      // A provider timeout or rate limit doesn't fail the
                      // bloc: the use case falls back to local matches and
                      // flags the gap on the loaded state instead.
                      final productsFailed =
                          ps is ProductsFailedState ||
                          (ps is ProductsLoadedState && ps.remoteSourceFailed);
                      final foodFailed =
                          fs is FoodFailedState ||
                          (fs is FoodLoadedState && fs.remoteSourceFailed);
                      final VoidCallback retryFailed =
                          productsFailed && foodFailed
                          ? _onAllSourcesRefreshButtonPressed
                          : (productsFailed
                                ? _onProductsRefreshButtonPressed
                                : _onFoodRefreshButtonPressed);
                      final products = ps is ProductsLoadedState
                          ? ps.products
                          : const <MealEntity>[];
                      final foods = fs is FoodLoadedState
                          ? fs.food
                          : const <MealEntity>[];
                      final merged = mergeAndRankMeals(products, foods, query);
                      final imperial = ps is ProductsLoadedState
                          ? ps.usesImperialUnits
                          : (fs is FoodLoadedState
                                ? fs.usesImperialUnits
                                : false);
                      if (merged.isEmpty) {
                        if (ps is ProductsInitial && fs is FoodInitial) {
                          return const DefaultsResultsWidget();
                        }
                        if (productsFailed && foodFailed) {
                          // Scrollable for the same reason as the partial
                          // branch below: on a landscape phone the space
                          // left in this Expanded is shorter than the error,
                          // which would overflow and push Retry off screen.
                          return SingleChildScrollView(
                            child: ErrorDialog(
                              errorText: S.of(context).errorFetchingProductData,
                              onRefreshPressed:
                                  _onAllSourcesRefreshButtonPressed,
                              retryIdentifier: 'search-all-retry',
                            ),
                          );
                        }
                        // Exactly one source failed: the other genuinely has
                        // zero matches, so this is not a hard error, but it
                        // is not a confirmed "no results" from both sources
                        // either — say so instead of only offering the
                        // scan/create actions a real zero-result state gets.
                        if (productsFailed || foodFailed) {
                          // SingleChildScrollView, not a plain Column: this
                          // sits directly inside the Expanded above, and
                          // NoResultsWidget alone already relies on its own
                          // internal scroll view to stay overflow-safe on a
                          // short viewport (see the landscape overflow this
                          // screen hit in #165). Stacking a second widget on
                          // top of it without that same protection would
                          // reintroduce that overflow.
                          return SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                PartialResultsNotice(onRetry: retryFailed),
                                NoResultsWidget(
                                  onScanBarcode: _onBarcodeIconPressed,
                                  onCreateCustomFood: () =>
                                      _onCustomAddButtonPressed(imperial),
                                ),
                              ],
                            ),
                          );
                        }
                        return NoResultsWidget(
                          onScanBarcode: _onBarcodeIconPressed,
                          onCreateCustomFood: () =>
                              _onCustomAddButtonPressed(imperial),
                        );
                      }
                      return Column(
                        children: [
                          // Both down with local matches left: say nothing
                          // online answered, not that one source is missing.
                          if (productsFailed || foodFailed)
                            PartialResultsNotice(
                              onRetry: retryFailed,
                              allSourcesDown: productsFailed && foodFailed,
                            ),
                          Expanded(
                            child: Semantics(
                              identifier: 'add-meal-all-list',
                              container: true,
                              // Basic foods, then products one row per
                              // name (the search-duplicates canvas, C).
                              child: ResultSections(
                                day: _day,
                                addMealType: _mealType,
                                usesImperialUnits: imperial,
                                merged: merged,
                                basicOrder: foods,
                                query: query,
                                history: _history,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ],
        );
      case _SearchSource.products:
        return Column(
          children: [
            _resultsHeader(context, palette),
            BlocBuilder<ProductsBloc, ProductsState>(
              bloc: _productsBloc,
              builder: (context, state) {
                if (state is ProductsInitial) {
                  return _productsPending(state, query)
                      ? _pendingSpinner
                      : const DefaultsResultsWidget();
                } else if (state is ProductsLoadingState) {
                  return _pendingSpinner;
                } else if (state is ProductsLoadedState) {
                  // Offline the tab said no foods matched, with no Retry:
                  // the search never ran. It says so, as All does.
                  final failed = state.remoteSourceFailed
                      ? PartialResultsNotice(
                          onRetry: _onProductsRefreshButtonPressed,
                        )
                      : null;
                  if (state.products.isEmpty) {
                    final noResults = NoResultsWidget(
                      onScanBarcode: _onBarcodeIconPressed,
                      onCreateCustomFood: () =>
                          _onCustomAddButtonPressed(state.usesImperialUnits),
                    );
                    return Flexible(
                      child: _productsPending(state, query)
                          ? _pendingSpinner
                          : failed == null
                          ? noResults
                          : SingleChildScrollView(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [failed, noResults],
                              ),
                            ),
                    );
                  }
                  return Flexible(
                    child: Column(
                      children: [
                        ?failed,
                        Expanded(
                          child: Semantics(
                            identifier: 'add-meal-products-list',
                            container: true,
                            // One row per product name, as in All.
                            child: ResultSections(
                              day: _day,
                              addMealType: _mealType,
                              usesImperialUnits: state.usesImperialUnits,
                              merged: state.products,
                              query: query,
                              productsHeading: false,
                              footer: state.remoteSourceEmpty
                                  ? const NoResultsWidget()
                                  : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                } else if (state is ProductsFailedState) {
                  return ErrorDialog(
                    errorText: S.of(context).errorFetchingProductData,
                    onRefreshPressed: _onProductsRefreshButtonPressed,
                  );
                }
                return const SizedBox();
              },
            ),
          ],
        );
      case _SearchSource.food:
        return Column(
          children: [
            _resultsHeader(context, palette),
            BlocBuilder<FoodBloc, FoodState>(
              bloc: _foodBloc,
              builder: (context, state) {
                if (state is FoodInitial) {
                  return _foodPending(state, query)
                      ? _pendingSpinner
                      : const DefaultsResultsWidget();
                } else if (state is FoodLoadingState) {
                  return _pendingSpinner;
                } else if (state is FoodLoadedState) {
                  if (state.food.isEmpty) {
                    return Flexible(
                      child: _foodPending(state, query)
                          ? _pendingSpinner
                          : NoResultsWidget(
                              onScanBarcode: _onBarcodeIconPressed,
                              onCreateCustomFood: () =>
                                  _onCustomAddButtonPressed(
                                    state.usesImperialUnits,
                                  ),
                            ),
                    );
                  }
                  return Flexible(
                    child: Semantics(
                      identifier: 'add-meal-food-list',
                      container: true,
                      child: ListView.builder(
                        itemCount:
                            state.food.length +
                            (state.remoteSourceEmpty ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == state.food.length) {
                            return const NoResultsWidget();
                          }
                          return WidthCap(
                            child: MealItemCard(
                              day: _day,
                              mealEntity: state.food[index],
                              addMealType: _mealType,
                              usesImperialUnits: state.usesImperialUnits,
                            ),
                          );
                        },
                      ),
                    ),
                  );
                } else if (state is FoodFailedState) {
                  return ErrorDialog(
                    errorText: S.of(context).errorFetchingProductData,
                    onRefreshPressed: _onFoodRefreshButtonPressed,
                  );
                }
                return const SizedBox();
              },
            ),
          ],
        );
      case _SearchSource.favourites:
        return _buildFavouriteResults(context, query);
      case _SearchSource.recent:
        // a chip over the unfiltered recents
        final recents = BlocBuilder<RecentMealBloc, RecentMealState>(
          bloc: _recentMealBloc,
          builder: (context, state) {
            // loaded from didChangeDependencies
            if (state is RecentMealInitial) {
              return const SizedBox();
            } else if (state is RecentMealLoadingState) {
              return const Padding(
                padding: EdgeInsets.only(top: 32),
                child: CircularProgressIndicator(semanticsLabel: 'Loading'),
              );
            } else if (state is RecentMealLoadedState) {
              // before anything is typed, the
              // history at the amounts last logged, then the favourites
              if (state.recentMeals.isNotEmpty && query.trim().isEmpty) {
                return SearchSections(
                  day: _day,
                  addMealType: _mealType,
                  usesImperialUnits: state.usesImperialUnits,
                  entries: state.forkIntakes,
                  favourites: _favouriteMealBloc,
                );
              }
              if (state.recentMeals.isNotEmpty) {
                return Semantics(
                  identifier: 'add-meal-recent-list',
                  container: true,
                  child: ListView.builder(
                    itemCount: state.recentMeals.length,
                    itemBuilder: (context, index) {
                      return WidthCap(
                        child: MealItemCard(
                          day: _day,
                          mealEntity: state.recentMeals[index],
                          addMealType: _mealType,
                          usesImperialUnits: state.usesImperialUnits,
                          forkLastLogged: state.forkIntakes[index],
                        ),
                      );
                    },
                  ),
                );
              }
              if (query.trim().isEmpty) {
                return EmptyHint(
                  icon: Icons.history_rounded,
                  title: S.of(context).noMealsRecentlyAddedLabel,
                );
              }
              return NoResultsWidget(
                onScanBarcode: _onBarcodeIconPressed,
                onCreateCustomFood: () =>
                    _onCustomAddButtonPressed(state.usesImperialUnits),
                // All skips queries below minQueryLength, so only offer it
                // once the query is long enough to actually search.
                onSearchAll:
                    _stickOnRecent && query.trim().length >= minQueryLength
                    ? _onSearchAllPressed
                    : null,
              );
            } else if (state is RecentMealFailedState) {
              return ErrorDialog(
                errorText: S.of(context).noMealsRecentlyAddedLabel,
                onRefreshPressed: _onRecentMealsRefreshButtonPressed,
              );
            }
            return const SizedBox();
          },
        );
        // While planning, what is left of the day says nothing yet.
        return query.trim().isNotEmpty || _planning
            ? recents
            : FitsLeftSwitch(
                day: _day,
                addMealType: _mealType,
                recents: recents,
              );
    }
  }

  Widget _buildFavouriteResults(BuildContext context, String query) {
    return BlocBuilder<FavouriteMealBloc, FavouriteMealState>(
      bloc: _favouriteMealBloc,
      builder: (context, state) {
        // the Favourites chip asks for them (_selectSource), the one way here
        if (state is FavouriteMealInitial) {
          return const SizedBox();
        } else if (state is FavouriteMealLoadingState) {
          return const Padding(
            padding: EdgeInsets.only(top: 32),
            child: CircularProgressIndicator(semanticsLabel: 'Loading'),
          );
        } else if (state is FavouriteMealLoadedState) {
          if (state.favourites.isNotEmpty) {
            return Semantics(
              identifier: 'add-meal-favourites-list',
              container: true,
              child: ListView.builder(
                itemCount: state.favourites.length,
                itemBuilder: (context, index) => WidthCap(
                  child: MealItemCard(
                    day: _day,
                    mealEntity: state.favourites[index],
                    addMealType: _mealType,
                    usesImperialUnits: state.usesImperialUnits,
                  ),
                ),
              ),
            );
          }
          if (query.trim().isEmpty) {
            return EmptyHint(
              icon: Icons.star_outline_rounded,
              title: S.of(context).favouritesEmptyTitle,
              subtitle: S.of(context).favouritesEmptySubtitle,
            );
          }
          return NoResultsWidget(
            onScanBarcode: _onBarcodeIconPressed,
            onCreateCustomFood: () =>
                _onCustomAddButtonPressed(state.usesImperialUnits),
          );
        } else if (state is FavouriteMealFailedState) {
          return ErrorDialog(
            errorText: S.of(context).errorLoadingFavourites,
            onRefreshPressed: _onFavouritesRefreshButtonPressed,
            retryIdentifier: 'add-meal-favourites-retry',
          );
        }
        return const SizedBox();
      },
    );
  }

  void _onBarcodeIconPressed() {
    Navigator.of(context).pushNamed(
      NavigationOptions.scannerRoute,
      arguments: ScannerScreenArguments(_day, _mealType.getIntakeType()),
    );
  }

  void _onBulkAddPressed(bool usesImperialUnits) {
    Navigator.of(context).pushNamed(
      NavigationOptions.bulkAddRoute,
      arguments: BulkAddScreenArguments(
        _mealType.getIntakeType(),
        _day,
        usesImperialUnits,
      ),
    );
  }

  /// "Planning lunch" over the day, in full at any text size.
  Widget _planningTitle(BuildContext context) {
    final title = planningTitle(
      _mealType.getTypeName(context),
      _day,
      Localizations.localeOf(context).toLanguageTag(),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title.meal, maxLines: 1, overflow: TextOverflow.ellipsis),
        Text(
          title.day,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }

  Widget _aiAddFab() => FutureBuilder<bool>(
    future: _aiAdd,
    builder: (context, ai) => ai.data != true
        ? const SizedBox.shrink()
        : BlocBuilder<AddMealBloc, AddMealState>(
            bloc: _addMealBloc,
            builder: (context, state) => state is AddMealLoadedState
                // above the keyboard; padded, not moved, as the FAB's slot
                // takes taps only inside its own size
                ? Padding(
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    child: AiAddFab(
                      onPressed: () =>
                          _onBulkAddPressed(state.usesImperialUnits),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
  );

  void _onQuickAddPressed() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => QuickAddBottomSheet(
        intakeType: _mealType.getIntakeType(),
        day: _day,
        // only the sheet closes: search stays, with its query and the bar
        onAdded: () {},
      ),
    );
  }

  void _onCustomAddButtonPressed(bool usesImperialUnits) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          scrollable: true,
          title: Text(S.of(context).createCustomDialogTitle),
          content: Text(S.of(context).createCustomDialogContent),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(), // close dialog
              child: Text(S.of(context).dialogCancelLabel),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(); // Close dialog
                _openEditMealScreen(usesImperialUnits);
              },
              child: Text(S.of(context).buttonYesLabel),
            ),
          ],
        );
      },
    );
  }

  void _openEditMealScreen(bool usesImperialUnits) {
    Navigator.of(context).pushNamed(
      NavigationOptions.editMealRoute,
      arguments: EditMealScreenArguments(
        _day,
        MealEntity.empty(),
        _mealType.getIntakeType(),
        usesImperialUnits,
      ),
    );
  }
}

enum _SearchSource { recent, favourites, all, products, food }

enum _AddAction { quick, bulk, custom }
