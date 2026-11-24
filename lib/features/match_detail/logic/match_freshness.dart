/// Which of two match payloads (the card/list item the user tapped vs the
/// `/match/:id` response) is fresher, so the Match Centre header never
/// steps back from what the card showed (6.3 ov on the card must not turn
/// into 6.2 ov in the header until the next poll).
library;

import '../../../core/api/json.dart';

final _oversRe = RegExp(r'\(\s*(\d+)(?:\.(\d+))?\s*(?:ov[a-z]*)?\s*\)');

/// Legal balls in a score string's overs ("77/2 (7.1)" → 43). "6.6" counts
/// as 7 overs. Null when the score has no overs.
int? legalBallsOfScore(String? score) {
  final m = _oversRe.firstMatch(score ?? '');
  if (m == null) return null;
  final whole = int.parse(m.group(1)!);
  final balls = m.group(2) == null ? 0 : int.parse(m.group(2)!);
  return whole * 6 + balls;
}

int? _runsOf(String? score) => int.tryParse(RegExp(r'^\s*(\d+)').firstMatch(score ?? '')?.group(1) ?? '');

/// Legal balls bowled in the match so far (both teams' current scores);
/// null when neither score carries overs.
int? totalLegalBalls(JsonMap raw) {
  final a = legalBallsOfScore(J.text(J.at(raw, 'teams.t1.score')));
  final b = legalBallsOfScore(J.text(J.at(raw, 'teams.t2.score')));
  if (a == null && b == null) return null;
  return (a ?? 0) + (b ?? 0);
}

int _totalRuns(JsonMap raw) =>
    (_runsOf(J.text(J.at(raw, 'teams.t1.score'))) ?? 0) + (_runsOf(J.text(J.at(raw, 'teams.t2.score'))) ?? 0);

DateTime? _updatedAt(JsonMap raw) => DateTime.tryParse(J.str(raw['updatedAt']).trim());

/// > 0 when [a] is fresher than [b], < 0 when older, 0 when the same or
/// unknown. Ball count first (it is what the header shows), then runs on
/// the same ball count, then `updatedAt`.
int compareFreshness(JsonMap a, JsonMap b) {
  final ba = totalLegalBalls(a), bb = totalLegalBalls(b);
  if (ba != null && bb != null && ba != bb) return ba.compareTo(bb);
  if (ba != null && bb != null) {
    final ra = _totalRuns(a), rb = _totalRuns(b);
    if (ra != rb) return ra.compareTo(rb);
  }
  final ua = _updatedAt(a), ub = _updatedAt(b);
  if (ua != null && ub != null) return ua.compareTo(ub);
  return 0;
}

/// [fetched] with the team scores (and `currentOver` / `updatedAt`, when
/// present) taken from [seed] when the seed is fresher; [fetched] itself
/// otherwise. Everything else (status, toss, line-up keys …) stays from the
/// detail response.
JsonMap freshestMatchPayload(JsonMap fetched, JsonMap? seed) {
  if (seed == null || compareFreshness(seed, fetched) <= 0) return fetched;
  final out = Map<String, dynamic>.of(fetched);
  final teams = Map<String, dynamic>.of(J.map(fetched['teams']));
  for (final t in const ['t1', 't2']) {
    final s = J.text(J.at(seed, 'teams.$t.score'));
    if (s == null) continue;
    teams[t] = Map<String, dynamic>.of(J.map(teams[t]))..['score'] = s;
  }
  out['teams'] = teams;
  if (seed['currentOver'] is Map) out['currentOver'] = seed['currentOver'];
  if (seed['updatedAt'] != null) out['updatedAt'] = seed['updatedAt'];
  return out;
}
