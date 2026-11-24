// Scorecard tables at 360 dp (realme 9i): every column fully visible with
// no sideways scroll at text scale 1.0 and 1.15; scrolling (with an edge
// fade) is only a fallback from 1.3 up. Uses the real Archivo font so the
// widths match the device.
import 'dart:io';

import 'package:crickbex/core/theme/app_theme.dart';
import 'package:crickbex/core/widgets/edge_fade_scroll.dart';
import 'package:crickbex/features/match_detail/tabs/scorecard_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Worst-case T20 widths: 3-digit runs / balls, SR "150.00" and above,
/// economy "12.75", long names and dismissals.
Map<String, dynamic> _t20Scorecard() => {
      'result': {
        'targetRuns': 167,
        'innings': [
          {
            'teamInfo': {'teamName': 'Sharjah Warriors', 'shortName': 'SW', 'runs': 166, 'wickets': 10, 'overs': '20.0', 'extras': 9},
            'batting': [
              {
                'playerKey': 'a',
                'playerName': 'Tom Kohler-Cadmore',
                'runs': 104,
                'ballsFaced': 66,
                'fours': 10,
                'sixes': 6,
                'strikeRate': 157.58,
                'isOut': true,
                'outSummary': 'c Sam Curran b Mohammad Amir',
              },
              {
                'playerKey': 'b',
                'playerName': 'Rahmanullah Gurbaz',
                'runs': 18,
                'ballsFaced': 12,
                'fours': 2,
                'sixes': 1,
                'strikeRate': 150.0,
                'isOut': true,
                'outSummary': 'run out (Alex Hales / Dan Lawrence)',
              },
              {
                'playerKey': 'c',
                'playerName': 'Adil Rashid',
                'runs': 0,
                'ballsFaced': 1,
                'fours': 0,
                'sixes': 0,
                'strikeRate': 0,
                'isOut': false,
              },
            ],
            'bowling': [
              {'playerKey': 'x', 'playerName': 'Mohammad Amir', 'overs': '4.0', 'maidens': 0, 'runsConceded': 51, 'wickets': 3, 'economyRate': 12.75},
              {'playerKey': 'y', 'playerName': 'Wanindu Hasaranga de Silva', 'overs': '3.4', 'maidens': 1, 'runsConceded': 28, 'wickets': 2, 'economyRate': 7.64},
            ],
          },
        ],
      },
    };

Future<void> _pump(WidgetTester tester, double scale, {Brightness b = Brightness.light}) async {
  tester.view.physicalSize = const Size(1080, 2408);
  tester.view.devicePixelRatio = 3; // 360 x 802 dp
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(host(MatchScorecardTab(scorecard: _t20Scorecard(), loading: false), brightness: b));
  await tester.pump();
}

Finder _hScroll(String table) => find.descendant(
      of: find.byKey(ValueKey(table)),
      matching: find.byWidgetPredicate((w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal),
    );

/// Every single-line value in the table is laid out at its full width (no
/// clipped "150.(") and inside the screen.
void _expectAllValuesVisible(WidgetTester tester, String table, List<String> values) {
  for (final v in values) {
    final f = find.descendant(of: find.byKey(ValueKey(table)), matching: find.text(v));
    expect(f, findsWidgets, reason: '$table shows $v');
    for (final e in f.evaluate()) {
      final rp = e.renderObject! as RenderParagraph;
      final need = rp.getMaxIntrinsicWidth(double.infinity);
      expect(rp.size.width + 0.01, greaterThanOrEqualTo(need), reason: '$v is not clipped in $table');
      final right = rp.localToGlobal(Offset(rp.size.width, 0)).dx;
      expect(right, lessThanOrEqualTo(360 - 16 + 0.01), reason: '$v sits inside the 16 dp gutter');
    }
  }
}

void main() {
  setUpAll(() async {
    final bytes = File('assets/fonts/Archivo.ttf').readAsBytesSync();
    await (FontLoader(AppFont.family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  });

  for (final scale in [1.0, 1.15]) {
    for (final b in Brightness.values) {
      testWidgets('360 dp × text $scale (${b.name}): both tables fit without sideways scroll', (tester) async {
        await _pump(tester, scale, b: b);
        expect(tester.takeException(), isNull);
        expect(_hScroll('scorecard_batting'), findsNothing);
        expect(_hScroll('scorecard_bowling'), findsNothing);
        expect(find.byKey(const ValueKey('num_table_scroll')), findsNothing);
        _expectAllValuesVisible(tester, 'scorecard_batting', ['SR', '157.58', '150.00', '104', '66', '10']);
        _expectAllValuesVisible(tester, 'scorecard_bowling', ['Econ', '12.75', '7.64', '4.0', '3.4', '51']);
        // Batter names keep at most two lines; the dismissal is the
        // smaller muted line.
        final name = tester.widget<Text>(find.text('Tom Kohler-Cadmore'));
        expect(name.maxLines, 2);
        final out = tester.widget<Text>(find.text('c Sam Curran b Mohammad Amir'));
        expect(out.style!.fontSize, lessThan(14));
      });
    }
  }

  testWidgets('text 2.0 at 360 dp: sideways scroll fallback with an edge fade', (tester) async {
    await _pump(tester, 2.0);
    expect(tester.takeException(), isNull);
    final scroll = find.descendant(of: find.byKey(const ValueKey('scorecard_batting')), matching: find.byType(EdgeFadeScroll));
    expect(scroll, findsOneWidget);
    Finder fade(String edges) =>
        find.descendant(of: scroll, matching: find.byWidgetPredicate((w) => w is MetaData && w.metaData == 'edge_fade_$edges'));
    double offset() => tester.state<ScrollableState>(find.descendant(of: _hScroll('scorecard_batting'), matching: find.byType(Scrollable))).position.pixels;
    // Right edge fades while more columns are off screen.
    expect(fade('r'), findsOneWidget);
    await tester.drag(_hScroll('scorecard_batting'), const Offset(-60, 0));
    await tester.pump();
    expect(fade('lr'), findsOneWidget, reason: 'both edges have more content mid-way');
    final mid = offset();
    expect(mid, greaterThan(0));
    await tester.pump();
    expect(offset(), mid, reason: 'the fade update keeps the scroll offset');
    await tester.drag(_hScroll('scorecard_batting'), const Offset(-2000, 0));
    await tester.pump();
    expect(fade('l'), findsOneWidget);
  });
}
