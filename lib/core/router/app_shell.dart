import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme.dart';
import '../widgets/app_bottom_bar.dart';
import '../widgets/offline_banner.dart';
import 'app_nav.dart';

/// Bottom-bar items, in [AppTab] order.
const kShellTabs = [
  AppBottomBarItem(icon: Icons.home_rounded, label: 'Home', keyName: 'home'),
  AppBottomBarItem(icon: Icons.sensors, label: 'Live', keyName: 'live'),
  AppBottomBarItem(
    icon: Icons.sports_cricket,
    label: 'Matches',
    keyName: 'matches',
  ),
  AppBottomBarItem(icon: Icons.explore, label: 'Discover', keyName: 'discover'),
  AppBottomBarItem(
    icon: Icons.settings,
    label: 'Settings',
    keyName: 'settings',
  ),
];

/// App shell: offline strip on top, the active tab, and the fixed orange
/// [AppBottomBar] as `Scaffold.bottomNavigationBar` (`extendBody: false`, so
/// content always ends above the bar).
///
/// Re-tapping the active tab: pops its stack to the root; at the root,
/// scrolls the tab's main list to the top ([scrollTabToTop]).
///
/// Android back: pops the current tab's stack; at a tab root returns to
/// Home; on the Home root opens the rating prompt (which has "Exit app"), or
/// falls back to double-back-to-exit.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  /// Fires with the tab index each time the active tab is re-tapped at its
  /// root (after the scroll-to-top starts). Screens may listen for extra
  /// behaviour (e.g. refresh); nothing is required of them.
  static final ValueNotifier<TabReselect?> reselected = ValueNotifier(null);

  /// Scroll-to-top animation on re-tap.
  static const scrollToTopDuration = Duration(milliseconds: 280);

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  DateTime? _lastBack;

  int _reselects = 0;

  /// A tab always opens at its root (RN popToTopOnBlur). Re-tapping the
  /// active tab pops it to its root, or at the root scrolls to the top.
  void _onTab(int index) {
    final shell = widget.shell;
    if (index != shell.currentIndex) {
      shell.goBranch(index, initialLocation: true);
      return;
    }
    final nav = shell.route.branches[index].navigatorKey.currentState;
    final atRoot =
        GoRouter.of(context).state.uri.path == AppTab.values[index].path;
    if (!atRoot) {
      shell.goBranch(index, initialLocation: true);
    } else if (nav != null && nav.canPop()) {
      // Dialog / sheet / pageless route over the tab root.
      nav.popUntil((r) => r.isFirst);
    } else {
      if (nav != null) scrollTabToTop(nav.context);
      AppShell.reselected.value = TabReselect(index, ++_reselects);
    }
  }

  void _onRootBack() {
    if (widget.shell.currentIndex != AppTab.home.index) {
      _onTab(AppTab.home.index);
      return;
    }
    final now = DateTime.now();
    if (_lastBack != null &&
        now.difference(_lastBack!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBack = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Press back again to exit'),
          duration: Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemOverlayFor(p),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          final router = GoRouter.of(context);
          if (router.canPop()) {
            router.pop();
          } else {
            _onRootBack();
          }
        },
        child: Scaffold(
          key: const ValueKey('app_shell'),
          extendBody: false,
          backgroundColor: p.canvas,
          body: Column(
            children: [
              const OfflineBanner(),
              Expanded(child: widget.shell),
            ],
          ),
          bottomNavigationBar: AppBottomBar(
            items: kShellTabs,
            currentIndex: widget.shell.currentIndex,
            onTap: _onTab,
          ),
        ),
      ),
    );
  }
}

/// A re-tap of the active tab at its root ([AppShell.reselected]).
@immutable
class TabReselect {
  const TabReselect(this.tab, this.seq);
  final int tab;

  /// Increments on every re-tap (so equal taps still notify).
  final int seq;
}

/// Scrolls the main vertical scroll view under [root] (a tab's navigator)
/// to the top, animated over [AppShell.scrollToTopDuration].
///
/// Prefers the route's [PrimaryScrollController] (what ListView /
/// CustomScrollView use when they have no controller of their own); if none
/// of its scroll views is scrolled, falls back to the first scrolled
/// vertical [Scrollable] in the tree (screens with their own controller).
/// Returns whether anything was scrolled.
bool scrollTabToTop(BuildContext root) {
  ScrollController? primary;
  final scrollables = <ScrollableState>[];
  void visit(Element e) {
    final w = e.widget;
    if (primary == null && w is PrimaryScrollController) {
      primary = w.controller;
    }
    if (e is StatefulElement) {
      final st = e.state;
      if (st is ScrollableState &&
          axisDirectionToAxis(st.axisDirection) == Axis.vertical) {
        scrollables.add(st);
      }
    }
    e.visitChildren(visit);
  }

  (root as Element).visitChildren(visit);

  bool scrolled(ScrollPosition p) =>
      p.hasPixels && p.pixels > p.minScrollExtent;

  final positions = <ScrollPosition>[
    if (primary != null && primary!.hasClients)
      ...primary!.positions.where(scrolled),
  ];
  if (positions.isEmpty) {
    for (final s in scrollables) {
      if (scrolled(s.position)) {
        positions.add(s.position);
        break;
      }
    }
  }
  for (final p in positions) {
    // Far down a long list: jump to one screen from the top first, so the
    // animation stays short and does not build every row in between.
    final viewport = p.hasViewportDimension ? p.viewportDimension : 800.0;
    final near = p.minScrollExtent + viewport;
    if (p.pixels > near * 3) p.jumpTo(near);
    p.animateTo(
      p.minScrollExtent,
      duration: AppShell.scrollToTopDuration,
      curve: Curves.easeOutCubic,
    );
  }
  return positions.isNotEmpty;
}
