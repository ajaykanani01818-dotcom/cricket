import 'package:flutter/material.dart';

/// Sideways scroll fallback with a visible affordance: the edge that still
/// has content fades out (24 dp), so a clipped column never looks like the
/// end of the table. Used by the Match Centre scorecard and the player
/// career tables.
class EdgeFadeScroll extends StatefulWidget {
  const EdgeFadeScroll({super.key, required this.child, this.scrollKey});
  final Widget child;

  /// Key of the inner horizontal [SingleChildScrollView] (tests, restoring).
  final Key? scrollKey;

  static const double fade = 24;

  @override
  State<EdgeFadeScroll> createState() => _EdgeFadeScrollState();
}

class _EdgeFadeScrollState extends State<EdgeFadeScroll> {
  final _c = ScrollController();
  bool _left = false, _right = true;

  void _sync() {
    if (!_c.hasClients) return;
    final pos = _c.position;
    final l = pos.pixels > pos.minScrollExtent + 0.5;
    final r = pos.pixels < pos.maxScrollExtent - 0.5;
    if (l != _left || r != _right) {
      setState(() {
        _left = l;
        _right = r;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _c.addListener(_sync);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scroll = SingleChildScrollView(
      key: widget.scrollKey,
      controller: _c,
      scrollDirection: Axis.horizontal,
      primary: false,
      child: widget.child,
    );
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _sync();
        return false;
      },
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth.isFinite && c.maxWidth > 0 ? c.maxWidth : 1.0;
        final f = (EdgeFadeScroll.fade / w).clamp(0.0, 0.5);
        // MetaData names the faded edges for tests without re-keying the
        // scroll view (which would reset its offset).
        return MetaData(
          metaData: 'edge_fade_${_left ? 'l' : ''}${_right ? 'r' : ''}',
          child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) => LinearGradient(
            colors: [
              _left ? Colors.transparent : Colors.black,
              Colors.black,
              Colors.black,
              _right ? Colors.transparent : Colors.black,
            ],
            stops: [0, f, 1 - f, 1],
          ).createShader(rect),
          child: scroll,
        ),
        );
      }),
    );
  }
}
