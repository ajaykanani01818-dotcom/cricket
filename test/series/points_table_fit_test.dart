import 'dart:io';

import 'package:crickbex/core/theme/app_theme.dart';
import 'package:crickbex/features/series/series_detail_views.dart';
import 'package:crickbex/features/series/series_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'series_test_helpers.dart';

/// Device finding: at 360 dp the points table cut names to "Abu Dh…" and
/// pushed NRR off-screen behind an unhinted horizontal scroll. The core
/// columns must fit 360 dp at text scale 1.0 and 1.15 (real Archivo
/// metrics, not the Ahem test font, so clipping is measured honestly).

// ILT20-style provider rows: long, non-code short names (as seen on device).
const _long = [
  ('Abu Dhabi Knight Riders', 'adkr', -10.25),
  ('MI Emirates', 'mie', 0.512),
  ('Gulf Giants', 'gg', -0.105),
  ('Sharjah Warriorz', 'sw', 1.234),
  ('Desert Vipers', 'dv', 0.004),
  ('Dubai Capitals', 'dc', -1.871),
];

Map<String, dynamic> _longNames() => {
  'series': {
    'pointsTable': [
      {
        'name': 'Group',
        'teams': [
          for (final n in _long)
            {
              'shortName': n.$1,
              'key': n.$2,
              'matches': 10,
              'won': 6,
              'lost': 3,
              'tied': 1,
              'noResult': 0,
              'points': 13,
              'netRunRate': n.$3,
              'qualify': n.$2 == 'adkr' ? true : null,
              'teamMatches': [
                {
                  'opponent': {'shortName': 'X'},
                  'result': {'wT': n.$2, 'sM': '5 runs'},
                },
              ],
            },
        ],
      },
    ],
  },
};

void main() {
  setUpAll(() async {
    final bytes = File('assets/fonts/Archivo.ttf').readAsBytesSync();
    await (FontLoader(AppFont.family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  });

  Future<void> pump(WidgetTester tester, List<PointsGroup> groups, double scale) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: MediaQuery(
          data: MediaQueryData(size: const Size(360, 780), textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: PointsTableList(data: groups, onShowFixtures: () {}),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  void expectUnclipped(WidgetTester tester, Finder f, double scale, String reason) {
    final r = tester.getRect(f);
    expect(r.left, greaterThanOrEqualTo(0), reason: reason);
    expect(r.right, lessThanOrEqualTo(360), reason: '$reason on screen');
    final text = tester.widget<Text>(f);
    final painter = TextPainter(
      text: TextSpan(text: text.data, style: DefaultTextStyle.of(tester.element(f)).style.merge(text.style)),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.linear(scale),
      maxLines: 1,
    )..layout();
    expect(painter.width, lessThanOrEqualTo(r.width + 0.5), reason: '$reason not clipped');
    painter.dispose();
  }

  final cases = {
    'long names': (_longNames(), ['-10.250', '+0.512', '-0.105', '+1.234', '+0.004', '-1.871']),
    'code names': (fixtureJson('series_point_table.json')['data'], ['+0.422', '+1.019', '+0.745', '-0.605', '-0.296', '-0.900']),
  };

  for (final scale in [1.0, 1.15]) {
    for (final c in cases.entries) {
      testWidgets('fits 360 dp at ${scale}x (${c.key}): # Team P W L Pts NRR visible, no horizontal scroll', (tester) async {
        await pump(tester, parsePointsTable(c.value.$1), scale);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('series_points_scroll_Group')), findsNothing);
        final table = find.byKey(const ValueKey('series_points_fit_Group'));
        expect(table, findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(PointsTableList),
            matching: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.right),
          ),
          findsNothing,
          reason: 'no horizontal scroll',
        );
        for (final h in ['#', 'Team', 'P', 'W', 'L', 'Pts', 'NRR']) {
          expectUnclipped(tester, find.descendant(of: table, matching: find.text(h)), scale, 'header $h');
        }
        for (final v in c.value.$2) {
          expectUnclipped(tester, find.text(v), scale, 'NRR $v');
        }
        for (final v in ['T', 'NR', 'Form']) {
          expect(find.text(v), findsNothing, reason: '$v lives in the row detail');
        }
        // Tabular figures on the numeric cells.
        final nrr = tester.widget<Text>(find.text(c.value.$2.first));
        expect(nrr.style?.fontFeatures, contains(const FontFeature.tabularFigures()));
      });
    }

    testWidgets('long names wrap to 2 lines (not "Abu Dh…") and tap opens T / NR / Form + results at ${scale}x', (tester) async {
      await pump(tester, parsePointsTable(_longNames()), scale);
      const id = 'Abu Dhabi Knight Riders';
      final name = find.byKey(const ValueKey('series_points_team_$id'));
      final t = tester.widget<Text>(name);
      expect(t.data, id);
      expect(t.maxLines, 2);
      final para = tester.renderObject<RenderParagraph>(find.descendant(of: name, matching: find.byType(RichText)));
      expect(para.didExceedMaxLines, isFalse, reason: 'full name fits two lines');
      expect(find.text('Q'), findsOneWidget, reason: 'provider qualify flag still shown');

      await tester.tap(find.byKey(const ValueKey('series_points_row_$id')));
      await tester.pump();
      expect(find.byKey(const ValueKey('series_points_results_adkr')), findsOneWidget);
      expect(find.byKey(const ValueKey('series_points_detail_tied')), findsOneWidget);
      expect(find.byKey(const ValueKey('series_points_detail_nr')), findsOneWidget);
      expect(find.byKey(const ValueKey('series_points_detail_form')), findsOneWidget);
      expect(find.text('v X, won by 5 runs'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('series_points_results_close')));
      await tester.pump();
      expect(find.byKey(const ValueKey('series_points_results_adkr')), findsNothing);
    });
  }

  test('code vs full-name team label', () {
    final rows = parsePointsTable(_longNames()).single.rows;
    expect(rows.first.hasCode, isFalse);
    expect(rows.first.teamLabel, 'Abu Dhabi Knight Riders');
    final codes = parsePointsTable(fixtureJson('series_point_table.json')['data']).single.rows;
    expect(codes.map((r) => r.hasCode), everyElement(isTrue));
    expect(codes.map((r) => r.teamLabel), ['ARA', 'UT', 'YL', 'EE', 'UAEB', 'RDC']);
  });
}
