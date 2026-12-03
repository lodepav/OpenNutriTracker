import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/off_data_source.dart';
import 'package:opennutritracker/features/add_meal/data/dto/off/off_word_response_dto.dart';
import 'package:opennutritracker/fork/off/few_hits_search.dart';
import 'package:package_info_plus/package_info_plus.dart';

const _salHost = 'search.openfoodfacts.org';
const _legacyPath = '/cgi/search.pl';

Map<String, dynamic> _body(int count, {String key = 'hits'}) => {
      'count': count,
      'page': 1,
      'page_count': 1,
      'page_size': 100,
      key: [
        for (var i = 0; i < count; i++)
          {
            'code': '$key$i',
            'product_name': 'Jelly candy $i',
            'nutriments': {'energy-kcal_100g': 350},
          },
      ],
    };

OFFWordResponseDTO _response(int count, {String key = 'hits'}) =>
    OFFWordResponseDTO.fromJson(_body(count, key: key));

Uri _salUrl(String query) =>
    Uri.https(_salHost, '/search', {'q': query, 'langs': 'en'});

void main() {
  group('brandContainsQuery', () {
    test('each word matches the text or a brand containing it', () {
      expect(
        brandContainsQuery('roshen jelly'),
        '(roshen OR brands:*roshen* OR brands:*Roshen* OR brands:*ROSHEN*) '
        '(jelly OR brands:*jelly* OR brands:*Jelly* OR brands:*JELLY*)',
      );
    });

    test('a word typed in mixed case is also matched as typed', () {
      expect(
        brandContainsQuery('RoShen'),
        '(roshen OR brands:*roshen* OR brands:*Roshen* OR brands:*ROSHEN* '
        'OR brands:*RoShen*)',
      );
    });

    test('query syntax in a word is escaped', () {
      expect(
        brandContainsQuery('coca-cola'),
        r'(coca\-cola OR brands:*coca\-cola* OR brands:*Coca\-cola* '
        r'OR brands:*COCA\-COLA*)',
      );
      expect(brandContainsQuery('a:b'), contains(r'brands:*a\:b*'));
      expect(brandContainsQuery('(x)'), startsWith(r'(\(x\) OR'));
      expect(brandContainsQuery('"x'), startsWith(r'(\"x OR'));
    });

    test('words without a letter or digit are left out', () {
      expect(brandContainsQuery('ben & jerrys'), isNot(contains('&')));
      expect(brandContainsQuery(' & - '), isNull);
      expect(brandContainsQuery(''), isNull);
    });

    test('words in any script are kept', () {
      expect(brandContainsQuery('рошен'), contains('brands:*Рошен*'));
    });

    test('a search longer than the limit is not widened', () {
      expect(brandContainsQuery('a b c d e f'), isNotNull);
      expect(brandContainsQuery('a b c d e f g'), isNull);
    });
  });

  group('widenFewHits', () {
    test('enough hits are kept without asking again', () async {
      final asked = <Uri>[];
      final hits = _response(brandRetryBelow);
      final result = await widenFewHits(
        search: 'jelly',
        hits: hits,
        fetch: (url) async {
          asked.add(url);
          return _response(50);
        },
        searchUrl: _salUrl,
      );
      expect(result, same(hits));
      expect(asked, isEmpty);
    });

    test('few hits ask the brand query and take its larger answer', () async {
      final asked = <Uri>[];
      final result = await widenFewHits(
        search: 'roshen jelly',
        hits: _response(2),
        fetch: (url) async {
          asked.add(url);
          return _response(8);
        },
        searchUrl: _salUrl,
      );
      expect(asked, hasLength(1));
      expect(asked.single.queryParameters['q'],
          brandContainsQuery('roshen jelly'));
      expect(result.products, hasLength(8));
    });

    test('a brand answer with no more hits keeps the first', () async {
      final hits = _response(3);
      final result = await widenFewHits(
        search: 'roshen jelly',
        hits: hits,
        fetch: (url) async => _response(1),
        searchUrl: _salUrl,
      );
      expect(result, same(hits));
    });

    test('no hits either way ask the classic search', () async {
      final asked = <Uri>[];
      final result = await widenFewHits(
        search: 'roshen jelly',
        hits: _response(0),
        fetch: (url) async {
          asked.add(url);
          return url.path == _legacyPath
              ? _response(5, key: 'products')
              : _response(0);
        },
        searchUrl: _salUrl,
      );
      expect(asked.map((u) => u.path), ['/search', _legacyPath]);
      expect(asked.last.queryParameters['search_terms'], 'roshen jelly');
      expect(result.products, hasLength(5));
    });

    test('failures keep the first answer and never throw', () async {
      final hits = _response(0);
      final result = await widenFewHits(
        search: 'roshen jelly',
        hits: hits,
        fetch: (url) async => throw Exception('OFF HTTP 503'),
        searchUrl: _salUrl,
      );
      expect(result, same(hits));
    });

    test('a failed brand query still falls to the classic search', () async {
      final result = await widenFewHits(
        search: 'roshen jelly',
        hits: _response(0),
        fetch: (url) async => url.path == _legacyPath
            ? _response(4, key: 'products')
            : throw Exception('OFF HTTP 502'),
        searchUrl: _salUrl,
      );
      expect(result.products, hasLength(4));
    });

    test('a search with nothing to widen goes to the classic search',
        () async {
      final asked = <Uri>[];
      await widenFewHits(
        search: '&',
        hits: _response(0),
        fetch: (url) async {
          asked.add(url);
          return _response(0, key: 'products');
        },
        searchUrl: _salUrl,
      );
      expect(asked.map((u) => u.path), [_legacyPath]);
    });
  });

  group('OFFDataSource with the S610 hook', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    setUpAll(() {
      PackageInfo.setMockInitialValues(
        appName: 'ont-test',
        packageName: 'test',
        version: '0.0.0',
        buildNumber: '1',
        buildSignature: '',
      );
    });

    test('"roshen jelly" finds the products only a brand contains', () async {
      final asked = <Uri>[];
      final dataSource = OFFDataSource(
        widenSearch: widenFewHits,
        clientFactory: () => MockClient((request) async {
          asked.add(request.url);
          final q = request.url.queryParameters['q'] ?? '';
          return http.Response(
            jsonEncode(_body(q.contains('brands:') ? 8 : 0)),
            200,
          );
        }),
      );

      final result = await dataSource.fetchSearchWordResults('roshen jelly');

      expect(asked, hasLength(2));
      expect(asked.every((u) => u.host == _salHost), isTrue);
      expect(asked.first.queryParameters['q'], 'roshen jelly');
      expect(asked.last.queryParameters['q'],
          brandContainsQuery('roshen jelly'));
      expect(asked.last.queryParameters['fields'],
          asked.first.queryParameters['fields']);
      expect(result.products, hasLength(8));
    });

    test('a 503 from the classic search shows no hits, not an error',
        () async {
      var asked = 0;
      final dataSource = OFFDataSource(
        widenSearch: widenFewHits,
        clientFactory: () => MockClient((request) async {
          asked++;
          if (request.url.path == _legacyPath) {
            return http.Response('Page temporarily unavailable', 503);
          }
          return http.Response(jsonEncode(_body(0)), 200);
        }),
      );

      final result = await dataSource.fetchSearchWordResults('zzqx');

      expect(result.products, isEmpty);
      expect(asked, 3, reason: 'plain, brand, classic: once each, no retry');
    });
  });
}
