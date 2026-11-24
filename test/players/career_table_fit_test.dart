// Player career tables at 360 dp (realme 9i), real Archivo font: the
// Format column stays pinned, M / Inn / Runs / HS fit without scrolling at
// text 1.0, and when the remaining columns are off screen the edge that
// still has columns fades (EdgeFadeScroll) so the scroll is discoverable.
import 'dart:io';

import 'package:crickbex/core/theme/app_theme.dart';
import 'package:crickbex/core/widgets/edge_fade_scroll.dart';
import 'package:crickbex/features/players/player_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

void main() {
  setUpAll(() async {
    final bytes = File('assets/fonts/Archivo.ttf').readAsBytesSync();
    await (FontLoader(AppFont.family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(WidgetTester t, double scale) async {
    t.view.physicalSize = const Size(1080, 2408);
    t.view.devicePixelRatio = 3; // 360 x 802 dp
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    FakeApi((r) => jsonRes(fixture('player_info')));
    await t.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: const Scaffold(body: PlayerDetailScreen(playerKey: 'aiden_markram')),
    ));
    await t.pumpAndSettle();
  }

  Finder page() => find.descendant(of: find.byKey(const ValueKey('player_detail_scroll')), matching: find.byType(Scrollable)).first;

  /// Right edge (global x) of [text]'s paragraph inside [table].
  double rightOf(WidgetTester t, Finder table, String text) {
    final rp = t.renderObject<RenderParagraph>(find.descendant(of: table, matching: find.text(text)).first);
    return rp.localToGlobal(Offset(rp.size.width, 0)).dx;
  }

  for (final (name, cols, firstCells) in [
    ('batting', ['M', 'Inn', 'Runs', 'HS'], ['52', '95', '3315', '152']),
    ('bowling', ['M', 'Inn', 'Wkts', 'Runs'], <String>[]),
  ]) {
    for (final scale in [1.0, 1.15]) {
      testWidgets('$name career table at 360 dp × text $scale: pinned Format, edge fade, leading columns fit', (t) async {
        await pump(t, scale);
        final table = find.byKey(ValueKey('player_${name}_table'));
        await t.scrollUntilVisible(table, 200, scrollable: page());
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);

        final fade = find.descendant(of: table, matching: find.byType(EdgeFadeScroll));
        expect(fade, findsOneWidget);
        final h = find.byKey(ValueKey('player_${name}_scroll'));
        final state = t.state<ScrollableState>(find.descendant(of: h, matching: find.byType(Scrollable)));
        Finder edges(String e) =>
            find.descendant(of: fade, matching: find.byWidgetPredicate((w) => w is MetaData && w.metaData == 'edge_fade_$e'));

        // The viewport's right edge (inside the card's 16 dp gutter).
        final viewRight = t.getRect(h).right;
        expect(viewRight, lessThanOrEqualTo(360 - 16 + 0.01));

        if (scale == 1.0) {
          for (final c in [...cols, ...firstCells]) {
            expect(rightOf(t, table, c), lessThanOrEqualTo(viewRight + 0.01), reason: '$c is visible without scrolling');
          }
        }

        if (state.position.maxScrollExtent > 0) {
          expect(edges('r'), findsOneWidget, reason: 'right edge fades while columns are off screen');
          final format = t.getRect(find.descendant(of: table, matching: find.text('Test')));
          await t.drag(h, const Offset(-2000, 0));
          await t.pumpAndSettle();
          expect(state.position.pixels, state.position.maxScrollExtent);
          expect(edges('l'), findsOneWidget, reason: 'left edge fades once earlier columns are scrolled away');
          expect(t.getRect(find.descendant(of: table, matching: find.text('Test'))), format, reason: 'Format column stays pinned');
          // The last column is fully reachable.
          final last = name == 'batting' ? '50s' : '5w';
          expect(rightOf(t, table, last), lessThanOrEqualTo(viewRight + 0.01));
        } else {
          expect(edges(''), findsOneWidget, reason: 'no fade when everything fits');
        }
        expect(t.takeException(), isNull);
      });
    }
  }
}
