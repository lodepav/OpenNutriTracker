import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:opennutritracker/core/utils/app_const.dart';
import 'package:opennutritracker/core/utils/secure_app_storage_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// The user's own Open Food Facts account (backlog: OFF contributions).
/// Kept in the platform keychain only: the password is a secret, and none
/// of it belongs in a backup. Ported after review from theoleuthardt's
/// `off_contribution_settings.dart`.
class OffAccount {
  final bool enabled;

  /// The Open Food Facts user name (not the e-mail address).
  final String userId;
  final String password;

  /// Sends to `world.openfoodfacts.net` instead of the real database, until
  /// the upload has been tried there.
  final bool useTestServer;

  const OffAccount({
    this.enabled = false,
    this.userId = '',
    this.password = '',
    this.useTestServer = true,
  });

  bool get isReady => enabled && userId.isNotEmpty && password.isNotEmpty;

  String get host =>
      useTestServer ? 'world.openfoodfacts.net' : 'world.openfoodfacts.org';

  Map<String, Object> toJson() => {
    'enabled': enabled,
    'userId': userId,
    'password': password,
    'useTestServer': useTestServer,
  };

  factory OffAccount.fromJson(Map<String, dynamic> json) => OffAccount(
    enabled: json['enabled'] as bool? ?? false,
    userId: json['userId'] as String? ?? '',
    password: json['password'] as String? ?? '',
    useTestServer: json['useTestServer'] as bool? ?? true,
  );
}

class OffAccountStore {
  static const _key = 'ForkOffAccount';

  final FlutterSecureStorage _storage;

  OffAccountStore([FlutterSecureStorage? storage])
    : _storage = storage ?? SecureAppStorageProvider.secureAppStorage;

  Future<OffAccount> load() async {
    try {
      final json = jsonDecode(await _storage.read(key: _key) ?? '{}');
      return json is Map<String, dynamic>
          ? OffAccount.fromJson(json)
          : const OffAccount();
    } on Exception {
      // Unreadable, or no keychain (widget tests): no account.
      return const OffAccount();
    }
  }

  Future<void> save(OffAccount account) =>
      _storage.write(key: _key, value: jsonEncode(account.toJson()));
}

/// What a custom food would add to Open Food Facts, per 100 g, with each
/// value's unit and salt instead of the app's sodium (salt = sodium × 2.5).
class OffUpload {
  final String barcode;
  final String? name;
  final String? brand;

  /// OFF nutrient name → (value, unit), the values the food has.
  final Map<String, (double, String)> nutrients;

  const OffUpload({
    required this.barcode,
    this.name,
    this.brand,
    this.nutrients = const {},
  });

  factory OffUpload.fromMeal(MealEntity meal) {
    final n = meal.nutriments;
    final sodium = n.sodium100;
    final values = <String, double?>{
      'energy-kcal': n.energyKcal100,
      'fat': n.fat100,
      'saturated-fat': n.saturatedFat100,
      'carbohydrates': n.carbohydrates100,
      'sugars': n.sugars100,
      'fiber': n.fiber100,
      'proteins': n.proteins100,
      'salt': sodium == null ? null : sodium * 2.5 / 1000,
      'calcium': n.calcium100,
      'iron': n.iron100,
      'potassium': n.potassium100,
      'magnesium': n.magnesium100,
      'vitamin-d': n.vitaminD100,
      'vitamin-b12': n.vitaminB12100,
    };
    String? text(String? value) =>
        value == null || value.trim().isEmpty ? null : value.trim();
    return OffUpload(
      barcode: meal.code ?? '',
      name: text(meal.name),
      brand: text(meal.brands),
      nutrients: {
        for (final MapEntry(:key, :value) in values.entries)
          if (value != null) key: (value, offNutrientUnits[key]!),
      },
    );
  }

  bool get isEmpty => name == null && brand == null && nutrients.isEmpty;

  OffUpload copyWith({
    String? Function()? name,
    String? Function()? brand,
    Map<String, (double, String)>? nutrients,
  }) => OffUpload(
    barcode: barcode,
    name: name == null ? this.name : name(),
    brand: brand == null ? this.brand : brand(),
    nutrients: nutrients ?? this.nutrients,
  );

  /// What Open Food Facts lacks or has differently (D81): the name and the
  /// brand each when it has none or another, each nutrient when it has none
  /// or a value [offValueDiffers] from. The user sees what each replaces
  /// before anything is sent.
  OffUpload without(OffProduct there) => OffUpload(
    barcode: barcode,
    name: offTextDiffers(name, there.name) ? name : null,
    brand: _brandDiffers(brand, there.brand) ? brand : null,
    nutrients: {
      for (final MapEntry(key: nutrient, value: (value, unit))
          in nutrients.entries)
        if (_valueDiffers(nutrient, value, there.nutrients[nutrient]))
          nutrient: (value, unit),
    },
  );

  /// The fields of OFF's product write form.
  Map<String, String> get fields => {
    'code': barcode,
    'product_name': ?name,
    'brands': ?brand,
    if (nutrients.isNotEmpty) 'nutrition_data_per': '100g',
    for (final MapEntry(key: nutrient, value: (value, unit))
        in nutrients.entries) ...{
      'nutriment_$nutrient': formatOffValue(value),
      'nutriment_${nutrient}_unit': unit,
    },
  };
}

String formatOffValue(double value) {
  final rounded = double.parse(value.toStringAsFixed(2));
  return rounded == rounded.roundToDouble()
      ? rounded.toInt().toString()
      : rounded.toString();
}

/// Each nutrient's unit, as the app keeps it and as it goes up.
const offNutrientUnits = {
  'energy-kcal': 'kcal',
  'fat': 'g',
  'saturated-fat': 'g',
  'carbohydrates': 'g',
  'sugars': 'g',
  'fiber': 'g',
  'proteins': 'g',
  'salt': 'g',
  'calcium': 'mg',
  'iron': 'mg',
  'potassium': 'mg',
  'magnesium': 'mg',
  'vitamin-d': 'µg',
  'vitamin-b12': 'µg',
};

/// Whether [mine] would change what Open Food Facts has for [nutrient]:
/// compared as sent, to 2 decimals, and energy to the whole kcal a label
/// prints, so 3.3 against 3.30000001 or a kcal folded from kJ is no change.
bool offValueDiffers(String nutrient, double mine, double theirs) =>
    nutrient == 'energy-kcal'
    ? mine.round() != theirs.round()
    : formatOffValue(mine) != formatOffValue(theirs);

String _plain(String text) =>
    text.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// Whether [mine] is a text to send in place of [theirs]: OFF has none, or
/// another one once case and spacing are set aside.
bool offTextDiffers(String? mine, String? theirs) =>
    mine != null && (theirs == null || _plain(mine) != _plain(theirs));

bool _valueDiffers(String nutrient, double mine, double? theirs) =>
    theirs == null || offValueDiffers(nutrient, mine, theirs);

/// OFF lists several brands with commas; one of them is no change.
bool _brandDiffers(String? mine, String? theirs) =>
    offTextDiffers(mine, theirs) &&
    !(theirs ?? '').split(',').any((brand) => !offTextDiffers(mine, brand));

/// What Open Food Facts already holds for a barcode: its name and brand,
/// and its values per 100 g in the app's units ([offNutrientUnits]).
class OffProduct {
  final String? name;
  final String? brand;
  final Map<String, double> nutrients;
  final bool hasNutritionPhoto;

  const OffProduct({
    this.name,
    this.brand,
    this.nutrients = const {},
    this.hasNutritionPhoto = false,
  });
}

enum OffFailure { offline, rejected, busy }

class OffContributionException implements Exception {
  final OffFailure failure;

  const OffContributionException(this.failure);

  @override
  String toString() => 'OffContributionException($failure)';
}

/// Writes to Open Food Facts through its product write form
/// (`/cgi/product_jqm2.pl`) as the user's own account. The test server sits
/// behind the basic auth `off:off` that Open Food Facts publishes for it.
class OffContributionClient {
  static const _timeout = Duration(seconds: 20);
  static const userAgentName = 'OpenBite';
  static const sourceUrl = 'https://github.com/lodepav/OpenNutriTracker';

  final http.Client _client;
  final Future<String> Function() _version;

  OffContributionClient(
    this._client, {
    Future<String> Function() version = AppConst.getVersionNumber,
  }) : _version = version;

  Future<OffProduct> product(OffAccount account, String barcode) async {
    final response = await _send(
      http.Request(
        'GET',
        Uri.https(account.host, '/api/v2/product/$barcode', {
          'fields': 'product_name,brands,nutriments,image_nutrition_url',
        }),
      ),
      account,
    );
    if (response.statusCode == 404) return const OffProduct();
    _throwOnServerError(response);
    final body = _decode(response);
    final product = body is Map<String, dynamic> ? body['product'] : null;
    if (product is! Map<String, dynamic>) return const OffProduct();
    String? text(Object? value) =>
        value is String && value.trim().isNotEmpty ? value.trim() : null;
    final nutriments = product['nutriments'];
    // OFF keeps mg and µg nutrients per 100 g in grams.
    const fromGrams = {'mg': 1000, 'µg': 1000000};
    final values = <String, double>{};
    if (nutriments is Map) {
      for (final MapEntry(key: nutrient, value: unit)
          in offNutrientUnits.entries) {
        final raw = nutriments['${nutrient}_100g'];
        final value = raw is num ? raw.toDouble() : double.tryParse('$raw');
        if (value != null && value.isFinite) {
          values[nutrient] = value * (fromGrams[unit] ?? 1);
        }
      }
    }
    return OffProduct(
      name: text(product['product_name']),
      brand: text(product['brands']),
      nutrients: values,
      hasNutritionPhoto: text(product['image_nutrition_url']) != null,
    );
  }

  /// Adds [jpeg] as the product's nutrition-table photo for [language],
  /// through OFF's image upload form.
  Future<void> uploadNutritionPhoto(
    OffAccount account,
    String barcode,
    Uint8List jpeg, {
    String language = 'en',
  }) async {
    final field = 'nutrition_$language';
    final request =
        http.MultipartRequest(
            'POST',
            Uri.https(account.host, '/cgi/product_image_upload.pl'),
          )
          ..fields.addAll({
            'user_id': account.userId,
            'password': account.password,
            'code': barcode,
            'imagefield': field,
          })
          ..files.add(
            http.MultipartFile.fromBytes(
              'imgupload_$field',
              jpeg,
              filename: 'nutrition.jpg',
            ),
          );
    final response = await _send(request, account);
    _throwOnServerError(response);
    final body = _decode(response);
    if (body is! Map<String, dynamic> || body['status'] != 'status ok') {
      throw const OffContributionException(OffFailure.rejected);
    }
  }

  Future<void> upload(OffAccount account, OffUpload upload) async {
    final request =
        http.Request('POST', Uri.https(account.host, '/cgi/product_jqm2.pl'))
          ..bodyFields = {
            'user_id': account.userId,
            'password': account.password,
            ...upload.fields,
          };
    final response = await _send(request, account);
    _throwOnServerError(response);
    final body = _decode(response);
    if (body is! Map<String, dynamic> || body['status'] != 1) {
      throw const OffContributionException(OffFailure.rejected);
    }
  }

  Future<http.Response> _send(
    http.BaseRequest request,
    OffAccount account,
  ) async {
    // OFF asks every app for its name, version and a way to reach its author.
    request.headers['User-Agent'] =
        '$userAgentName - ${AppConst.getPlatformName()} - Version '
        '${await _version()} - $sourceUrl';
    if (account.useTestServer) {
      request.headers['Authorization'] =
          'Basic ${base64Encode(utf8.encode('off:off'))}';
    }
    try {
      return await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(_timeout);
    } on Exception {
      throw const OffContributionException(OffFailure.offline);
    }
  }

  Object? _decode(http.Response response) {
    try {
      return jsonDecode(response.body);
    } on FormatException {
      return null;
    }
  }

  void _throwOnServerError(http.Response response) {
    final status = response.statusCode;
    if (status == 429 || status >= 500) {
      throw const OffContributionException(OffFailure.busy);
    }
    if (status != 200) {
      throw const OffContributionException(OffFailure.rejected);
    }
  }
}
