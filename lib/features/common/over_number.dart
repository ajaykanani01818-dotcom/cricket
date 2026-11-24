/// One rule for "which over is this?" across the Home card and the Match
/// Centre (cricket convention: at 7.3 overs the 8th over is in progress, so
/// the strip says "Over 8").
///
/// Provider fields (checked against real payloads):
///  - `currentOver.overNumber` and `balls[].overNumber` are 0-based over
///    INDEXES (7 while the 8th over is bowled);
///  - `overSummary.overNumber` is the 1-based number of the over it closes.
library;

/// 1-based over number from the provider's 0-based over index. Null for a
/// missing or negative index.
int? overNumberFromIndex(int? index) =>
    index == null || index < 0 ? null : index + 1;

/// 1-based number of the over a strip shows, from an overs figure.
///
/// "0.3" → 1, "7.3" → 8. On an over boundary ("7.0", or "6.6" in the
/// six-ball notation some feeds use) the strip either still holds the over
/// just completed ([showsCompletedOver], the usual case: 7) or is waiting
/// for the next one's first ball (8). "0.0" / "0" → 1. Null when [overs]
/// does not parse.
int? overNumberFromOvers(String? overs, {bool showsCompletedOver = true}) {
  final s = (overs ?? '').trim();
  final m = RegExp(r'^(\d+)(?:\.(\d+))?$').firstMatch(s);
  if (m == null) return null;
  var whole = int.parse(m.group(1)!);
  var balls = m.group(2) == null ? 0 : int.parse(m.group(2)!);
  if (balls >= 6) {
    whole += balls ~/ 6;
    balls = balls % 6;
  }
  if (balls > 0) return whole + 1;
  if (whole == 0) return 1;
  return showsCompletedOver ? whole : whole + 1;
}

/// The over number for a strip, best source first: the over-end summary's
/// own 1-based number, the provider's 0-based over index, then the overs
/// figure. Null when none is usable.
int? resolveOverNumber({
  int? summaryOverNumber,
  int? providerIndex,
  String? overs,
  bool showsCompletedOver = true,
}) {
  if (summaryOverNumber != null && summaryOverNumber > 0) {
    return summaryOverNumber;
  }
  return overNumberFromIndex(providerIndex) ??
      overNumberFromOvers(overs, showsCompletedOver: showsCompletedOver);
}

/// "Over 8", or "This over" when the number is unknown.
String overLabel(int? overNumber) =>
    overNumber == null ? 'This over' : 'Over $overNumber';
