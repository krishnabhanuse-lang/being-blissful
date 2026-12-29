import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../domain/board_scene.dart';

/// Draws the built-in goal pictures at any size. The subject sits in the upper
/// two thirds, because titles cover the bottom of a tile.
abstract final class SceneArt {
  static void paint(Canvas canvas, Rect rect, BoardScene scene) {
    canvas.save();
    canvas.clipRect(rect);
    canvas.translate(rect.left, rect.top);
    // The short side is always 100 units.
    final k = math.min(rect.width, rect.height) / 100;
    canvas.scale(k);
    _Scene(canvas, rect.width / k, rect.height / k).draw(scene);
    canvas.restore();
  }
}

class ScenePicture extends StatelessWidget {
  const ScenePicture(this.scene, {super.key});
  final BoardScene scene;

  @override
  Widget build(BuildContext context) =>
      Semantics(label: scene.label, image: true, child: CustomPaint(painter: _ScenePainter(scene), size: Size.infinite));
}

class _ScenePainter extends CustomPainter {
  const _ScenePainter(this.scene);
  final BoardScene scene;
  @override
  void paint(Canvas canvas, Size size) => SceneArt.paint(canvas, Offset.zero & size, scene);
  @override
  bool shouldRepaint(_ScenePainter old) => old.scene != scene;
}

class _Scene {
  _Scene(this.c, this.w, this.h);
  final Canvas c;
  final double w, h;

  double get cx => w / 2;
  double get cy => h * 0.42;

  Paint _p(int color, [double a = 1]) => Paint()
    ..color = Color(0xFF000000 | color).withValues(alpha: a)
    ..isAntiAlias = true;
  Paint _line(int color, double width, [double a = 1]) => _p(color, a)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void _sky(List<int> colors) => c.drawRect(
        Rect.fromLTWH(0, 0, w, h),
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [for (final x in colors) Color(0xFF000000 | x)],
              [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)]),
      );

  void _glow(double x, double y, double r, int color, [double a = .6]) => c.drawCircle(
        Offset(x, y),
        r,
        Paint()
          ..shader = ui.Gradient.radial(Offset(x, y), r,
              [Color(0xFF000000 | color).withValues(alpha: a), Color(0xFF000000 | color).withValues(alpha: 0)]),
      );

  void _sun(double x, double y, double r, [int color = 0xFFF1C9]) {
    _glow(x, y, r * 3.2, color);
    c.drawCircle(Offset(x, y), r, _p(color));
  }

  void _stars(int n, {double below = .55, int seed = 7}) {
    final rnd = math.Random(seed);
    for (var i = 0; i < n; i++) {
      c.drawCircle(Offset(rnd.nextDouble() * w, rnd.nextDouble() * h * below), .25 + rnd.nextDouble() * .5,
          _p(0xFFFFFF, .4 + rnd.nextDouble() * .6));
    }
  }

  /// A soft hill line across the whole width.
  void _hill(double y, double amp, int color, {double phase = 0, double waves = 1.2, double a = 1}) {
    final p = Path()..moveTo(0, h);
    for (var x = 0.0; x <= w + 2; x += 2) {
      p.lineTo(x, y + math.sin(x / 100 * math.pi * waves + phase) * amp);
    }
    c.drawPath(p..lineTo(w, h)..close(), _p(color, a));
  }

  void _poly(List<double> xy, Paint paint) {
    final p = Path()..moveTo(xy[0], xy[1]);
    for (var i = 2; i < xy.length; i += 2) {
      p.lineTo(xy[i], xy[i + 1]);
    }
    c.drawPath(p..close(), paint);
  }

  void _rr(double l, double t, double ww, double hh, double r, Paint paint) =>
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(l, t, ww, hh), Radius.circular(r)), paint);

  Path _heart(double x, double y, double s) => Path()
    ..moveTo(x, y + s * .9)
    ..cubicTo(x - s * 1.5, y - s * .1, x - s * .8, y - s * 1.1, x, y - s * .35)
    ..cubicTo(x + s * .8, y - s * 1.1, x + s * 1.5, y - s * .1, x, y + s * .9)
    ..close();

  void _cloud(double x, double y, double s, [double a = .85]) {
    final paint = _p(0xFFFFFF, a);
    c.drawPath(
        Path()
          ..addOval(Rect.fromCenter(center: Offset(x - s * .7, y), width: s * 1.2, height: s * .8))
          ..addOval(Rect.fromCenter(center: Offset(x, y - s * .25), width: s * 1.4, height: s * 1.1))
          ..addOval(Rect.fromCenter(center: Offset(x + s * .8, y), width: s * 1.3, height: s * .8)),
        paint);
  }

  void _petal(double x, double y, double angle, double len, double width, Paint paint) {
    c.save();
    c.translate(x, y);
    c.rotate(angle);
    c.drawPath(
        Path()
          ..moveTo(0, 0)
          ..cubicTo(-width, -len * .45, -width * .5, -len * .85, 0, -len)
          ..cubicTo(width * .5, -len * .85, width, -len * .45, 0, 0)
          ..close(),
        paint);
    c.restore();
  }

  void draw(BoardScene s) => switch (s) {
        BoardScene.sunrise => _sunrise(),
        BoardScene.lighthouse => _lighthouse(),
        BoardScene.balloons => _balloons(),
        BoardScene.summit => _summit(),
        BoardScene.hearts => _hearts(),
        BoardScene.sprout => _sprout(),
        BoardScene.lanterns => _lanterns(),
        BoardScene.meditation => _meditation(),
        BoardScene.skyline => _skyline(),
        BoardScene.wealth => _wealth(),
        BoardScene.home => _home(),
        BoardScene.car => _car(),
        BoardScene.beach => _beach(),
        BoardScene.lotus => _lotus(),
        BoardScene.books => _books(),
      };

  void _sunrise() {
    _sky([0x3B2A5C, 0xB6557B, 0xF6A56B, 0xFFE0A3]);
    final y = h * .5;
    for (var i = 0; i < 14; i++) {
      final a = math.pi + math.pi * i / 13;
      c.drawLine(Offset(cx + math.cos(a) * 20, y + math.sin(a) * 20),
          Offset(cx + math.cos(a) * 34, y + math.sin(a) * 34), _line(0xFFF3CF, .9, .45));
    }
    _sun(cx, y, 14);
    _hill(h * .55, 3, 0x8A4668, phase: .4);
    _hill(h * .66, 4, 0x5E3158, phase: 2);
    _hill(h * .8, 3, 0x361F3F, phase: 4);
  }

  void _lighthouse() {
    _sky([0x122547, 0x2F5D86, 0xE8A97A]);
    _stars(26, below: .35);
    final base = h * .66, top = h * .2;
    final x = cx + 8;
    _poly([x, top + 5, 0, top - 8, 0, top + 20], _p(0xFFEFB0, .35));
    _poly([x, top + 5, w, top, w, top + 16], _p(0xFFEFB0, .22));
    _poly([x - 5, top + 9, x + 5, top + 9, x + 8, base, x - 8, base], _p(0xF7F1E5));
    final hh = base - top - 9;
    for (final t in [.15, .5, .82]) {
      final y1 = top + 9 + hh * t, y2 = y1 + hh * .16;
      double half(double y) => 5 + 3 * (y - top - 9) / hh;
      _poly([x - half(y1), y1, x + half(y1), y1, x + half(y2), y2, x - half(y2), y2], _p(0xC4483E));
    }
    _rr(x - 4.5, top + 1, 9, 8, 1, _p(0xFFE48A));
    _glow(x, top + 5, 16, 0xFFE9A8, .8);
    _poly([x - 6, top + 1, x + 6, top + 1, x, top - 5], _p(0x8E2F2A));
    _hill(base, 1.5, 0x3A3340, waves: 2.2);
    _hill(h * .74, 1.6, 0x1E4F73, waves: 4);
    _hill(h * .84, 1.4, 0x153B5A, waves: 5, phase: 2);
  }

  void _balloon(double x, double y, double r, int a, int b) {
    final rect = Rect.fromCenter(center: Offset(x, y), width: r * 2, height: r * 2.15);
    c.drawLine(Offset(x - r * .5, y + r * .85), Offset(x - r * .2, y + r * 1.75), _line(0x5A4636, r * .05));
    c.drawLine(Offset(x + r * .5, y + r * .85), Offset(x + r * .2, y + r * 1.75), _line(0x5A4636, r * .05));
    c.drawOval(rect, _p(a));
    c.drawOval(Rect.fromCenter(center: Offset(x, y), width: r * 1.2, height: r * 2.15), _p(b));
    c.drawOval(Rect.fromCenter(center: Offset(x, y), width: r * .45, height: r * 2.15), _p(a));
    _rr(x - r * .25, y + r * 1.7, r * .5, r * .4, r * .08, _p(0x8A5A34));
  }

  void _balloons() {
    _sky([0x6FB7DE, 0xBFE3EE, 0xFFE9C9]);
    _cloud(w * .2, h * .16, 8);
    _cloud(w * .85, h * .46, 7, .7);
    _hill(h * .7, 4, 0x8DBB8A, phase: 1);
    _hill(h * .8, 4, 0x5C9A72, phase: 3);
    _balloon(cx - 6, h * .3, 14, 0xE4573D, 0xF6B53C);
    _balloon(cx + 26, h * .24, 7.5, 0x4C5FA8, 0xF2D27A);
    _balloon(cx - 32, h * .5, 6, 0x9C4F96, 0xF3A6B8);
  }

  void _summit() {
    _sky([0x1C3C6E, 0x5F93C4, 0xF8D6A8]);
    _sun(cx + 24, h * .22, 6);
    final p = h * .17, b = h * .82;
    _poly([cx - 72, b, cx - 34, h * .42, cx + 4, b], _p(0x7D93B5));
    _poly([cx, b, cx + 42, h * .38, cx + 84, b], _p(0x6A82A8));
    _poly([cx - 48, b, cx, p, cx + 48, b], _p(0x3E5478));
    _poly([cx, p, cx + 48, b, cx + 8, b], _p(0x2F4262));
    _poly([cx, p, cx - 13, p + (b - p) * .27, cx - 6, p + (b - p) * .22, cx - 1, p + (b - p) * .3, cx + 5,
      p + (b - p) * .21, cx + 13, p + (b - p) * .27], _p(0xFFFFFF));
    c.drawLine(Offset(cx, p), Offset(cx, p - 12), _line(0xF8F3E6, 1));
    _poly([cx, p - 12, cx + 10, p - 9, cx, p - 5.5], _p(0xE0A92E));
    _hill(h * .8, 3, 0x20304B, phase: 1);
  }

  void _hearts() {
    _sky([0x5B2148, 0xC0567E, 0xF8B7A5]);
    final rnd = math.Random(3);
    for (var i = 0; i < 16; i++) {
      final s = 1.5 + rnd.nextDouble() * 3;
      c.drawPath(_heart(rnd.nextDouble() * w, rnd.nextDouble() * h * .8, s), _p(0xFFFFFF, .12 + rnd.nextDouble() * .2));
    }
    _glow(cx, cy, 46, 0xFFE2C4, .5);
    c.drawPath(_heart(cx + 11, cy - 3, 17), _p(0xF7D27C));
    c.drawPath(_heart(cx - 9, cy + 3, 19), _p(0xD9315C));
    c.drawPath(_heart(cx - 9, cy + 3, 19), _line(0xFFFFFF, .8, .5));
    c.drawOval(Rect.fromCenter(center: Offset(cx - 19, cy - 5), width: 6, height: 4), _p(0xFFFFFF, .4));
  }

  void _sprout() {
    _sky([0x9ED6C3, 0xDDF0C8, 0xFFF3C4]);
    _sun(cx, h * .26, 10, 0xFFE596);
    final g = h * .68;
    _hill(g, 2, 0x7A5638, waves: 1);
    _hill(g + 9, 2, 0x5C3E27, waves: 1.6, phase: 1);
    c.drawPath(Path()..moveTo(cx, g + 1)..quadraticBezierTo(cx - 3, g - 16, cx, g - 32), _line(0x3E8E4E, 2.2));
    _petal(cx, g - 16, -1.0, 24, 9, _p(0x4DAA5B));
    _petal(cx, g - 20, .95, 26, 10, _p(0x68C06C));
    _petal(cx, g - 31, -.15, 13, 5, _p(0x8BD47F));
    for (final dx in [-34.0, 32.0]) {
      _petal(cx + dx, g + 1, -.6, 9, 3.5, _p(0x4DAA5B));
      _petal(cx + dx, g + 1, .6, 9, 3.5, _p(0x68C06C));
    }
  }

  void _lanterns() {
    _sky([0x0D1536, 0x2C2A63, 0x8E4E78]);
    _stars(34);
    void lantern(double x, double y, double s) {
      _glow(x, y, s * 2.4, 0xFFB347, .6);
      final body = Path()
        ..moveTo(x - s * .55, y - s * .7)
        ..quadraticBezierTo(x, y - s * 1.05, x + s * .55, y - s * .7)
        ..lineTo(x + s * .42, y + s * .7)
        ..lineTo(x - s * .42, y + s * .7)
        ..close();
      c.drawPath(
          body,
          Paint()
            ..shader = ui.Gradient.linear(Offset(x, y - s), Offset(x, y + s * .7),
                const [Color(0xFFE8743B), Color(0xFFFFE08A)]));
    }

    lantern(cx - 4, h * .34, 13);
    lantern(cx + 25, h * .22, 8);
    lantern(cx - 30, h * .2, 7);
    lantern(cx + 34, h * .5, 5.5);
    lantern(cx - 33, h * .52, 5);
    lantern(cx + 10, h * .1, 4);
    _hill(h * .74, 3, 0x17183A, phase: 2);
    _hill(h * .85, 2, 0x0C0E26, phase: .5);
  }

  void _meditation() {
    _sky([0xF6B98B, 0xFAD9AE, 0xFDF0D2]);
    _sun(cx, h * .38, 25, 0xFFF6DC);
    _hill(h * .66, 2, 0x8FB3A0, phase: 1);
    _hill(h * .72, 1.5, 0x5E8F80, phase: 2);
    final y = h * .68;
    const body = 0x3C3557;
    c.drawCircle(Offset(cx, y - 37), 5.4, _p(body));
    c.drawCircle(Offset(cx, y - 43), 2.4, _p(body));
    c.drawPath(
        Path()
          ..moveTo(cx - 9, y - 28)
          ..quadraticBezierTo(cx, y - 33, cx + 9, y - 28)
          ..lineTo(cx + 6.5, y - 8)
          ..lineTo(cx - 6.5, y - 8)
          ..close(),
        _p(body));
    final arm = _line(body, 3.6);
    c.drawPath(Path()..moveTo(cx - 8, y - 27)..quadraticBezierTo(cx - 17, y - 17, cx - 19, y - 7), arm);
    c.drawPath(Path()..moveTo(cx + 8, y - 27)..quadraticBezierTo(cx + 17, y - 17, cx + 19, y - 7), arm);
    c.drawPath(
        Path()
          ..moveTo(cx - 25, y - 2)
          ..quadraticBezierTo(cx - 12, y - 14, cx, y - 9)
          ..quadraticBezierTo(cx + 12, y - 14, cx + 25, y - 2)
          ..quadraticBezierTo(cx, y + 5, cx - 25, y - 2)
          ..close(),
        _p(body));
  }

  void _skyline() {
    _sky([0x14254C, 0x4F5F9B, 0xF0A779]);
    _sun(cx + 16, h * .34, 9, 0xFFE2B0);
    final rnd = math.Random(11);
    for (var x = -4.0; x < w; x += 13) {
      final t = h * (.36 + rnd.nextDouble() * .18);
      c.drawRect(Rect.fromLTWH(x, t, 11, h), _p(0x4A4F86, .75));
    }
    void tower(double x, double t, double ww, int color) {
      c.drawRect(Rect.fromLTWH(x, t, ww, h - t), _p(color));
      for (var yy = t + 4; yy < h; yy += 5.5) {
        for (var xx = x + 2.2; xx < x + ww - 2; xx += 4) {
          if (rnd.nextDouble() > .35) c.drawRect(Rect.fromLTWH(xx, yy, 1.8, 2.6), _p(0xFFE39A, .9));
        }
      }
    }

    tower(cx - 40, h * .4, 15, 0x232C55);
    tower(cx + 24, h * .34, 17, 0x202850);
    tower(cx - 21, h * .27, 17, 0x1B2247);
    tower(cx + 1, h * .15, 18, 0x151B3B);
    c.drawLine(Offset(cx + 10, h * .15), Offset(cx + 10, h * .06), _line(0x151B3B, 1.2));
  }

  void _wealth() {
    _sky([0x0F3D3A, 0x1F6B5C, 0xE3C878]);
    _glow(cx, cy, 55, 0xFFE9A8, .45);
    final base = h * .66;
    const counts = [3, 5, 7, 9];
    for (final (i, n) in counts.indexed) {
      final x = cx - 31 + i * 20.5;
      for (var k = 0; k < n; k++) {
        final y = base - k * 4.2;
        c.drawOval(Rect.fromCenter(center: Offset(x, y + 1.9), width: 17, height: 6), _p(0xA87B1E));
        c.drawOval(Rect.fromCenter(center: Offset(x, y), width: 17, height: 6), _p(0xF0C24B));
        c.drawOval(Rect.fromCenter(center: Offset(x, y), width: 11, height: 3.4), _line(0xC7962B, .7));
      }
    }
    c.drawPath(
        Path()
          ..moveTo(cx - 34, base - 22)
          ..lineTo(cx - 12, base - 32)
          ..lineTo(cx + 6, base - 38)
          ..lineTo(cx + 32, base - 52),
        _line(0xFFFFFF, 1.8));
    _poly([cx + 38, base - 55, cx + 29, base - 55.5, cx + 33.5, base - 47.5], _p(0xFFFFFF));
    _hill(base + 5, .5, 0x0C2F2D, waves: 1);
  }

  void _home() {
    _sky([0x7CC0E4, 0xCDE8EE, 0xFFF0CF]);
    _sun(w * .16, h * .16, 6, 0xFFE9A3);
    _cloud(w * .8, h * .15, 7);
    final g = h * .66;
    _hill(g - 4, 3, 0x9CCB8B, phase: 1);
    for (final dx in [-38.0, 38.0]) {
      c.drawLine(Offset(cx + dx, g), Offset(cx + dx, g - 14), _line(0x7A5638, 2.4));
      c.drawCircle(Offset(cx + dx, g - 21), 10, _p(0x4C9A5E));
      c.drawCircle(Offset(cx + dx - 3, g - 24), 5, _p(0x68B674));
    }
    c.drawRect(Rect.fromLTRB(cx + 12, g - 40, cx + 18, g - 24), _p(0xA9573F));
    c.drawRect(Rect.fromLTRB(cx - 23, g - 24, cx + 23, g + 1), _p(0xFDF6E8));
    _poly([cx - 29, g - 23, cx, g - 45, cx + 29, g - 23], _p(0xC65A43));
    _rr(cx - 5, g - 15, 10, 16, 1.2, _p(0x7C4A2E));
    c.drawCircle(Offset(cx + 2.8, g - 7), .8, _p(0xF2D27A));
    for (final dx in [-14.0, 14.0]) {
      _rr(cx + dx - 4.5, g - 17, 9, 9, .8, _p(0xFFDf8A));
      c.drawLine(Offset(cx + dx, g - 17), Offset(cx + dx, g - 8), _line(0xFFFFFF, .8));
      c.drawLine(Offset(cx + dx - 4.5, g - 12.5), Offset(cx + dx + 4.5, g - 12.5), _line(0xFFFFFF, .8));
    }
    c.drawCircle(Offset(cx, g - 32), 3, _p(0xFFDF8A));
    _hill(g + 1, 1, 0x6DAE6B);
    _poly([cx - 5, g + 1, cx + 5, g + 1, cx + 14, h, cx - 14, h], _p(0xE8D5AE));
  }

  void _car() {
    _sky([0x35265E, 0xD0627A, 0xFFC98A]);
    _sun(cx, h * .4, 13, 0xFFE8B8);
    _hill(h * .47, 3, 0x7A3F6B, phase: 1);
    _hill(h * .53, 2, 0x4D2C54, phase: 3);
    c.drawRect(Rect.fromLTWH(0, h * .62, w, h), _p(0x2B2738));
    for (var x = -6.0; x < w; x += 18) {
      _rr(x, h * .76, 10, 1.6, .8, _p(0xF8E7B0, .8));
    }
    final y = h * .64;
    c.drawOval(Rect.fromCenter(center: Offset(cx, y + 3), width: 66, height: 5), _p(0x000000, .35));
    c.drawPath(
        Path()
          ..moveTo(cx - 19, y - 12)
          ..quadraticBezierTo(cx - 12, y - 25, cx - 2, y - 25)
          ..quadraticBezierTo(cx + 13, y - 25, cx + 21, y - 12)
          ..close(),
        _p(0xC8952B));
    _poly([cx - 15, y - 13, cx - 9, y - 22, cx, y - 22, cx, y - 13], _p(0xD8ECF5));
    _poly([cx + 2.5, y - 13, cx + 2.5, y - 22, cx + 9, y - 20.5, cx + 16, y - 13], _p(0xBBD9E8));
    c.drawPath(
        Path()
          ..moveTo(cx - 33, y - 1)
          ..quadraticBezierTo(cx - 34, y - 11, cx - 24, y - 13)
          ..lineTo(cx + 20, y - 13)
          ..quadraticBezierTo(cx + 34, y - 11, cx + 34, y - 1)
          ..close(),
        _p(0xE8B53F));
    c.drawOval(Rect.fromCenter(center: Offset(cx + 31.5, y - 7), width: 4, height: 3), _p(0xFFFBE0));
    for (final dx in [-19.0, 20.0]) {
      c.drawCircle(Offset(cx + dx, y - 1), 6.4, _p(0x17141F));
      c.drawCircle(Offset(cx + dx, y - 1), 3, _p(0xC9CBD6));
    }
  }

  void _beach() {
    _sky([0x3FA9D8, 0xA6E0EA, 0xFFEBC2]);
    _sun(w * .24, h * .2, 8, 0xFFF0B5);
    c.drawRect(Rect.fromLTWH(0, h * .48, w, h), _p(0x2E9DB6));
    for (var i = 0; i < 5; i++) {
      c.drawLine(Offset(w * (.1 + i * .19), h * (.52 + (i % 3) * .035)),
          Offset(w * (.1 + i * .19) + 9, h * (.52 + (i % 3) * .035)), _line(0xFFFFFF, .7, .6));
    }
    _poly([cx - 34, h * .48, cx - 16, h * .48, cx - 20, h * .52, cx - 31, h * .52], _p(0xFFFFFF));
    _poly([cx - 26, h * .47, cx - 26, h * .33, cx - 15, h * .46], _p(0xF26B4E));
    _hill(h * .66, 3, 0xF3D9A4, phase: 2.6);
    final bx = cx + 20, by = h * .7, tx = cx + 11, ty = h * .28;
    c.drawPath(Path()..moveTo(bx, by)..quadraticBezierTo(bx + 1, h * .45, tx, ty), _line(0x8A5F3B, 3));
    for (final a in [-2.1, -1.4, -.5, .5, 1.3, 2.0]) {
      _petal(tx, ty, a, 23, 4.2, _p(a.abs() > 1 ? 0x2E8B57 : 0x43A66B));
    }
    c.drawCircle(Offset(tx - 1.5, ty + 2.5), 1.9, _p(0x5B3A22));
    c.drawCircle(Offset(tx + 2, ty + 3), 1.9, _p(0x6E4729));
  }

  void _lotus() {
    _sky([0x2B1E54, 0x7A4E93, 0xF2B8B5]);
    _glow(cx, h * .38, 50, 0xFFE7C0, .7);
    for (final r in [22.0, 30.0, 38.0]) {
      c.drawCircle(Offset(cx, h * .4), r, _line(0xF2D27A, .5, .55));
    }
    final y = h * .6;
    for (final (a, col) in [(-1.25, 0xD8709C), (1.25, 0xD8709C), (-.85, 0xE488AC), (.85, 0xE488AC), (-.42, 0xF0A5BF),
      (.42, 0xF0A5BF), (0.0, 0xFBCBD6)]) {
      _petal(cx, y, a, 34 - a.abs() * 4, 10, _p(col));
      _petal(cx, y, a, 34 - a.abs() * 4, 10, _line(0xFFFFFF, .4, .5));
    }
    c.drawRect(Rect.fromLTWH(0, y + 1, w, h), _p(0x35275F));
    c.drawOval(Rect.fromCenter(center: Offset(cx, y + 2), width: 58, height: 7), _p(0x3F8F74));
    for (final (i, ww) in [74.0, 90.0].indexed) {
      c.drawOval(Rect.fromCenter(center: Offset(cx, y + 3), width: ww, height: 11 + i * 5), _line(0xFFFFFF, .5, .3));
    }
  }

  void _books() {
    _sky([0x243B53, 0x486581, 0xF0D9B5]);
    _glow(cx, h * .3, 48, 0xFFE9B8, .55);
    final b = h * .66;
    var y = b;
    for (final (ww, dx, col) in [(58.0, 0.0, 0x9C3D3D), (50.0, 3.0, 0xD9A441), (54.0, -3.0, 0x2F6F73)]) {
      y -= 8.5;
      _rr(cx - ww / 2 + dx, y, ww, 8, 1.4, _p(col));
      c.drawRect(Rect.fromLTWH(cx - ww / 2 + dx + 5, y + 1.6, ww - 6, 4.8), _p(0xFBF3E0));
      c.drawRect(Rect.fromLTWH(cx - ww / 2 + dx + 5, y + 1.6, 3, 4.8), _p(col));
    }
    // Graduation cap
    _poly([cx - 13, y - 11, cx + 13, y - 11, cx + 11, y - .5, cx - 11, y - .5], _p(0x151B3B));
    _poly([cx - 25, y - 14, cx, y - 24, cx + 25, y - 14, cx, y - 4.5], _p(0x1F2850));
    c.drawPath(Path()..moveTo(cx, y - 14)..lineTo(cx + 19, y - 11)..lineTo(cx + 19, y - 2), _line(0xE8B53F, 1.1));
    c.drawCircle(Offset(cx + 19, y - 1), 1.9, _p(0xE8B53F));
    c.drawRect(Rect.fromLTWH(0, b, w, h), _p(0x6B4A33));
    c.drawRect(Rect.fromLTWH(0, b, w, 1.6), _p(0x8A6246));
  }
}
