import '../../core/api/json.dart';
import 'player_models.dart';

/// Ordering of player search results so the player people most likely mean
/// comes first ("kohli" → Virat Kohli, not an unranked namesake). Used by the
/// Players screen search and the player group of the global Search.
///
/// Keys, in order:
/// 1. name: exact full name, then exact surname (last word), then the rest;
/// 2. ICC ranked (any category/format) before unranked, better best rank
///    first;
/// 3. trending (`isTopPlayer`, or in the trending list) before the rest;
/// 4. more career matches first (when the payload has them);
/// 5. alphabetical by name.

String _norm(String s) => s
    .toLowerCase()
    .replaceAll("'", '')
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim();

/// 0 = exact full name, 1 = exact surname, 2 = anything else.
int nameMatchTier(String name, String query) {
  final n = _norm(name), q = _norm(query);
  if (q.isEmpty) return 2;
  if (n == q) return 0;
  final words = n.split(' ');
  if (words.length > 1 && words.last == q) return 1;
  return 2;
}

/// Best (lowest) ICC rank in any category / format, or null when unranked.
int? bestIccRank(JsonMap raw) {
  final m = raw['iccRanking'];
  if (m is! Map) return null;
  return IccRanks(J.map(m)).best()?.$1;
}

/// Career matches from the payload: a top-level count when the provider
/// sends one, else the largest per-format sum of batting / bowling
/// `matches`. null when unknown.
int? careerMatches(JsonMap raw) {
  for (final k in ['matches', 'totalMatches', 'careerMatches']) {
    final n = J.number(raw[k]);
    if (n != null && n > 0) return n.toInt();
  }
  int? sum(dynamic list) {
    var total = 0;
    var any = false;
    for (final f in J.maps(list)) {
      final s = J.map(f['stats']);
      final n = J.number(s['matches'] ?? s['match']);
      if (n != null) {
        total += n.toInt();
        any = true;
      }
    }
    return any ? total : null;
  }

  final a = sum(raw['battingStats']), b = sum(raw['bowlingStats']);
  if (a == null && b == null) return null;
  return (a ?? 0) > (b ?? 0) ? a : b;
}

bool isTrendingPlayer(JsonMap raw, String key, Set<String> trendingKeys) =>
    J.boolean(raw['isTopPlayer']) ||
    (key.isNotEmpty && trendingKeys.contains(key));

/// Compares two players for [query] (negative: [a] first). [relevance]
/// (higher is better) breaks ties before the alphabetical order.
int comparePlayersForQuery({
  required String query,
  required String nameA,
  required JsonMap rawA,
  required String keyA,
  required String nameB,
  required JsonMap rawB,
  required String keyB,
  Set<String> trendingKeys = const {},
  int relevanceA = 0,
  int relevanceB = 0,
}) {
  var c = nameMatchTier(nameA, query).compareTo(nameMatchTier(nameB, query));
  if (c != 0) return c;
  final ra = bestIccRank(rawA), rb = bestIccRank(rawB);
  if ((ra == null) != (rb == null)) return ra == null ? 1 : -1;
  if (ra != null && rb != null && ra != rb) return ra.compareTo(rb);
  final ta = isTrendingPlayer(rawA, keyA, trendingKeys);
  final tb = isTrendingPlayer(rawB, keyB, trendingKeys);
  if (ta != tb) return ta ? -1 : 1;
  final ma = careerMatches(rawA) ?? -1, mb = careerMatches(rawB) ?? -1;
  if (ma != mb) return mb.compareTo(ma);
  c = relevanceB.compareTo(relevanceA);
  if (c != 0) return c;
  c = nameA.toLowerCase().compareTo(nameB.toLowerCase());
  return c != 0 ? c : keyA.compareTo(keyB);
}

/// [list] ordered for [query] (see the library doc); stable for equal keys.
List<CountryPlayer> rankPlayersForQuery(
  Iterable<CountryPlayer> list,
  String query, {
  Set<String> trendingKeys = const {},
}) {
  final indexed = list.toList();
  final pos = {for (var i = 0; i < indexed.length; i++) indexed[i]: i};
  return indexed..sort((a, b) {
    final c = comparePlayersForQuery(
      query: query,
      nameA: a.name,
      rawA: a.raw,
      keyA: a.playerKey,
      nameB: b.name,
      rawB: b.raw,
      keyB: b.playerKey,
      trendingKeys: trendingKeys,
    );
    return c != 0 ? c : pos[a]!.compareTo(pos[b]!);
  });
}

bool _blank(dynamic v) =>
    v == null || (v is String && v.trim().isEmpty) || (v is Map && v.isEmpty);

/// De-dupes [list] by player key (or id) at the first occurrence's place,
/// filling fields the first row lacks from later rows (a server search row
/// without `iccRanking` keeps the rank of the same player from a loaded
/// country list, so the ranking above still sees it).
List<CountryPlayer> mergePlayerResults(Iterable<CountryPlayer> list) {
  final order = <String>[];
  final byKey = <String, CountryPlayer>{};
  for (final p in list) {
    final k = p.playerKey.isEmpty ? p.id : p.playerKey;
    final prev = byKey[k];
    if (prev == null) {
      order.add(k);
      byKey[k] = p;
      continue;
    }
    final raw = <String, dynamic>{...prev.raw};
    var changed = false;
    p.raw.forEach((key, v) {
      if (_blank(raw[key]) && !_blank(v)) {
        raw[key] = v;
        changed = true;
      }
    });
    if (bestIccRank(prev.raw) == null && bestIccRank(p.raw) != null) {
      raw['iccRanking'] = p.raw['iccRanking'];
      changed = true;
    }
    if (J.boolean(p.raw['isTopPlayer']) &&
        !J.boolean(prev.raw['isTopPlayer'])) {
      raw['isTopPlayer'] = true;
      changed = true;
    }
    if (changed) byKey[k] = CountryPlayer.fromJson(raw) ?? prev;
  }
  return [for (final k in order) byKey[k]!];
}
