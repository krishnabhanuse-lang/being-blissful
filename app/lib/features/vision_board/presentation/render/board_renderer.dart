import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../domain/affirmations.dart';
import '../../domain/vision_board.dart';
import 'scene_art.dart';

/// Colours of one board style.
class BoardColors {
  const BoardColors(this.top, this.bottom, this.card, this.text, this.soft, this.accent);
  final Color top, bottom, card, text, soft, accent;

  static BoardColors of(BoardPalette p) => switch (p) {
        BoardPalette.midnightGold => const BoardColors(Color(0xFF0B1426), Color(0xFF1B2745), Color(0xFF16213A),
            Color(0xFFF8F3E6), Color(0xFFB9BBC6), Color(0xFFE3BE55)),
        BoardPalette.ivoryGold => const BoardColors(Color(0xFFFDFAF1), Color(0xFFF3E8CD), Color(0xFFFFFFFF),
            Color(0xFF2B2417), Color(0xFF6F6550), Color(0xFF94700F)),
        BoardPalette.roseBlush => const BoardColors(Color(0xFFFFF4F3), Color(0xFFF7D5D8), Color(0xFFFFFFFF),
            Color(0xFF47202E), Color(0xFF7E5562), Color(0xFFAF3B5E)),
        BoardPalette.emerald => const BoardColors(Color(0xFF08302A), Color(0xFF11513F), Color(0xFF0D3F34),
            Color(0xFFF4F7EA), Color(0xFFB4CDBE), Color(0xFFE6C566)),
        BoardPalette.ocean => const BoardColors(Color(0xFFF1FAFD), Color(0xFFC5E4EE), Color(0xFFFFFFFF),
            Color(0xFF0F2F45), Color(0xFF45657A), Color(0xFF0D6C90)),
        BoardPalette.lavender => const BoardColors(Color(0xFFF8F4FE), Color(0xFFDDD0F2), Color(0xFFFFFFFF),
            Color(0xFF2F2148), Color(0xFF62557E), Color(0xFF6D43A8)),
      };
}

/// One finished page: its size and how to paint it.
class BoardPage {
  const BoardPage(this.size, this.paint);
  final Size size;
  final void Function(Canvas canvas) paint;
}

/// Draws the board, affirmations and action plan. The same code paints the
/// on-screen preview and the downloaded files, so they always match.
class BoardRenderer {
  BoardRenderer(this.board, this.photos);
  final VisionBoard board;

  /// Decoded photos by path. Missing ones fall back to the built-in picture.
  final Map<String, ui.Image> photos;

  /// A4 at 150 dpi.
  static const a4 = Size(1240, 1754);

  /// Tall phone screen.
  static const phone = Size(1080, 2340);

  static final _short = DateFormat('d MMM yyyy');
  static String range(DateTime a, DateTime b) => '${_short.format(a)}  –  ${_short.format(b)}';

  late final BoardColors _c = BoardColors.of(board.palette);

  /// Loads every font the pages use. Never fails: a missing font falls back to the phone's own.
  static Future<void> loadFonts() async {
    for (final w in [FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w700]) {
      GoogleFonts.inter(fontWeight: w);
    }
    GoogleFonts.playfairDisplay(fontWeight: FontWeight.w700);
    GoogleFonts.playfairDisplay(fontWeight: FontWeight.w500, fontStyle: FontStyle.italic);
    try {
      await GoogleFonts.pendingFonts();
    } catch (_) {}
  }

  // ───────── Text helpers ─────────
  TextStyle _serif(double size, Color color, {FontWeight weight = FontWeight.w700, FontStyle? style, double height = 1.15}) =>
      GoogleFonts.playfairDisplay(fontSize: size, color: color, fontWeight: weight, fontStyle: style, height: height);
  TextStyle _sans(double size, Color color, {FontWeight weight = FontWeight.w400, double spacing = 0, double height = 1.35}) =>
      GoogleFonts.inter(fontSize: size, color: color, fontWeight: weight, letterSpacing: spacing, height: height);

  static TextPainter _text(String s, TextStyle style, double width, {int? lines, TextAlign align = TextAlign.left}) =>
      TextPainter(
        text: TextSpan(text: s, style: style),
        textDirection: ui.TextDirection.ltr,
        textAlign: align,
        maxLines: lines,
        ellipsis: lines == null ? null : '…',
      )..layout(minWidth: align == TextAlign.left ? 0 : width, maxWidth: width);

  /// Largest size between [max] and [min] at which the text fits the box.
  static TextPainter _fit(String s, TextStyle Function(double) style, double width,
      {required double max, required double min, required int lines, double? height, TextAlign align = TextAlign.left}) {
    for (var size = max; size > min; size -= math.max(1, max * .04)) {
      final t = _text(s, style(size), width, lines: lines, align: align);
      if (!t.didExceedMaxLines && (height == null || t.height <= height)) return t;
    }
    // Still too long: keep only the lines that fit.
    var n = lines;
    var t = _text(s, style(min), width, lines: n, align: align);
    while (height != null && t.height > height && n > 1) {
      t = _text(s, style(min), width, lines: --n, align: align);
    }
    return t;
  }

  void _background(Canvas canvas, Size size) {
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, Offset(size.width * .3, size.height), [_c.top, _c.bottom]));
    // Thin double frame
    final f = size.width * .022;
    for (final (inset, w) in [(f, 2.5), (f + 8, 1.0)]) {
      canvas.drawRRect(
          RRect.fromRectAndRadius((Offset.zero & size).deflate(inset), const Radius.circular(18)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w
            ..color = _c.accent.withValues(alpha: .65));
    }
  }

  static void _cover(Canvas canvas, ui.Image img, Rect dst) {
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    final scale = math.max(dst.width / iw, dst.height / ih);
    final sw = dst.width / scale, sh = dst.height / scale;
    // Portraits: keep a little more of the top, where faces are.
    final src = Rect.fromLTWH((iw - sw) / 2, (ih - sh) * (ih > iw ? .35 : .5), sw, sh);
    canvas.drawImageRect(img, src, dst, Paint()..filterQuality = FilterQuality.high);
  }

  // ───────── Board ─────────
  BoardPage boardPage([Size size = a4]) => BoardPage(size, (canvas) => _paintBoard(canvas, size));

  List<_Tile> get _tiles {
    final goals = [
      for (final g in board.goals)
        _Tile(goal: g, image: g.photoPath == null ? null : photos[g.photoPath]),
    ];
    final extras = [
      for (final p in board.extraPhotoPaths)
        if (photos[p] != null) _Tile(image: photos[p]),
    ];
    if (extras.isEmpty || goals.isEmpty) return [...goals, ...extras];
    // Spread the inspiration photos between the goals.
    final out = <_Tile>[];
    final every = goals.length / extras.length;
    var next = 0;
    for (final (i, g) in goals.indexed) {
      out.add(g);
      while (next < extras.length && i + 1 >= every * (next + 1) - 1e-6) {
        out.add(extras[next++]);
      }
    }
    return out..addAll(extras.skip(next));
  }

  void _paintBoard(Canvas canvas, Size size) {
    _background(canvas, size);
    final w = size.width, h = size.height;
    final isPhone = h / w > 1.8;
    final m = w * .055;
    // Phones show the clock at the top of a wallpaper and buttons at the bottom.
    final top = isPhone ? h * .13 : m * 1.05;
    final bottom = isPhone ? h * .06 : m * .95;

    // Header
    final hero = photos[board.heroPhotoPath];
    final heroSize = hero == null ? 0.0 : w * .19;
    final textW = w - m * 2 - (hero == null ? 0 : heroSize + w * .035);
    final centred = hero == null;
    final align = centred ? TextAlign.center : TextAlign.left;
    final tx = m + (hero == null ? 0 : heroSize + w * .035);
    final kicker = _text(
        board.clientName.trim().isEmpty ? 'MY VISION BOARD' : '${board.clientName.trim().toUpperCase()}’S VISION BOARD',
        _sans(w * .0185, _c.accent, weight: FontWeight.w600, spacing: w * .0032),
        textW,
        lines: 1,
        align: align);
    final title = _fit(board.themeName.trim(), (s) => _serif(s, _c.text), textW,
        max: w * .066, min: w * .036, lines: 2, align: align);
    final dates = _text(range(board.startDate, board.deadline),
        _sans(w * .0195, _c.soft, weight: FontWeight.w500), textW, lines: 1, align: align);
    final textH = kicker.height + title.height + dates.height + w * .02;
    final headH = math.max(textH, heroSize);
    var y = top + (headH - textH) / 2;
    kicker.paint(canvas, Offset(tx, y));
    y += kicker.height + w * .008;
    title.paint(canvas, Offset(tx, y));
    y += title.height + w * .012;
    dates.paint(canvas, Offset(tx, y));
    if (hero != null) {
      final r = Rect.fromLTWH(m, top + (headH - heroSize) / 2, heroSize, heroSize);
      canvas.save();
      canvas.clipPath(Path()..addOval(r));
      _cover(canvas, hero, r);
      canvas.restore();
      canvas.drawOval(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * .005
            ..color = _c.accent);
    }

    // Footer
    final brand = _text('BEING BLISSFUL™', _sans(w * .0125, _c.accent, weight: FontWeight.w600, spacing: w * .002),
        w - m * 2, lines: 1, align: TextAlign.center);
    final quote = _fit(_quote, (s) => _serif(s, _c.text, weight: FontWeight.w500, style: FontStyle.italic, height: 1.3),
        w - m * 3, max: w * .025, min: w * .018, lines: 3, align: TextAlign.center);
    final brandY = h - bottom - brand.height;
    final quoteY = brandY - w * .012 - quote.height;
    quote.paint(canvas, Offset(m * 1.5, quoteY));
    brand.paint(canvas, Offset(m, brandY));

    final area = Rect.fromLTRB(m, top + headH + w * .026, w - m, quoteY - w * .02);
    _paintTiles(canvas, area, w);
  }

  String get _quote {
    if (board.declaration?.trim().isNotEmpty ?? false) return '“${board.declaration!.trim()}”';
    return '“I take one step every day, and I am grateful for the life I am creating.”';
  }

  /// Splits [n] tiles into rows of similar size for a box with this shape.
  @visibleForTesting
  static List<int> rowsFor(int n, double aspect) {
    if (n <= 0) return const [];
    var best = 1;
    var bestScore = double.infinity;
    for (var rows = 1; rows <= n; rows++) {
      final tileAspect = aspect * rows / (n / rows);
      final score = (math.log(tileAspect / 1.12)).abs() + (n % rows == 0 ? 0 : .06);
      if (score < bestScore) {
        bestScore = score;
        best = rows;
      }
    }
    final base = n ~/ best, extra = n % best;
    // Fuller rows alternate with wider ones.
    return [for (var i = 0; i < best; i++) base + ((i + 1) * extra ~/ best - i * extra ~/ best)];
  }

  void _paintTiles(Canvas canvas, Rect area, double w) {
    final tiles = _tiles;
    if (tiles.isEmpty) return;
    final scrap = board.layout == BoardLayout.scrapbook;
    final gap = w * (scrap ? .02 : .014);
    final rows = rowsFor(tiles.length, area.width / area.height);
    final rowH = (area.height - gap * (rows.length - 1)) / rows.length;
    var i = 0;
    for (final (r, count) in rows.indexed) {
      final weights = [
        for (var k = 0; k < count; k++) scrap || count == 1 ? 1.0 : ((r + k).isEven ? 1.16 : .92),
      ];
      final unit = (area.width - gap * (count - 1)) / weights.reduce((a, b) => a + b);
      var x = area.left;
      for (var k = 0; k < count; k++) {
        final rect = Rect.fromLTWH(x, area.top + r * (rowH + gap), unit * weights[k], rowH);
        scrap ? _polaroid(canvas, rect, tiles[i], i, w) : _galleryTile(canvas, rect, tiles[i], w);
        x += rect.width + gap;
        i++;
      }
    }
  }

  void _picture(Canvas canvas, Rect r, _Tile t) =>
      t.image != null ? _cover(canvas, t.image!, r) : SceneArt.paint(canvas, r, board.pictureOf(t.goal!));

  void _galleryTile(Canvas canvas, Rect r, _Tile t, double w) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(w * .016));
    canvas.save();
    canvas.clipRRect(rr);
    _picture(canvas, r, t);
    if (t.goal case final g?) {
      final pad = math.min(w * .018, r.width * .07);
      final tw = r.width - pad * 2;
      final date = _text('by ${_short.format(g.deadline)}', _sans(w * .0145, const Color(0xFFF3DFA6), weight: FontWeight.w500), tw, lines: 1);
      final title = _fit(g.title, (s) => _serif(s, Colors.white, height: 1.18), tw,
          max: math.min(w * .0255, r.height * .105), min: w * .0155, lines: 3, height: r.height * .36);
      final area = _text(g.area.label.toUpperCase(),
          _sans(w * .0118, const Color(0xFFF2D27A), weight: FontWeight.w700, spacing: w * .0012), tw, lines: 1);
      final textH = area.height + title.height + date.height + w * .008;
      final start = r.bottom - pad - textH;
      canvas.drawRect(
          Rect.fromLTRB(r.left, start - r.height * .16, r.right, r.bottom),
          Paint()
            ..shader = ui.Gradient.linear(Offset(0, start - r.height * .16), Offset(0, start + textH * .4),
                const [Color(0x00080E1C), Color(0xCC080E1C)]));
      var y = start;
      for (final (p, after) in [(area, w * .003), (title, w * .005), (date, 0.0)]) {
        p.paint(canvas, Offset(r.left + pad, y));
        y += p.height + after;
      }
    }
    canvas.restore();
    canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * .002
          ..color = _c.accent.withValues(alpha: .8));
  }

  void _polaroid(Canvas canvas, Rect cell, _Tile t, int i, double w) {
    const tilts = [-.030, .022, -.014, .033, .012, -.024];
    canvas.save();
    canvas.translate(cell.center.dx, cell.center.dy);
    canvas.rotate(tilts[i % tilts.length]);
    final r = Rect.fromCenter(center: Offset.zero, width: cell.width * .95, height: cell.height * .95);
    canvas.drawRect(r.shift(Offset(w * .003, w * .005)),
        Paint()
          ..color = const Color(0x55000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * .006));
    canvas.drawRect(r, Paint()..color = const Color(0xFFFFFDF7));
    final pad = w * .011;
    final tw = r.width - pad * 2;
    var capH = 0.0;
    if (t.goal case final g?) {
      final title = _fit(g.title, (s) => _serif(s, const Color(0xFF2B2417), height: 1.15), tw,
          max: math.min(w * .025, r.height * .1), min: w * .0155, lines: 2, height: r.height * .26, align: TextAlign.center);
      final date = _text('${g.area.label} · ${_short.format(g.deadline)}',
          _sans(w * .0122, const Color(0xFF7A5A12), weight: FontWeight.w600), tw, lines: 1, align: TextAlign.center);
      capH = title.height + date.height + w * .012;
      title.paint(canvas, Offset(r.left + pad, r.bottom - capH));
      date.paint(canvas, Offset(r.left + pad, r.bottom - capH + title.height + w * .003));
    }
    final pic = Rect.fromLTRB(r.left + pad, r.top + pad, r.right - pad, r.bottom - (capH == 0 ? pad : capH + w * .006));
    canvas.save();
    canvas.clipRect(pic);
    _picture(canvas, pic, t);
    canvas.restore();
    // Washi tape
    canvas.drawRect(Rect.fromCenter(center: Offset(0, r.top), width: w * .07, height: w * .02),
        Paint()..color = _c.accent.withValues(alpha: .6));
    canvas.restore();
  }

  // ───────── Affirmations and plan (flowing pages) ─────────
  static const _margin = 100.0;
  static double get _flowW => a4.width - _margin * 2;

  _Block _para(String s, TextStyle style, {double before = 0, double indent = 0, TextAlign align = TextAlign.left}) {
    final t = _text(s, style, _flowW - indent, align: align);
    return _Block(before + t.height, (c, y) => t.paint(c, Offset(_margin + indent, y + before)));
  }

  _Block _heading(String title, String sub) {
    final a = _text(title, _serif(58, _c.text), _flowW, align: TextAlign.center, lines: 2);
    final b = _text(sub, _sans(23, _c.soft, weight: FontWeight.w500), _flowW, align: TextAlign.center, lines: 2);
    return _Block(a.height + b.height + 62, (c, y) {
      a.paint(c, Offset(_margin, y));
      b.paint(c, Offset(_margin, y + a.height + 10));
      final ly = y + a.height + b.height + 34;
      c.drawLine(Offset(a4.width / 2 - 70, ly), Offset(a4.width / 2 + 70, ly),
          Paint()
            ..color = _c.accent
            ..strokeWidth = 3);
    });
  }

  String get _byline => [
        if (board.clientName.trim().isNotEmpty) board.clientName.trim(),
        board.themeName.trim(),
        range(board.startDate, board.deadline),
      ].join('  ·  ');

  List<_Block> _affirmationBlocks() {
    // A board with many goals has a long text: shrink it to share the first page with the heading.
    final declaration = _fit(Affirmations.forBoard(board),
        (s) => _serif(s, _c.text, weight: FontWeight.w500, style: FontStyle.italic, height: 1.5), _flowW - 84,
        max: 30, min: 15, lines: 80, height: a4.height - _margin - _footer - 330, align: TextAlign.center);
    return [
      _heading('My Affirmations', _byline),
      _Block(declaration.height + 100, (c, y) {
        final box = RRect.fromRectAndRadius(
            Rect.fromLTWH(_margin, y, _flowW, declaration.height + 72), const Radius.circular(22));
        c.drawRRect(box, Paint()..color = _c.card);
        c.drawRRect(
            box,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = _c.accent);
        declaration.paint(c, Offset(_margin + 42, y + 36));
      }),
      for (final g in board.goals) _affirmation(g),
    ];
  }

  _Block _affirmation(VisionGoal g) {
    const pic = 118.0, left = _margin + pic + 28;
    final width = a4.width - _margin - left;
    final area = _text(g.area.label.toUpperCase(), _sans(17, _c.accent, weight: FontWeight.w700, spacing: 1.6), width, lines: 1);
    final body = _text(Affirmations.forGoal(g), _sans(26, _c.text, weight: FontWeight.w500, height: 1.42), width);
    final textH = area.height + 6 + body.height;
    final h = math.max(pic, textH);
    return _Block(h + 34, (c, y) {
      final r = Rect.fromLTWH(_margin, y, pic, pic);
      c.save();
      c.clipRRect(RRect.fromRectAndRadius(r, const Radius.circular(18)));
      _picture(c, r, _Tile(goal: g, image: photos[g.photoPath]));
      c.restore();
      final ty = y + (h - textH) / 2;
      area.paint(c, Offset(left, ty));
      body.paint(c, Offset(left, ty + area.height + 6));
    });
  }

  List<_Block> _planBlocks() => [
        _heading('My Action Plan', _byline),
        for (final g in board.goals) ...[
          // Title, dates and first step stay together on one page.
          _Block.group([
            _para(g.area.label.toUpperCase(), _sans(17, _c.accent, weight: FontWeight.w700, spacing: 1.6), before: 12),
            _para(g.title, _serif(34, _c.text), before: 4),
            _para(range(g.startDate, g.deadline), _sans(21, _c.soft, weight: FontWeight.w500), before: 6),
            if (g.why.trim().isNotEmpty) _para('Why it matters: ${g.why.trim()}', _sans(23, _c.text), before: 8),
            if (g.steps.isNotEmpty) _step(g.steps.first),
          ]),
          for (final s in g.steps.skip(1)) _step(s),
          _Block(26, (c, y) => c.drawLine(Offset(_margin, y + 24), Offset(a4.width - _margin, y + 24),
              Paint()
                ..color = _c.accent.withValues(alpha: .35)
                ..strokeWidth = 1)),
        ],
      ];

  _Block _step(ActionStep s) {
    final t = _text(s.text, _sans(24, _c.text), _flowW - 48);
    return _Block(t.height + 12, (c, y) {
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(_margin, y + 16, 24, 24), const Radius.circular(5));
      c.drawRRect(
          r,
          Paint()
            ..style = s.done ? PaintingStyle.fill : PaintingStyle.stroke
            ..strokeWidth = 2.2
            ..color = _c.accent);
      if (s.done) {
        c.drawPath(
            Path()
              ..moveTo(_margin + 6, y + 28)
              ..lineTo(_margin + 10.5, y + 33)
              ..lineTo(_margin + 18.5, y + 22.5),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..strokeCap = StrokeCap.round
              ..color = _c.top);
      }
      t.paint(c, Offset(_margin + 44, y + 12));
    });
  }

  List<BoardPage> affirmationPages() => _paginate(_affirmationBlocks());
  List<BoardPage> planPages() => _paginate(_planBlocks());

  /// All affirmations on a single page that is as tall as it needs to be (for JPG).
  BoardPage affirmationPoster() => _page(_affirmationBlocks(), fixed: false);

  static const _footer = 110.0;

  List<BoardPage> _paginate(List<_Block> blocks) {
    final pages = <List<_Block>>[[]];
    final room = a4.height - _margin - _footer;
    var used = 0.0;
    for (final b in blocks) {
      if (used + b.height > room && pages.last.isNotEmpty) {
        pages.add([]);
        used = 0;
      }
      pages.last.add(b);
      used += b.height;
    }
    return [for (final p in pages) _page(p)];
  }

  BoardPage _page(List<_Block> blocks, {bool fixed = true}) {
    final content = blocks.fold(0.0, (s, b) => s + b.height);
    final needed = content + _margin + _footer;
    final size = Size(a4.width, fixed ? math.max(a4.height, needed) : math.max(a4.width, needed));
    return BoardPage(size, (canvas) {
      _background(canvas, size);
      var y = _margin;
      for (final b in blocks) {
        b.paint(canvas, y);
        y += b.height;
      }
      _text('BEING BLISSFUL™', _sans(16, _c.accent, weight: FontWeight.w600, spacing: 2.4), _flowW, align: TextAlign.center)
          .paint(canvas, Offset(_margin, size.height - 78));
    });
  }
}

class _Tile {
  const _Tile({this.goal, this.image});
  final VisionGoal? goal;
  final ui.Image? image;
}

class _Block {
  const _Block(this.height, this.paint);
  final double height;
  final void Function(Canvas canvas, double y) paint;

  factory _Block.group(List<_Block> parts) => _Block(parts.fold(0.0, (s, b) => s + b.height), (c, y) {
        for (final b in parts) {
          b.paint(c, y);
          y += b.height;
        }
      });
}

final _fontsProvider = FutureProvider<void>((ref) => BoardRenderer.loadFonts());

/// Shows a [BoardPage] on screen, scaled to the available width.
class BoardPageView extends ConsumerWidget {
  const BoardPageView(this.page, {super.key, this.semanticLabel});
  final BoardPage page;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Semantics(
        label: semanticLabel,
        image: true,
        child: AspectRatio(
          aspectRatio: page.size.aspectRatio,
          child: RepaintBoundary(child: CustomPaint(painter: _PagePainter(page, ref.watch(_fontsProvider).hasValue))),
        ),
      );
}

class _PagePainter extends CustomPainter {
  _PagePainter(this.page, this.fontsReady);
  final BoardPage page;
  final bool fontsReady;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / page.size.width);
    page.paint(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PagePainter old) => old.page != page || old.fontsReady != fontsReady;
}
