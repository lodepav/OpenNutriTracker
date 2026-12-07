import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/favourite_meal_repository.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/toggle_favourite_meal_usecase.dart';
import 'package:opennutritracker/features/add_meal/data/repository/products_repository.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/edit_meal/presentation/bloc/edit_meal_bloc.dart';
import 'package:opennutritracker/features/scanner/domain/usecase/search_product_by_barcode_usecase.dart';
import 'package:opennutritracker/fork/edit_meal/kept_edit.dart';

const _code = '4750020001605';

MealEntity _offProduct({String? code = _code}) => MealEntity(
  code: code,
  name: null,
  url: null,
  mealQuantity: null,
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: MealNutrimentsEntity.empty(),
  source: MealSourceEntity.off,
);

class _Unused {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

class _Config extends _Unused implements GetConfigUsecase {}

class _ConfigRepository extends _Unused implements ConfigRepository {}

class _Intakes extends _Unused implements IntakeRepository {}

class _Products extends _Unused implements ProductsRepository {}

class _Toggle extends _Unused implements ToggleFavouriteMealUsecase {}

class _Favourites extends _Unused implements FavouriteMealRepository {
  @override
  Future<void> moveFavourite(MealEntity previous, MealEntity updated) async {}
}

class _Library extends _Unused implements CustomMealDataSource {
  final meals = <MealDBO>[];

  @override
  List<MealDBO> getAllCustomMeals() => meals;

  @override
  Future<void> saveCustomMeal(MealDBO meal, {MealDBO? previous}) async =>
      meals.add(meal);
}

/// The empty product the scan cached before the edit.
class _Cache extends _Unused implements RemoteSearchCacheDataSource {
  @override
  MealDBO? getDetailedByBarcode(String barcode) =>
      barcode == _code ? MealDBO.fromMealEntity(_offProduct()) : null;
}

void main() {
  test('an edited Open Food Facts product with a barcode becomes the '
      'user\'s own food', () {
    expect(sourceAfterEdit(_offProduct(), null), MealSourceEntity.custom);
    // The user cleared the barcode: not saved under the removed code.
    expect(sourceAfterEdit(_offProduct(), ''), MealSourceEntity.off);
    // No barcode, nothing a scan would find: it stays a product.
    expect(sourceAfterEdit(_offProduct(code: null), null), MealSourceEntity.off);
    expect(
      sourceAfterEdit(_offProduct(code: 'abc'), null),
      MealSourceEntity.off,
    );
  });

  test('the next scan finds the edit, not the cached empty product', () async {
    final library = _Library();
    final bloc = EditMealBloc(
      _Config(),
      library,
      _ConfigRepository(),
      _Favourites(),
      _Intakes(),
    );
    addTearDown(bloc.close);
    final edited = bloc.createNewMealEntity(
      _offProduct(),
      'Buckwheat crispbread',
      '',
      '',
      '',
      '100',
      'g',
      '336',
      '61',
      '3.3',
      '10',
      fiberText: '12',
      barcodeOverride: _code,
    );
    expect(edited.source, MealSourceEntity.custom);
    await bloc.saveCustomMeal(edited, previous: _offProduct());

    final scanned = await SearchProductByBarcodeUseCase(
      _Products(),
      library,
      _Cache(),
      _Toggle(),
    ).searchProductByBarcode(_code);

    expect(scanned.name, 'Buckwheat crispbread');
    expect(scanned.nutriments.energyKcal100, 336);
    expect(scanned.nutriments.fiber100, 12);
  });
}
