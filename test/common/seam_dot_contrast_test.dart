import 'dart:math' as math;

import 'package:crickbex/core/theme/app_theme.dart';
import 'package:crickbex/core/widgets/seam_strip.dart';
import 'package:crickbex/features/common/live_match_card.dart';
import 'package:crickbex/features/common/match_parsing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

double _lum(Color c) {
  double ch(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double _contrast(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  for (final p in [AppPalette.light, AppPalette.dark]) {
    test('dot-ball pip >= 3:1 on the card surface (${p.brightness.name})', () {
      expect(_contrast(SeamTokens.dotPip(p), p.surface), greaterThanOrEqualTo(3));
      expect(_contrast(SeamTokens.dotPip(p), p.surfaceAlt), greaterThanOrEqualTo(3));
      expect(SeamTokens.dotPip(p).a, 1, reason: 'solid, no alpha wash');
    });
  }

  test('dot stays quieter than a run bead', () {
    // Big enough to see (was 0.32 of the bead radius), smaller than the
    // run bead's ring (0.86) and drawn without a digit; the ring is
    // fainter than the run ring (inkMuted at 60 %).
    expect(SeamTokens.dotPipFactor, inInclusiveRange(0.36, 0.45));
    expect(SeamTokens.dotRingFactor, lessThanOrEqualTo(0.86));
    for (final p in [AppPalette.light, AppPalette.dark]) {
      expect(SeamTokens.dotRing(p).a, lessThan(0.6));
    }
  });

  testWidgets('Home card strip paints a dot ball in dark mode', (tester) async {
    final m = parseMatchList([liveMatchJson()]).single;
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(brightness: Brightness.dark),
      home: Scaffold(
        body: LiveMatchCard(match: m, onTap: () {}, fullWidth: true, overBalls: const ['0', '1', '0'], overNumber: 4),
      ),
    ));
    final paint = tester.widget<CustomPaint>(find.byKey(const ValueKey('seam_strip_paint')));
    final painter = paint.painter! as SeamPainter;
    expect(painter.palette.isDark, isTrue);
    expect(painter.balls.where((b) => b.kind == BallKind.dot), hasLength(2));
    expect(tester.takeException(), isNull);
  });
}
