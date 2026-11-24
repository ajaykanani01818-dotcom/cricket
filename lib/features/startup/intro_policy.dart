import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/storage/prefs.dart';

/// How often the full brand intro (the owner's video splash, or the
/// code-drawn intro when the video is not ready) plays on a cold start.
enum IntroFrequency {
  /// Every cold start plays the full intro.
  everyLaunch,

  /// Only the first cold start of each (local) calendar day plays it; the
  /// others go straight from the native splash to Home with a short fade.
  oncePerDay,

  /// Never: always the short fade.
  never,
}

/// What a cold start shows between the native splash and Home.
enum IntroLaunch {
  /// The full intro (video when ready in time, else the code-drawn one).
  full,

  /// Native splash → Home with a [IntroPolicy.skipFade] cross-fade.
  skipped,
}

/// Startup intro policy. Every knob lives in [introPolicy] below.
@immutable
class IntroPolicy {
  const IntroPolicy({
    required this.frequency,
    required this.videoReadyTimeout,
    required this.skipFade,
  });

  final IntroFrequency frequency;

  /// Longest the app waits (after its first frame) for the video decoder.
  /// Not ready by then → the instant code-drawn intro plays instead.
  final Duration videoReadyTimeout;

  /// Cross-fade from the splash mark to Home when the intro is skipped.
  final Duration skipFade;

  /// Prefs key holding the local date (yyyy-mm-dd) of the last full intro.
  static const lastShownKey = 'introLastShownDay';

  /// Local calendar day of [t] as `yyyy-mm-dd`.
  static String dayKey(DateTime t) {
    final l = t.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${l.year.toString().padLeft(4, '0')}-${two(l.month)}-${two(l.day)}';
  }

  /// Pure decision: full intro or skipped, given the last day it was shown.
  IntroLaunch decide({required String? lastShownDay, required DateTime now}) =>
      switch (frequency) {
        IntroFrequency.everyLaunch => IntroLaunch.full,
        IntroFrequency.never => IntroLaunch.skipped,
        IntroFrequency.oncePerDay =>
          lastShownDay == dayKey(now) ? IntroLaunch.skipped : IntroLaunch.full,
      };

  /// Reads the last-shown day, decides, and (for a full intro) records
  /// today. The write is not awaited; never throws (prefs failure → full).
  Future<IntroLaunch> resolveLaunch({DateTime? now}) async {
    final t = now ?? DateTime.now();
    String? last;
    try {
      last = await AppPrefs.getString(lastShownKey);
    } catch (_) {}
    final launch = decide(lastShownDay: last, now: t);
    if (launch == IntroLaunch.full && frequency != IntroFrequency.everyLaunch) {
      unawaited(
        AppPrefs.setString(
          lastShownKey,
          dayKey(t),
        ).then((_) {}, onError: (Object _) {}),
      );
    }
    return launch;
  }
}

/// OWNER KNOBS: the startup intro policy.
///
/// * `frequency`: the owner chose `IntroFrequency.everyLaunch` (24 Nov 2026):
///   the video splash plays on every cold start (~2 s decoder warm-up +
///   2.1 s video before scores). `IntroFrequency.oncePerDay` plays it on the
///   first cold start of the day only (other starts show scores in ~1.5 s);
///   `IntroFrequency.never` skips it.
/// * `videoReadyTimeout`: max wait for the video before the code-drawn
///   intro is used instead. Measured on a realme 9i 5G (profile build): the
///   platform video decoder needs ~0.9–1.2 s to become ready at 1080p or
///   720p alike, and the player can only be created once the Flutter engine is
///   up (~1.1 s after process start), so the video is ready ~1.7–2.2 s after
///   launch; 350 ms meant it never played. 2000 ms lets the
///   owner's video play.
/// * `skipFade`: splash → Home cross-fade on the other cold starts (≤ 250 ms).
const introPolicy = IntroPolicy(
  frequency: IntroFrequency.everyLaunch,
  videoReadyTimeout: Duration(milliseconds: 2000),
  skipFade: Duration(milliseconds: 220),
);

/// `[Intro] mode=video|code|skipped wait=…ms` lines for device checks
/// (`adb logcat | grep Intro`). Debug and profile builds only.
class IntroLog {
  IntroLog._();

  /// Started at the top of `main()`.
  static final Stopwatch sinceMain = Stopwatch();

  static String? last;

  static void mode(String mode, {int waitMs = 0, String? note}) {
    final t = sinceMain.isRunning
        ? ' t=${sinceMain.elapsedMilliseconds}ms'
        : '';
    final line =
        '[Intro] mode=$mode wait=${waitMs}ms$t${note == null ? '' : ' ($note)'}';
    last = line;
    if (!kReleaseMode) debugPrint(line);
  }
}
