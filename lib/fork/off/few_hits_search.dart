import 'package:logging/logging.dart';
import 'package:opennutritracker/core/utils/off_const.dart';
import 'package:opennutritracker/features/add_meal/data/dto/off/off_word_response_dto.dart';

/// A search with fewer hits than this is asked again with [brandContainsQuery]
/// (D75).
const brandRetryBelow = 10;

/// Searches with more words than this are not widened: a wildcard per word
/// is expensive for Open Food Facts, and a long search is rarely a brand
/// plus a kind of food.
const brandRetryMaxWords = 6;

final _log = Logger('FewHitsSearch');

/// Fetches one page of word-search results from [url].
typedef OffWordFetch = Future<OFFWordResponseDTO> Function(Uri url);

/// The hook `OFFDataSource` calls after Search-a-licious answers (S610).
typedef OffWidenSearch = Future<OFFWordResponseDTO> Function({
  required String search,
  required OFFWordResponseDTO hits,
  required OffWordFetch fetch,
  required Uri Function(String query) searchUrl,
});

// Lucene's query-string syntax, as Search-a-licious parses it.
const _special = r'+-=&|><!(){}[]^"~*?:\/';

String _escape(String text) {
  final out = StringBuffer();
  for (final char in text.split('')) {
    if (_special.contains(char)) out.write(r'\');
    out.write(char);
  }
  return out.toString();
}

String _capitalized(String word) => word.isEmpty
    ? word
    : word.substring(0, 1).toUpperCase() + word.substring(1).toLowerCase();

final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// The Search-a-licious query that lets each word of [search] match the
/// product's text or be contained in one of its brands, or null when there
/// is nothing to widen.
///
/// Search-a-licious keeps brands as exact, case-sensitive keywords such as
/// `xx:Roshen`, so "roshen jelly" finds nothing where no product name says
/// "Roshen" (D75). A brand is matched in lower case, capitalized, upper
/// case and as typed.
String? brandContainsQuery(String search) {
  final words = search
      .split(RegExp(r'\s+'))
      .where((word) => word.contains(_letterOrDigit))
      .toList();
  if (words.isEmpty || words.length > brandRetryMaxWords) return null;
  return words.map((word) {
    final forms = {
      word.toLowerCase(),
      _capitalized(word),
      word.toUpperCase(),
      word,
    };
    final brands = forms.map((form) => 'brands:*${_escape(form)}*');
    return '(${[_escape(word.toLowerCase()), ...brands].join(' OR ')})';
  }).join(' ');
}

/// Widens a Search-a-licious answer with fewer than [brandRetryBelow] hits:
/// asks again with [brandContainsQuery], and when that is empty too, asks
/// the classic search. Never throws: a failed widening keeps [hits].
Future<OFFWordResponseDTO> widenFewHits({
  required String search,
  required OFFWordResponseDTO hits,
  required OffWordFetch fetch,
  required Uri Function(String query) searchUrl,
}) async {
  if (hits.products.length >= brandRetryBelow) return hits;
  var best = hits;
  final query = brandContainsQuery(search);
  if (query != null) {
    try {
      final wider = await fetch(searchUrl(query));
      if (wider.products.length > best.products.length) best = wider;
    } catch (error) {
      _log.warning('Brand search failed: $error');
    }
  }
  if (best.products.isNotEmpty) return best;
  try {
    final classic = await fetch(OFFConst.getOffLegacyWordSearchUrl(search));
    if (classic.products.isNotEmpty) return classic;
  } catch (error) {
    _log.warning('Classic search failed: $error');
  }
  return best;
}
