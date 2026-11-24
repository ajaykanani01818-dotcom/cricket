import 'dart:async';

import '../../core/api/json.dart';
import '../../core/services/cricket_services.dart';
import '../../core/utils/match_transform.dart';
import '../common/match_parsing.dart';
import '../common/match_time.dart';
import '../players/player_search_rank.dart';

/// There is no search endpoint (research §0.2, §8), so search is local:
/// an in-memory index of what the app has already loaded (Home and Live
/// feed it as they load) plus what [SearchIndex.warmUp] fetches once per
/// session: live / upcoming / recent matches, the series list and trending
/// players. Players are also looked up through the trending-players
/// endpoint's `search` parameter, which is the only server-side filter.

/// A series result.
class SeriesHit {
  const SeriesHit({
    required this.id,
    required this.name,
    this.dates,
    this.status,
  });
  final String id;
  final String name;

  /// "Nov 19 – Nov 29" when both dates parse.
  final String? dates;

  /// Sentence-case provider status ("Ongoing", "Upcoming").
  final String? status;

  static SeriesHit? fromJson(JsonMap s) {
    final name = J.text(s['name']);
    final id = J.text(s['sb_series_key']) ?? J.text(s['_id']);
    if (name == null || id == null) return null;
    final a = J.text(s['startDate']), b = J.text(s['endDate']);
    final st = J.text(s['seriesStatus']);
    return SeriesHit(
      id: id,
      name: name,
      dates: a != null && b != null
          ? '${formatShortDate(a)} – ${formatShortDate(b)}'
          : null,
      status: st == null ? null : sentenceCase(st),
    );
  }
}

/// A player result.
class PlayerHit {
  const PlayerHit({
    required this.key,
    required this.name,
    this.country,
    this.logo,
    this.raw = const {},
  });
  final String key;
  final String name;
  final String? country;
  final String? logo;
  final JsonMap raw;

  static PlayerHit? fromJson(JsonMap p) {
    final key = J.text(p['key']) ?? J.text(p['playerKey']);
    final name = J.text(p['name']) ?? J.text(p['playerName']);
    if (key == null || name == null) return null;
    return PlayerHit(
      key: key,
      name: name,
      country: J.text(p['country']),
      logo: J.text(p['logo']),
      raw: p,
    );
  }
}

class SearchResults {
  const SearchResults({
    this.matches = const [],
    this.series = const [],
    this.players = const [],
  });
  final List<MatchSummary> matches;
  final List<SeriesHit> series;
  final List<PlayerHit> players;
  bool get isEmpty => matches.isEmpty && series.isEmpty && players.isEmpty;
  int get length => matches.length + series.length + players.length;
}

const _accents = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', //
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', //
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', //
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ñ': 'n', 'ç': 'c', //
};

/// Lower case, accents folded, "&" -> "and", punctuation -> spaces.
String normalizeForSearch(String s) {
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    b.write(_accents[ch] ?? ch);
  }
  return b
      .toString()
      .replaceAll('&', ' and ')
      .replaceAll("'", '')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
}

bool _oneEditAway(String a, String b) {
  if ((a.length - b.length).abs() > 1) return false;
  var i = 0, j = 0, edits = 0;
  while (i < a.length && j < b.length) {
    if (a[i] == b[j]) {
      i++;
      j++;
      continue;
    }
    if (++edits > 1) return false;
    if (a.length > b.length) {
      i++;
    } else if (b.length > a.length) {
      j++;
    } else {
      i++;
      j++;
    }
  }
  return edits + (a.length - i) + (b.length - j) <= 1;
}

/// [t] is one edit away from [w] or from a prefix of it ("austrlia" ~
/// "australia", "cummns" ~ "cummins").
bool _typoMatch(String t, String w) {
  if (_oneEditAway(t, w)) return true;
  for (final n in [t.length, t.length + 1]) {
    if (w.length > n && _oneEditAway(t, w.substring(0, n))) return true;
  }
  return false;
}

/// Relevance of [haystack] for the query tokens: 0 = no match. Every token
/// must hit a word (prefix), the whole text (substring, 3+ letters) or,
/// for 5+ letters, a word one typo away.
int scoreText(List<String> tokens, String haystack) {
  if (tokens.isEmpty) return 0;
  final words = haystack.split(' ');
  var score = 0;
  for (final t in tokens) {
    if (words.contains(t)) {
      score += 4;
    } else if (words.any((w) => w.startsWith(t))) {
      score += 3;
    } else if (t.length >= 3 && haystack.contains(t)) {
      score += 2;
    } else if (t.length >= 5 && words.any((w) => _typoMatch(t, w))) {
      score += 1;
    } else {
      return 0;
    }
  }
  return score;
}

List<String> queryTokens(String q) =>
    normalizeForSearch(q).split(' ').where((t) => t.isNotEmpty).toList();

int _phaseRank(MatchSummary m) => m.isInProgress
    ? 0
    : m.isUpcoming
    ? 1
    : 2;

/// When a finished match ended: `endDate` / `endTime` when the payload has
/// one, else its start (matches end in the order they start).
DateTime? matchEndTime(MatchSummary m) {
  for (final k in ['endDate', 'endTime', 'end_date']) {
    final t = DateTime.tryParse(J.str(m.raw[k]));
    if (t != null) return t.toLocal();
  }
  return m.startTime;
}

/// Order inside one relevance tier: in progress first, then upcoming by
/// start time ascending (soonest first), then results by end time
/// descending (latest first). Unknown times go last in their phase.
int compareMatchesByPhaseAndTime(MatchSummary a, MatchSummary b) {
  final p = _phaseRank(a).compareTo(_phaseRank(b));
  if (p != 0) return p;
  int byTime(DateTime? x, DateTime? y, {required bool ascending}) {
    if (x == null || y == null) {
      return x == null ? (y == null ? 0 : 1) : -1;
    }
    return ascending ? x.compareTo(y) : y.compareTo(x);
  }

  return switch (_phaseRank(a)) {
    1 => byTime(a.startTime, b.startTime, ascending: true),
    2 => byTime(matchEndTime(a), matchEndTime(b), ascending: false),
    _ => byTime(a.startTime, b.startTime, ascending: true),
  };
}

bool _blank(dynamic v) =>
    v == null || (v is String && v.trim().isEmpty) || (v is Map && v.isEmpty);

class SearchIndex {
  SearchIndex({MatchService? matchService, PlayerService? playerService})
    : _matchSvc = matchService,
      _playerSvc = playerService;

  /// Replaceable in tests.
  static SearchIndex instance = SearchIndex();

  final MatchService? _matchSvc;
  final PlayerService? _playerSvc;
  MatchService get _m => _matchSvc ?? MatchService.instance;
  PlayerService get _p => _playerSvc ?? PlayerService.instance;

  final _matches = <String, (MatchSummary, String)>{};

  /// Team names / codes, series and match name, per match id: a hit there
  /// outranks a hit on the venue alone.
  final _matchTeams = <String, String>{};
  final _series = <String, (SeriesHit, String)>{};
  final _players = <String, (PlayerHit, String)>{};

  int get size => _matches.length + _series.length + _players.length;

  void addMatches(Iterable<MatchSummary> list) {
    for (final m in list) {
      if (m.id.isEmpty) continue;
      final hay = normalizeForSearch(
        [
          m.team1,
          m.team2,
          m.shortName(1) ?? '',
          m.shortName(2) ?? '',
          m.series,
          m.venue,
          m.name ?? '',
          m.format ?? '',
        ].join(' '),
      );
      _matches[m.id] = (m, hay);
      _matchTeams[m.id] = normalizeForSearch(
        [
          m.team1,
          m.team2,
          m.shortName(1) ?? '',
          m.shortName(2) ?? '',
          m.series,
          m.name ?? '',
        ].join(' '),
      );
    }
  }

  void addSeries(Iterable<SeriesHit> list) {
    for (final s in list) {
      _series[s.id] = (s, normalizeForSearch(s.name));
    }
  }

  /// Keys of the trending list (warm-up), a ranking signal for player hits.
  final _trendingKeys = <String>{};

  void addPlayers(Iterable<PlayerHit> list, {bool trending = false}) {
    for (final p in list) {
      if (trending) _trendingKeys.add(p.key);
      // A later row (e.g. a server search hit without `iccRanking`) must not
      // drop what an earlier one knew: blank fields keep the old value.
      final old = _players[p.key]?.$1;
      final hit = old == null
          ? p
          : PlayerHit(
              key: p.key,
              name: p.name,
              country: p.country ?? old.country,
              logo: p.logo ?? old.logo,
              raw: {
                ...old.raw,
                for (final e in p.raw.entries)
                  if (!_blank(e.value) || !old.raw.containsKey(e.key))
                    e.key: e.value,
                if (bestIccRank(p.raw) == null && bestIccRank(old.raw) != null)
                  'iccRanking': old.raw['iccRanking'],
              },
            );
      _players[p.key] = (
        hit,
        normalizeForSearch('${hit.name} ${hit.country ?? ''}'),
      );
    }
  }

  /// Local search over everything indexed.
  ///
  /// Matches are ranked in tiers, then by phase and time inside a tier
  /// ([compareMatchesByPhaseAndTime]):
  /// 0. every query word hits a team, the series or the match name;
  /// 1. some words hit there, the rest only the venue / format;
  /// 2. venue / format only.
  /// So "emirates" lists MI Emirates and United Arab Emirates fixtures
  /// before a live match merely played in the Emirates.
  ///
  /// Players: [comparePlayersForQuery] (exact name / surname, ICC ranked,
  /// trending, career matches), then text relevance, then name.
  SearchResults search(String query, {int perGroup = 8}) {
    final tokens = queryTokens(query);
    if (tokens.isEmpty) return const SearchResults();
    List<(T, int)> hits<T>(Map<String, (T, String)> m) => [
      for (final e in m.values)
        if (scoreText(tokens, e.$2) case final s when s > 0) (e.$1, s),
    ];

    int tier(MatchSummary m) {
      final primary = _matchTeams[m.id] ?? '';
      if (scoreText(tokens, primary) > 0) return 0;
      final any = tokens.any((t) => scoreText([t], primary) > 0);
      return any ? 1 : 2;
    }

    final ms = [for (final h in hits(_matches)) (h.$1, tier(h.$1))]
      ..sort((a, b) {
        final t = a.$2.compareTo(b.$2);
        return t != 0 ? t : compareMatchesByPhaseAndTime(a.$1, b.$1);
      });
    final ss = hits(_series)..sort((a, b) => b.$2.compareTo(a.$2));
    final ps = hits(_players)
      ..sort(
        (a, b) => comparePlayersForQuery(
          query: query,
          nameA: a.$1.name,
          rawA: a.$1.raw,
          keyA: a.$1.key,
          nameB: b.$1.name,
          rawB: b.$1.raw,
          keyB: b.$1.key,
          trendingKeys: _trendingKeys,
          relevanceA: a.$2,
          relevanceB: b.$2,
        ),
      );
    return SearchResults(
      matches: [for (final h in ms.take(perGroup)) h.$1],
      series: [for (final h in ss.take(perGroup)) h.$1],
      players: [for (final h in ps.take(perGroup)) h.$1],
    );
  }

  Future<void>? _warm;
  DateTime? _warmedAt;

  /// Failure of the last warm-up when every source failed (null = fine).
  Object? warmError;

  /// Fetches the searchable lists (each failure is tolerated; [warmError]
  /// is set only when everything failed). Re-runs after 5 minutes.
  Future<void> warmUp({bool force = false}) {
    final fresh =
        _warmedAt != null &&
        DateTime.now().difference(_warmedAt!) < const Duration(minutes: 5);
    if (!force && fresh && warmError == null) return Future.value();
    return _warm ??= _doWarm().whenComplete(() => _warm = null);
  }

  Future<void> _doWarm() async {
    var ok = 0;
    Object? lastError;
    Future<void> run(Future<void> Function() f) async {
      try {
        await f();
        ok++;
      } catch (e) {
        lastError = e;
      }
    }

    await Future.wait([
      run(
        () async =>
            addMatches(parseMatchList((await _m.getLiveMatches()).data)),
      ),
      run(
        () async =>
            addMatches(parseMatchList((await _m.getUpcomingMatches()).data)),
      ),
      run(
        () async =>
            addMatches(parseMatchList((await _m.getRecentMatches()).data)),
      ),
      run(
        () async =>
            addSeries(_parseSeries((await _m.getSeries(perPage: 50)).data)),
      ),
      run(
        () async => addPlayers(
          _parsePlayers((await _p.getTrendingPlayers(perPage: 50)).data),
          trending: true,
        ),
      ),
    ]);
    _warmedAt = DateTime.now();
    warmError = ok == 0 ? lastError : null;
  }

  /// Server-side player lookup (trending players `search` param). Adds the
  /// hits to the index; throws on failure.
  Future<List<PlayerHit>> searchPlayers(String query) async {
    final q = query.trim();
    if (q.length < 2) return const [];
    final res = await _p.getTrendingPlayers(search: q, perPage: 20);
    final list = _parsePlayers(res.data);
    addPlayers(list);
    return list;
  }

  static List<SeriesHit> _parseSeries(dynamic data) => [
    for (final s in J.maps(data is Map ? data['series'] ?? data['data'] : data))
      ?SeriesHit.fromJson(s),
  ];

  static List<PlayerHit> _parsePlayers(dynamic data) => [
    for (final p in J.maps(
      data is Map ? data['players'] ?? data['data'] : data,
    ))
      ?PlayerHit.fromJson(p),
  ];

  void clear() {
    _matches.clear();
    _matchTeams.clear();
    _series.clear();
    _players.clear();
    _trendingKeys.clear();
    _warmedAt = null;
    warmError = null;
  }
}
