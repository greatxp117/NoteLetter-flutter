import 'dart:math' as math;

import 'package:flutter/material.dart'
    show Icons, InputBorder, InputDecoration, TextField, TextInputAction;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../models/document.dart';
import '../../shared/local_flags.dart';
import '../../shared/shelf_pick.dart' show noShelfWord;
import '../../theme/app_colors.dart';
import '../../theme/app_motion.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/oklab.dart';
import '../../theme/app_part.dart' show PageHead;
import '../../theme/tokens.dart';
import 'kit_d_format.dart' show kitThousands;
import 'kit_shell.dart' show KitGlyph, KitMapGlyph;
import 'kit_source_link.dart';
import 'kit_text.dart';
import 'kit_busy_mark.dart';
import 'kit_haptics.dart';
import 'kit_lift.dart';
import 'kit_progress.dart';
import 'kit_shelf_chips.dart' show KitShelvesRead;
import 'kit_icon.dart';
import 'kit_sync_mark.dart' show KitSyncMark, kitFromService;
import 'kit_d_shelves.dart' show KitShelfNode;

// ── Direction D's small shared parts (component-kit §31–§39) ────────────────
//
// One place for every part a D page composes besides its frame (the frame is
// kit_d_frame.dart, the chrome kit_d_chrome.dart, the covers kit_d_covers.dart).
// Web's equivalents are `src/kit/d/` — each class names its web part.

/// Direction D's breakpoints and small rules, read off the WINDOW where web
/// reads `@media` and off a container where web reads `@container`.
class KitD {
  KitD._();

  /// Whether something stands over the whole app: the opening (§52), until it
  /// begins to lift. What a page plays as it opens (§54's line) waits for it.
  static final ValueNotifier<bool> covered = ValueNotifier(false);

  /// §30: at 680 or less the page takes a phone's metrics — what is a phone's
  /// own: the gutter, the rows that stack, the tracks that fill. The running
  /// head is [chromeMax]'s, not this (680 until ADR-308).
  static const double phoneMax = 680;

  /// §30: at 1024 or less the phone's bar and the tab bar carry the page's
  /// tools AND the sheet drops from the bar (ADR-308, ADR-309): a phone either
  /// way up, a foldable open, a tablet in portrait. One breakpoint decides
  /// both, so a page under the bar never draws its sheet in the page.
  static const double chromeMax = 1024;

  /// §30 (ADR-308): a window this short, at [chromeMax] or narrower, is a
  /// **short screen** — a phone on its side.
  static const double shortMax = 500;

  /// §30: the system status bar where the shell is drawn — the top of the
  /// screen is the plum chrome, so its glyphs are light in both themes
  /// (Xavier 2026-12-11: "the status bar text should be white"). The shell's
  /// header is not a Material `AppBar`, so nothing else said so, and iOS drew
  /// black glyphs on plum. Android's navigation bar is left as it is.
  static const SystemUiOverlayStyle statusBarOnChrome = SystemUiOverlayStyle(
    statusBarColor: Color(0x00000000),
    statusBarBrightness: Brightness.dark, // iOS: the bar is dark
    statusBarIconBrightness: Brightness.light, // Android: light icons
  );

  /// A page on `--bg`, outside the shell (sign-in, the landing, the share
  /// page): the glyphs follow the theme. The app's root says it, because a
  /// style once set stays until a region says otherwise: without it, signing
  /// out from the shell would leave white glyphs on paper.
  static SystemUiOverlayStyle statusBarOnGround(Brightness theme) =>
      SystemUiOverlayStyle(
        statusBarColor: const Color(0x00000000),
        statusBarBrightness: theme,
        statusBarIconBrightness:
            theme == Brightness.dark ? Brightness.light : Brightness.dark,
      );

  /// §29: wider than [chromeMax], a page container this narrow stacks the
  /// sheet above the column (860 until ADR-308: an iPad on its side keeps its
  /// sheet beside the text).
  static const double stackMax = 640;

  /// A container of this width or less (and wider than [stackMax]) keeps the
  /// sheet beside the column at 240 (ADR-308): web's `@container hx ≤860`.
  static const double tightMax = 860;

  /// §32: a column this narrow drops a register row's author and shelf.
  static const double regNarrow = 760;

  static bool phone(BuildContext context) =>
      MediaQuery.sizeOf(context).width <= phoneMax;

  /// The app chrome — the phone's bar and the tab bar (§30, §30.1).
  static bool chrome(BuildContext context) =>
      MediaQuery.sizeOf(context).width <= chromeMax;

  /// §30's short screen (ADR-308): at most [chromeMax] wide and [shortMax]
  /// tall. It takes the compact tab bar and the phone's masthead TIGHTENED
  /// (§26, 2026-12-14: its height is what is short) — page 16 above, the
  /// folio 10 above the title, title 34, standfirst 16/24 8 below, the
  /// source page's byline 8 and its notice 10 below, rule 14 below.
  static bool short(BuildContext context) {
    final s = MediaQuery.sizeOf(context);
    return s.width <= chromeMax && s.height <= shortMax;
  }

  /// §26's phone metrics — a phone, or a short screen whatever its width
  /// (web's `(max-width:680px),(max-width:1024px) and (max-height:500px)`):
  /// the masthead (rail, folio, title, standfirst, rule), the page's 26 above
  /// and 40 below, the grid's 26 and a section's 56. The gutter is not in it.
  static bool phoneMast(BuildContext context) =>
      phone(context) || short(context);

  /// §30's running-head gutter (web `--dock-x`): 20 on a phone; above 680 the
  /// masthead's own gutter, `clamp(20, 3.2% of the window, 64)`, so the
  /// line's first glyph stands over the page's first letter (ADR-308).
  static double dockX(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w <= phoneMax ? 20 : (0.032 * w).clamp(20.0, 64.0);
  }

  /// §40: all of D's motion is off when the platform asks for reduced motion.
  static bool still(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [d], or nothing under reduced motion.
  static Duration dur(BuildContext context, Duration d) =>
      still(context) ? Duration.zero : d;

  /// The upright numerals D numbers sections with (web `ROMAN`).
  static const List<String> roman = [
    'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', //
    'XI', 'XII', 'XIII', 'XIV', 'XV', 'XVI',
  ];

  static String numeral(int i) =>
      i >= 0 && i < roman.length ? roman[i] : '${i + 1}';

  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// Web's `fmt.short` (`Oct 30`), on this device's calendar.
  static String shortDate(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${_months[d.month - 1]} ${d.day}';
  }
}

/// Marks a subtree as a D page (web `.hx-d`), so a shared component that takes
/// D's form there — §37's empty state — can ask. [KitDPage] provides it.
class KitDScope extends InheritedWidget {
  const KitDScope({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitDScope>() != null;

  @override
  bool updateShouldNotify(KitDScope oldWidget) => false;
}

/// Marks the inside of a §28 settings panel (web `.d-pnl`). Setting rows drawn
/// there drop their section header and icon plates, and the row list goes flat:
/// no card, border, shadow or row inset. The panel's own [KitDLabel] names the
/// group.
class KitPanelScope extends InheritedWidget {
  const KitPanelScope({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitPanelScope>() != null;

  @override
  bool updateShouldNotify(KitPanelScope oldWidget) => false;
}

/// A pressable D part: hover (a fine pointer only), keyboard focus and
/// activation in one place, so every part draws its states from the same two
/// booleans. [label] replaces the subtree's semantics when given.
class KitDTap extends StatefulWidget {
  final Widget Function(BuildContext context, bool hover, bool focus) builder;
  final VoidCallback? onTap;
  final String? label;
  final bool? selected;
  final bool? expanded;
  final bool enabled;

  /// §49 — how this part lifts toward the hand, and its shape; null for a
  /// part that does not (a field, a picker's option, a reading-text link, an
  /// open popover's item) or one that lifts inside its own [KitLift].
  final KitLiftFace? lift;
  final BorderRadius liftRadius;

  /// [KitLift.room] — side room for a part whose words would touch the box
  /// its lift shows (a ghost, a row), given straight back (F-227).
  final double liftRoom;

  /// [KitLift.rule] — a ruled row's divider, which gives way to the row
  /// face's edge while it is up. The part draws no rule of its own.
  final Color? liftRule;

  const KitDTap({
    super.key,
    required this.builder,
    this.onTap,
    this.label,
    this.selected,
    this.expanded,
    this.enabled = true,
    this.lift,
    this.liftRadius = BorderRadius.zero,
    this.liftRoom = 0,
    this.liftRule,
  });

  @override
  State<KitDTap> createState() => _KitDTapState();
}

class _KitDTapState extends State<KitDTap> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.enabled && widget.onTap != null;
    final room = widget.lift == null ? 0.0 : widget.liftRoom;
    final built = widget.builder(context, _hover && on, _focus && on);
    final child = FocusableActionDetector(
      enabled: on,
      mouseCursor: on ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onShowHoverHighlight: (v) => setState(() => _hover = v),
      onShowFocusHighlight: (v) => setState(() => _focus = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: on ? widget.onTap : null,
        child: widget.lift == null
            ? built
            : KitLift(
                face: widget.lift!,
                radius: widget.liftRadius,
                enabled: on,
                rule: widget.liftRule,
                child: room > 0
                    ? Padding(
                        padding: EdgeInsets.symmetric(horizontal: room),
                        child: built,
                      )
                    : built,
              ),
      ),
    );
    final part = Semantics(
      button: true,
      enabled: on,
      selected: widget.selected,
      expanded: widget.expanded,
      label: widget.label,
      excludeSemantics: widget.label != null,
      // The label hides the subtree, the detector's own tap action with it, so
      // a labelled part says it here (F-266): a button nothing could press.
      onTap: widget.label != null && on ? widget.onTap : null,
      child: child,
    );
    // The room OUTSIDE the detector, so the hitbox reaches it too.
    return room > 0 ? KitSideRoom(room: room, child: part) : part;
  }
}

/// `.hx-label.d-l` — the label over a part of the sheet or a panel's group:
/// the `label` role in `--fg-muted`, 26 above (none when [first]), 8 under.
class KitDLabel extends StatelessWidget {
  final String text;
  final bool first;
  final double top;
  final double bottom;

  const KitDLabel(
    this.text, {
    super.key,
    this.first = false,
    this.top = 26,
    this.bottom = 8,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: first ? 0 : top, bottom: bottom),
    child: Semantics(
      header: true,
      child: Text(text, style: KitText.label(context)),
    ),
  );
}

/// §1.2's attention pill on the PAGE (the support footer's unread, §13 in D):
/// sans 12/16, min-width 16, `0 6px`, `--r-pill`, `--accent` under
/// `--accent-fg`, tabular, `999+` past 999. Nothing at zero.
class KitAttentionPill extends StatelessWidget {
  final int count;
  final String label;

  const KitAttentionPill(this.count, {super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    final t = Tokens.of(context);
    return Semantics(
      label: '$count $label',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: 16),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: t.accent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          count > 999 ? '999+' : '$count',
          textAlign: TextAlign.center,
          style: KitText.count(context, height: 16 / 12, color: t.accentFg),
        ),
      ),
    );
  }
}

/// §39 — the crumb's way back: a leading chevron and a label naming WHERE it
/// returns, never just "Back"; the `label` role in `--fg-muted`, `--fg` on
/// hover, a 2px accent focus ring. Its hit area is 44 tall with 8 to each side
/// — the masthead takes the 14 above and below back out of its own spacing, so
/// the text sits where web's negative margins put it.
class KitDBackControl extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  /// The `/` after it in a crumb (dropped on a phone).
  final bool separator;

  /// Further links after it in the crumb — a shelf's ancestors, outermost
  /// first (`screens/library.md` §Nested shelves; web `.dp-crumb`): each the
  /// same link, no chevron, each followed by the `/` too.
  final List<(String, VoidCallback)> trail;

  /// The phone's bar form (§30.1, ADR-309): a native back — a 26 chevron and
  /// the screen it names in sans 15/500 `--fg`, at most 150 wide. The trail
  /// stays in the masthead's crumb.
  final bool bar;

  /// The bar form's words: drawn at rest, folded to the chevron alone while
  /// the bar's middle carries the page's title over its running line, as a
  /// native back gives its label up to a title that needs the room (§30.1;
  /// Xavier, 2026-12-21). The control keeps [label] as its accessible name.
  final bool showLabel;

  const KitDBackControl(
    this.label, {
    super.key,
    required this.onTap,
    this.separator = false,
    this.trail = const [],
    this.bar = false,
    this.showLabel = true,
  });

  @override
  Widget build(BuildContext context) {
    if (bar) return _barLink(context);
    if (trail.isEmpty) return _link(context, label, onTap, chevron: true);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      // Each link keeps 8px either side, so two of them stand web's 16 apart.
      spacing: 0,
      children: [
        _link(context, label, onTap, chevron: true),
        for (final (l, go) in trail) _link(context, l, go, chevron: false),
      ],
    );
  }

  Widget _barLink(BuildContext context) {
    final t = Tokens.of(context);
    return KitDTap(
      lift: KitLiftFace.ghost,
      liftRadius: AppRadius.smR,
      onTap: onTap,
      label: label,
      builder: (context, hover, focus) => Container(
        height: 40,
        // 150 of words (`.d-bar-back>span`), the chevron and the room round
        // them.
        constraints: const BoxConstraints(maxWidth: 186),
        padding: const EdgeInsets.only(left: 2, right: 8),
        decoration: BoxDecoration(
          color: hover ? t.hover : null,
          border: focus ? Border.all(color: t.accent, width: 2) : null,
          borderRadius: AppRadius.smR,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            KitIcon(Icons.chevron_left, size: 26, color: t.fg),
            Flexible(
              child: AnimatedSize(
                duration: KitD.dur(context, AppMotion.durBase),
                curve: AppMotion.easeOut,
                alignment: Alignment.centerLeft,
                child: showLabel
                    ? Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTheme.fontSans,
                          fontSize: 15,
                          height: 20 / 15,
                          fontWeight: FontWeight.w500,
                          color: t.fg,
                        ),
                      )
                    : const SizedBox(height: 0, width: 0),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _link(
    BuildContext context,
    String label,
    VoidCallback onTap, {
    required bool chevron,
  }) {
    final t = Tokens.of(context);
    return KitDTap(
      // §49's ghost face (`.src-back`, F-227): its 8 each side and 44 tall
      // are a hitbox past the words, shown while it is up.
      lift: KitLiftFace.ghost,
      liftRadius: AppRadius.smR,
      onTap: onTap,
      label: label,
      builder: (context, hover, focus) {
        final fg = hover ? t.fg : t.fgMuted;
        return Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: focus
              ? BoxDecoration(
                  border: Border.all(color: t.accent, width: 2),
                  borderRadius: AppRadius.smR,
                )
              : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (chevron) ...[
                KitIcon(Icons.chevron_left, size: 15, color: fg),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitText.label(context, color: fg),
                ),
              ),
              if (separator) ...[
                const SizedBox(width: 18),
                Transform.rotate(
                  angle: 20 * math.pi / 180,
                  child: Container(width: 1, height: 12, color: t.borderStrong),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// §31 — **SectionHead**, the edition's head for listing pages: a serif title,
/// an optional `label` meta on its baseline, and the head's actions at the
/// trailing edge (they wrap under the title when they do not fit). It draws no
/// rule: the page's line passes behind it (§54). [small]: a 22px title (Home's
/// *Recently added*). A meta that states a figure is a measurement: pass null
/// while its read is out.
class KitSectionHead extends StatelessWidget {
  final String title;
  final String? meta;
  final bool small;
  final List<Widget> actions;

  /// A page's first head in its column has no top margin, nor has one whose
  /// section brings its own.
  final bool flushTop;

  /// Between the head and what it is over: 30, 10 where [small].
  final double? gap;

  /// The page's line crosses over the section here (§54); false for a head it
  /// goes by.
  final bool crossed;

  const KitSectionHead(
    this.title, {
    super.key,
    this.meta,
    this.small = false,
    this.actions = const [],
    this.flushTop = false,
    this.gap,
    this.crossed = true,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final phone = KitD.phone(context);
    final top = flushTop || small ? 0.0 : (phone ? 56.0 : 76.0);
    final size = small ? 22.0 : 28.0;
    // The meta stands on the title's baseline, as web's `align-items: baseline`
    // sets it: a Wrap lines its children up by their boxes, so the difference
    // between the two faces' descents goes under the smaller one.
    final titleBlock = Wrap(
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 16,
      runSpacing: 8,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: AppTheme.serif(
              small ? SerifRole.heading : SerifRole.display,
              t,
              fontSize: size,
              height: 1.15,
              color: t.fg,
            ),
          ),
        ),
        if (meta != null)
          Padding(
            padding: EdgeInsets.only(bottom: small ? 2 : 3.7),
            child: Text(
              meta!,
              style: KitText.label(context, color: t.fgSubtle),
            ),
          ),
      ],
    );
    return PageHead(
      inset: top,
      crossed: crossed,
      child: Padding(
        padding: EdgeInsets.only(
          top: top + (small ? 12 : 17),
          bottom: gap ?? (small ? 10 : 30),
        ),
        child: actions.isEmpty
            ? Align(alignment: Alignment.centerLeft, child: titleBlock)
            : _HeadFlow(
                title: titleBlock,
                actions: Wrap(
                  spacing: 20,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: actions,
                ),
              ),
      ),
    );
  }
}

/// §31's SectionHead line (web `.hx-sh`: `flex-wrap: wrap; gap: 8px 16px`,
/// the actions `margin-left: auto`): the title and its meta keep their line,
/// and the actions sit at its trailing edge when they fit beside them, else
/// they wrap under, still at the trailing edge — never the title squeezed so
/// the actions can stay beside it (the chapter opening's rule, which put a
/// phone's meta under the title and the List / Grid toggle beside it).
class _HeadFlow extends MultiChildRenderObjectWidget {
  _HeadFlow({required Widget title, required Widget actions})
    : super(children: [title, actions]);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHeadFlow();
}

class _HeadFlowData extends ContainerBoxParentData<RenderBox> {}

class _RenderHeadFlow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _HeadFlowData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _HeadFlowData> {
  static const double _gapX = 16;
  static const double _gapY = 8;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _HeadFlowData) {
      child.parentData = _HeadFlowData();
    }
  }

  @override
  void performLayout() {
    final title = firstChild!;
    final actions = childAfter(title)!;
    final bounded = constraints.hasBoundedWidth;
    final width = bounded ? constraints.maxWidth : double.infinity;
    // Actions too wide for one line take the whole width and begin at its left,
    // as a shrink-to-fit box does; on one line they stand at the right.
    actions.layout(const BoxConstraints(), parentUsesSize: true);
    final wraps = actions.size.width > width;
    if (wraps) {
      actions.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
    }
    title.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
    final t = title.parentData! as _HeadFlowData;
    final a = actions.parentData! as _HeadFlowData;
    t.offset = Offset.zero;
    if (!bounded ||
        title.size.width + _gapX + actions.size.width <= width) {
      final w = bounded
          ? width
          : title.size.width + _gapX + actions.size.width;
      // Beside the title they stand on its baseline.
      final tb = title.getDistanceToBaseline(TextBaseline.alphabetic)!;
      final ab = actions.getDistanceToBaseline(TextBaseline.alphabetic)!;
      final down = math.max(0.0, tb - ab), up = math.max(0.0, ab - tb);
      t.offset = Offset(0, up);
      a.offset = Offset(w - actions.size.width, down);
      size = constraints.constrain(
        Size(
          w,
          math.max(title.size.height + up, actions.size.height + down),
        ),
      );
      return;
    }
    a.offset = Offset(
      wraps ? 0 : width - actions.size.width,
      title.size.height + _gapY,
    );
    size = constraints.constrain(
      Size(width, title.size.height + _gapY + actions.size.height),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// §31 — **SecHead**, the numbered head of a page whose sheet carries Contents:
/// `§ {Roman}` in the serif, upright and muted, beside the serif title,
/// optional actions at the trailing edge, a hairline above every section after
/// the first. It stands BEFORE its section's content. [n] is zero-based; give it
/// the section's key from [KitSections.keyOf] so Contents can follow it.
class KitSecHead extends StatelessWidget {
  final int n;
  final String title;
  final List<Widget> actions;

  /// False when the caller places the 72 (56 on a phone) above the section
  /// itself — a section that WRAPS its body (web `SecHeadLine` in `SecD`) is
  /// measured from its hairline, as a browser measures a box without its
  /// margin, so a jump lands the hairline 24 under the top.
  final bool margin;

  /// The space above the section where a page sets its own (a service's page
  /// keeps 56 at every width, web `.dp-svc .rx-sec-d`).
  final double? above;

  const KitSecHead({
    super.key,
    required this.n,
    required this.title,
    this.actions = const [],
    this.margin = true,
    this.above,
  });

  /// The space above every section after the first (56 on a phone and on a
  /// short screen, web's `.rx-sec-d` in the §26 phone block, ADR-308).
  static double gap(BuildContext context) => KitD.phoneMast(context) ? 56 : 72;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final first = n == 0;
    return Container(
      margin:
          EdgeInsets.only(top: first || !margin ? 0 : above ?? gap(context)),
      padding: EdgeInsets.only(top: first ? 0 : 22, bottom: 20),
      decoration: first
          ? null
          : BoxDecoration(
              border: Border(top: BorderSide(color: t.borderStrong)),
            ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          ExcludeSemantics(
            child: Text(
              '§ ${KitD.numeral(n)}',
              style: AppTheme.serif(
                SerifRole.figure,
                t,
                fontSize: 32,
                height: 1,
                letterSpacing: -0.02 * 32,
                color: t.fgMuted,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: AppTheme.serif(
                  SerifRole.heading,
                  t,
                  fontSize: 28,
                  height: 1.1,
                  color: t.fg,
                ),
              ),
            ),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(width: 14),
            Wrap(spacing: 14, children: actions),
          ],
        ],
      ),
    );
  }
}

// ── §34 Switch ──────────────────────────────────────────────────────────────

/// One option of a [KitSlideSwitch].
class KitSlideOption<T> {
  final T value;
  final String label;
  final IconData? icon;
  final bool disabled;

  const KitSlideOption(
    this.value,
    this.label, {
    this.icon,
    this.disabled = false,
  });
}

enum KitSlideVariant { plain, view, priority }

/// §34 — the sliding switch: every segmented choice D draws. An outlined
/// track; the chosen option on the solid fill (`--solid` under `--solid-fg`);
/// the fill slides to the next choice over `--dur-slow` `--ease-quill`, not on
/// first paint and not under reduced motion. **It moves only when [value]
/// moves**: pressing the chosen option does nothing, and a caller that persists
/// the choice awaits its write before changing [value] (write before you move).
/// [held]: the whole control at `--held-opacity`, no pointer events, and the
/// option that was pressed draws the busy mark (§6.1 Busy): every press comes
/// through here, so the switch knows which.
class KitSlideSwitch<T> extends StatefulWidget {
  final List<KitSlideOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;

  /// The group's accessible name — required: it names the choice.
  final String label;
  final bool held;
  final KitSlideVariant variant;

  /// The options fill the track (`flex: 1 1 auto`): each its own width and an
  /// equal share of what is left.
  final bool expand;

  /// [expand] at `padding: 0 8px`, for a line with little room to give (the
  /// Library's *Order by*).
  final bool fill;

  /// Option height; 26 by default (§34), 32/36 where the phone asks.
  final double? height;

  const KitSlideSwitch({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.label,
    this.held = false,
    this.variant = KitSlideVariant.plain,
    this.expand = false,
    this.fill = false,
    this.height,
  });

  @override
  State<KitSlideSwitch<T>> createState() => _KitSlideSwitchState<T>();
}

class _KitSlideSwitchState<T> extends State<KitSlideSwitch<T>> {
  static const _labelStyle = TextStyle(
    fontFamily: AppTheme.fontSans,
    fontSize: 12.5,
    fontWeight: FontWeight.w400,
  );

  static Widget _label(String text, Color fg) => Text(
    text,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.fade,
    style: _labelStyle.copyWith(color: fg),
  );

  final GlobalKey _track = GlobalKey();
  final Map<int, GlobalKey> _keys = {};
  Rect? _box;
  bool _live = false;

  /// The option pressed, for as long as the press held the switch. A press
  /// that held nothing (a local choice) leaves nothing behind.
  T? _pressed;
  bool _hasPressed = false;

  void _press(T value) {
    setState(() {
      _pressed = value;
      _hasPressed = true;
    });
    if (value != widget.value) KitHaptics.select();
    widget.onChanged(value);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.held) setState(() => _hasPressed = false);
    });
  }

  @override
  void didUpdateWidget(KitSlideSwitch<T> old) {
    super.didUpdateWidget(old);
    if (old.held && !widget.held) _hasPressed = false;
  }

  GlobalKey _keyOf(int i) => _keys.putIfAbsent(i, () => GlobalKey());

  bool get _fills => widget.fill || widget.expand;

  /// An option's words, its glyph and the room at their sides, as drawn: the
  /// ambient style merged with the label's own (see [KitWrapSwitch]).
  double _own(BuildContext context, KitSlideOption<T> o) {
    final view = widget.variant == KitSlideVariant.view;
    final tp = TextPainter(
      text: TextSpan(
        text: o.label,
        style: DefaultTextStyle.of(context).style.merge(_labelStyle),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final words = tp.width;
    tp.dispose();
    return words +
        (o.icon == null ? 0 : (view ? 20 : 18)) +
        _sides.horizontal;
  }

  EdgeInsets get _sides {
    if (widget.fill) return const EdgeInsets.symmetric(horizontal: 8);
    final pri = widget.variant == KitSlideVariant.priority;
    return EdgeInsets.only(
      left: widget.variant == KitSlideVariant.view ? 9 : (pri ? 12 : 11),
      right: pri ? 12 : 11,
    );
  }

  /// The least room at an option's sides, once a line too short for the whole
  /// switch has taken the rest of [_sides].
  EdgeInsets get _least =>
      EdgeInsets.only(left: 4, right: 4 + _sides.right - _sides.left);

  /// The line in [_fills]' shares; where the options do not fit it, each gives
  /// up in proportion to its width, as `flex-shrink` has it.
  Widget _shared(List<Widget> options) => LayoutBuilder(
    builder: (context, c) {
      final own = [for (final o in widget.options) _own(context, o)];
      final sum = own.fold(0.0, (a, b) => a + b);
      final room = c.maxWidth - 2 * (own.length - 1);
      return Row(
        children: [
          for (final (i, option) in options.indexed) ...[
            if (i > 0) const SizedBox(width: 2),
            SizedBox(
              width: room >= sum
                  ? own[i] + (room - sum) / own.length
                  : math.max(0, own[i] * room / sum),
              child: option,
            ),
          ],
        ],
      );
    },
  );

  void _measure() {
    if (!mounted) return;
    final i = widget.options.indexWhere((o) => o.value == widget.value);
    final track = _track.currentContext?.findRenderObject() as RenderBox?;
    final opt = i < 0
        ? null
        : _keys[i]?.currentContext?.findRenderObject() as RenderBox?;
    if (track == null || opt == null || !opt.hasSize || !track.hasSize) {
      if (_box != null) setState(() => _box = null);
      return;
    }
    final o = opt.localToGlobal(Offset.zero, ancestor: track);
    final next = o & opt.size;
    if (next != _box) setState(() => _box = next);
    if (!_live) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_live) setState(() => _live = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final t = Tokens.of(context);
    final h = widget.height ?? 26;
    final view = widget.variant == KitSlideVariant.view;
    final box = _box;
    final options = <Widget>[];
    for (var i = 0; i < widget.options.length; i++) {
      final o = widget.options[i];
      final on = o.value == widget.value;
      final own = _fills ? null : _own(context, o);
      final opt = KitDTap(
        key: _keyOf(i),
        label: o.label,
        selected: on,
        enabled: !o.disabled,
        onTap: on ? () {} : () => _press(o.value),
        // §49: the option under the hand — a mouse, or a finger held past the
        // press delay — only tints, inside the track that lifts whole.
        builder: (context, mouse, focus) => KitLift.builder(
          moves: false,
          enabled: !o.disabled && !on,
          builder: (context, held, _) {
          final hover = mouse || held > 0;
          final fg = on ? t.solidFg : (hover ? t.fg : t.fgMuted);
          return AnimatedContainer(
            duration: KitD.dur(context, AppMotion.durBase),
            curve: AppMotion.easeOut,
            height: h,
            constraints: own == null ? null : BoxConstraints(minWidth: own),
            padding: _least,
            decoration: BoxDecoration(
              // Until the fill is measured the chosen option paints its own
              // solid, so its label is never --solid-fg on paper. §49: the
              // option under the hand only tints, inside the track.
              color: on && box == null
                  ? t.solid
                  : (hover && !on ? t.hover : null),
              borderRadius: AppRadius.controlR(24),
              border: focus ? Border.all(color: t.accent, width: 2) : null,
            ),
            child: Align(
              widthFactor: 1,
              child: Opacity(
                opacity: o.disabled ? AppSpacing.heldOpacity : 1,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (o.icon != null) ...[
                      KitGlyph(o.icon!, size: 14, color: fg),
                      SizedBox(width: view ? 6 : 4),
                    ],
                    Flexible(child: _label(o.label, fg)),
                    if (widget.held && _hasPressed && _pressed == o.value)
                      KitBusyMark(size: 13, color: fg),
                  ],
                ),
              ),
            ),
          );
        },
        ),
      );
      // Its own width, or its part of a line that is short of the whole.
      options.add(own == null
          ? opt
          : Flexible(flex: math.max(1, (own * 10).round()), child: opt));
    }
    final track = Container(
      key: _track,
      // 3 in all, as web's, whose edge is painted inside its padding: a
      // [Container] adds a border's own 1 to what it is given.
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        borderRadius: AppRadius.controlR(32),
        border: Border.all(color: t.borderStrong),
      ),
      child: Stack(
        children: [
          if (box != null)
            AnimatedPositioned(
              duration: _live
                  ? KitD.dur(context, AppMotion.durSlow)
                  : Duration.zero,
              curve: AppMotion.easeQuill,
              left: box.left - 3,
              top: box.top - 3,
              width: box.width,
              height: box.height,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: t.solid,
                    borderRadius: AppRadius.controlR(24),
                  ),
                ),
              ),
            ),
          if (_fills)
            _shared(options)
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, option) in options.indexed) ...[
                  if (i > 0) const SizedBox(width: 2),
                  option,
                ],
              ],
            ),
        ],
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.label,
      child: IgnorePointer(
        ignoring: widget.held,
        child: Opacity(
          opacity: widget.held ? AppSpacing.heldOpacity : 1,
          // §49: the switch lifts WHOLE — the track rises with its thumb,
          // keeping its outline; no option rises out of it on its own.
          child: KitLift(
            whole: true,
            radius: AppRadius.controlR(32),
            enabled: !widget.held,
            child: track,
          ),
        ),
      ),
    );
  }
}

// ── §32 List / Grid ─────────────────────────────────────────────────────────

/// §32 — the app-wide List / Grid choice, read: [builder] gets `list` or
/// `grid` and is rebuilt on every change, whichever toggle made it.
class KitSourceView extends StatefulWidget {
  final Widget Function(BuildContext context, String view) builder;

  const KitSourceView({super.key, required this.builder});

  @override
  State<KitSourceView> createState() => _KitSourceViewState();
}

class _KitSourceViewState extends State<KitSourceView> {
  @override
  void initState() {
    super.initState();
    LocalFlags.ensureLoaded();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: LocalFlags.sourceView,
    builder: (context, v, _) => widget.builder(context, v),
  );
}

/// §32 — the toggle: a §34 Switch, variant *view*, *List* and *Grid*, named
/// *Show sources as*. Only listings of sources get it, and the caller leaves
/// it out while the listing is empty. Writes before it moves.
class KitViewToggle extends StatelessWidget {
  const KitViewToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final phone = KitD.phone(context);
    return KitSourceView(
      builder: (context, view) => KitSlideSwitch<String>(
        variant: KitSlideVariant.view,
        label: 'Show sources as',
        height: phone ? 32 : 26,
        value: view,
        onChanged: (v) => LocalFlags.setSourceView(v),
        options: const [
          KitSlideOption('list', 'List', icon: Icons.view_agenda_outlined),
          KitSlideOption('grid', 'Grid', icon: Icons.grid_view),
        ],
      ),
    );
  }
}

/// §32 — the shelves' toggle (5.107.0, ADR-300): on the Shelves index and
/// the shelf map only, the same Switch with a third option, *Map* (the map
/// glyph), named *Show the shelves as*. *Map* is a PAGE, never a value of
/// `nl-source-view`: [onMap] opens it. On the map ([map] true) *Map* is on,
/// and *List* or *Grid* sets the choice — written before it moves — then
/// [onLeave] returns to the index.
class KitShelvesViewToggle extends StatelessWidget {
  final bool map;
  final VoidCallback onMap;
  final VoidCallback? onLeave;

  const KitShelvesViewToggle({
    super.key,
    this.map = false,
    required this.onMap,
    this.onLeave,
  });

  @override
  Widget build(BuildContext context) {
    final phone = KitD.phone(context);
    return KitSourceView(
      builder: (context, view) => KitSlideSwitch<String>(
        key: const Key('shelves-view-toggle'),
        variant: KitSlideVariant.view,
        label: 'Show the shelves as',
        height: phone ? 32 : 26,
        value: map ? 'map' : view,
        onChanged: (v) async {
          if (v == 'map') {
            if (!map) onMap();
            return;
          }
          await LocalFlags.setSourceView(v);
          if (map) onLeave?.call();
        },
        options: const [
          KitSlideOption('list', 'List', icon: Icons.view_agenda_outlined),
          KitSlideOption('grid', 'Grid', icon: Icons.grid_view),
          KitSlideOption('map', 'Map', icon: KitMapGlyph.icon),
        ],
      ),
    );
  }
}

// ── §35 Shelf tag ───────────────────────────────────────────────────────────

/// The label's spine: the shelf's color pressed into ink (`.d-tag::before`).
Color kitTagSpine(Color shelf) => mixOklab(shelf, AppColors.coverInk700, 0.72);

/// §35 — a source's shelf as a cloth label (UI-only at 5.98.0; web
/// `kit/d/ShelfTag.jsx`, `.d-tag`): a 6×15 spine in the shelf's cloth
/// ([kitTagSpine], shaded on its trailing edge) leads the title in serif
/// `name` 15/1 in `--fg`, on the shelf's colour at 13% and ringed in it at 36%
/// (an inset 1px), 26 tall, `0 10px 0 7px`, gap 7, radius `--r-c-24`; the
/// colour is the label's, never the text's. *Unshelved*: no ground, ring or
/// leading padding, a hollow spine (1.25 `--border-strong`), upright
/// `reading` in `--fg-muted` — quieter than a shelf. While the shelves read is refused
/// ([KitShelvesRead]), *—* for a source whose own `tag_ids` say it is shelved
/// (INV-24; [noShelfWord], F-201), drawn bare: a label would claim a shelf
/// nobody read. [row]: a register row's cell (`.reg-shelf`), placed by its
/// host. [trailing]: Filing's chip (`.hx-d .ms-shelf`), the same label with
/// its remove control inside and `0 4px 0 7px`.
///
/// A shelf OFFERED is this label too (UI-only at 5.114.0, Xavier 2026-12-13;
/// `features/shelf-chooser-label.md`): [noneWord] is a chooser's own word for
/// choosing no shelf (*Leave unshelved*, *Top level*), drawn as *Unshelved*
/// is and set in 7 ([inset]) so its hollow spine stands in line with the
/// shelves'; [name] is the name as a chooser draws it (the picker's matched
/// run in bold; the split editor's field), and [expand] with [height] 32 is
/// the split editor's label stretched to its row.
///
/// The name's line box is 1.3 (web `.d-tag-t`, 2026-12-13): an ellipsized
/// name is clipped to its box, and at 1 that box ended inside the
/// descenders, so a long shelf lost the tails of its g, y and p.
class KitShelfTag extends StatelessWidget {
  final String? title;

  /// The shelf's colour, resolved for the theme; null draws `--border-strong`.
  final Color? color;
  final bool row;

  /// The source, so a null [title] can tell "on none" from "not read".
  final Document? doc;

  /// The chip's remove control, last inside the label.
  final Widget? trailing;

  /// A chooser's word for no shelf; with no [title], the unshelved state
  /// under this word rather than [noShelfWord]'s.
  final String? noneWord;

  /// Set the none word's spine in by the label's leading 7, as a chooser's
  /// column of spines needs.
  final bool inset;

  /// The name as the host draws it, in the label's type; the label keeps
  /// [title] for its accessible name.
  final Widget? name;

  /// Fill the width the host gives (the split editor's part).
  final bool expand;
  final double height;

  /// The host always gives a bounded width (a chooser row, a select's
  /// trigger), so the label asks no [LayoutBuilder] — which cannot answer an
  /// intrinsic size, and the select sizes itself by one ([IntrinsicWidth]).
  final bool bounded;

  const KitShelfTag({
    super.key,
    this.title,
    this.color,
    this.row = false,
    this.doc,
    this.trailing,
    this.noneWord,
    this.inset = false,
    this.name,
    this.expand = false,
    this.height = 26,
    this.bounded = false,
  });

  /// `rgba(0,0,0,.25)`, the spine's `inset -1.5px 0 2px` shade.
  static const _shade = Color(
    0x40000000,
  ); // literal-ok: the reference's rgba(0,0,0,.25) shade on the spine's cloth — a scrim under its alpha, as the covers' is

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final none = title == null || title!.isEmpty;
    final text = none
        ? (noneWord ?? noShelfWord(doc, KitShelvesRead.refused(context)))
        : title!;
    final dash = none && noneWord == null && text != 'Unshelved';
    final style = AppTheme.serif(
      none && !dash ? SerifRole.reading : SerifRole.name,
      t,
      fontSize: 15,
      height: 1.3,
      letterSpacing: -0.005 * 15,
      color: none ? t.fgMuted : t.fg,
    );
    final shelf = color ?? t.borderStrong;
    final spine = dash
        ? null
        : Container(
            width: 6,
            height: 15,
            decoration: BoxDecoration(
              color: none ? null : kitTagSpine(shelf),
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(1),
                right: Radius.circular(2),
              ),
              border: none
                  ? Border.all(color: t.borderStrong, width: 1.25)
                  : null,
            ),
            foregroundDecoration: none
                ? null
                : const BoxDecoration(
                    borderRadius: BorderRadius.horizontal(
                      left: Radius.circular(1),
                      right: Radius.circular(2),
                    ),
                    gradient: LinearGradient(
                      colors: [
                        Color(0x00000000),
                        Color(0x00000000),
                        _shade,
                      ], // literal-ok: a clear stop and the reference's rgba(0,0,0,.25) shade, the spine's inset shadow on its trailing edge
                      stops: [0, 0.4, 1],
                    ),
                  ),
          );
    Widget build(bool finite) {
      final Widget word = none || name == null
          ? Text(
              text,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: style,
            )
          : DefaultTextStyle.merge(
              style: style,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              child: name!,
            );
      final row = Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (spine != null) ...[spine, const SizedBox(width: 7)],
          if (expand)
            Expanded(child: word)
          else if (finite)
            Flexible(child: word)
          else
            word,
        ],
      );
      // An editable name (the split editor's field) keeps its own
      // semantics; a drawn one is read as the label's text.
      final named = name != null && !none
          ? row
          : Semantics(label: text, excludeSemantics: true, child: row);
      if (dash) return named;
      final body = trailing == null
          ? named
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (finite) Flexible(child: named) else named,
                const SizedBox(width: 7),
                trailing!,
              ],
            );
      return Container(
        // A name being written (§38.1) wraps, and its label grows with it.
        height: expand ? null : height,
        constraints: expand ? BoxConstraints(minHeight: height) : null,
        padding: EdgeInsets.only(
          left: none ? (inset ? 7 : 0) : (height > 26 ? 8 : 7),
          right: trailing == null ? 10 : 4,
          top: expand ? 5 : 0,
          bottom: expand ? 5 : 0,
        ),
        decoration: none
            ? null
            : BoxDecoration(
                color: shelf.withValues(alpha: shelf.a * 0.13),
                borderRadius: AppRadius.controlR(height > 26 ? 32 : 24),
                border: Border.all(
                  color: shelf.withValues(alpha: shelf.a * 0.36),
                ),
              ),
        child: body,
      );
    }

    return bounded
        ? build(true)
        : LayoutBuilder(builder: (context, c) => build(c.maxWidth.isFinite));
  }
}

/// The split editor's part name, written on its own §35 label (UI-only at
/// 5.114.0, Xavier 2026-12-13; web `SplitReview`'s `.d-tag.split-part-tag`):
/// the label in the colour the new shelf gets, stretched to the row and 32
/// tall, the field in the label's serif with no box of its own, and the
/// accent ring while it is typed in.
class KitShelfNameField extends StatefulWidget {
  final TextEditingController controller;
  final Color? color;
  final String? placeholder;
  final bool enabled;
  final String? semanticsLabel;

  const KitShelfNameField({
    super.key,
    required this.controller,
    this.color,
    this.placeholder,
    this.enabled = true,
    this.semanticsLabel,
  });

  @override
  State<KitShelfNameField> createState() => _KitShelfNameFieldState();
}

class _KitShelfNameFieldState extends State<KitShelfNameField> {
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _focus.removeListener(_changed);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final style = AppTheme.serif(
      SerifRole.name,
      t,
      fontSize: 15,
      height: 1.3,
      letterSpacing: -0.005 * 15,
      color: t.fg,
    );
    final field = TextField(
      controller: widget.controller,
      focusNode: _focus,
      enabled: widget.enabled,
      // §38.1: a long name wraps; Return is still Done.
      minLines: 1,
      maxLines: null,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.done,
      inputFormatters: [
        FilteringTextInputFormatter.deny(
          RegExp(r'\s*[\r\n]+\s*'),
          replacementString: ' ',
        ),
      ],
      style: style,
      cursorColor: t.accent,
      // No box of its own: the label is the field (each border state by
      // name, as KitTextField's, F-08).
      decoration: InputDecoration(
        isDense: true,
        filled: false,
        contentPadding: EdgeInsets.zero,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        hintText: widget.placeholder,
        hintStyle: style.copyWith(color: t.fgSubtle),
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.enabled ? _focus.requestFocus : null,
      child: Container(
        // `outline: 2px solid --accent; outline-offset: 2px` while typed in.
        padding: const EdgeInsets.all(2),
        decoration: _focus.hasFocus
            ? BoxDecoration(
                borderRadius: AppRadius.controlR(36),
                border: Border.all(color: t.accent, width: 2),
              )
            : BoxDecoration(
                borderRadius: AppRadius.controlR(36),
                border: Border.all(
                  color: const Color(0x00000000),
                  width: 2,
                ), // literal-ok: a clear ring holding the focus ring's room, so the label never moves
              ),
        child: Semantics(
          textField: true,
          label: widget.semanticsLabel,
          child: KitShelfTag(
            title: widget.controller.text.isEmpty
                ? ' '
                : widget.controller.text,
            color: widget.color,
            expand: true,
            height: 32,
            name: field,
          ),
        ),
      ),
    );
  }
}

/// An import row's shelves (5.59.0, ADR-213; web `.import-row-shelves`): every
/// shelf holding the document as a §35 label, the home shelf first, wrapping
/// `6px 8px` apart, 6 under the title; *Unshelved* when none (*—* for a shelved
/// [doc] while the shelves read is refused, F-201). `(title, colour)` — the
/// colour already resolved for the theme.
class KitImportShelves extends StatelessWidget {
  final List<(String, Color?)> shelves;

  /// The imported source, which says whether it is shelved at all.
  final Document? doc;

  const KitImportShelves({super.key, required this.shelves, this.doc});

  @override
  Widget build(BuildContext context) {
    // 4 here and the card's own 2 under its title make web's margin-top 6.
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: shelves.isEmpty
          ? KitShelfTag(row: true, doc: doc)
          : Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final (title, color) in shelves)
                  KitShelfTag(title: title, color: color, row: true),
              ],
            ),
    );
  }
}

// ── §36 Row hover ───────────────────────────────────────────────────────────

/// §36 — every D list row hovers the way the Activity feed does: a rounded
/// `--hover` fill reaching [reach] past the row's text on each side (0 for a
/// row with padding of its own), the text staying on the column's edge and the
/// rule straight; keyboard focus draws the same shape as a 2px accent outline.
/// No hover on touch. [onTap] null is a row with no hover at all.
///
/// A row whose own parts answer the hover too (an Echo's arrow that steps
/// right, kit §43) passes [builder] instead of [child], and is handed the
/// same hover the fill reads — one pointer, one state.
class KitRowHover extends StatelessWidget {
  final Widget? child;
  final Widget Function(BuildContext context, bool hover)? builder;
  final VoidCallback? onTap;
  final String? label;
  final double reach;

  const KitRowHover({
    super.key,
    this.child,
    this.builder,
    this.onTap,
    this.label,
    this.reach = 12,
  }) : assert((child == null) != (builder == null),
            'a row hover takes a child or a builder, never both');

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return KitDTap(
      onTap: onTap,
      label: label,
      // §49's plate face: while the row is up its plate becomes the surface
      // with the `--lift-edge` hairline (F-227) and casts the lift shadow,
      // and the row rises with it.
      builder: (context, hover, focus) => KitLift.builder(
        enabled: onTap != null,
        child: builder?.call(context, hover) ?? child!,
        builder: (context, lift, row) => Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: -reach,
              right: -reach,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(
                      painter: KitLiftShadowPainter(
                        shadows: KitLift.shadowOf(context),
                        radius: AppRadius.smR,
                        fill: t.surface,
                        edge: KitLiftChrome.of(context)
                            ? null
                            : t.liftEdge.color,
                        lift: lift,
                      ),
                    ),
                    AnimatedOpacity(
                      opacity: hover || focus ? 1 : 0,
                      duration: KitD.dur(context, AppMotion.durFast),
                      curve: AppMotion.easeOut,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: hover ? t.hover : null,
                          borderRadius: AppRadius.smR,
                          border: focus
                              ? Border.all(color: t.accent, width: 2)
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            row!,
          ],
        ),
      ),
    );
  }
}

// ── §32 Register row ────────────────────────────────────────────────────────

/// The 6px accent unread dot on a row (`.unread-dot`).
class KitUnreadDot extends StatelessWidget {
  const KitUnreadDot({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 6,
    height: 6,
    decoration: BoxDecoration(
      color: Tokens.of(context).accent,
      shape: BoxShape.circle,
    ),
  );
}

/// What a source still being read is doing, in the row's words (web
/// `stageOf`). The vocabulary is OPEN — anything unknown is *Being read*; a
/// stalled run says so and its bar stops (ADR-108). Null for a source that is
/// not being read.
({String label, bool live})? kitStageOf(Document d, [DateTime? now]) {
  if (d.status != DocumentStatus.queued &&
      d.status != DocumentStatus.processing) {
    return null;
  }
  if (d.isStalled(now)) return (label: 'Stalled', live: false);
  if (d.status == DocumentStatus.queued) return (label: 'Queued', live: false);
  const stage = {
    'embedding': 'Indexing passages',
    'extraction': 'Reading the text',
    'extracting': 'Reading the text',
    'chunking': 'Finding passages',
    'syncing': 'Syncing',
  };
  return (label: stage[d.processingStage] ?? 'Being read', live: true);
}

/// §32 — the register row: a source in List, a link to it, five cells — the
/// date it was added (sans 12), the title (serif, one line) led by the unread
/// dot while it has never been opened, the author (italic), its shelves — a §35
/// tag for every shelf holding it directly, its home shelf first, wrapping
/// (UI-only at 5.118.0; *Unshelved* on none) — and its word count (sans 12,
/// trailing; an EMPTY cell when never taken, ADR-109; passages until
/// 2026-12-25). In a column 760 or
/// narrower author and shelves drop. A source still being read ([kitStageOf]) draws its stage —
/// a bar and the stage word — in the shelf cell, no dot and an empty count.
/// [lead] replaces the date cell: the Library's rank (`01`) when its
/// catalogue is ordered by Longest (web `RegisterRow`'s `lead`). A
/// source from a connected service carries §53's sync mark after its title
/// (5.118.0, ADR-311).
class KitRegisterRow extends StatelessWidget {
  final Document doc;

  /// Every shelf holding the source directly, its home shelf first
  /// ([kitShelfModel]'s `shelvesOf`); null or empty draws *Unshelved*.
  final List<KitShelfNode>? shelves;
  final VoidCallback? onOpen;
  final String? lead;

  const KitRegisterRow({
    super.key,
    required this.doc,
    this.shelves,
    this.onOpen,
    this.lead,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final stage = kitStageOf(doc);
    final n = doc.wordCount;
    final title = doc.title.isEmpty ? 'Untitled' : doc.title;
    final unread = stage == null && doc.viewCount == 0;
    return KitSourceLink(
      docId: doc.id,
      onOpen: onOpen,
      builder: (context, open) => KitRowHover(
        onTap: open,
        label: '$title${unread ? ' (unread)' : ''}',
        child: LayoutBuilder(
          builder: (context, c) {
            final narrow = c.maxWidth <= KitD.regNarrow;
            final date = Text(
              lead ??
                  (doc.createdAt == null
                      ? ''
                      : KitD.shortDate(doc.createdAt!)),
              maxLines: 1,
              style: KitText.count(context),
            );
            final titleCell = Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (unread) ...[const KitUnreadDot(), const SizedBox(width: 8)],
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.serif(
                      SerifRole.name,
                      t,
                      fontSize: 17,
                      height: 23 / 17,
                      color: t.fg,
                    ),
                  ),
                ),
                // §53: a source from a connected service carries its sync
                // mark after the title, which gives way (ellipsis) before the
                // mark does — 8 after it, 1 down; not on a row still being
                // read, which is not yet anything a service keeps in sync.
                if (stage == null && kitFromService(doc)) ...[
                  const SizedBox(width: 8),
                  Transform.translate(
                    offset: const Offset(0, 1),
                    child: KitSyncMark(doc: doc),
                  ),
                ],
              ],
            );
            final author = Text(
              doc.author ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.serif(
                SerifRole.aside,
                t,
                fontSize: 15,
                fontStyle: FontStyle.italic,
                color: t.fgLede,
              ),
            );
            // Wide, the stage takes the shelf cell's track; in a column 760
            // or narrower it is web's `auto` track — its own width, beside a
            // title that takes the rest (a Flexible inside an unbounded cell
            // threw, and Home's phone drew no reading row at all).
            final stageWord = stage == null
                ? null
                : Text(
                    stage.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitText.label(context, color: t.accentText),
                  );
            final stageCell = stage == null
                ? null
                : Row(
                    mainAxisSize: narrow ? MainAxisSize.min : MainAxisSize.max,
                    children: [
                      // `.reg-stage .hx-prog`: §50, 32 wide, its em 10.
                      SizedBox(
                        width: 32,
                        child: KitProgress(waiting: !stage.live, size: 10),
                      ),
                      const SizedBox(width: 10),
                      if (narrow) stageWord! else Flexible(child: stageWord!),
                    ],
                  );
            final count = Text(
              stage != null || n == null ? '' : kitThousands(n),
              textAlign: TextAlign.right,
              maxLines: 1,
              style: KitText.count(context, color: t.fgMuted),
            );
            final cells = <Widget>[
              SizedBox(width: narrow ? 52 : 62, child: date),
              const SizedBox(width: 18),
              Expanded(flex: narrow ? 10 : 15, child: titleCell),
            ];
            if (!narrow) {
              cells
                ..add(const SizedBox(width: 18))
                ..add(Expanded(flex: 10, child: author))
                ..add(const SizedBox(width: 18))
                ..add(
                  Expanded(
                    flex: 8,
                    child:
                        stageCell ??
                        Align(
                          alignment: Alignment.centerLeft,
                          // Web `.reg-shelf`: the tags wrap, 6 between lines
                          // and 8 between tags, as wide as they are.
                          child: shelves == null || shelves!.isEmpty
                              ? KitShelfTag(row: true, doc: doc)
                              : Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    for (final s in shelves!)
                                      KitShelfTag(
                                        title: s.title,
                                        color: AppColors.shelfColor(
                                          s.color,
                                          dark: t.isDark,
                                        ),
                                        row: true,
                                        doc: doc,
                                      ),
                                  ],
                                ),
                        ),
                  ),
                );
            } else if (stageCell != null) {
              cells
                ..add(const SizedBox(width: 18))
                ..add(stageCell);
            }
            if (!(narrow && stageCell != null)) {
              cells
                ..add(const SizedBox(width: 18))
                ..add(SizedBox(width: 52, child: count));
            }
            return Container(
              padding: const EdgeInsets.fromLTRB(0, 12, 8, 12),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: t.rule)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: cells,
              ),
            );
          },
        ),
      ),
    );
  }
}

// ── §38 Composer ────────────────────────────────────────────────────────────

/// §38 — a composer that starts ONE line tall and grows with its text to
/// about seven lines (172px), then scrolls inside; a change of width rewraps
/// it. Sans 16/24 in `--fg`, `7px 0`, no border; the placeholder in
/// `--fg-subtle`. Enter and Shift+Enter are the host's (Ask's, Support's).
class KitGrowField extends StatelessWidget {
  final TextEditingController controller;
  final String placeholder;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final double max;

  /// The words stay as they are while a write is out (kit §46 rule 2, a
  /// note's *Saving…*): shown, selectable, not editable.
  final bool readOnly;

  /// Lines tall while empty: one for §38's composers (Ask, Support), three
  /// for §46's note (Xavier 2026-12-10: one line read as a one-line input).
  /// The placeholder wraps within them.
  final int minLines;

  /// §46's note is written in the reading serif, 17 on the same 24.
  final bool serif;

  const KitGrowField({
    super.key,
    required this.controller,
    required this.placeholder,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.max = 172,
    this.minLines = 1,
    this.readOnly = false,
    this.serif = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final style = serif
        ? AppTheme.serif(
            SerifRole.reading,
            t,
            fontSize: 17,
            height: 24 / 17,
            letterSpacing: 0,
            color: t.fg,
          )
        : KitText.body(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: max),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        enabled: enabled,
        readOnly: readOnly,
        minLines: minLines,
        maxLines: null,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        textInputAction: TextInputAction.newline,
        style: style,
        cursorColor: t.accent,
        // §38's field has no border and no fill — its dock is its frame — so
        // the app's input theme (an outlined, filled box) is overridden here,
        // once, for every composer (Ask's, Support's).
        decoration: InputDecoration(
          isCollapsed: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 7),
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          hintText: placeholder,
          hintMaxLines: minLines,
          hintStyle: style.copyWith(color: t.fgSubtle),
        ),
      ),
    );
  }
}

// ── The skeleton lines (web `.hx-skel-set`) ─────────────────────────────────

/// One skeleton line's form: a [width] fraction of the column (null → whole)
/// and [tall] for a headline's 40px bar (`.hx-skel.h1`).
class KitSkelLine {
  final double? width;
  final bool tall;
  const KitSkelLine([this.width, this.tall = false]);
}

/// A D page's loading lines (web `.hx-skel-set`, W2's kit request): bars 12
/// tall (a headline's 40), radius 4 (6), 10 apart, 16 above, solid in the
/// theme's own ink as an overlay (`--hover-strong`), so they read a step off
/// whatever they sit on (page, sheet, the letter's paper) in both themes
/// (kit §29, W3). They are set, not swept (2026-12-11): each line writes
/// itself in from its start edge, 140ms behind the one above, holds while the
/// read is out, fades in the same order and is set again — one 2.8s cycle.
/// Under reduced motion they stand fully drawn and still.
/// Never `--surface-sunken`: it is darker than the dark page, and the lines
/// drew as near-black bars. Hidden from assistive technology; the region is
/// busy.
/// [center] centres the bars (the letter card's loading head).
class KitSkeletonLines extends StatefulWidget {
  final List<KitSkelLine> lines;
  final bool center;
  final double top;

  const KitSkeletonLines({
    super.key,
    this.lines = const [KitSkelLine(0.6), KitSkelLine(), KitSkelLine(0.7)],
    this.center = false,
    this.top = 16,
  });

  @override
  State<KitSkeletonLines> createState() => _KitSkeletonLinesState();
}

class _KitSkeletonLinesState extends State<KitSkeletonLines>
    with SingleTickerProviderStateMixin {
  // One cycle for every line: web's `hx-skel-write`, 2.8s.
  static const _cycleMs = 2800;
  // Line n runs this far behind line n-1 (web's `--i * 140ms`).
  static const _staggerMs = 140;

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _cycleMs),
  );
  bool _still = false;
  // Web's delay runs once, before the first cycle, and its `both` fill holds
  // each line unset through it; after that the lines loop on their offsets.
  bool _first = true;
  double _last = 0;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (_c.value < _last) _first = false;
      _last = _c.value;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = KitD.still(context);
    if (_still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Line [i]'s (scaleX, opacity) at the controller's [t]: written in from
  /// its start edge over the first 30% (`--ease-quill`), held to 82%, faded
  /// out by 94%, and gone until it is set again. The keyframes, segment by
  /// segment, as web's are timed.
  /// On the [first] cycle a line still inside its delay is unset (scaleX 0),
  /// as web's `both` fill draws it, not wrapped into the previous cycle's fade.
  static (double, double) _lineAt(double t, int i, {bool first = false}) {
    final lag = i * _staggerMs / _cycleMs;
    if (first && t < lag) return (0, 1);
    final p = (t - lag) % 1.0;
    if (p < 0.30) return (AppMotion.easeQuill.transform(p / 0.30), 1);
    if (p < 0.82) return (1, 1);
    if (p < 0.94) {
      return (1, 1 - AppMotion.easeQuill.transform((p - 0.82) / 0.12));
    }
    return (1, 0);
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    Widget bar(KitSkelLine l, int i) {
      final line = Container(
        height: l.tall ? 40 : 12,
        decoration: BoxDecoration(
          color: t.hoverStrong,
          borderRadius: BorderRadius.circular(l.tall ? 6 : 4),
        ),
      );
      if (_still) return line;
      return AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final (scale, opacity) = _lineAt(_c.value, i, first: _first);
          return Opacity(
            opacity: opacity,
            child: Transform.scale(
              scaleX: scale,
              scaleY: 1,
              alignment: AlignmentDirectional.centerStart,
              child: child,
            ),
          );
        },
        child: line,
      );
    }
    return ExcludeSemantics(
      child: Padding(
        padding: EdgeInsets.only(top: widget.top),
        child: LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth.isFinite ? c.maxWidth : 320.0;
          return Column(
            crossAxisAlignment: widget.center
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < widget.lines.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                SizedBox(
                  width: w * (widget.lines[i].width ?? 1),
                  child: bar(widget.lines[i], i),
                ),
              ],
            ],
          );
        }),
      ),
    );
  }
}

/// §40's late content: what arrives after a page has settled rises 4 and
/// fades in, once, over 300ms on the quill ease (web `kit/d/motion.js`
/// `ARRIVE_MS`). Still under reduced motion. It plays when it is first built,
/// so a host builds it only once its content is whole (the setup strip).
class KitArrive extends StatefulWidget {
  final Widget child;
  const KitArrive({super.key, required this.child});

  /// `ARRIVE_MS`, and the rise.
  static const Duration dur = Duration(milliseconds: 300);
  static const double rise = 4;

  @override
  State<KitArrive> createState() => _KitArriveState();
}

class _KitArriveState extends State<KitArrive>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: KitArrive.dur,
  );
  late final Animation<double> _v = CurvedAnimation(
    parent: _c,
    curve: AppMotion.easeQuill,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isDismissed) {
      KitD.still(context) ? _c.value = 1 : _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _v,
    child: widget.child,
    builder: (context, child) => Opacity(
      opacity: _v.value,
      child: Transform.translate(
        offset: Offset(0, KitArrive.rise * (1 - _v.value)),
        child: child,
      ),
    ),
  );
}
