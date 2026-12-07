import 'package:opennutritracker/core/utils/barcode_validator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/edit_meal/presentation/bloc/edit_meal_bloc.dart';

/// The source an edited meal is saved with (D81). An Open Food Facts product
/// that keeps a barcode becomes the user's own food, so it is saved to the
/// library and the next scan, which checks the library first, finds the
/// edit rather than the product cached before it. A cleared barcode field
/// keeps the product: nothing is saved under the code the user removed.
MealSourceEntity sourceAfterEdit(MealEntity old, String? barcodeOverride) {
  if (old.source != MealSourceEntity.off || barcodeOverride == '') {
    return old.source;
  }
  final code = codeAfterEdit(old, barcodeOverride);
  return code != null && isBarcodeFormatValid(code)
      ? MealSourceEntity.custom
      : old.source;
}
