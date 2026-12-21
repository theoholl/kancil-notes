// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../widgets/kancil_mascot.dart';

/// Plays once, when the first note arrives on an empty list: the resting
/// Kancil wakes up and hops into the greeting card while the list slides in.
///
/// [emptyState] and [list] must each hold a hidden [KancilMascot] (kept in
/// the layout, but invisible) under [fromKey] and [toKey]; Kancil flies
/// from the first to the second. [list] should look exactly like the list
/// that replaces this widget in [onDone], so the hand-over doesn't show.
class WakeUpTransition extends StatefulWidget {
  const WakeUpTransition({
    super.key,
    required this.emptyState,
    required this.list,
    required this.fromKey,
    required this.toKey,
    required this.onDone,
  });

  final Widget emptyState;
  final Widget list;
  final GlobalKey fromKey;
  final GlobalKey toKey;
  final VoidCallback onDone;

  static const duration = Duration(milliseconds: 1100);

  /// How far the list rises as it fades in.
  static const _rise = 24.0;

  @override
  State<WakeUpTransition> createState() => _WakeUpTransitionState();
}

class _WakeUpTransitionState extends State<WakeUpTransition>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: WakeUpTransition.duration,
  );

  // The two mascots' places, measured once both are laid out.
  Rect? _from;
  Rect? _to;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final from = _rectOf(widget.fromKey);
      // The list starts [_rise] lower than where it ends up.
      final to = _rectOf(widget.toKey)?.translate(0, -WakeUpTransition._rise);
      if (from == null || to == null) {
        widget.onDone();
        return;
      }
      setState(() {
        _from = from;
        _to = to;
      });
      _controller.forward().whenComplete(() {
        if (mounted) widget.onDone();
      });
    });
  }

  /// Where the widget under [key] sits, relative to this widget.
  Rect? _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    final self = context.findRenderObject() as RenderBox?;
    if (box == null || self == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero, ancestor: self) & box.size;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// [_controller]'s value mapped onto the part from [begin] to [end].
  double _part(double begin, double end, [Curve curve = Curves.linear]) => curve
      .transform(((_controller.value - begin) / (end - begin)).clamp(0, 1));

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final listIn = _part(0.45, 1, Curves.easeOut);
        return Stack(
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: 1 - _part(0, 0.3, Curves.easeIn),
                child: widget.emptyState,
              ),
            ),
            Positioned.fill(
              child: Opacity(
                opacity: listIn,
                child: Transform.translate(
                  offset: Offset(0, WakeUpTransition._rise * (1 - listIn)),
                  child: widget.list,
                ),
              ),
            ),
            if (_from != null && _to != null) _flyingKancil(_from!, _to!),
          ],
        );
      },
    );
  }

  Widget _flyingKancil(Rect from, Rect to) {
    // Wake up first (eyes open, legs unfold), then hop across in an arc.
    final awake = _part(0.08, 0.32, Curves.easeInOut);
    final t = _part(0.2, 0.88, Curves.easeInOutCubic);
    final width = lerpDouble(from.width, to.width, t)!;
    final feet =
        Offset.lerp(from.bottomCenter, to.bottomCenter, t)! -
        Offset(0, math.sin(math.pi * t) * 56);
    final height = width * 1.2;
    return Positioned(
      left: feet.dx - width / 2,
      top: feet.dy - height,
      width: width,
      height: height,
      child: Stack(
        children: [
          Align(
            alignment: Alignment.bottomCenter,
            child: Opacity(
              opacity: 1 - awake,
              child: KancilMascot(width: width, pose: KancilPose.resting),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Opacity(
              opacity: awake,
              // No shadow mid-air; it returns when Kancil lands.
              child: KancilMascot(width: width, shadow: t == 0 || t == 1),
            ),
          ),
        ],
      ),
    );
  }
}
