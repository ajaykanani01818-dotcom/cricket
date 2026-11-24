import 'dart:async';

import 'package:crickbex/core/theme/app_theme.dart';
import 'package:crickbex/features/startup/startup_screens.dart';
import 'package:crickbex/features/startup/startup_video.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _home = ValueKey('stub_home');
const _intro = ValueKey('startup_intro');
const _video = ValueKey('startup_video');
const _quick = ValueKey('startup_quick');

Future<void> _pumpHost(WidgetTester tester, IntroLaunch launch) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) =>
          StartupIntroHost(launch: launch, child: child ?? const SizedBox()),
      home: const ColoredBox(key: _home, color: Colors.white),
    ),
  );
}

bool _homeVisible(WidgetTester tester) => tester
    .widget<Visibility>(
      find
          .descendant(
            of: find.byType(StartupIntroHost),
            matching: find.byType(Visibility),
          )
          .first,
    )
    .visible;

void main() {
  final day1 = DateTime(2026, 11, 23, 8, 30);
  final day1Late = DateTime(2026, 11, 23, 23, 59);
  final day2 = DateTime(2026, 11, 24, 0, 1);

  group('IntroPolicy.decide', () {
    test('dayKey is the local calendar day', () {
      expect(IntroPolicy.dayKey(DateTime(2026, 1, 5, 23, 59)), '2026-01-05');
    });

    test('shipped policy: every launch, 2000 ms video wait, ≤250 ms fade', () {
      expect(introPolicy.frequency, IntroFrequency.everyLaunch);
      expect(introPolicy.videoReadyTimeout, const Duration(milliseconds: 2000));
      expect(introPolicy.skipFade.inMilliseconds, lessThanOrEqualTo(250));
      expect(StartupVideoIntro.initTimeout, introPolicy.videoReadyTimeout);
    });

    test(
      'once per day: first launch full, same day skipped, next day full',
      () {
        const p = IntroPolicy(
          frequency: IntroFrequency.oncePerDay,
          videoReadyTimeout: Duration(milliseconds: 2000),
          skipFade: Duration(milliseconds: 220),
        );
        expect(p.decide(lastShownDay: null, now: day1), IntroLaunch.full);
        final shown = IntroPolicy.dayKey(day1);
        expect(
          p.decide(lastShownDay: shown, now: day1Late),
          IntroLaunch.skipped,
        );
        expect(p.decide(lastShownDay: shown, now: day2), IntroLaunch.full);
      },
    );

    test('every launch / never', () {
      const every = IntroPolicy(
        frequency: IntroFrequency.everyLaunch,
        videoReadyTimeout: Duration(milliseconds: 350),
        skipFade: Duration(milliseconds: 220),
      );
      const never = IntroPolicy(
        frequency: IntroFrequency.never,
        videoReadyTimeout: Duration(milliseconds: 350),
        skipFade: Duration(milliseconds: 220),
      );
      final today = IntroPolicy.dayKey(day1);
      expect(every.decide(lastShownDay: today, now: day1), IntroLaunch.full);
      expect(never.decide(lastShownDay: null, now: day1), IntroLaunch.skipped);
    });
  });

  group('IntroPolicy.resolveLaunch (prefs)', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('once per day: first cold start of the day → full, and today is recorded', () async {
      const daily = IntroPolicy(
        frequency: IntroFrequency.oncePerDay,
        videoReadyTimeout: Duration(milliseconds: 2000),
        skipFade: Duration(milliseconds: 220),
      );
      expect(await daily.resolveLaunch(now: day1), IntroLaunch.full);
      await Future<void>.delayed(Duration.zero);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(IntroPolicy.lastShownKey), '2026-11-23');
    });

    test('once per day: second cold start the same day → skipped; next day → full', () async {
      const daily = IntroPolicy(
        frequency: IntroFrequency.oncePerDay,
        videoReadyTimeout: Duration(milliseconds: 2000),
        skipFade: Duration(milliseconds: 220),
      );
      await daily.resolveLaunch(now: day1);
      await Future<void>.delayed(Duration.zero);
      expect(await daily.resolveLaunch(now: day1Late), IntroLaunch.skipped);
      expect(await daily.resolveLaunch(now: day2), IntroLaunch.full);
    });

    test('shipped policy (every launch): every cold start → full', () async {
      expect(await introPolicy.resolveLaunch(now: day1), IntroLaunch.full);
      await Future<void>.delayed(Duration.zero);
      expect(await introPolicy.resolveLaunch(now: day1Late), IntroLaunch.full);
    });
  });

  group('StartupIntroHost modes', () {
    testWidgets('first launch (video unavailable in tests) → code intro', (
      tester,
    ) async {
      await _pumpHost(tester, IntroLaunch.full);
      expect(find.byKey(_intro), findsOneWidget);
      expect(IntroLog.last, contains('mode=code'));
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump();
    });

    testWidgets('skipped: Home painted on frame 0, splash fades ≤250 ms', (
      tester,
    ) async {
      await _pumpHost(tester, IntroLaunch.skipped);
      expect(IntroLog.last, contains('mode=skipped wait=0ms'));
      expect(find.byKey(_quick), findsOneWidget);
      expect(find.byKey(_intro), findsNothing);
      expect(_homeVisible(tester), isTrue, reason: 'Home under the fade');
      // No dark AnnotatedRegion: AppShell's (orange nav bar) is in charge.
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is AnnotatedRegion<SystemUiOverlayStyle> &&
              w.value == kSplashOverlayStyle,
        ),
        findsNothing,
      );
      for (var i = 0; i < 16; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.byKey(_quick), findsNothing);
      expect(find.byKey(_home).hitTestable(), findsOneWidget);
    });

    testWidgets('skipped: tap finishes at once', (tester) async {
      await _pumpHost(tester, IntroLaunch.skipped);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.tapAt(const Offset(20, 20));
      await tester.pump();
      expect(find.byKey(_quick), findsNothing);
    });

    testWidgets('skipped + reduced motion: no fade at all', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _pumpHost(tester, IntroLaunch.skipped);
      expect(find.byKey(_quick), findsNothing);
      await tester.pump();
      expect(find.byKey(_home).hitTestable(), findsOneWidget);
    });

    testWidgets('full intro covers Home with splash-coloured system bars', (
      tester,
    ) async {
      await _pumpHost(tester, IntroLaunch.full);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is AnnotatedRegion<SystemUiOverlayStyle> &&
              w.value == kSplashOverlayStyle,
        ),
        findsOneWidget,
      );
      expect(
        kSplashOverlayStyle.systemNavigationBarColor,
        const Color(0xFF17130F),
      );
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump();
    });

    testWidgets('video not ready within the shipped timeout (2000 ms) → code-drawn intro', (
      tester,
    ) async {
      StartupVideoIntro.enabled = true;
      final never = Completer<void>();
      StartupVideoIntro.debugInitialize = (_) => never.future;
      addTearDown(() {
        StartupVideoIntro.enabled = false;
        StartupVideoIntro.debugInitialize = null;
      });
      await _pumpHost(tester, IntroLaunch.full);
      expect(find.byKey(_video), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1950));
      expect(find.byKey(_video), findsOneWidget, reason: 'still waiting');
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      expect(find.byKey(_video), findsNothing);
      expect(find.byKey(_intro), findsOneWidget);
      expect(IntroLog.last, contains('mode=code'));
      expect(IntroLog.last, contains('video not ready'));
      final wait = int.parse(
        RegExp(r'wait=(\d+)ms').firstMatch(IntroLog.last!)!.group(1)!,
      );
      expect(wait, inInclusiveRange(2000, 2050));
      // The code-drawn intro then runs its normal 1.5 s.
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.byKey(_intro), findsNothing);
      expect(find.byKey(_home).hitTestable(), findsOneWidget);
    });
  });
}
