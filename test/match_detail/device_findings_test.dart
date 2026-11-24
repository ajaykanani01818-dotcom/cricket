// Regressions for the realme 9i (360 dp) device pass on a live T20:
// header team names, over numbering, fresher-of seeding.
import 'dart:async';

import 'package:crickbex/core/api/json.dart';
import 'package:crickbex/core/theme/app_theme.dart';
import 'package:crickbex/core/widgets/score_text.dart';
import 'package:crickbex/features/common/live_match_card.dart';
import 'package:crickbex/features/common/match_parsing.dart';
import 'package:crickbex/features/common/match_seed.dart';
import 'package:crickbex/features/match_detail/logic/match_detail_logic.dart';
import 'package:crickbex/features/match_detail/logic/match_freshness.dart';
import 'package:crickbex/features/match_detail/logic/match_state.dart';
import 'package:crickbex/features/match_detail/match_detail_screen.dart';
import 'package:crickbex/features/match_detail/widgets/match_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import 'helpers.dart';

/// Live T20: Sharjah Warriors 166/10 (20.0), Desert Vipers chasing. The
/// provider's short_names are single words ("Sharjah", "Vipers").
JsonMap _sharjahVipers({String chase = '74/2 (7.3)'}) {
  final d = t20ChaseDetail();
  d['teams'] = {
    't1': {'key': 'dv', 'name': 'Desert Vipers', 'short_name': 'Vipers', 'logo': '', 'score': chase},
    't2': {'key': 'sw', 'name': 'Sharjah Warriors', 'short_name': 'Sharjah', 'logo': '', 'score': '166/10 (20.0)'},
  };
  d['inningsOrder'] = ['t2_1', 't1_1'];
  d['currentOver'] = {
    'overNumber': 7,
    'balls': [
      for (var i = 1; i <= 3; i++)
        {'overNumber': 7, 'ballNumber': i, 'value': i == 2 ? '0' : '1', 'inningsIndex': 't1_1', 'type': 'ball'},
    ],
  };
  return d;
}

Future<void> _pump(WidgetTester tester, FakeApi api, String matchId, {double textScale = 1}) async {
  tester.view.physicalSize = const Size(1080, 2408);
  tester.view.devicePixelRatio = 3; // 360 dp wide
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final router = GoRouter(
    initialLocation: '/live/match/$matchId',
    routes: [
      GoRoute(
        path: '/live',
        builder: (_, _) => const Scaffold(body: Text('home')),
        routes: [
          GoRoute(
            path: 'match/:matchId',
            builder: (_, s) => MatchDetailScreen(
              matchId: s.pathParameters['matchId']!,
              matchService: api.matches,
              playerService: api.players,
            ),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(theme: buildAppTheme(), routerConfig: router));
}

Future<void> _settle(WidgetTester tester, [int frames = 8]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

String _text(WidgetTester tester, String key) {
  final w = tester.widget(find.byKey(ValueKey(key)));
  if (w is ScoreText) return stripJoiners(w.text);
  return stripJoiners((w as Text).data ?? '');
}

/// Live feed matching the detail (no balls feed: the strip comes from the
/// detail's currentOver).
JsonMap _live(int runs, int wickets, String overs) {
  final l = t20ChaseLive(runs: runs, wickets: wickets, overs: overs);
  J.map(l['score'])['teams'] = {
    'team1': {'key': 'dv', 'name': 'Desert Vipers', 'shortName': 'Vipers', 'inningsStats': {'runs': runs, 'wickets': wickets, 'overs': overs}},
    'team2': {'key': 'sw', 'name': 'Sharjah Warriors', 'shortName': 'Sharjah', 'inningsStats': {'runs': 166, 'wickets': 10, 'overs': '20.0'}},
  };
  l['balls'] = [];
  l['recentOvers'] = [];
  return l;
}

void main() {
  tearDown(MatchSeeds.clear);

  group('1. header team names: full name everywhere, never short_name', () {
    for (final scale in [1.0, 1.15]) {
      testWidgets('360 dp, text ×$scale', (tester) async {
        final api = FakeApi(matchId: 'SWDV')
          ..detail = ((_) => ok(_sharjahVipers()))
          ..live = ((_) => ok(_live(74, 2, '7.3')))
          ..scorecard = ((_) => err(404, 'none'));
        await _pump(tester, api, 'SWDV', textScale: scale);
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(_text(tester, 'match_detail_batting_name'), 'Desert Vipers');
        expect(_text(tester, 'match_detail_team_name_team2'), 'Sharjah Warriors');
        expect(find.text('Vipers'), findsNothing);
        expect(find.text('Sharjah'), findsNothing);
        expect(_text(tester, 'match_detail_situation'), startsWith('Desert Vipers need 93'));
        // The full name fits beside the big score: not ellipsised.
        final rp = tester.renderObject<RenderParagraph>(
          find.descendant(of: find.byKey(const ValueKey('match_detail_batting_name')), matching: find.byType(RichText)),
        );
        expect(rp.didExceedMaxLines, isFalse);
      });
    }

    testWidgets('sticky bar uses the same rule; the score never truncates', (tester) async {
      tester.view.physicalSize = const Size(1080, 2408);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final m = MatchDetailVM.fromJson(_sharjahVipers());
      final s = deriveSituation(
        match: m,
        status: m.matchStatus,
        innings: buildInnings(match: m),
        teamLabel: (x) => (x == TeamSide.team1 ? m.t1 : m.t2).displayName,
      );
      final bar = CollapsedScoreBar(match: m, situation: s, lastBall: '1');
      expect(bar.primary, 'Desert Vipers 74/2 (7.3)');
      await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: Scaffold(body: bar)));
      expect(_text(tester, 'match_detail_collapsed_name'), 'Desert Vipers');
      expect(_text(tester, 'match_detail_collapsed_score'), '74/2 (7.3)');
      expect(tester.takeException(), isNull);
    });
  });

  group('2. over numbering: Home card and Match Centre agree', () {
    testWidgets('7.3 overs → "Over 8" on both', (tester) async {
      final raw = _sharjahVipers();
      // Match Centre (detail currentOver, provider index 7).
      final views = buildOverViews(match: MatchDetailVM.fromJson(raw));
      expect(views.first.title, 'Over 8');
      // Home card from the same payload.
      final card = parseMatchList([raw]).single;
      await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: LiveMatchCard(match: card, onTap: () {}, fullWidth: true)),
      ));
      expect(find.text('Over 8'), findsOneWidget);
    });
  });

  group('4. freshest data on open', () {
    test('compareFreshness: balls, then runs, then updatedAt', () {
      JsonMap m(String s, [String? at]) => {
            'teams': {
              't1': {'score': s},
              't2': {'score': '166/10 (20.0)'},
            },
            'updatedAt': ?at,
          };
      expect(legalBallsOfScore('77/2 (7.1)'), 43);
      expect(legalBallsOfScore('42/1 (6.6)'), 42);
      expect(compareFreshness(m('70/2 (6.3)'), m('69/2 (6.2)')), greaterThan(0));
      expect(compareFreshness(m('69/2 (6.2)'), m('70/2 (6.3)')), lessThan(0));
      expect(compareFreshness(m('71/2 (6.3)'), m('70/2 (6.3)')), greaterThan(0));
      expect(compareFreshness(m('70/2 (6.3)', '2026-11-23T10:00:05Z'), m('70/2 (6.3)', '2026-11-23T10:00:00Z')), greaterThan(0));
      expect(compareFreshness(m('70/2 (6.3)'), m('70/2 (6.3)')), 0);

      final fetched = m('69/2 (6.2)')..['toss'] = 'from detail';
      final merged = freshestMatchPayload(fetched, m('70/2 (6.3)'));
      expect(J.at(merged, 'teams.t1.score'), '70/2 (6.3)');
      expect(merged['toss'], 'from detail');
      expect(identical(freshestMatchPayload(fetched, m('68/2 (6.1)')), fetched), isTrue);
      expect(identical(freshestMatchPayload(fetched, null), fetched), isTrue);
    });

    testWidgets('seeded from the card (6.3) while detail + live lag (6.2); live fetched at once', (tester) async {
      final detail = Completer<http.Response>();
      final api = FakeApi(matchId: 'SWDV')
        ..detail = ((_) => detail.future)
        ..live = ((_) => ok(_live(69, 2, '6.2')))
        ..scorecard = ((_) => err(404, 'none'));
      MatchSeeds.putRaw('SWDV', _sharjahVipers(chase: '70/2 (6.3)'));
      await _pump(tester, api, 'SWDV');
      await tester.pump();
      // Header shows the card's data immediately; live was requested
      // without waiting for the detail round trip.
      expect(find.byKey(const ValueKey('match_detail_header')), findsOneWidget);
      expect(_text(tester, 'match_detail_score_team1'), '70/2');
      expect(api.count('live'), 1);
      await _settle(tester, 2);
      expect(_text(tester, 'match_detail_score_team1'), '70/2', reason: 'older live never steps the header back');

      detail.complete(ok(_sharjahVipers(chase: '69/2 (6.2)')));
      await _settle(tester);
      expect(_text(tester, 'match_detail_score_team1'), '70/2', reason: 'older detail never steps the header back');
      expect(find.text('6.3 ov'), findsOneWidget);
      expect(find.text('6.2 ov'), findsNothing);
    });

    testWidgets('a fresher detail replaces the seed', (tester) async {
      final api = FakeApi(matchId: 'SWDV')
        ..detail = ((_) => ok(_sharjahVipers(chase: '75/2 (7.4)')))
        ..live = ((_) => ok(_live(75, 2, '7.4')))
        ..scorecard = ((_) => err(404, 'none'));
      MatchSeeds.putRaw('SWDV', _sharjahVipers(chase: '70/2 (6.3)'));
      await _pump(tester, api, 'SWDV');
      await _settle(tester);
      expect(_text(tester, 'match_detail_score_team1'), '75/2');
      expect(find.text('7.4 ov'), findsOneWidget);
    });
  });
}
