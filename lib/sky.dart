import 'dart:math';

import 'package:material_ui/material_ui.dart';

const kSkyTop = Color(0xFF7FD6FF);
const kSkyMid = Color(0xFF5BB5FF);
const kAccent = Color(0xFF1F9BEA);

class Sky extends StatefulWidget {
  final double height; // fraction of screen covered by the blue
  final Widget child;
  const Sky({super.key, required this.child, this.height = 0.55});
  @override
  State<Sky> createState() => _SkyState();
}

class _SkyState extends State<Sky> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..repeat();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: c,
            builder: (_, __) =>
                CustomPaint(painter: _SkyPainter(c.value, widget.height)),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _SkyPainter extends CustomPainter {
  final double t;
  final double h;
  _SkyPainter(this.t, this.h);
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF080A0D), Color(0xFF10151B), Color(0xFF111A22), Color(0xFF07090C)],
          stops: [0, .34, .72, 1],
        ).createShader(bounds),
    );
    // Ambient glass lighting: slow-moving cyan and indigo blooms create depth
    // behind translucent surfaces without competing with the conversation.
    final drift = sin(t * 2 * pi);
    final glowPaint = Paint()..blendMode = BlendMode.screen;
    canvas.drawCircle(
      Offset(size.width * (.16 + drift * .035), size.height * .13),
      size.width * .48,
      glowPaint..shader = RadialGradient(colors: [const Color(0x4435BFFF), Colors.transparent]).createShader(
        Rect.fromCircle(center: Offset(size.width * (.16 + drift * .035), size.height * .13), radius: size.width * .48),
      ),
    );
    canvas.drawCircle(
      Offset(size.width * (.88 - drift * .025), size.height * .68),
      size.width * .42,
      glowPaint..shader = RadialGradient(colors: [const Color(0x332D5DEB), Colors.transparent]).createShader(
        Rect.fromCircle(center: Offset(size.width * (.88 - drift * .025), size.height * .68), radius: size.width * .42),
      ),
    );
    // Keep the background quiet so the conversation remains the visual focus.
    final sky = Rect.fromLTWH(0, 0, size.width, size.height * h);
    final rnd = Random(7);
    for (var i = 0; i < 38; i++) {
      final x = rnd.nextDouble() * size.width;
      final y = rnd.nextDouble() * sky.height * .8;
      final ph = rnd.nextDouble();
      final a =
          (0.12 + 0.38 * (0.5 + 0.5 * sin((t + ph) * 2 * pi))) *
          (1 - y / sky.height);
      final r = 0.8 + rnd.nextDouble() * 1.6;
      canvas.drawCircle(
        Offset(x, y),
        r,
        Paint()..color = Colors.white.withValues(alpha: a.clamp(0, 1)),
      );
    }
  }

  @override
  bool shouldRepaint(_SkyPainter o) => o.t != t || o.h != h;
}

enum LumiPhase { idle, attentive, thinking, writing }

/// LUMI’s floating mascot. The still image stays put when motion is disabled.
class Lumi extends StatefulWidget {
  final double size;
  final bool thinking;
  final LumiPhase? phase;
  const Lumi({super.key, this.size = 150, this.thinking = false, this.phase});

  @override
  State<Lumi> createState() => _LumiState();
}

class _LumiState extends State<Lumi> with SingleTickerProviderStateMixin {
  late final AnimationController _bob = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _bob.stop();
    } else if (!_bob.isAnimating) {
      _bob.repeat();
    }
  }

  @override
  void dispose() {
    _bob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = Directionality.of(context) == TextDirection.rtl
        ? 'Lumi AI'
        : 'Lumi AI';
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final phase =
        widget.phase ?? (widget.thinking ? LumiPhase.thinking : LumiPhase.idle);
    final description = switch (phase) {
      LumiPhase.idle => name,
      LumiPhase.attentive =>
        '$name${Directionality.of(context) == TextDirection.rtl ? ' ينتبه' : ' is listening'}',
      LumiPhase.thinking =>
        '$name${Directionality.of(context) == TextDirection.rtl ? ' يفكر' : ' is thinking'}',
      LumiPhase.writing =>
        '$name${Directionality.of(context) == TextDirection.rtl ? ' يكتب الرد' : ' is writing'}',
    };
    final isHero = widget.size >= 100;
    final portrait = Image.asset(
      isHero ? 'assets/lumi.png' : 'assets/lumi_face.png',
      width: widget.size,
      height: widget.size * .9,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      excludeFromSemantics: true,
    );
    return Semantics(
      label: description,
      key: ValueKey('lumi-phase-${phase.name}-${widget.size}'),
      image: true,
      child: AnimatedBuilder(
        animation: _bob,
        child: portrait,
        builder: (_, child) {
          final t = _bob.value;
          final wave = sin(t * 2 * pi);
          final y = reduceMotion
              ? 0.0
              : wave *
                    widget.size *
                    switch (phase) {
                      LumiPhase.idle => .035,
                      LumiPhase.attentive => .022,
                      LumiPhase.thinking => .025,
                      LumiPhase.writing => .05,
                    };
          final turn = reduceMotion
              ? 0.0
              : switch (phase) {
                  LumiPhase.idle => wave * .022,
                  LumiPhase.attentive => -.12 + wave * .025,
                  LumiPhase.thinking => wave * .075,
                  LumiPhase.writing => wave * .065,
                };
          final blink = !reduceMotion && (t > .91 && t < .947);
          return Transform.translate(
            offset: Offset(0, y),
            child: Transform.rotate(
              angle: turn,
              child: Transform.scale(
                scale: phase == LumiPhase.attentive && !reduceMotion ? 1.06 : 1,
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    child!,
                    if (blink)
                      IgnorePointer(
                        child: SizedBox(
                          width: widget.size * .9,
                          height: widget.size * .9,
                          child: CustomPaint(painter: _LumiBlink(isHero)),
                        ),
                      ),
                    if (phase == LumiPhase.writing ||
                        phase == LumiPhase.thinking)
                      PositionedDirectional(
                        end: -widget.size * .06,
                        bottom: 0,
                        child: ExcludeSemantics(
                          child: Icon(
                            phase == LumiPhase.writing
                                ? Icons.edit_rounded
                                : Icons.more_horiz_rounded,
                            size: widget.size > 65 ? 19 : 14,
                            color: const Color(0xFF075393),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LumiBlink extends CustomPainter {
  final bool full;
  const _LumiBlink(this.full);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width, size.height);
    final centers = full
        ? const [Offset(.355, .377), Offset(.55, .316)]
        : const [Offset(.367, .554), Offset(.703, .457)];
    for (final center in centers) {
      final w = full ? .105 : .205;
      final h = full ? .069 : .125;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(-.24);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        Paint()..color = const Color(0xFFF0EFFF),
      );
      final curve = Path()
        ..moveTo(-w * .44, 0)
        ..quadraticBezierTo(0, h * .42, w * .43, -h * .08);
      canvas.drawPath(
        curve,
        Paint()
          ..color = const Color(0xFF252649)
          ..strokeWidth = (full ? .009 : .015)
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LumiBlink oldDelegate) => oldDelegate.full != full;
}
