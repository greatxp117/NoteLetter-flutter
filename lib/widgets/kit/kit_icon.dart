import 'package:flutter/material.dart';
import 'package:path_parsing/path_parsing.dart';

import '../../theme/tokens.dart';

part 'kit_web_icons.g.dart';

// ── The kit's icons are web's (ADR-309 part 5) ─────────────────────────────
//
// Web draws one family (`src/icons.jsx`): Lucide-style, a 24-unit box, stroke
// 1.75, round caps and joins. This client drew Material's icons in 407 places,
// heavier and of another hand, so the same screen read as a different app (the
// tab bar's Library was a book here and a row of spines there). [KitIcon] is
// [Icon]'s drop-in: it draws web's glyph wherever web has one for the
// [IconData] asked for ([kitWebIconFor]), and Material's only where web has
// none. The glyphs are mirrored, never redrawn: `tool/gen_web_icons.py` writes
// `kit_web_icons.g.dart` from icons.jsx, and a test reads it back.

/// One shape of a web icon, on its 24-unit viewBox.
class KitWebShape {
  final String? d;
  final double cx, cy, r;
  final double x, y, w, h, rx;
  final bool fill;
  final bool stroke;

  const KitWebShape.path(String this.d, {this.fill = false, this.stroke = true})
    : cx = 0,
      cy = 0,
      r = 0,
      x = 0,
      y = 0,
      w = 0,
      h = 0,
      rx = 0;

  const KitWebShape.circle(
    this.cx,
    this.cy,
    this.r, {
    this.fill = false,
    this.stroke = true,
  }) : d = null,
       x = 0,
       y = 0,
       w = 0,
       h = 0,
       rx = -1;

  const KitWebShape.rect(
    this.x,
    this.y,
    this.w,
    this.h, {
    this.rx = 0,
    this.fill = false,
    this.stroke = true,
  }) : d = null,
       cx = 0,
       cy = 0,
       r = -1;

  bool get isCircle => d == null && r >= 0 && rx < 0;
}

/// Web's name for the glyph standing in for [icon], or null where web has no
/// equivalent (then Material's is drawn). Material's filled and outlined
/// spellings of one idea name the same web glyph; a FILLED one asks for it
/// filled ([kitWebIconFilled]).
String? kitWebIconFor(IconData icon) => _webFor[icon];

/// Whether [icon] asks for its web glyph filled (a chosen star).
bool kitWebIconFilled(IconData icon) => _filled.contains(icon);

final Set<IconData> _filled = {Icons.star_rounded, Icons.star};

final Map<IconData, String> _webFor = {
  Icons.add: 'IcoPlus',
  Icons.close: 'IcoX',
  Icons.upload_outlined: 'IcoUpload',
  Icons.check: 'IcoCheck',
  Icons.arrow_forward: 'IcoArrowR',
  Icons.menu_book_outlined: 'IcoLibrary',
  // The Guide's glyph, as web's navigation draws it (2026-12-21).
  Icons.book_outlined: 'IcoBook',
  // A verse: Settings' Scripture row.
  Icons.format_quote: 'IcoQuote',
  Icons.mail_outline: 'IcoMail',
  Icons.mail_outlined: 'IcoLetter',
  Icons.chat_bubble_outline: 'IcoChat',
  Icons.search: 'IcoSearch',
  Icons.open_in_new: 'IcoExternal',
  Icons.play_arrow: 'IcoPlay',
  Icons.play_arrow_outlined: 'IcoPlay',
  Icons.pause: 'IcoPause',
  Icons.visibility_outlined: 'IcoEye',
  Icons.link: 'IcoLink',
  Icons.auto_awesome_outlined: 'IcoSparkle',
  Icons.auto_awesome: 'IcoSparkle',
  Icons.tune: 'IcoSliders',
  Icons.more_horiz: 'IcoMore',
  Icons.notifications_none: 'IcoBell',
  Icons.insert_drive_file_outlined: 'IcoFile',
  Icons.description_outlined: 'IcoFile',
  Icons.article_outlined: 'IcoFile',
  Icons.delete_outline: 'IcoTrash',
  Icons.refresh: 'IcoRetry',
  Icons.replay_10: 'IcoBack15',
  Icons.forward_10: 'IcoFwd15',
  Icons.layers_outlined: 'IcoLayers',
  Icons.headset_outlined: 'IcoHeadset',
  Icons.headphones_outlined: 'IcoHeadset',
  Icons.chevron_right: 'IcoChevR',
  Icons.chevron_left: 'IcoChevL',
  Icons.keyboard_arrow_down: 'IcoChevD',
  Icons.expand_more: 'IcoChevD',
  Icons.timeline_outlined: 'IcoActivity',
  Icons.settings_outlined: 'IcoSettings',
  Icons.schedule_outlined: 'IcoClock',
  Icons.schedule: 'IcoClock',
  Icons.edit_outlined: 'IcoEdit',
  Icons.title: 'IcoText',
  Icons.inbox_outlined: 'IcoInbox',
  Icons.history: 'IcoHistory',
  Icons.help_outline: 'IcoHelp',
  Icons.dark_mode_outlined: 'IcoMoon',
  Icons.light_mode_outlined: 'IcoSun',
  Icons.wb_sunny_outlined: 'IcoSun',
  Icons.desktop_windows_outlined: 'IcoMonitor',
  Icons.brightness_auto_outlined: 'IcoMonitor',
  Icons.call_split: 'IcoSplit',
  Icons.calendar_today_outlined: 'IcoCalendar',
  Icons.event_note_outlined: 'IcoCalendar',
  Icons.view_agenda_outlined: 'IcoRows',
  Icons.grid_view: 'IcoGrid',
  Icons.speed_outlined: 'IcoGauge',
  Icons.speed: 'IcoGauge',
  Icons.restart_alt: 'IcoRestart',
  Icons.menu: 'IcoMenu',
  Icons.logout: 'IcoLogOut',
  Icons.copy_outlined: 'IcoCopy',
  Icons.home_outlined: 'IcoHome',
  Icons.download_outlined: 'IcoDownload',
  Icons.undo: 'IcoUndo',
  Icons.content_cut: 'IcoScissor',
  Icons.open_in_full: 'IcoExpand',
  Icons.close_fullscreen: 'IcoCompress',
  Icons.drag_indicator: 'IcoGrip',
  Icons.remove: 'IcoMinus',
  Icons.star_rounded: 'IcoStar',
  Icons.star_border_rounded: 'IcoStar',
  Icons.star: 'IcoStar',
  Icons.shelves: 'IcoShelf',
  Icons.warning_amber_rounded: 'IcoAlert',
  // §53's sync mark (5.118.0, ADR-311): web's turn and cloud.
  Icons.sync_rounded: 'IcoSync',
  Icons.cloud_outlined: 'IcoCloud',
  Icons.archive_outlined: 'IcoArchive',
  Icons.style_outlined: 'IcoCards',
  Icons.person_outline: 'IcoUser',
};

/// [Icon], drawn in web's hand where web has the glyph (see the file's head).
/// Same arguments, same box: [size] (the [IconTheme]'s when null) square, the
/// glyph centred, [color] (the IconTheme's when null).
class KitIcon extends StatelessWidget {
  final IconData? icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;
  final TextDirection? textDirection;
  final List<Shadow>? shadows;

  const KitIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
    this.textDirection,
    this.shadows,
  });

  @override
  Widget build(BuildContext context) {
    final i = icon;
    final name = i == null ? null : kitWebIconFor(i);
    final shapes = name == null ? null : kitWebIcons[name];
    if (i == null || shapes == null) {
      return Icon(
        icon,
        size: size,
        color: color,
        semanticLabel: semanticLabel,
        textDirection: textDirection,
        shadows: shadows,
      );
    }
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    final c = color ?? theme.color ?? Theme.of(context).colorScheme.onSurface;
    // Laid out as [Icon] lays out: a box of its own size, and the glyph at that
    // size in the middle of whatever a parent makes the box fill.
    final glyph = SizedBox.square(
      dimension: s,
      child: Center(
        child: SizedBox.square(
          dimension: s,
          child: CustomPaint(
            painter: KitWebIconPainter(shapes, c, filled: kitWebIconFilled(i)),
          ),
        ),
      ),
    );
    if (semanticLabel == null) return ExcludeSemantics(child: glyph);
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(child: glyph),
    );
  }
}

/// Paints a web icon's shapes at the box's size: the 24-unit viewBox scaled
/// to fit, stroke 1.75 of those units, round caps and joins (icons.jsx's
/// `Ico`). [filled] fills every shape as well (a chosen star).
class KitWebIconPainter extends CustomPainter {
  final List<KitWebShape> shapes;
  final Color color;
  final bool filled;

  /// The line, in viewBox units: the family's [stroke] unless a part asks for
  /// a heavier one ([KitShelfMark]).
  final double strokeWidth;

  const KitWebIconPainter(
    this.shapes,
    this.color, {
    this.filled = false,
    this.strokeWidth = stroke,
  });

  /// icons.jsx's `strokeWidth`, in viewBox units.
  static const double stroke = 1.75;

  static final Map<String, Path> _parsed = {};

  static Path _path(String d) => _parsed.putIfAbsent(d, () {
    final p = Path();
    writeSvgPathDataToPath(d, _Proxy(p));
    return p;
  });

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.shortestSide / 24;
    canvas.save();
    canvas.translate((size.width - 24 * k) / 2, (size.height - 24 * k) / 2);
    canvas.scale(k);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    for (final sh in shapes) {
      final Path p;
      if (sh.d != null) {
        p = _path(sh.d!);
      } else if (sh.isCircle) {
        p = Path()
          ..addOval(
            Rect.fromCircle(center: Offset(sh.cx, sh.cy), radius: sh.r),
          );
      } else {
        p = Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(sh.x, sh.y, sh.w, sh.h),
              Radius.circular(sh.rx),
            ),
          );
      }
      if (sh.fill || filled) canvas.drawPath(p, fill);
      if (sh.stroke) canvas.drawPath(p, line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(KitWebIconPainter old) =>
      old.shapes != shapes ||
      old.color != color ||
      old.filled != filled ||
      old.strokeWidth != strokeWidth;
}

/// A shelf's mark (kit §35a; UI-only at 5.118.1, Xavier 2026-12-21): books
/// standing on it (web `IcoBooks`, `kit/d/ShelfMark.jsx`) in the shelf's
/// color, wherever a small mark stands for one shelf — a shelf row, a running
/// head, a cover's home-shelf line, a sub-shelf's group in Grid. It replaced
/// an 8×11 rounded swatch. The line is [line], heavier than the family's
/// 1.75, so the color reads at 12–15. [color] null draws the neutral mark
/// (`--fg-subtle`: Every shelf, Unshelved, no home shelf). Hidden from
/// assistive technology: the row beside it names the shelf.
class KitShelfMark extends StatelessWidget {
  final Color? color;
  final double size;
  const KitShelfMark(this.color, {super.key, this.size = 15});

  /// web `.shelf-mark svg`'s `stroke-width`.
  static const double line = 2.25;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: KitWebIconPainter(
          kitWebIcons['IcoBooks']!,
          color ?? Tokens.of(context).fgSubtle,
          strokeWidth: line,
        ),
      ),
    ),
  );
}

class _Proxy extends PathProxy {
  final Path p;
  _Proxy(this.p);
  @override
  void moveTo(double x, double y) => p.moveTo(x, y);
  @override
  void lineTo(double x, double y) => p.lineTo(x, y);
  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => p.cubicTo(x1, y1, x2, y2, x3, y3);
  @override
  void close() => p.close();
}
