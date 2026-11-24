import '../../core/api/json.dart';
import '../../core/utils/match_transform.dart';

/// The list/card payload of the match the user just tapped, handed to the
/// Match Centre so its header can show at once (and never older data than
/// the card showed) while `/match/:id` is still loading.
///
/// Cards and rows call [put] on tap; the Match Centre calls [take] once
/// when it opens. Entries expire after [ttl] so a stale tap never seeds a
/// later visit.
class MatchSeeds {
  MatchSeeds._();

  static const Duration ttl = Duration(seconds: 90);
  static final Map<String, (JsonMap, DateTime)> _seeds = {};

  /// Test hook.
  static DateTime Function() now = DateTime.now;

  static void put(MatchSummary m) {
    if (m.id.isEmpty || m.raw.isEmpty) return;
    putRaw(m.id, m.raw);
  }

  static void putRaw(String id, JsonMap raw) {
    if (id.isEmpty || raw.isEmpty) return;
    _seeds[id] = (raw, now());
    // Keep the map tiny: only the latest few taps matter.
    if (_seeds.length > 8) _seeds.remove(_seeds.keys.first);
  }

  /// The seed for [id] (removed), or null when absent or expired.
  static JsonMap? take(String id) {
    final e = _seeds.remove(id);
    if (e == null) return null;
    if (now().difference(e.$2) > ttl) return null;
    return e.$1;
  }

  static void clear() => _seeds.clear();
}
