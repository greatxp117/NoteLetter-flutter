import 'package:flutter/widgets.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_lift.dart';
import 'kit_cards.dart' show kitFigure;
import 'kit_text.dart';
import 'kit_provider_logo.dart';
import 'kit_menu_line.dart';
import 'kit_icon.dart';
import 'kit_logo.g.dart';
import 'kit_quill_path.g.dart';
import 'kit_wordmark_path.g.dart';

/// §1.1 — the app shell: a **chrome rail** and an inset **main pane**.
///
/// The inset is the whole device: the pane reads as a sheet lying on the plum
/// desk. A main pane flush to the edges is a different app — which is what this
/// client shipped, because `AppLayout` was a bare `Row(Sidebar, Expanded)` with
/// no chrome behind it, no inset, no corner and no ground.
///
/// **The frame starts under the status bar** (§30). The plum runs up behind it,
/// under the light glyphs `AppLayout` asks for; the rail and the pane both begin
/// at its foot. It stood 8 from the top of the screen whatever was there, so on
/// an iPad the clock was white on the pane's white paper. The shell takes the
/// inset out of what it hands down, so nothing inside clears it twice.
///
/// **And it ends above a bar of buttons.** An Android tablet's taskbar is opaque
/// and 56 tall, and it hid the reader's card's *Activity* row. A swipe handle (an
/// iPad's 20, Android's 24) is drawn over the page, so the frame runs under one.
///
/// **The menu's line goes on into the page** (§55): the two find each other through
/// the [KitLineLink] made here.
class KitShell extends StatefulWidget {
  final Widget rail;
  final Widget child;

  /// The least bottom inset that is a bar of buttons, not a swipe handle: the
  /// tallest handle is an iPhone's 34, the shortest bar Android's 48.
  static const double barMin = 40;

  const KitShell({super.key, required this.rail, required this.child});

  @override
  State<KitShell> createState() => _KitShellState();
}

class _KitShellState extends State<KitShell> {
  final KitLineLink _link = KitLineLink();

  @override
  Widget build(BuildContext context) =>
      KitLineScope(link: _link, child: _frame(context));

  Widget _frame(BuildContext context) {
    final t = Tokens.of(context);
    final system = MediaQuery.paddingOf(context);
    final bar = system.bottom >= KitShell.barMin;
    return ColoredBox(
      color: t.chrome,
      child: Padding(
        padding: EdgeInsets.only(
            top: system.top, bottom: bar ? system.bottom : 0),
        child: MediaQuery.removePadding(
          context: context,
          removeTop: true,
          removeBottom: bar,
          child: Row(
            children: [
              SizedBox(width: AppSpacing.railWidth, child: widget.rail),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, AppSpacing.shellInset,
                      AppSpacing.shellInset, AppSpacing.shellInset),
                  child: ClipRRect(
                    borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(AppRadius.lg)),
                    child: ColoredBox(color: t.bg, child: widget.child),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The compact (phone) form of the shell: the rail becomes a drawer and the
/// pane goes full-bleed, painting its own `--bg` as the wide one does.
///
/// A phone on its side gives its sides to the sensor housing and the rounded
/// corners (the safe area's left and right insets; F-240, ADR-308). Safari
/// sets a page inside them, and nothing here did: the page's first letters
/// stood under the island.
///
/// **A ground runs under them; what is read stands inside them** (§30.1,
/// ADR-309). The shell sets nothing inside them itself: the phone's bar, the
/// Now playing bar and the dropped panels paint their fill to the screen's
/// edges, as the tab bar does, and set their controls and words inside
/// [sidesOf]; a D page sets its column inside them. The shell takes them out
/// of what it hands down, so nothing inside sets them twice. A screen in the
/// shell that is not a D page ([inset], `/branding`) is set inside them here.
class KitShellCompact extends StatelessWidget {
  final Widget child;

  /// Set the whole child inside the side insets: a screen that is not a D
  /// page, and so sets nothing inside them itself.
  final bool inset;

  const KitShellCompact({super.key, required this.child, this.inset = false});

  /// The side insets the compact shell took out of the [MediaQuery] it hands
  /// down: zero outside it, and inside an [inset] shell.
  static EdgeInsets sidesOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Sides>()?.sides ??
      EdgeInsets.zero;

  @override
  Widget build(BuildContext context) {
    final side = MediaQuery.paddingOf(context);
    final sides = EdgeInsets.only(left: side.left, right: side.right);
    final Widget handed = MediaQuery.removePadding(
      context: context,
      removeLeft: true,
      removeRight: true,
      child: inset ? child : _Sides(sides: sides, child: child),
    );
    return ColoredBox(
      color: Tokens.of(context).bg,
      child: inset ? Padding(padding: sides, child: handed) : handed,
    );
  }
}

class _Sides extends InheritedWidget {
  final EdgeInsets sides;

  const _Sides({required this.sides, required super.child});

  @override
  bool updateShouldNotify(_Sides old) => old.sides != sides;
}

/// §1.2 — the chrome rail's scaffolding: brand lockup, scrollable nav region,
/// pinned bottom.
///
/// **Foregrounds on chrome are white at token alphas, not `--fg`.** The chrome
/// surface is plum in both themes, so a foreground taken from the page tokens
/// flips to near-black in light mode and disappears.
class KitChromeRail extends StatelessWidget {
  final Widget brand;
  final List<Widget> items;
  final Widget? footer;

  /// Which page is open: a change of it is another page, and the line in the menu
  /// goes to its name (§55).
  final Object? open;

  const KitChromeRail(
      {super.key,
      required this.brand,
      required this.items,
      this.footer,
      this.open});

  /// The side of every row and card: the line comes down this margin, so nothing
  /// else stands in it.
  static const double side = 24;

  /// A short window: every row a little closer, so the whole menu is in sight.
  static bool tight(BuildContext context) =>
      MediaQuery.sizeOf(context).height <= 780;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    const sides = EdgeInsets.symmetric(horizontal: side);
    // §49: on the plum chrome a lift casts the chrome pair.
    return KitLiftChrome(
      child: ColoredBox(
        color: t.chrome,
        child: KitMenuLine(
          open: open,
          child: Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(36, 4, 24, tight(context) ? 10 : 18),
                  child: Align(
                      alignment: AlignmentDirectional.centerStart, child: brand),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: sides,
                    child: KitMenuRows(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: AppSpacing.s1,
                        children: items,
                      ),
                    ),
                  ),
                ),
                // The reader's card grows when the activity answers, and lifts
                // the Guide.
                if (footer != null)
                  KitMenuRows(child: Padding(padding: sides, child: footer!)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The logo (§56): the quill as tall as the capitals, its stem going straight on
/// into the line it is writing, and the name standing on that line. One drawing
/// in one cut, only ever resized: [size] is the name's, as web's `.nl-logo` has
/// its font size. Every number is the logo's build's (contracts `assets/logo/`),
/// in [KitLogoCut], and the name is the outlines the opening draws
/// (`kit_wordmark_path.g.dart`: one cut, weight 700 at optical size 28, by day
/// and by night). A drawing and not type, so a reader's larger text leaves it.
class KitLogo extends StatelessWidget {
  final double size;
  final Color color;
  final KitLogoPart part;

  const KitLogo({super.key, required this.size, required this.color, this.part = KitLogoPart.whole});

  @override
  Widget build(BuildContext context) => Semantics(
        label: part == KitLogoPart.quill ? null : 'NoteLetter',
        child: CustomPaint(
          size: Size(part.width, KitLogoCut.height) * (size / 100),
          painter: _LogoPainter(color, part),
        ),
      );
}

/// What of the logo a place draws. A menu whose mark and name are two buttons
/// draws it in its two halves, which meet where the name begins.
enum KitLogoPart {
  whole(0, KitLogoCut.width),

  /// The quill, over a line as long as it is wide.
  quill(0, KitLogoCut.lead),
  name(KitLogoCut.lead, KitLogoCut.width);

  final double from, to;
  const KitLogoPart(this.from, this.to);
  double get width => to - from;
}

class _LogoPainter extends CustomPainter {
  final Color color;
  final KitLogoPart part;
  const _LogoPainter(this.color, this.part);

  static final Path _name = kWordmarkPath();

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()..color = color;
    canvas.save();
    canvas.scale(size.height / KitLogoCut.height);
    canvas.translate(-part.from, -KitLogoCut.top);
    // Cut only where the other half goes on. The quill's line runs a hair over
    // that, or two soft edges would leave a notch in it where the halves meet.
    if (part == KitLogoPart.quill) canvas.clipRect(const Rect.fromLTRB(-9, -200, KitLogoCut.lead + 5, 99));
    if (part == KitLogoPart.name) canvas.clipRect(const Rect.fromLTRB(KitLogoCut.lead, -200, 999, 99));
    canvas.drawPath(KitLogoCut.ink, ink);
    if (part != KitLogoPart.quill) canvas.drawPath(_name.shift(KitLogoCut.name), ink);
    if (part != KitLogoPart.name) {
      canvas.translate(KitLogoCut.quill.dx, KitLogoCut.quill.dy);
      canvas.scale(KitLogoCut.quillScale);
      canvas.drawPath(KitQuill.path, ink);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.color != color || old.part != part;
}

/// The logo in the app's own chrome (§1.2), in its foreground: web's `.sb-brand`
/// and, a little larger, setup's `.ob-brand`.
class KitBrand extends StatelessWidget {
  final double size;
  const KitBrand({super.key}) : size = 17;
  const KitBrand.onboarding({super.key}) : size = 20;

  @override
  Widget build(BuildContext context) => KitLogo(size: size, color: Tokens.of(context).chromeFg);
}

/// The quill — the reference's `IcoFeather` (a 512-unit filled path), the
/// app's mark wherever web draws one. Material has no such glyph; the nearest
/// (`edit_note`) is a notepad, which is what this client drew for months.
class KitQuill extends StatelessWidget {
  final double size;
  final Color color;

  const KitQuill({super.key, required this.size, required this.color});

  /// A sentinel for kit widgets that take an [IconData] (§7's [KitMark], the
  /// settings feature card): pass this and [KitGlyph] draws the quill.
  static const IconData icon = IconData(0xF8FF, fontFamily: 'NoteLetterQuill');

  /// The quill's outline in its own 512 units (web's `QUILL_PATH`), for the one
  /// place that draws it as a pen and not as a mark: the landing's line.
  static Path get path => _QuillPainter._path;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _QuillPainter(color)),
    );
  }
}

class _QuillPainter extends CustomPainter {
  final Color color;

  const _QuillPainter(this.color);

  static final Path _path = kQuillPath();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 512, size.height / 512);
    canvas.drawPath(_path, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_QuillPainter old) => old.color != color;
}

/// The reference's `IcoSparkle` — eight short strokes radiating from an
/// empty centre (icons.jsx), at its 1.75 stroke on a 24 grid. Material has no
/// such glyph: its `auto_awesome` is a FILLED twinkle, which is the prompt
/// glyph Ask drew in this client's frames and in no one else's (F-78 (2)).
class KitSparkle extends StatelessWidget {
  final double size;
  final Color color;

  const KitSparkle({super.key, required this.size, required this.color});

  /// A sentinel for kit widgets that take an [IconData], as [KitQuill.icon].
  static const IconData icon = IconData(0xF8FE, fontFamily: 'NoteLetterSparkle');

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _SparklePainter(color)),
      );
}

class _SparklePainter extends CustomPainter {
  final Color color;
  const _SparklePainter(this.color);

  /// `M12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1
  /// M5.6 18.4l2.1-2.1M16.3 7.7l2.1-2.1`.
  static const _strokes = [
    (12.0, 3.0, 12.0, 6.0),
    (12.0, 18.0, 12.0, 21.0),
    (3.0, 12.0, 6.0, 12.0),
    (18.0, 12.0, 21.0, 12.0),
    (5.6, 5.6, 7.7, 7.7),
    (16.3, 16.3, 18.4, 18.4),
    (5.6, 18.4, 7.7, 16.3),
    (16.3, 7.7, 18.4, 5.6),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round;
    for (final (x1, y1, x2, y2) in _strokes) {
      canvas.drawLine(Offset(x1, y1), Offset(x2, y2), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.color != color;
}

/// The reference's `IcoUpload` (Lucide `upload`): an open tray with an arrow
/// rising out of it, stroked at 1.75 on a 24 grid. Material's upload glyphs
/// are a filled arrow over a bar — the drop zone drew one, centred, where the
/// reference draws this (F-79 (1)).
class KitUploadGlyph extends StatelessWidget {
  final double size;
  final Color color;

  const KitUploadGlyph({super.key, required this.size, required this.color});

  /// A sentinel for kit widgets that take an [IconData], as [KitQuill.icon].
  static const IconData icon = IconData(0xF8FD, fontFamily: 'NoteLetterUpload');

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _UploadPainter(color)),
      );
}

class _UploadPainter extends CustomPainter {
  final Color color;
  const _UploadPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4
    canvas.drawPath(
        Path()
          ..moveTo(21, 15)
          ..lineTo(21, 19)
          ..arcToPoint(const Offset(19, 21), radius: const Radius.circular(2))
          ..lineTo(5, 21)
          ..arcToPoint(const Offset(3, 19), radius: const Radius.circular(2))
          ..lineTo(3, 15),
        paint);
    // M17 8l-5-5-5 5M12 3v12
    canvas.drawPath(
        Path()
          ..moveTo(17, 8)
          ..lineTo(12, 3)
          ..lineTo(7, 8)
          ..moveTo(12, 3)
          ..lineTo(12, 15),
        paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_UploadPainter old) => old.color != color;
}

/// The reference's `IcoStack` — three stacked layers (a diamond and two
/// chevrons under it), stroked at 1.75 on a 24 grid: a set, a stack of cards. A
/// shelf's own glyph is `Icons.shelves` (web's `IcoShelf`). Material's `layers`
/// is two (F-81 (6)).
class KitStackGlyph extends StatelessWidget {
  final double size;
  final Color color;

  const KitStackGlyph({super.key, required this.size, required this.color});

  /// A sentinel for kit widgets that take an [IconData], as [KitQuill.icon].
  static const IconData icon = IconData(0xF8FC, fontFamily: 'NoteLetterStack');

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _StackPainter(color)),
      );
}

class _StackPainter extends CustomPainter {
  final Color color;
  const _StackPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // M2 6l10-4 10 4-10 4z  M2 12l10 4 10-4  M2 18l10 4 10-4
    canvas.drawPath(
        Path()
          ..moveTo(2, 6)
          ..lineTo(12, 2)
          ..lineTo(22, 6)
          ..lineTo(12, 10)
          ..close()
          ..moveTo(2, 12)
          ..lineTo(12, 16)
          ..lineTo(22, 12)
          ..moveTo(2, 18)
          ..lineTo(12, 22)
          ..lineTo(22, 18),
        paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StackPainter old) => old.color != color;
}

/// The reference's `IcoCards` — a card with two lines on it and a second
/// card's edge tilted behind: Study's glyph. Material's `style` is three fanned
/// cards, which read as another app's (F-90 (2)).
class KitCardsGlyph extends StatelessWidget {
  final double size;
  final Color color;

  const KitCardsGlyph({super.key, required this.size, required this.color});

  /// A sentinel for kit widgets that take an [IconData], as [KitQuill.icon].
  static const IconData icon = IconData(0xF8FB, fontFamily: 'NoteLetterCards');

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _CardsPainter(color)),
      );
}

class _CardsPainter extends CustomPainter {
  final Color color;
  const _CardsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // M8.6 4.7l6.6-1.5a1.6 1.6 0 0 1 1.9 1.2l1 4.4
    canvas.drawPath(
        Path()
          ..moveTo(8.6, 4.7)
          ..lineTo(15.2, 3.2)
          ..arcToPoint(const Offset(17.1, 4.4),
              radius: const Radius.circular(1.6))
          ..lineTo(18.1, 8.8),
        paint);
    // rect x4 y7 w12.5 h14 rx1.8
    canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(4, 7, 12.5, 14),
            const Radius.circular(1.8)),
        paint);
    // M7.6 12.5h5.3M7.6 16h3.2
    canvas.drawLine(const Offset(7.6, 12.5), const Offset(12.9, 12.5), paint);
    canvas.drawLine(const Offset(7.6, 16), const Offset(10.8, 16), paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CardsPainter old) => old.color != color;
}

/// The reference's `IcoMap` (5.107.0, ADR-300) — three discs, two of them
/// holding a dot: the shelf map's glyph (*Shelf map*, *See on map*, the
/// shelves' toggle's *Map*). Until 5.107.0 a box over two, joined by a forked
/// line — the layered map it drew is retired. Material's `map` is a folded
/// paper map, which says geography, not shelves (F-126).
class KitMapGlyph extends StatelessWidget {
  final double size;
  final Color color;

  const KitMapGlyph({super.key, required this.size, required this.color});

  /// A sentinel for kit widgets that take an [IconData], as [KitQuill.icon].
  static const IconData icon = IconData(0xF8F6, fontFamily: 'NoteLetterMap');

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _MapPainter(color)),
      );
}

class _MapPainter extends CustomPainter {
  final Color color;
  const _MapPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final ring = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75;
    // circle 8.5,9.5 r5.5 · circle 17,16.5 r4 · circle 18,5.5 r2
    canvas.drawCircle(const Offset(8.5, 9.5), 5.5, ring);
    canvas.drawCircle(const Offset(17, 16.5), 4, ring);
    canvas.drawCircle(const Offset(18, 5.5), 2, ring);
    // the dots, filled and stroked: circle 7.5,9 r1 · circle 17,17 r1
    final dot = Paint()..color = color;
    for (final c in const [Offset(7.5, 9), Offset(17, 17)]) {
      canvas.drawCircle(c, 1, dot);
      canvas.drawCircle(c, 1, ring);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.color != color;
}

/// An [IconData] as a kit widget draws it: [KitQuill.icon] is the quill,
/// [KitSparkle.icon] the reference's sparkle, [KitUploadGlyph.icon] its
/// upload tray, [KitStackGlyph.icon] its shelf stack, [KitCardsGlyph.icon]
/// Study's cards, [KitMapGlyph.icon] the shelf map's, any other a Material
/// [Icon].
class KitGlyph extends StatelessWidget {
  final IconData icon;
  final double size;
  final Color color;

  const KitGlyph(this.icon, {super.key, required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    final Widget? painted = icon == KitQuill.icon
        ? KitQuill(size: size, color: color)
        : icon == KitSparkle.icon
            ? KitSparkle(size: size, color: color)
            : icon == KitUploadGlyph.icon
                ? KitUploadGlyph(size: size, color: color)
                : icon == KitStackGlyph.icon
                    ? KitStackGlyph(size: size, color: color)
                    : icon == KitCardsGlyph.icon
                        ? KitCardsGlyph(size: size, color: color)
                        : icon == KitMapGlyph.icon
                        ? KitMapGlyph(size: size, color: color)
                        : KitProviderLogo.providerOf(icon) != null
                            // A vendor's mark carries its own colours.
                            ? KitProviderLogo(
                                provider: KitProviderLogo.providerOf(icon)!,
                                size: size)
                            : null;
    if (painted == null) return KitIcon(icon, size: size, color: color);
    // Laid out as [Icon] lays out: its own box at [size], the glyph centred
    // in whatever a parent forces it to fill. A bare painted box took a
    // tile's tight 36 and drew the sheet's 18 mark at 36, over its own tile
    // (the 2026-10-12 shelf-create-sheet frame).
    return SizedBox(
        width: size, height: size, child: Center(child: painted));
  }
}

/// The phone app bar's trailing control (`.mh-btn`): 36 square, `--r-sm`, the
/// glyph 20 at white .80, hover fill white .08 with the glyph at `--paper-50`.
/// The search control (F-57) is the first.
class KitAppBarButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  const KitAppBarButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  State<KitAppBarButton> createState() => _KitAppBarButtonState();
}

class _KitAppBarButtonState extends State<KitAppBarButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: KitLift(
            radius: AppRadius.smR,
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _hover ? t.chromeHoverStrong : const Color(0x00000000),
                borderRadius: AppRadius.smR,
              ),
              child: KitIcon(widget.icon,
                  size: 20, color: _hover ? t.chromeFg : t.chromeMuted),
            ),
          ),
        ),
      ),
    );
  }
}

/// How many unread a badge says (`shell/notify.jsx`): the count, capped at
/// `999+` (direction D, kit §1.2 — it was `9+` before; the screen's own folio
/// carries the exact figure). Thousands are grouped as web's `toLocaleString`
/// groups them.
String kitBadgeLabel(int count) => count > 999 ? '999+' : '$count';

/// §1.2 attention count (4.100.0, ADR-135): the pill's text for [count] —
/// null (no pill) at zero, `999+` past 999 (direction D), and the em dash while
/// the count is unmeasured (null). Pair it with [KitNavItem.badgeUnmeasured].
String? kitAttentionLabel(int? count) => count == null
    ? '—'
    : count > 0
        ? kitBadgeLabel(count)
        : null;

/// A rail nav item.
///
/// The **page you are on has the line under its name** (§55, [KitMenuLine]), and
/// the name and its icon are in [part]'s color, or in the chrome's ink for a page
/// with no part: no fill, no bar.
class KitNavItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final AppPart? part;
  final bool active;
  final VoidCallback? onTap;

  /// Room over it: it begins another run of rows.
  final bool gap;

  /// §1.2's optional trailing count, in the chrome's own foregrounds.
  final String? count;

  /// The **unread badge** (`screens/activity.md` §Toasts and unread) — the
  /// same trailing slot as [count], drawn as a filled pill rather than a
  /// figure. Takes that slot when both are given: a count is how many things
  /// there are, a badge is that some of them are new, and the second is the
  /// one worth the space.
  final String? badge;

  /// §1.2's **attention count** whose read failed or has not answered
  /// (INV-30): [badge] (the em dash) is drawn in the same pill, quieter — a
  /// failed read is not work waiting.
  final bool badgeUnmeasured;

  const KitNavItem({
    super.key,
    required this.icon,
    required this.label,
    this.part,
    this.active = false,
    this.onTap,
    this.gap = false,
    this.count,
    this.badge,
    this.badgeUnmeasured = false,
  });

  @override
  State<KitNavItem> createState() => _KitNavItemState();
}

class _KitNavItemState extends State<KitNavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), tight = KitChromeRail.tight(context);
    final row = KitMenuEntry(
      on: widget.active,
      part: widget.part,
      idle: _hover ? t.chromeFg : t.chromeMuted,
      builder: (context, ink) => Semantics(
        container: true,
        button: true,
        selected: widget.active,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: widget.onTap,
            // §49: a rail item lifts whole, casting the chrome pair.
            child: KitLift(
              radius: AppRadius.smR,
              enabled: widget.onTap != null,
              child: KitMenuFace(
                child: Container(
                  padding: EdgeInsets.symmetric(
                      horizontal: 12, vertical: tight ? 6 : 9),
                  decoration: BoxDecoration(
                    color: _hover ? t.chromeHover : const Color(0x00000000),
                    borderRadius: AppRadius.smR,
                  ),
                  child: Row(
                    children: [
                      KitGlyph(widget.icon, size: 20, color: ink),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          heightFactor: 1,
                          child: _MenuName(widget.label, ink),
                        ),
                      ),
                      if (widget.badge != null)
                        _KitNavBadge(widget.badge!,
                            unmeasured: widget.badgeUnmeasured)
                      else if (widget.count != null)
                        Text(
                          widget.count!,
                          style: KitText.count(context,
                              color:
                                  widget.active ? t.chromeFg : t.chromeSubtle,
                              weight: FontWeight.w500),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return widget.gap
        ? Padding(padding: EdgeInsets.only(top: tight ? 4 : 10), child: row)
        : row;
  }
}

/// A name in the menu, a row's and the library card's: 16 on 24, 500 whether its
/// page is open or not, so opening one moves nothing.
class _MenuName extends StatelessWidget {
  final String label;
  final Color ink;
  const _MenuName(this.label, this.ink);

  @override
  Widget build(BuildContext context) => KitMenuName(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.sans(
            fontSize: 16,
            height: 24 / 16,
            fontWeight: FontWeight.w500,
            color: ink,
          ),
        ),
      );
}

/// The filled pill a [KitNavItem] wears when something is unread.
///
/// Web's `.count.attn`: the chrome's ink on `--chrome-fill`. Unmeasured, the
/// quieter ink on `--chrome-hover` (kit §1.2).
class _KitNavBadge extends StatelessWidget {
  final String label;
  final bool unmeasured;

  const _KitNavBadge(this.label, {this.unmeasured = false});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 18),
      margin: const EdgeInsets.only(left: AppSpacing.s2),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: unmeasured ? t.chromeHover : t.chromeFill,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: KitText.count(context,
            height: 18 / 12,
            weight: FontWeight.w500,
            color: unmeasured ? t.chromeSubtle : t.chromeFg),
      ),
    );
  }
}

/// The rail's **library card** (web `.sb-libcard`): the corpus at a glance, and
/// the place a newly added source visibly lands.
///
/// A card, not a row, because it carries figures. The line passes between its name
/// and those, as it does under a [KitNavItem]'s; the card is raised a step while it
/// is the page.
class KitRailCard extends StatefulWidget {
  final IconData icon;
  final String label;
  final AppPart? part;
  final List<KitRailFigure> figures;
  final bool active;
  final VoidCallback? onTap;

  const KitRailCard({
    super.key,
    required this.icon,
    required this.label,
    this.part,
    required this.figures,
    this.active = false,
    this.onTap,
  });

  @override
  State<KitRailCard> createState() => _KitRailCardState();
}

class _KitRailCardState extends State<KitRailCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), tight = KitChromeRail.tight(context);
    return Padding(
      padding: EdgeInsets.only(top: tight ? 4 : 6, bottom: 4),
      child: KitMenuEntry(
        on: widget.active,
        part: widget.part,
        idle: _hover ? t.chromeFg : t.chromeMuted,
        builder: (context, ink) => Semantics(
          container: true,
          button: true,
          selected: widget.active,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hover = true),
            onExit: (_) => setState(() => _hover = false),
            child: GestureDetector(
              onTap: widget.onTap,
              // §49: the library card lifts like a cover, casting the chrome pair
              // (black, and deeper — at the paper's weight it read as a twitch).
              child: KitLift(
                radius: AppRadius.mdR,
                enabled: widget.onTap != null,
                child: KitMenuFace(
                  child: Container(
                    padding: EdgeInsets.fromLTRB(
                        11, tight ? 7 : 10, 11, tight ? 9 : 12),
                    decoration: BoxDecoration(
                      color: widget.active || _hover
                          ? t.chromeHoverStrong
                          : t.chromeHover,
                      borderRadius: AppRadius.mdR,
                      border: Border.all(color: t.chromeLine),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 24,
                      children: [
                        Row(
                          children: [
                            KitIcon(widget.icon, size: 20, color: ink),
                            const SizedBox(width: 12),
                            Flexible(child: _MenuName(widget.label, ink)),
                          ],
                        ),
                        // From the card's one side to its other.
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          spacing: 4,
                          children: [
                            for (final f in widget.figures)
                              Flexible(child: _figure(context, t, f)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _figure(BuildContext context, Tokens t, KitRailFigure f) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Text(
            kitFigure(f.value).text,
            style: KitText.figure(context).copyWith(
              fontSize: 17,
              height: 1,
              color:
                  kitFigure(f.value).measured ? t.chromeFg : t.chromeSubtle,
            ),
          ),
          Text(
            f.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: KitText.labelSmall(context, color: t.chromeSubtle),
          ),
        ],
      );
}

/// One figure in a [KitRailCard].
class KitRailFigure {
  /// Null means NOT MEASURED — drawn by [kitFigure], the one rule (ADR-109).
  final String? value;
  final String label;

  const KitRailFigure(this.value, this.label);
}

/// The rail's footer identity block: initials avatar, name, secondary line.
class KitRailFooter extends StatelessWidget {
  final String initials;
  final String name;
  final String? secondary;

  const KitRailFooter(
      {super.key,
      required this.initials,
      required this.name,
      this.secondary});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: t.chromeFill,
              shape: BoxShape.circle,
            ),
            child: Text(
              initials,
              style: TextStyle(
                fontFamily: AppTheme.fontSans,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: t.chromeFg,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTheme.fontSans,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: t.chromeFg,
                  ),
                ),
                if (secondary != null && secondary!.isNotEmpty)
                  Text(
                    secondary!,
                    overflow: TextOverflow.ellipsis,
                    style: KitText.labelSmall(context, color: t.chromeSubtle),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// §1.3 — the utility rail at the top of the main pane: a breadcrumb,
/// a flexible gap, then trailing controls. 48px, closed by a `--rule`.
/// The narrowest a crumb may be and still be one — about a dozen letters.
/// Under it the bar draws none.
const double _crumbFloor = 108;

class KitUtilityBar extends StatelessWidget {
  final String? crumb;
  final List<Widget> actions;
  final Widget? leading;

  const KitUtilityBar(
      {super.key, this.crumb, this.actions = const [], this.leading});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.rule)),
      ),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: AppSpacing.s2),
          ],
          if (crumb != null)
            // Expanded, not Flexible + a Spacer: a loose Flexible that draws
            // nothing (the crumb dropped below its floor) still leaves its
            // share of the row EMPTY at the end, so the actions sat mid-bar
            // — the readings day view's Library control stood in the middle of
            // a phone's bar while the reference's sits at the edge (frames,
            // 2026-10-05). The crumb takes all the free room; the actions end
            // the row either way.
            Expanded(
              // A crumb squeezed to a stub is worse than no crumb: `§ LET…`
              // and `READI…` are what this bar drew on the readings day view
              // at phone width, where the back control and one action leave
              // about six characters. They read as a rendering fault and say
              // nothing, and the back control beside them has already named
              // the parent. Below the floor the crumb is dropped; above it
              // the ellipsis still earns its place, because a truncated
              // `READINGS · THURSDAY, SEPTEMB…` is a crumb.
              //
              // The LayoutBuilder sits INSIDE the Expanded deliberately: its
              // `maxWidth` is the room the crumb actually got, after the
              // leading control and the actions have taken theirs. Measured
              // at the outer bar it would be the whole width, and the rule
              // would fire on screens where the crumb fits perfectly well
              // — a detector red on correct code is worse than none.
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < _crumbFloor) {
                    return const SizedBox.shrink();
                  }
                  return Text(
                    crumb!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitText.labelSmall(context, color: t.fgSubtle),
                  );
                },
              ),
            )
          else
            const Spacer(),
          if (crumb != null && actions.isNotEmpty)
            const SizedBox(width: AppSpacing.s2),
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.s1),
            actions[i],
          ],
        ],
      ),
    );
  }
}
