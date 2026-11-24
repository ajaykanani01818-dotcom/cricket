// Device finding (ILT20 2026): the points payload has only the provider's
// short names ("Abu Dhabi", "Emirates", "Gulf", "Sharjah", "Vipers",
// "Dubai"). The table resolves full names from the fixtures (and squads)
// the hub already loaded — no extra request — and falls back to the
// provider value until they arrive. Full names may wrap to two lines and
// must still fit 360 dp at text 1.0 / 1.15 (real Archivo metrics).
import 'dart:async';
import 'dart:io';

import 'package:crickbex/core/services/cricket_services.dart';
import 'package:crickbex/core/theme/app_theme.dart';
import 'package:crickbex/features/series/series_controllers.dart';
import 'package:crickbex/features/series/series_detail_screen.dart';
import 'package:crickbex/features/series/series_detail_views.dart';
import 'package:crickbex/features/series/series_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import 'series_test_helpers.dart';

// (full name, provider short name, key, NRR)
const _ilt20 = [
  ('Abu Dhabi Knight Riders', 'Abu Dhabi', 'adkr', 1.234),
  ('MI Emirates', 'Emirates', 'mie', 0.512),
  ('Gulf Giants', 'Gulf', 'gg', -0.105),
  ('Sharjah Warriors', 'Sharjah', 'sw', -10.25),
  ('Desert Vipers', 'Vipers', 'dv', 0.004),
  ('Dubai Capitals', 'Dubai', 'dc', -1.871),
];

/// Points payload as the provider sends it: short names only, no `name`.
Map<String, dynamic> _points() => {
  'series': {
    'pointsTable': [
      {
        'name': 'Group',
        'teams': [
          for (final t in _ilt20)
            {
              'shortName': t.$2,
              'key': t.$3,
              'matches': 10,
              'won': 6,
              'lost': 3,
              'tied': 1,
              'noResult': 0,
              'points': 13,
              'netRunRate': t.$4,
              'teamMatches': [
                {
                  'opponent': {'shortName': t.$3 == 'dv' ? 'Sharjah' : 'Vipers'},
                  'result': {'wT': t.$3, 'sM': '5 runs'},
                },
              ],
            },
        ],
      },
    ],
  },
};

/// Fixtures (`data` list) pairing the six teams; `teams.t1/t2` carry the
/// full name with `short_name` and `key`.
List<dynamic> _fixtures() {
  final template = Map<String, dynamic>.from((fixtureJson('series_fixtures.json')['data'] as List).first as Map);
  Map<String, dynamic> team((String, String, String, double) t) => {'key': t.$3, 'name': t.$1, 'short_name': t.$2, 'logo': ''};
  return [
    for (var i = 0; i < _ilt20.length; i += 2)
      {
        ...template,
        '_id': 'm$i',
        'sb_match_key': 'm$i',
        'teams': {'t1': team(_ilt20[i]), 't2': team(_ilt20[i + 1])},
      },
  ];
}

void main() {
  setUpAll(() async {
    final bytes = File('assets/fonts/Archivo.ttf').readAsBytesSync();
    await (FontLoader(AppFont.family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  });

  group('SeriesTeamNames', () {
    test('resolves by key, then short name; unknown stays null', () {
      final names = SeriesTeamNames.from(fixtures: parseSeriesFixtures(_fixtures()));
      expect(names.lookup(key: 'sw', short: 'x'), 'Sharjah Warriors');
      expect(names.lookup(short: 'Vipers'), 'Desert Vipers');
      expect(names.lookup(short: 'gulf'), 'Gulf Giants', reason: 'case-insensitive');
      expect(names.lookup(key: 'zz', short: 'Nobody'), isNull);
      expect(names.lookup(short: '–'), isNull);
    });

    test('squads fill in when fixtures are missing (unique prefix only)', () {
      const squads = [
        SquadTeam(key: 'a-0', name: 'Sharjah Warriors', players: []),
        SquadTeam(key: 'b-1', name: 'Dubai Capitals', players: []),
        SquadTeam(key: 'c-2', name: 'Dubai Stars', players: []),
      ];
      final names = SeriesTeamNames.from(squads: squads);
      expect(names.lookup(short: 'Sharjah'), 'Sharjah Warriors');
      expect(names.lookup(short: 'Dubai'), isNull, reason: 'ambiguous → provider value');
    });

    test('table rows: full names; codes and provider names kept; same list when nothing applies', () {
      final groups = parsePointsTable(_points());
      expect(groups.single.rows.map((r) => r.teamLabel), _ilt20.map((t) => t.$2), reason: 'before fixtures: provider value');
      expect(groups.single.rows.map((r) => r.hasCode), everyElement(isFalse), reason: '"Gulf" / "Dubai" are names, not codes');

      final named = withTeamNames(groups, SeriesTeamNames.from(fixtures: parseSeriesFixtures(_fixtures())));
      expect(named.single.rows.map((r) => r.teamLabel), _ilt20.map((t) => t.$1));
      expect(named.single.rows.first.results.single.opponent, 'Desert Vipers');

      expect(identical(withTeamNames(groups, SeriesTeamNames.empty), groups), isTrue);
      final codes = parsePointsTable(fixtureJson('series_point_table.json')['data']);
      final codesNamed = withTeamNames(codes, SeriesTeamNames.from(fixtures: parseSeriesFixtures(fixtureJson('series_fixtures.json')['data'])));
      expect(codesNamed.single.rows.map((r) => r.teamLabel), ['ARA', 'UT', 'YL', 'EE', 'UAEB', 'RDC'], reason: 'real codes stay');
    });
  });

  test('controller: short names until fixtures arrive, then full names; no extra requests', () async {
    final fixturesGate = Completer<http.Response>();
    final api = FakeApi((req) {
      if (req.url.path.endsWith('/point-table')) return jsonResponse({'data': _points()});
      return fixturesGate.future;
    });
    final c = SeriesDetailController(seriesId: 'ILT', service: api.service);
    final fx = c.load(SeriesView.fixtures);
    await c.load(SeriesView.points);
    List<String> labels() => (c.pointsData! as List<PointsGroup>).single.rows.map((r) => r.teamLabel).toList();
    expect(labels(), _ilt20.map((t) => t.$2));
    expect(identical(c.pointsData, c.pointsData), isTrue, reason: 'memoised');
    fixturesGate.complete(jsonResponse({'data': _fixtures()}));
    await fx;
    expect(labels(), _ilt20.map((t) => t.$1));
    expect(api.requests.map((u) => u.path), unorderedEquals(['/series/ILT', '/series/ILT/point-table']));
    c.dispose();
  });

  testWidgets('series hub: the points tab updates to full names when fixtures land', (tester) async {
    late MatchService original;
    original = MatchService.instance;
    addTearDown(() => MatchService.instance = original);
    final fixturesGate = Completer<http.Response>();
    final api = FakeApi((req) {
      if (req.url.path.endsWith('/point-table')) return jsonResponse({'data': _points()});
      if (req.url.path == '/series/ILT') return fixturesGate.future;
      return jsonResponse({'data': []});
    });
    MatchService.instance = api.service;
    final router = GoRouter(
      initialLocation: '/s',
      routes: [GoRoute(path: '/s', builder: (_, _) => const SeriesDetailScreen(seriesId: 'ILT', seriesName: 'ILT20'))],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(routerApp(router));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('tab_points')));
    await settleNetwork(tester, 10);
    expect(find.text('Sharjah'), findsOneWidget, reason: 'provider value while fixtures load');
    fixturesGate.complete(jsonResponse({'data': _fixtures()}));
    await settleNetwork(tester, 10);
    expect(find.text('Sharjah Warriors'), findsOneWidget);
    expect(find.text('Sharjah'), findsNothing);
    expect(api.count((u) => u.path.endsWith('/point-table')), 1);
    expect(api.count((u) => u.path == '/series/ILT'), 1);
  });

  for (final scale in [1.0, 1.15]) {
    testWidgets('360 dp × text $scale: full names wrap to ≤2 lines, NRR visible, no sideways scroll', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3; // 360 dp
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final groups = withTeamNames(parsePointsTable(_points()), SeriesTeamNames.from(fixtures: parseSeriesFixtures(_fixtures())));
      await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: PointsTableList(data: groups, onShowFixtures: () {})),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('series_points_scroll_Group')), findsNothing);
      expect(find.byKey(const ValueKey('series_points_fit_Group')), findsOneWidget);
      for (final t in _ilt20) {
        final f = find.byKey(ValueKey('series_points_team_${t.$2}'));
        final text = tester.widget<Text>(f);
        expect(text.data, t.$1);
        expect(text.maxLines, 2);
        final para = tester.renderObject<RenderParagraph>(find.descendant(of: f, matching: find.byType(RichText)));
        expect(para.didExceedMaxLines, isFalse, reason: '${t.$1} fits two lines');
        expect(tester.getRect(f).right, lessThanOrEqualTo(360));
      }
      for (final v in ['+1.234', '-10.250', '-1.871']) {
        final r = tester.getRect(find.text(v));
        expect(r.right, lessThanOrEqualTo(360), reason: 'NRR $v on screen');
        final rp = tester.renderObject<RenderParagraph>(find.text(v));
        expect(rp.size.width + 0.5, greaterThanOrEqualTo(rp.getMaxIntrinsicWidth(double.infinity)), reason: 'NRR $v not clipped');
      }
    });
  }
}
