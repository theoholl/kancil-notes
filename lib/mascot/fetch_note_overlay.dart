// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import 'kancil_mascot.dart';

/// Kancil fetching a deleted note, painted over the list.
///
/// [carryAway] folds a note's tile into a paper square that drops to the
/// floor, and Kancil trots in, picks it up, turns and trots off with it.
/// [bringBack] undoes that from wherever it has got to: Kancil brings the
/// paper back (if it has it) and drops it, and the paper unfolds into the
/// tile's place.
class FetchNoteOverlay extends StatefulWidget {
  const FetchNoteOverlay({super.key, this.onIdle});

  /// Called when Kancil and the paper have both gone.
  final VoidCallback? onIdle;

  @override
  State<FetchNoteOverlay> createState() => FetchNoteOverlayState();
}

class FetchNoteOverlayState extends State<FetchNoteOverlay>
    with SingleTickerProviderStateMixin {
  late final _ticker = createTicker(_tick);
  _Show? _show;
  double _time = 0;
  Completer<void>? _done;

  /// Whether Kancil or the paper is on screen.
  bool get isBusy => _show != null;

  /// Folds the tile at [tile] (in this widget's coordinates) into a paper
  /// square, which Kancil fetches. Completes once Kancil has left.
  Future<void> carryAway(Rect tile) => _play(_Show.carryAway(tile, _size));

  /// Brings the paper back into [tile]'s place. [onRise] is called as the
  /// paper starts back up to the list. Completes once it has unfolded there
  /// (Kancil may still be trotting off).
  Future<void> bringBack(Rect tile, {VoidCallback? onRise}) {
    final from = _show?.frameAt(_time) ?? _Frame.offStage(_size);
    final unfolded = Completer<void>();
    unawaited(
      _play(_Show.bringBack(from, tile, _size), onUnfolded: unfolded.complete),
    );
    _onRise = onRise;
    return unfolded.future;
  }

  void Function()? _onUnfolded;
  VoidCallback? _onRise;

  Size get _size =>
      (context.findRenderObject() as RenderBox?)?.size ?? Size.zero;

  Future<void> _play(_Show show, {void Function()? onUnfolded}) {
    _done?.complete();
    final done = _done = Completer<void>();
    _onUnfolded?.call();
    _onUnfolded = onUnfolded;
    _onRise = null;
    setState(() {
      _show = show;
      _time = 0;
    });
    _ticker.stop();
    _ticker.start();
    return done.future;
  }

  void _tick(Duration elapsed) {
    final show = _show;
    if (show == null) return;
    setState(() => _time = elapsed.inMicroseconds / 1e6);
    if (_onRise != null && _time >= (show.riseAt ?? 0)) {
      final call = _onRise!;
      _onRise = null;
      call();
    }
    if (_onUnfolded != null &&
        show.unfoldedAt != null &&
        _time >= show.unfoldedAt!) {
      final call = _onUnfolded!;
      _onUnfolded = null;
      call();
    }
    if (_time >= show.length) {
      _ticker.stop();
      final call = _onUnfolded;
      _onUnfolded = null;
      call?.call();
      setState(() => _show = null);
      _done?.complete();
      _done = null;
      widget.onIdle?.call();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _done?.complete();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final show = _show;
    final colors = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: show == null
            ? null
            : _FetchPainter(
                show.frameAt(_time),
                speed: show.speedAt(_time),
                paper: colors.surfaceContainerHigh,
                ink: colors.outlineVariant,
              ),
      ),
    );
  }
}

/// How big Kancil is drawn, in pixels per drawing unit.
const _scale = 0.5;

/// The folded paper's side, in pixels.
const _square = 13.0;

/// Kancil's trotting speed, in pixels per second.
const _trot = 260.0;

/// Where everything is at one moment.
class _Frame {
  _Frame({
    required this.kancilX,
    required this.floor,
    this.facing = 1,
    this.headDown = 0,
    this.travel = 0,
    this.carrying = false,
    this.paper,
    this.fold = 1,
    this.spin = 0,
  });

  _Frame.offStage(Size size)
    : this(kancilX: -80, floor: _floorOf(size), facing: -1, carrying: true);

  double kancilX;
  double floor;

  /// 1 facing right, -1 facing left; in between while turning.
  double facing;

  /// 0 looking ahead, 1 head down at the ground.
  double headDown;

  /// How far Kancil has trotted, in pixels, for the step cycle.
  double travel;

  /// Whether the paper is in Kancil's mouth (then [paper] is ignored).
  bool carrying;

  /// Where the paper is, when it isn't carried; null when not shown.
  Rect? paper;

  /// 0 for the flat note, 1 for the folded square.
  double fold;

  /// The paper's rotation in radians.
  double spin;

  _Frame copy() => _Frame(
    kancilX: kancilX,
    floor: floor,
    facing: facing,
    headDown: headDown,
    travel: travel,
    carrying: carrying,
    paper: paper,
    fold: fold,
    spin: spin,
  );

  static double _floorOf(Size size) => size.height - 76;
}

/// One change over a span of time, applied on top of what came before.
class _Step {
  const _Step(this.begin, this.end, this.apply, [this.curve = Curves.linear]);

  final double begin, end;
  final Curve curve;
  final void Function(_Frame frame, double t) apply;
}

/// A little play: a starting frame and the steps that change it.
class _Show {
  _Show(this.start, this.steps, {this.riseAt, this.unfoldedAt})
    : length = steps.map((s) => s.end).fold(0.0, math.max);

  final _Frame start;
  final List<_Step> steps;
  final double length;

  /// When the paper starts back up to its tile, and when it has unfolded
  /// there, if it does.
  final double? riseAt, unfoldedAt;

  _Frame frameAt(double time) {
    final frame = start.copy();
    for (final step in steps) {
      if (time < step.begin) continue;
      final t = step.end <= step.begin
          ? 1.0
          : ((time - step.begin) / (step.end - step.begin)).clamp(0.0, 1.0);
      step.apply(frame, step.curve.transform(t));
    }
    return frame;
  }

  /// How fast Kancil is moving at [time], from 0 (still) to 1 (trotting).
  double speedAt(double time) {
    const dt = 1 / 60;
    final a = frameAt(math.max(0, time - dt)).kancilX;
    final b = frameAt(time + dt).kancilX;
    return ((b - a).abs() / (2 * dt) / _trot).clamp(0.0, 1.0);
  }

  /// The paper's square, centred at [centre].
  static Rect _squareAt(Offset centre) =>
      Rect.fromCenter(center: centre, width: _square, height: _square);

  /// Where Kancil has to stand for its lowered mouth to reach [paperX].
  static double _standFor(double paperX, double facing) {
    final mouth = kancilMouth(_headDown);
    return paperX - facing * (mouth.dx - _centre) * _scale;
  }

  /// Moves Kancil from [from] to [to] along the floor, keeping count of
  /// the distance for its steps.
  static _Step _walk(
    double begin,
    double end,
    double from,
    double to,
    double travelBefore, [
    Curve curve = Curves.linear,
  ]) => _Step(begin, end, (f, t) {
    f.kancilX = lerpDouble(from, to, t)!;
    f.travel = travelBefore + (to - from).abs() * t;
  }, curve);

  /// How long a trot from [from] to [to] takes.
  static double _trotTime(double from, double to) =>
      math.max(0.35, (to - from).abs() / _trot);

  factory _Show.carryAway(Rect tile, Size size) {
    final floor = _Frame._floorOf(size);
    final folded = Offset(tile.left + 40, tile.center.dy);
    final landing = Offset(math.max(56, size.width * 0.3), floor - _square / 2);
    final stand = _standFor(landing.dx, 1);
    const enter = -70.0;
    final arrive = 0.4 + _trotTime(enter, stand) + 0.15;
    final leave = arrive + 0.75;
    const exit = -90.0;
    return _Show(_Frame(kancilX: enter, floor: floor, paper: tile, fold: 0), [
      // The note creases into a square.
      _Step(0, 0.3, (f, t) {
        f.fold = t;
        f.paper = Rect.lerp(tile, _squareAt(folded), t);
      }, Curves.easeInOut),
      // It drops to the floor, under gravity, with a little bounce.
      _Step(0.3, 0.62, (f, t) {
        f.paper = _squareAt(Offset.lerp(folded, landing, t)!);
        f.spin = 0.7 * t;
      }, Curves.easeIn),
      _Step(0.62, 0.76, (f, t) {
        final hop = math.sin(math.pi * t) * 6;
        f.paper = _squareAt(landing - Offset(0, hop));
        f.spin = 0.7 - 0.7 * t;
      }),
      // Kancil trots in and slows to a stop at the paper.
      _walk(0.4, arrive - 0.15, enter, stand, 0, Curves.easeOutCubic),
      // Head down, pick it up, head up.
      _Step(
        arrive - 0.1,
        arrive + 0.12,
        (f, t) => f.headDown = t,
        Curves.easeInOut,
      ),
      _Step(arrive + 0.12, arrive + 0.12, (f, t) => f.carrying = true),
      _Step(
        arrive + 0.12,
        arrive + 0.3,
        (f, t) => f.headDown = 1 - t,
        Curves.easeInOut,
      ),
      // Turn around, like a sheet of paper flipping over.
      _Step(
        arrive + 0.3,
        arrive + 0.5,
        (f, t) => f.facing = 1 - 2 * t,
        Curves.easeInOut,
      ),
      // And off it goes.
      _walk(
        arrive + 0.5,
        leave + 0.2,
        stand,
        exit,
        (stand - enter).abs(),
        Curves.easeInCubic,
      ),
    ]);
  }

  factory _Show.bringBack(_Frame from, Rect tile, Size size) {
    final floor = _Frame._floorOf(size);
    final steps = <_Step>[];
    var time = 0.0;
    var x = from.kancilX;
    var travel = from.travel;
    final onStage = x > -60;
    Offset landing;
    if (from.carrying) {
      landing = Offset(math.max(56, size.width * 0.3), floor - _square / 2);
      // Face right, coming back.
      if (from.facing < 1) {
        final f0 = from.facing;
        final turn = onStage ? 0.2 : 0.0;
        steps.add(
          _Step(
            time,
            time + turn,
            (f, t) => f.facing = lerpDouble(f0, 1, t)!,
            Curves.easeInOut,
          ),
        );
        time += turn;
      }
      final stand = _standFor(landing.dx, 1);
      final trip = _trotTime(x, stand);
      steps.add(
        _walk(time, time + trip, x, stand, travel, Curves.easeOutCubic),
      );
      travel += (stand - x).abs();
      x = stand;
      time += trip + 0.05;
      // Head down and let go.
      steps.add(
        _Step(time, time + 0.18, (f, t) => f.headDown = t, Curves.easeInOut),
      );
      time += 0.18;
      final dropAt = time;
      steps.add(
        _Step(dropAt, dropAt, (f, t) {
          f.carrying = false;
          f.paper = _squareAt(landing);
          f.fold = 1;
          f.spin = 0;
        }),
      );
      steps.add(
        _Step(
          time,
          time + 0.18,
          (f, t) => f.headDown = 1 - t,
          Curves.easeInOut,
        ),
      );
    } else {
      landing = from.paper?.center ?? Offset(tile.left + 40, tile.center.dy);
    }
    // The paper rises back to its place and unfolds into the note.
    final unfoldFrom = time;
    final startRect = from.carrying ? _squareAt(landing) : from.paper;
    final startFold = from.carrying ? 1.0 : from.fold;
    final startSpin = from.carrying ? 0.0 : from.spin;
    final rise = startRect == null ? 0.0 : 0.6;
    if (startRect != null) {
      final startCentre = startRect.center;
      final folded = Offset(tile.left + 40, tile.center.dy);
      steps.add(
        _Step(unfoldFrom, unfoldFrom + rise, (f, t) {
          // Up as a square, then unfolding once it's there.
          final up = Curves.easeOutCubic.transform(math.min(1, t / 0.7));
          final open = Curves.easeInOut.transform(
            ((t - 0.55) / 0.45).clamp(0.0, 1.0),
          );
          final square = _squareAt(Offset.lerp(startCentre, folded, up)!);
          f.paper = Rect.lerp(
            Rect.lerp(startRect, square, math.min(1, t * 4)),
            tile,
            open,
          );
          f.fold = lerpDouble(startFold, 0, open)!;
          f.spin = lerpDouble(startSpin, 0, up)!;
        }),
      );
    }
    final unfolded = unfoldFrom + rise;
    steps.add(_Step(unfolded, unfolded, (f, t) => f.paper = null));
    // Kancil, if it's here, turns and trots off.
    var kancilDone = time;
    if (from.carrying || onStage) {
      final turnFrom = from.carrying ? time + 0.05 : 0.0;
      final f0 = from.carrying ? 1.0 : from.facing;
      steps.add(
        _Step(
          turnFrom,
          turnFrom + 0.2,
          (f, t) => f.facing = lerpDouble(f0, -1, t)!,
          Curves.easeInOut,
        ),
      );
      const exit = -90.0;
      final trip = _trotTime(x, exit);
      steps.add(
        _walk(
          turnFrom + 0.2,
          turnFrom + 0.2 + trip,
          x,
          exit,
          travel,
          Curves.easeInCubic,
        ),
      );
      kancilDone = turnFrom + 0.2 + trip;
    } else {
      steps.add(_Step(0, 0, (f, t) => f.kancilX = -200));
    }
    final start = from.copy()
      ..floor = floor
      ..headDown = 0;
    if (!from.carrying && !onStage) start.kancilX = -200;
    // Keep the show running until both are done.
    final end = math.max(unfolded, kancilDone);
    steps.add(_Step(end, end, (f, t) {}));
    return _Show(start, steps, riseAt: unfoldFrom, unfoldedAt: unfolded);
  }
}

const _centre = 105.0;

/// Kancil reaching down to the ground.
const _headDown = KancilStance(
  lift: 14,
  tilt: 16,
  headTilt: 64,
  nearBack: Offset(64, 150),
  farBack: Offset(76, 150),
  nearFront: Offset(132, 150),
  farFront: Offset(143, 150),
);

/// Kancil's stance mid-trot, [travel] pixels along, moving at [speed]
/// (0 still, 1 full trot), with its head [headDown].
KancilStance _trotting(double travel, double speed, double headDown) {
  const stride = 48.0; // drawing units per full step cycle
  const reach = stride / 4;
  final cycle = travel / _scale / stride;
  Offset foot(Offset base, double phase, double height) {
    final u = (cycle + phase) % 1;
    double dx, dy;
    if (u < 0.5) {
      // On the ground, sliding back as the body moves on.
      dx = reach * (1 - 4 * u);
      dy = 0;
    } else {
      // In the air, swinging forward.
      final s = (u - 0.5) * 2;
      dx = -reach + 2 * reach * Curves.easeInOut.transform(s);
      dy = -math.sin(math.pi * s) * height;
    }
    return base + Offset(dx, dy) * speed;
  }

  const st = KancilStance.standing;
  final bob = math.cos(4 * math.pi * cycle) * 1.5 * speed;
  final trot = KancilStance(
    lift: bob,
    tilt: math.sin(2 * math.pi * cycle) * 1.2 * speed,
    headTilt: math.sin(4 * math.pi * cycle) * 2 * speed,
    // Diagonal pairs move together.
    nearFront: foot(st.nearFront, 0, 10),
    farBack: foot(st.farBack, 0, 8),
    farFront: foot(st.farFront, 0.5, 10),
    nearBack: foot(st.nearBack, 0.5, 8),
  );
  return KancilStance.lerp(trot, _headDown, headDown);
}

class _FetchPainter extends CustomPainter {
  _FetchPainter(
    this.frame, {
    required this.speed,
    required this.paper,
    required this.ink,
  });

  final _Frame frame;
  final double speed;
  final Color paper;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final f = frame;
    final stance = _trotting(f.travel, speed, f.headDown);

    // Shadows on the floor.
    if (f.kancilX > -100 && f.kancilX < size.width + 100) {
      canvas.save();
      canvas.translate(f.kancilX, f.floor);
      canvas.scale(_scale * f.facing.abs().clamp(0.3, 1), _scale);
      canvas.translate(-_centre, -KancilStance.ground);
      paintKancilShadow(canvas, spread: 0.9);
      canvas.restore();
    }
    final loose = f.paper;
    if (!f.carrying && loose != null && f.fold > 0.9) {
      final height = (f.floor - loose.bottom).clamp(0.0, 200.0);
      final strength = (1 - height / 120).clamp(0.0, 1.0);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(loose.center.dx, f.floor + 1),
          width: (_square + 6) * (0.5 + 0.5 * strength),
          height: 4,
        ),
        Paint()
          ..color = const Color(0xFF000000).withValues(alpha: 0.12 * strength),
      );
    }

    if (!f.carrying && loose != null) _paper(canvas, loose, f.fold, f.spin);

    // Kancil, mirrored when facing left.
    canvas.save();
    canvas.translate(f.kancilX, f.floor);
    canvas.scale(_scale * f.facing, _scale);
    canvas.translate(-_centre, -KancilStance.ground);
    paintKancil(canvas, stance);
    if (f.carrying) {
      final mouth = kancilMouth(stance);
      canvas.save();
      canvas.translate(mouth.dx, mouth.dy);
      canvas.scale(1 / _scale);
      // Hangs from the mouth, swinging a little with the steps.
      final swing = math.sin(f.travel / 20) * 0.12 * speed;
      _paper(
        canvas,
        Rect.fromCenter(
          center: const Offset(2, _square / 2 - 1),
          width: _square,
          height: _square,
        ),
        1,
        0.15 + swing,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  /// The note as paper: a flat sheet (fold 0) creasing into a square with
  /// a diagonal fold (fold 1).
  void _paper(Canvas canvas, Rect rect, double fold, double spin) {
    canvas.save();
    canvas.translate(rect.center.dx, rect.center.dy);
    canvas.rotate(spin);
    final r = Rect.fromCenter(
      center: Offset.zero,
      width: rect.width,
      height: rect.height,
    );
    final radius = Radius.circular(lerpDouble(12, 2, fold)!);
    final sheet = Color.lerp(paper, const Color(0xFFFFFBF4), fold)!;
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, radius),
      Paint()..color = sheet,
    );
    if (fold > 0.4) {
      // The folded half, a shade darker.
      final crease = Path()
        ..moveTo(r.right, r.top)
        ..lineTo(r.right, r.bottom)
        ..lineTo(r.left, r.bottom)
        ..close();
      canvas.drawPath(
        crease,
        Paint()
          ..color = const Color(0xFFE9DCCB)
              .withValues(alpha: (fold - 0.4) / 0.6),
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, radius),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = ink.withValues(alpha: 0.4 + 0.6 * fold),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FetchPainter oldDelegate) => true;
}
