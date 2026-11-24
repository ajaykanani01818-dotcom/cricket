import 'match_detail_logic.dart';

/// The one team-naming rule of the Match Centre: the FULL team name
/// ([TeamVM.displayName]) everywhere — header, scorecard and stats chips,
/// summary titles and commentary filters. Provider short names are not
/// reliable codes ("Vipers" for Desert Vipers, "Sharjah" for Sharjah
/// Warriors), so a short name is shown only when nothing better exists.
///
/// Tab payloads (scorecard `teamInfo`, commentary `teams`, stats `teams`)
/// may carry a short or differently spelled name; [resolve] maps them onto
/// the match header's teams by key / name / short name.
class TeamNames {
  const TeamNames([this.teams = const []]);

  /// The match teams (t1, t2) from the match detail payload.
  final List<TeamVM> teams;

  /// Content key (rebuild only when a name actually changes).
  String get signature => teams.map((t) => '${t.key}|${t.name}|${t.shortName}|${t.known}').join('||');

  static String _n(String? s) => (s ?? '').trim().toLowerCase();

  /// The match team [name] / [short] / [key] refer to, or null.
  TeamVM? find({String? name, String? short, String? key}) {
    final k = _n(key), n = _n(name), s = _n(short);
    final known = teams.where((t) => t.known).toList(growable: false);
    if (k.isNotEmpty) {
      for (final t in known) {
        if (_n(t.key) == k) return t;
      }
    }
    for (final probe in [n, s]) {
      if (probe.isEmpty || probe == '-') continue;
      for (final t in known) {
        if (_n(t.name) == probe || _n(t.shortName) == probe) return t;
      }
    }
    // "Sharjah" inside "Sharjah Warriors" — only when exactly one team matches.
    for (final probe in [n, s]) {
      if (probe.length < 3 || probe == '-') continue;
      final hits = known.where((t) {
        final tn = _n(t.name);
        return tn.contains(probe) || (tn.length >= 3 && probe.contains(tn));
      }).toList(growable: false);
      if (hits.length == 1) return hits.single;
    }
    return null;
  }

  /// Full display name for a team named in a tab payload.
  String resolve({String? name, String? short, String? key, String fallback = 'Team'}) {
    final t = find(name: name, short: short, key: key);
    if (t != null) return t.displayName;
    final n = name?.trim() ?? '';
    if (n.isNotEmpty && n != '-') return n;
    final s = short?.trim() ?? '';
    return s.isNotEmpty ? s : fallback;
  }
}

String ordinal(int n) => switch (n % 100) {
      11 || 12 || 13 => '${n}th',
      _ => switch (n % 10) { 1 => '${n}st', 2 => '${n}nd', 3 => '${n}rd', _ => '${n}th' },
    };

/// Innings filter chip: "Sharjah Warriors 1st inns". Test matches give each
/// side a 1st and a 2nd.
String inningsChip(String team, int number) => '$team ${ordinal(number)} inns';

/// Section title: "Sharjah Warriors innings" when every side batted once,
/// "Sharjah Warriors 2nd innings" when a side bats twice (Tests).
String inningsTitle(String team, int number, {required bool multi}) =>
    multi ? '$team ${ordinal(number)} innings' : '$team innings';

/// Per-team innings numbers (1-based) for a batting order of team names.
List<int> inningsNumbers(List<String> teamsInOrder) {
  final counts = <String, int>{};
  return [for (final t in teamsInOrder) counts[t] = (counts[t] ?? 0) + 1];
}
