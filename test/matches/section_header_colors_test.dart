import 'package:crickbex/core/theme/app_theme.dart';
import 'package:crickbex/features/matches/matches_tab_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Device finding: in light theme the sticky series headers rendered as
/// solid near-black bars. Both themes must use the same subtle tonal token
/// band, with text at ≥ 4.5:1.

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

Widget _sliverHost(ThemeData theme, {AppPalette? palette}) => MaterialApp(
  theme: theme,
  home: Scaffold(
    body: CustomScrollView(
      slivers: [
        SliverPersistentHeader(
          pinned: true,
          delegate: SeriesHeaderDelegate(
            title: 'Mens Asia Cup Rising Stars 2026',
            count: 4,
            scaler: TextScaler.noScaling,
            palette: palette,
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 2000)),
      ],
    ),
  ),
);

void main() {
  for (final p in [AppPalette.light, AppPalette.dark]) {
    final mode = p.brightness.name;
    group('$mode section header', () {
      final c = sectionHeaderColors(p);

      test('colours are palette tokens (tonal surfaceAlt band, ink / inkMuted text)', () {
        expect(c.background, p.surfaceAlt);
        expect(c.title, p.ink);
        expect(c.count, p.inkMuted);
        expect(c.divider, p.hairline);
      });

      test('title and count contrast ≥ 4.5:1 on the band', () {
        expect(_contrast(c.title, c.background), greaterThanOrEqualTo(4.5));
        expect(_contrast(c.count, c.background), greaterThanOrEqualTo(4.5));
      });

      test('band is subtle: close to the canvas, never a heavy inverted bar', () {
        expect(_contrast(c.background, p.canvas), lessThan(1.3));
        expect(_contrast(c.background, p.surface), lessThan(1.3));
        // Light band stays light, dark band stays dark.
        expect(c.background.computeLuminance() > 0.5, p.brightness == Brightness.light);
      });

      testWidgets('rendered header uses the tokens', (tester) async {
        await tester.pumpWidget(_sliverHost(buildAppTheme(brightness: p.brightness)));
        final box = tester.widget<Container>(find.byKey(const ValueKey('section_header_Mens Asia Cup Rising Stars 2026')));
        expect((box.decoration! as BoxDecoration).color, p.surfaceAlt);
        final title = tester.widget<Text>(find.text('Mens Asia Cup Rising Stars 2026'));
        expect(title.style?.color, p.ink);
        expect(tester.widget<Text>(find.text('4')).style?.color, p.inkMuted);
      });
    });
  }

  testWidgets('pinned header follows a theme switch (no stale dark band in light)', (tester) async {
    await tester.pumpWidget(_sliverHost(buildAppTheme(brightness: Brightness.dark), palette: AppPalette.dark));
    Color band() =>
        (tester.widget<Container>(find.byKey(const ValueKey('section_header_Mens Asia Cup Rising Stars 2026'))).decoration!
                as BoxDecoration)
            .color!;
    expect(band(), AppPalette.dark.surfaceAlt);
    await tester.pumpWidget(_sliverHost(buildAppTheme(), palette: AppPalette.light));
    await tester.pump();
    expect(band(), AppPalette.light.surfaceAlt);
    // Context fallback: after the MaterialApp theme animation settles.
    await tester.pumpWidget(_sliverHost(buildAppTheme(brightness: Brightness.dark)));
    await tester.pumpAndSettle();
    expect(band(), AppPalette.dark.surfaceAlt, reason: 'context fallback');
    await tester.pumpWidget(_sliverHost(buildAppTheme()));
    await tester.pumpAndSettle();
    expect(band(), AppPalette.light.surfaceAlt, reason: 'context fallback');
  });
}
