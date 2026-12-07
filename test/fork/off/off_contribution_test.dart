import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/fork/off/off_contribution.dart';

MealEntity _crispbread() => MealEntity(
  code: '6410500090014',
  name: 'Rye crispbread',
  brands: 'Finn Crisp',
  url: null,
  mealQuantity: null,
  mealUnit: 'g',
  servingQuantity: 10,
  servingUnit: 'g',
  servingSize: null,
  nutriments: MealNutrimentsEntity(
    energyKcal100: 350,
    carbohydrates100: 58,
    fat100: 2.5,
    proteins100: 11,
    sugars100: null,
    saturatedFat100: null,
    fiber100: 19,
    sodium100: 480,
  ),
  source: MealSourceEntity.custom,
);

const _account = OffAccount(enabled: true, userId: 'me', password: 'pw');

void main() {
  test('a custom food goes up per 100 g, sodium as salt, blanks left out', () {
    final fields = OffUpload.fromMeal(_crispbread()).fields;

    expect(fields['code'], '6410500090014');
    expect(fields['product_name'], 'Rye crispbread');
    expect(fields['brands'], 'Finn Crisp');
    expect(fields['nutrition_data_per'], '100g');
    expect(fields['nutriment_energy-kcal'], '350');
    expect(fields['nutriment_fat'], '2.5');
    expect(fields['nutriment_salt'], '1.2');
    expect(fields['nutriment_salt_unit'], 'g');
    expect(fields.containsKey('nutriment_sugars'), isFalse);
  });

  test('what Open Food Facts lacks or has differently is sent', () {
    final upload = OffUpload.fromMeal(_crispbread());
    const same = {
      'energy-kcal': 350.0,
      'fat': 2.5,
      'carbohydrates': 58.0,
      'proteins': 11.0,
      'fiber': 19.0,
      'salt': 1.2,
    };

    final nameOnly = upload.without(
      const OffProduct(brand: 'Finn Crisp', nutrients: same),
    );
    expect(nameOnly.fields.keys, ['code', 'product_name']);
    expect(
      upload
          .without(
            const OffProduct(
              name: 'rye  Crispbread',
              brand: 'Fazer, finn crisp',
              nutrients: same,
            ),
          )
          .isEmpty,
      isTrue,
    );

    final corrected = upload.without(
      OffProduct(
        name: 'Rye crispbread',
        brand: 'Finn Crisp',
        nutrients: {...same}
          ..['fat'] = 3.0
          ..['proteins'] = 11.000001,
      ),
    );
    expect(corrected.nutrients.keys, ['fat']);
    expect(corrected.name, isNull);

    // The app's name is OFF's localized one; another name or brand there is
    // a translation or a brand list, not a correction.
    final named = upload.without(
      const OffProduct(name: 'Ruisnäkkileipä', brand: 'Fazer', nutrients: same),
    );
    expect(named.isEmpty, isTrue);
  });

  test('an edited product offers only the values the edit changed', () {
    final edited = OffUpload.fromMeal(_crispbread());
    // Before the edit: a stale fat the user left alone, protein they fixed,
    // no fibre.
    final before = OffUpload(
      barcode: edited.barcode,
      nutrients: {
        'energy-kcal': (350.0, 'kcal'),
        'fat': (2.5, 'g'),
        'carbohydrates': (58.0, 'g'),
        'proteins': (10.0, 'g'),
        'salt': (1.2, 'g'),
      },
    );
    const there = OffProduct(
      name: 'Rye crispbread',
      brand: 'Finn Crisp',
      nutrients: {
        'energy-kcal': 350.0,
        'fat': 3.0,
        'carbohydrates': 58.0,
        'proteins': 12.0,
        'salt': 1.2,
      },
    );

    expect(edited.without(there, before: before).nutrients.keys, [
      'fiber',
      'proteins',
    ]);
    // Without a before (a user's own food) every difference is offered.
    expect(edited.without(there).nutrients.keys, [
      'fat',
      'fiber',
      'proteins',
    ]);
  });

  test('a value differs only past what is sent: 2 decimals, whole kcal', () {
    expect(offValueDiffers('fat', 3.3, 3.30000001), isFalse);
    expect(offValueDiffers('fat', 3.3, 3.31), isTrue);
    expect(offValueDiffers('salt', 0.01, 0.0127), isFalse);
    expect(offValueDiffers('energy-kcal', 336, 336.3), isFalse);
    expect(offValueDiffers('energy-kcal', 336, 338), isTrue);
  });

  test('the client reads what is there and writes as the user', () async {
    final requests = <http.Request>[];
    final client = OffContributionClient(
      MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'product': {
                'product_name': 'Rye crispbread',
                'brands': '',
                'nutriments': {
                  'fat_100g': 2.5,
                  'energy-kcal_100g': 350,
                  'carbohydrates_100g': '58',
                  'proteins_100g': 11,
                  'fiber_100g': 19,
                  'salt_100g': 1.2,
                  'iron_100g': 0.0021,
                },
              },
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'status': 1}), 200);
      }),
      version: () async => '1.0',
    );

    final there = await client.product(_account, '6410500090014');
    expect(there.name, 'Rye crispbread');
    expect(there.brand, isNull);
    expect(there.nutrients['carbohydrates'], 58);
    // OFF keeps minerals per 100 g in grams; the app's iron is in mg.
    expect(there.nutrients['iron'], closeTo(2.1, 1e-9));

    await client.upload(
      _account,
      OffUpload.fromMeal(_crispbread()).without(there),
    );
    final post = requests.last;
    expect(post.url.host, 'world.openfoodfacts.net');
    expect(post.headers['Authorization'], startsWith('Basic '));
    expect(post.headers['User-Agent'], startsWith('OpenBite - '));
    expect(post.headers['User-Agent'], contains('Version 1.0'));
    expect(post.bodyFields, {
      'user_id': 'me',
      'password': 'pw',
      'code': '6410500090014',
      'brands': 'Finn Crisp',
    });
  });

  test('an unknown product has nothing; a refusal raises', () async {
    final client = OffContributionClient(
      MockClient(
        (request) async => request.method == 'GET'
            ? http.Response('{}', 404)
            : http.Response(jsonEncode({'status': 0}), 200),
      ),
      version: () async => '1.0',
    );
    final real = const OffAccount(
      enabled: true,
      userId: 'me',
      password: 'pw',
      useTestServer: false,
    );

    expect((await client.product(real, '1')).nutrients, isEmpty);
    await expectLater(
      client.upload(real, OffUpload.fromMeal(_crispbread())),
      throwsA(
        isA<OffContributionException>().having(
          (e) => e.failure,
          'failure',
          OffFailure.rejected,
        ),
      ),
    );
  });

  test('the label photo goes up as the nutrition picture', () async {
    late http.Request sent;
    final client = OffContributionClient(
      MockClient((request) async {
        sent = request;
        return http.Response(jsonEncode({'status': 'status ok'}), 200);
      }),
      version: () async => '1.0',
    );

    await client.uploadNutritionPhoto(
      _account,
      '6410500090014',
      Uint8List.fromList([0xFF, 0xD8, 0xFF]),
      language: 'lv',
    );

    expect(sent.url.path, '/cgi/product_image_upload.pl');
    expect(sent.headers['Content-Type'], startsWith('multipart/form-data'));
    final body = latin1.decode(sent.bodyBytes);
    expect(body, contains('name="imagefield"\r\n\r\nnutrition_lv'));
    expect(body, contains('name="imgupload_nutrition_lv"'));
    expect(body, contains('name="user_id"\r\n\r\nme'));
  });
}
