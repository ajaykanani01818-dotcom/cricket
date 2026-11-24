import 'package:crickbex/core/theme/app_theme.dart';
import 'package:crickbex/core/utils/match_transform.dart';
import 'package:crickbex/features/common/live_match_card.dart';
import 'package:crickbex/features/common/match_parsing.dart';
import 'package:crickbex/features/common/match_seed.dart';
import 'package:crickbex/features/common/over_number.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

MatchSummary _match(Map<String, dynamic> m) => parseMatchList([m]).single;

Widget _wrap(Widget child) => MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  group('over number helper (one rule for Home card + Match Centre)', () {
    test('overs figure: the over in progress is the next one', () {
      expect(overNumberFromOvers('0.0'), 1);
      expect(overNumberFromOvers('0'), 1);
      expect(overNumberFromOvers('0.3'), 1);
      expect(overNumberFromOvers('7.3'), 8, reason: '7.3 overs = 8th over in progress');
      expect(overNumberFromOvers('19.5'), 20);
    });

    test('over boundary: completed over vs waiting for the next', () {
      expect(overNumberFromOvers('7.0'), 7, reason: 'strip still shows the over just completed');
      expect(overNumberFromOvers('6.6'), 7, reason: 'six-ball notation = 7 overs complete');
      expect(overNumberFromOvers('7.0', showsCompletedOver: false), 8);
      expect(overNumberFromOvers('6.6', showsCompletedOver: false), 8);
      expect(overNumberFromOvers('20.0'), 20);
      expect(overNumberFromOvers('19.6'), 20);
      expect(overNumberFromOvers('20.0', showsCompletedOver: false), 21);
    });

    test('provider 0-based index and over-end summary', () {
      expect(overNumberFromIndex(0), 1);
      expect(overNumberFromIndex(7), 8);
      expect(overNumberFromIndex(19), 20);
      expect(overNumberFromIndex(-1), isNull);
      expect(overNumberFromIndex(null), isNull);
      expect(overNumberFromOvers('n/a'), isNull);
      // Summary (1-based) wins, then the index, then the overs figure.
      expect(resolveOverNumber(summaryOverNumber: 62, providerIndex: 61, overs: '1.0'), 62);
      expect(resolveOverNumber(providerIndex: 7, overs: '1.0'), 8);
      expect(resolveOverNumber(overs: '7.3'), 8);
      expect(resolveOverNumber(), isNull);
      expect(overLabel(8), 'Over 8');
      expect(overLabel(null), 'This over');
    });
  });

  group('LiveMatchCard strip label', () {
    testWidgets('index 7 (7.3 overs) reads "Over 8", like the Match Centre', (tester) async {
      await tester.pumpWidget(_wrap(LiveMatchCard(
        match: _match(liveMatchJson()),
        onTap: () {},
        fullWidth: true,
        overBalls: const ['1', '0', '4'],
        overNumber: 7,
      )));
      expect(find.text('Over 8'), findsOneWidget);
      expect(find.text('Over 7'), findsNothing);
    });

    testWidgets('no index: falls back to the batting side overs figure', (tester) async {
      // liveMatchJson: UAE Bulls 45/2 (4.1) chasing → the 5th over.
      await tester.pumpWidget(_wrap(LiveMatchCard(
        match: _match(liveMatchJson()),
        onTap: () {},
        fullWidth: true,
        overBalls: const ['1'],
      )));
      expect(find.text('Over 5'), findsOneWidget);
    });
  });

  group('MatchSeeds', () {
    tearDown(() {
      MatchSeeds.clear();
      MatchSeeds.now = DateTime.now;
    });

    testWidgets('tapping the live card seeds the Match Centre with its payload', (tester) async {
      final m = _match(liveMatchJson());
      var taps = 0;
      await tester.pumpWidget(_wrap(LiveMatchCard(match: m, onTap: () => taps++, fullWidth: true)));
      await tester.tap(find.byType(LiveMatchCard));
      await tester.pump(const Duration(milliseconds: 200));
      expect(taps, 1);
      final seed = MatchSeeds.take(m.id);
      expect(seed, isNotNull);
      expect(seed!['teams'], m.raw['teams']);
      expect(MatchSeeds.take(m.id), isNull, reason: 'taken once');
    });

    test('expired seeds are ignored', () {
      var t = DateTime(2026, 11, 23, 12);
      MatchSeeds.now = () => t;
      MatchSeeds.putRaw('X', {'status': 'LIVE'});
      t = t.add(MatchSeeds.ttl + const Duration(seconds: 1));
      expect(MatchSeeds.take('X'), isNull);
    });
  });
}
