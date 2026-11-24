// Device finding (ILT20 2026, Sharjah Warriors v Desert Vipers): the header
// showed full team names but the Scorecard chips said "Sharjah 1st", the
// Summary titles "Vipers innings" and the Commentary chips mixed full and
// short names. One rule everywhere in the Match Centre: the full name
// (TeamVM.displayName); chips "<full name> 1st inns", Tests "1st"/"2nd".
// 360 dp × text 1.0 / 1.15 with the real Archivo font.
import 'dart:io';

import 'package:crickbex/core/api/json.dart';
import 'package:crickbex/core/theme/app_theme.dart';
import 'package:crickbex/features/match_detail/logic/match_detail_logic.dart';
import 'package:crickbex/features/match_detail/logic/team_names.dart';
import 'package:crickbex/features/match_detail/match_detail_screen.dart';
import 'package:crickbex/features/match_detail/tabs/commentary_tab.dart';
import 'package:crickbex/features/match_detail/tabs/scorecard_tab.dart';
import 'package:crickbex/features/match_detail/tabs/tab_scorecard_parse.dart';
import 'package:crickbex/features/match_detail/tabs/tab_stats_parse.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'helpers.dart';

const _dv = TeamVM(name: 'Desert Vipers', shortName: 'Vipers', key: 'dv');
const _sw = TeamVM(name: 'Sharjah Warriors', shortName: 'Sharjah', key: 'sw');

/// Completed ILT20 T20: Sharjah Warriors (t2) batted first.
JsonMap _completedDetail() {
  final d = completedT10Detail()
    ..['format'] = 'T20'
    ..['inningsOrder'] = ['t2_1', 't1_1']
    ..['teams'] = {
      't1': {'key': 'dv', 'name': 'Desert Vipers', 'short_name': 'Vipers', 'logo': '', 'score': '167/4 (19.2)'},
      't2': {'key': 'sw', 'name': 'Sharjah Warriors', 'short_name': 'Sharjah', 'logo': '', 'score': '166/10 (20.0)'},
    };
  return d;
}

/// Provider scorecard as seen on device: short names in `teamInfo`, one
/// innings even carries the short name as `teamName`.
JsonMap _scorecard() => scorecardWith(
      innings: [
        inningsJson('Sharjah Warriors', 'Sharjah', 166, 10, '20.0'),
        inningsJson('Vipers', 'Vipers', 167, 4, '19.2'),
      ],
      order: ['t2_1', 't1_1'],
    );

/// Commentary whose `score.teams` mixes a full and a short name.
JsonMap _commentary() {
  final page = commentaryPage(count: 12, totalCount: 12);
  final balls = J.maps(page['balls']);
  for (var i = 0; i < balls.length; i++) {
    balls[i]['inningsIndex'] = i < 6 ? 't1_1' : 't2_1';
  }
  page['balls'] = balls;
  page['score'] = {
    ...J.map(page['score']),
    'teams': {
      'team1': {'key': 'dv', 'name': 'Desert Vipers', 'shortName': 'Vipers'},
      'team2': {'key': 'sw', 'name': 'Sharjah', 'shortName': 'Sharjah'},
    },
  };
  return page;
}

/// Tab content inside the page scroll view (how the Match Centre hosts it).
Widget host(Widget child) => MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.symmetric(horizontal: 16), child: child)),
    );

Future<void> _font() async {
  final bytes = File('assets/fonts/Archivo.ttf').readAsBytesSync();
  await (FontLoader(AppFont.family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

void _view(WidgetTester tester, double scale) {
  tester.view.physicalSize = const Size(1080, 2408);
  tester.view.devicePixelRatio = 3; // 360 dp wide
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _pumpScreen(WidgetTester tester, FakeApi api) async {
  final router = GoRouter(
    initialLocation: '/m',
    routes: [
      GoRoute(
        path: '/m',
        builder: (_, _) => MatchDetailScreen(matchId: '3QJ-e3k', matchService: api.matches, playerService: api.players),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(theme: buildAppTheme(), routerConfig: router));
}

Future<void> _settle(WidgetTester tester, [int frames = 10]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// [text] is laid out in full (no ellipsis) and inside the 360 dp screen.
void _expectFull(WidgetTester tester, Finder f, String why) {
  expect(f, findsOneWidget, reason: why);
  final rp = tester.renderObject<RenderParagraph>(find.descendant(of: f, matching: find.byType(RichText)).first);
  expect(rp.didExceedMaxLines, isFalse, reason: '$why: not ellipsized');
  expect(rp.size.width + 0.5, greaterThanOrEqualTo(rp.getMaxIntrinsicWidth(double.infinity)), reason: '$why: not clipped');
}

void main() {
  setUpAll(_font);

  group('naming rule', () {
    test('TeamNames resolves short / partial / key names to the header name', () {
      const names = TeamNames([_dv, _sw]);
      expect(names.resolve(name: 'Sharjah'), 'Sharjah Warriors');
      expect(names.resolve(name: 'Vipers'), 'Desert Vipers');
      expect(names.resolve(name: 'x', key: 'SW'), 'Sharjah Warriors');
      expect(names.resolve(name: 'Sharjah Warriorz'), 'Sharjah Warriorz', reason: 'no match → provider value');
      expect(names.resolve(name: '-', short: 'Gulf'), 'Gulf');
      expect(const TeamNames().resolve(name: 'Sharjah Warriors', short: 'Sharjah'), 'Sharjah Warriors', reason: 'full name preferred');
      expect(ordinal(1), '1st');
      expect(ordinal(2), '2nd');
      expect(ordinal(11), '11th');
      expect(inningsChip('Sharjah Warriors', 1), 'Sharjah Warriors 1st inns');
      expect(inningsTitle('Pakistan', 2, multi: true), 'Pakistan 2nd innings');
      expect(inningsTitle('Pakistan', 1, multi: false), 'Pakistan innings');
      expect(inningsNumbers(['A', 'B', 'A', 'B']), [1, 1, 2, 2]);
    });

    test('commentary chips: page names mapped to full names; t1/t2 fallback without page teams', () {
      final page = CommentaryPage.fromJson(_commentary());
      const names = TeamNames([_dv, _sw]);
      expect(inningsChipLabel('t1_1', page, names), 'Desert Vipers 1st inns');
      expect(inningsChipLabel('t2_1', page, names), 'Sharjah Warriors 1st inns');
      const noTeams = CommentaryPage(balls: [], totalCount: 0);
      expect(inningsChipLabel('t2_2', noTeams, names), 'Sharjah Warriors 2nd inns');
      expect(inningsChipLabel('t1_1', noTeams), 't1_1 1st inns');
    });

    test('stats innings labels use the full name', () {
      final v = parseStats(
        scoringRate: {
          'teams': {
            'team1': {'name': 'Vipers', 'shortName': 'Vipers', 'innings': {'t1_1': {'scoringRate': 8.6}}},
            'team2': {'name': 'Sharjah', 'shortName': 'Sharjah', 'innings': {'t2_1': {'scoringRate': 8.3}}},
          },
        },
        order: ['t2_1', 't1_1'],
        names: const TeamNames([_dv, _sw]),
      );
      expect(v.innings.map((i) => i.shortLabel), ['Sharjah Warriors 1st inns', 'Desert Vipers 1st inns']);
      expect(v.innings.first.label, 'Sharjah Warriors 1st innings');
    });
  });

  for (final scale in [1.0, 1.15]) {
    testWidgets('Scorecard at 360 dp × $scale: full-name chips (T20) and 1st / 2nd (Test)', (tester) async {
      _view(tester, scale);
      await tester.pumpWidget(host(MatchScorecardTab(scorecard: _scorecard(), loading: false, teams: const [_dv, _sw])));
      await tester.pump();
      expect(tester.takeException(), isNull);
      _expectFull(tester, find.descendant(of: find.byKey(const ValueKey('scorecard_inning_option_0')), matching: find.text('Sharjah Warriors 1st inns')), 'chip 0');
      _expectFull(tester, find.descendant(of: find.byKey(const ValueKey('scorecard_inning_option_1')), matching: find.text('Desert Vipers 1st inns')), 'chip 1');
      expect(find.text('Sharjah 1st'), findsNothing);
      expect(find.text('Vipers 1st'), findsNothing);
      expect(tester.widget<Text>(find.byKey(const ValueKey('scorecard_hero_team'))).data, 'Desert Vipers', reason: 'latest innings, full name');

      // Test match: each side bats twice.
      const pak = TeamVM(name: 'Pakistan', shortName: 'PAK', key: 'pak');
      const sl = TeamVM(name: 'Sri Lanka', shortName: 'SL', key: 'sl');
      final test = scorecardWith(innings: [
        inningsJson('Sri Lanka', 'SL', 300, 10, '90.0'),
        inningsJson('Pakistan', 'PAK', 250, 10, '80.0'),
        inningsJson('Sri Lanka', 'SL', 200, 10, '60.0'),
        inningsJson('Pakistan', 'PAK', 120, 3, '30.0'),
      ]);
      expect(inningsLabels(parseScorecard(test), const TeamNames([pak, sl])),
          ['Sri Lanka 1st inns', 'Pakistan 1st inns', 'Sri Lanka 2nd inns', 'Pakistan 2nd inns']);
      await tester.pumpWidget(host(MatchScorecardTab(scorecard: test, loading: false, teams: const [pak, sl])));
      await tester.pump();
      expect(tester.takeException(), isNull);
      for (var i = 0; i < 4; i++) {
        final chip = find.byKey(ValueKey('scorecard_inning_option_$i'));
        await tester.ensureVisible(chip);
        await tester.pump();
        _expectFull(tester, find.descendant(of: chip, matching: find.byType(Text)), 'Test chip $i');
      }
    });

    testWidgets('Summary + Commentary at 360 dp × $scale: full names, no short names', (tester) async {
      _view(tester, scale);
      final api = FakeApi()
        ..detail = ((_) => ok(_completedDetail()))
        ..scorecard = ((_) => ok(_scorecard()))
        ..commentary = ((_) => ok(_commentary()));
      await _pumpScreen(tester, api);
      await _settle(tester);
      expect(tester.takeException(), isNull);
      for (final (i, title) in [(0, 'Sharjah Warriors innings'), (1, 'Desert Vipers innings')]) {
        final digest = find.byKey(ValueKey('match_detail_digest_$i'));
        await tester.ensureVisible(digest);
        await tester.pump();
        _expectFull(tester, find.descendant(of: digest, matching: find.text(title)), 'summary title $i');
      }
      expect(find.text('Sharjah innings'), findsNothing);
      expect(find.text('Vipers innings'), findsNothing);

      final tab = find.byKey(const ValueKey('match_detail_tab_commentary'));
      await tester.ensureVisible(tab);
      await tester.tap(tab);
      await _settle(tester);
      expect(tester.takeException(), isNull);
      final dv = find.byKey(const ValueKey('match_detail_commentary_team_t1_1'));
      final sw = find.byKey(const ValueKey('match_detail_commentary_team_t2_1'));
      expect(find.descendant(of: dv, matching: find.text('Desert Vipers 1st inns')), findsOneWidget);
      expect(find.descendant(of: sw, matching: find.text('Sharjah Warriors 1st inns')), findsOneWidget);
      for (final chip in [dv, sw]) {
        await tester.ensureVisible(chip);
        await tester.pump();
        _expectFull(tester, find.descendant(of: chip, matching: find.byType(Text)), 'commentary chip');
      }
    });
  }

  testWidgets('Summary titles for a completed Test: "<team> 1st / 2nd innings"', (tester) async {
    _view(tester, 1.0);
    final d = completedDetailData()
      ..['teams'] = {
        't1': {'key': 'pak', 'name': 'Pakistan', 'short_name': 'PAK', 'logo': '', 'score': '250 & 120/3'},
        't2': {'key': 'sl', 'name': 'Sri Lanka', 'short_name': 'SL', 'logo': '', 'score': '300 & 200'},
      };
    final api = FakeApi()
      ..detail = ((_) => ok(d))
      ..scorecard = ((_) => ok(scorecardWith(innings: [
            inningsJson('Sri Lanka', 'SL', 300, 10, '90.0'),
            inningsJson('Pakistan', 'PAK', 250, 10, '80.0'),
            inningsJson('Sri Lanka', 'SL', 200, 10, '60.0'),
            inningsJson('Pakistan', 'PAK', 120, 3, '30.0'),
          ], order: ['t2_1', 't1_1', 't2_2', 't1_2'])));
    await _pumpScreen(tester, api);
    await _settle(tester);
    expect(tester.takeException(), isNull);
    final titles = ['Sri Lanka 1st innings', 'Pakistan 1st innings', 'Sri Lanka 2nd innings', 'Pakistan 2nd innings'];
    for (var i = 0; i < titles.length; i++) {
      final digest = find.byKey(ValueKey('match_detail_digest_$i'));
      await tester.ensureVisible(digest);
      await tester.pump();
      expect(find.descendant(of: digest, matching: find.text(titles[i])), findsOneWidget, reason: titles[i]);
    }
  });
}
