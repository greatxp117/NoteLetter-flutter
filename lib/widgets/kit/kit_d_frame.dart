import 'dart:math' as math;
import 'dart:async' show Timer;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart' show Icons, Scaffold;
import 'package:flutter/rendering.dart'
    show
        BoxHitTestEntry,
        BoxHitTestResult,
        ContainerBoxParentData,
        ContainerRenderObjectMixin,
        RenderAbstractViewport,
        RenderBoxContainerDefaultsMixin,
        RenderConstrainedBox,
        RenderProxyBox;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_motion.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_part.dart' show PageMarkList, PageMarks;
import '../../theme/tokens.dart';
import 'kit_page_line.dart';
import 'kit_bleed.dart';
import 'kit_lift.dart';
import 'kit_back_swipe.dart';
import 'kit_d_parts.dart';
import 'kit_frame.dart' show KitScrollView;
import 'kit_shell.dart' show KitGlyph, KitShellCompact;
import 'kit_text.dart';
import 'kit_busy_mark.dart';
import 'kit_icon.dart';
import 'kit_leave.dart';
import 'kit_underline.dart';

// ── Direction D's frame (component-kit §26–§30) ─────────────────────────────
//
// Every D page composes [KitDPage]: the masthead (§26) with the one toolbar
// (§27), the settings panel (§28), the sheet beside the main column (§29) —
// which at 1024 and under drops from the phone's bar (§30.1), the page's own —
// and the page's tools registered for the tab bar, which lives outside it.
// Web: `src/kit/d/Page.jsx`, `Masthead.jsx`, `Panel.jsx`, `Sheet.jsx`,
// `pageTools.js`.

// ── §27 Registration ────────────────────────────────────────────────────────

/// The two D scrims (fixed, not paired): the panel's and the dropped sheet's.
class AppColorsScrim {
  AppColorsScrim._();
  static const Color panel = AppColors.scrimSoft;
  static const Color sheet = AppColors.scrim;
}

/// The page's ONE action (§27): the only filled button on the page, and the
/// tab bar's centre at 1024 and under, where it draws [short].
class KitPageAction {
  final String label;
  final String short;
  final IconData icon;
  final VoidCallback onPressed;
  final bool disabled;

  /// §6.1 Busy (ADR-237): this action's own request is in flight.
  final bool busy;

  const KitPageAction({
    required this.label,
    String? short,
    this.icon = Icons.add,
    required this.onPressed,
    this.disabled = false,
    this.busy = false,
  }) : short = short ?? label;
}

/// The page's settings as it declares them (§28): the panel's [label] (the
/// control's accessible name), its [body] — handed `close` — and [held] while a
/// write is in flight. Only a page whose settings are the thing it shows has
/// any (a shelf's *Edit shelf*): a setting has one home, and no page draws a
/// copy of one.
class KitPageSettings {
  final String label;

  /// The §28 panel's body. Null only with [onOpen].
  final Widget Function(BuildContext context, VoidCallback close)? body;
  final bool held;

  /// Opens something of the page's own instead of the panel — a shelf's *Edit
  /// shelf* sheet on a phone (`screens/library.md` §Editing a shelf) — and the
  /// [icon] that says so.
  final VoidCallback? onOpen;
  final IconData icon;

  const KitPageSettings({
    required this.label,
    this.body,
    this.held = false,
    this.onOpen,
    this.icon = Icons.settings_outlined,
  }) : assert(body != null || onOpen != null, 'the control opens something');
}

/// The settings as the chrome reads them: drawn by the gear in the masthead's
/// toolbar, or at 1024 and under the phone's bar's.
class KitSettingsHandle {
  final String label;
  final bool open;
  final bool held;
  final VoidCallback toggle;
  final VoidCallback show;

  /// [KitPageSettings.icon], and whether it opens a sheet of the page's own.
  final IconData icon;
  final bool leaves;

  const KitSettingsHandle({
    this.icon = Icons.settings_outlined,
    this.leaves = false,
    required this.label,
    required this.open,
    required this.held,
    required this.toggle,
    required this.show,
  });
}

/// True when [context]'s route is the top of its navigator AND of every
/// navigator around it. A shell page sits in the inner navigator, where its
/// route still reads as current while the outer one pushes the Reader over
/// it; asked only of the inner route, a covered shelf page that rebuilt (its
/// documents changed under a note just written) re-registered on top and the
/// Reader's tab bar drew *Ask shelf* (F-220's quick-notes frame).
bool kitRouteIsCurrent(BuildContext context) {
  BuildContext at = context;
  ModalRoute<Object?>? inner;
  while (true) {
    final r = ModalRoute.of(at);
    if (r == null || identical(r, inner)) return true;
    if (!r.isCurrent) return false;
    inner = r;
    final nav = r.navigator;
    if (nav == null || !nav.mounted) return true;
    at = nav.context;
  }
}

/// §27's app-level store: the mounted page writes its action and its
/// settings here, and the tab bar — outside the page — reads
/// them. The chrome draws the most recent registrant's (the current route's
/// page); a page's disposal takes its tools away and hands the chrome back to
/// the page still mounted, so a page with no tools leaves the chrome showing
/// none. A control the chrome draws calls the page's LATEST handler, read at
/// the press.
///
/// [scrim] is the dismiss callback of whatever D overlay is open (the panel,
/// the sheet dropped from the bar): the tab bar draws the overlay's scrim over
/// itself while it is set, as web's scrims cover the tab bar.
class KitPageTools extends ChangeNotifier {
  KitPageTools._();
  static final KitPageTools instance = KitPageTools._();

  KitPageAction? _action;
  KitSettingsHandle? _settings;
  String _key = '#';
  bool _announcing = false;

  /// (dismiss, scrim colour) of the open D overlay, or null.
  final ValueNotifier<(VoidCallback, Color)?> scrim = ValueNotifier(null);

  KitPageAction? get action => _action;
  KitSettingsHandle? get settings => _settings;

  static String _keyOf(KitPageAction? a, KitSettingsHandle? s) =>
      '${a == null ? '' : '${a.label}|${a.short}|${a.disabled}|${a.icon.codePoint}'}'
      '#${s == null ? '' : '${s.label}|${s.open}|${s.held}'}';

  /// Every mounted page that has registered, the most recent last: the
  /// chrome draws the LAST one's tools. A stack, not one slot, because a
  /// route change can have the outgoing page register AFTER the incoming
  /// one. Home sits in the inner shell's navigator, where its own route still
  /// reads as current while the outer navigator replaces it with the source
  /// page; Home re-registered during the transition, then disposed and
  /// cleared the slot — and the source page, which had nothing to rebuild
  /// it, drew no gear and no centre action (F-142's device holds, traced
  /// 2026-10-30). Removing the leaving page now hands the chrome back to the
  /// page that is still mounted.
  final List<(Object, KitPageAction?, KitSettingsHandle?)> _live = [];

  /// Store [owner]'s tools now (so a press reads the latest handler) and tell
  /// the chrome after the frame when something it draws changed.
  void register(Object owner, KitPageAction? action, KitSettingsHandle? s) {
    _live.removeWhere((e) => identical(e.$1, owner));
    _live.add((owner, action, s));
    _apply();
  }

  /// [owner]'s page is gone: take what it wrote away. If it was the one the
  /// chrome drew, the most recent page still mounted takes its place.
  void clear(Object owner) {
    final before = _live.length;
    _live.removeWhere((e) => identical(e.$1, owner));
    if (_live.length != before) _apply();
  }

  void _apply() {
    final top = _live.isEmpty ? null : _live.last;
    _action = top?.$2;
    _settings = top?.$3;
    final k = _keyOf(_action, _settings);
    if (k != _key) {
      _key = k;
      _announce();
    }
  }

  /// A control on the page naming its own settings (*Edit shelf* in a shelf's
  /// sheet) opens the panel (web `openPageSettings`). False when it has none.
  bool openSettings() {
    final s = _settings;
    if (s == null) return false;
    if (!s.open) s.show();
    return true;
  }

  void _announce() {
    if (_announcing) return;
    _announcing = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _announcing = false;
      notifyListeners();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @visibleForTesting
  void reset() {
    _live.clear();
    _action = null;
    _settings = null;
    _key = '#';
    scrim.value = null;
  }
}

/// The shell's verbs for kit parts that sit on every page (web `DShellProvider`):
/// Search opens quick search — on this client, the Search screen — and the tab
/// bar's default action opens quick add (F-152).
class KitDShell extends InheritedWidget {
  final VoidCallback openSearch;
  final VoidCallback openAdd;

  /// For your review's count is above zero: §1.2's attention dot, which the
  /// phone's bar draws on its menu (§30.1).
  final bool attention;

  const KitDShell({
    super.key,
    required this.openSearch,
    required this.openAdd,
    this.attention = false,
    required super.child,
  });

  static KitDShell? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitDShell>();

  @override
  bool updateShouldNotify(KitDShell old) =>
      old.openSearch != openSearch ||
      old.openAdd != openAdd ||
      old.attention != attention;
}

// ── §26 Masthead ────────────────────────────────────────────────────────────

/// The folio as D sets it: each ` · ` separator keeps a no-break space before
/// the dot (web c62733f), so a folio that wraps never starts a line with `·`.
String kitFolioText(String folio) => folio.replaceAll(' · ', '\u00a0· ');

/// §26 — the edition's masthead: the **rail** (the folio, or a crumb — the §39
/// back control, then the folio — and at its trailing edge the page's tools),
/// the **title** (display serif, upright and one color), an optional
/// **standfirst** in the app's own voice, and the 12 of room the page's line
/// starts in (§54). At 1024 and under
/// the tools leave the rail (the chrome carries them) and on a phone — or a
/// short screen, ADR-308 — the folio wraps instead of truncating.
/// A link that ends a standfirst (web: an `a.link` inside `.ed-stand`): the
/// standfirst's own type and color, underlined in `--link-decor`. Study's
/// *How deep study works* (5.45.0) — the masthead, not the toolbar, because
/// the toolbar leaves the rail at 1024 and under, and the link must reach a
/// phone.
class KitStandLink {
  final String label;
  final VoidCallback onTap;
  const KitStandLink(this.label, {required this.onTap});
}

class KitMasthead extends StatelessWidget {
  final String folio;
  final Widget? back;
  final Widget? tools;
  final String title;
  final String? stand;

  /// A link set after the standfirst, in its line ([KitStandLink]).
  final KitStandLink? standLink;

  /// A title still being read (the source page's cold open): drawn in the
  /// title's place, e.g. a skeleton line.
  final Widget? titleWidget;

  /// What stands under the title in place of (or after) a standfirst, before
  /// the rule — the source page's byline and its freshness notice (W2's
  /// `byline` slot).
  final Widget? byline;

  /// On a phone the crumb stacks: the back control, then the folio UNDER it,
  /// 16 above the title (the source page's phone order, `screens/reader.md`
  /// §Composition). Elsewhere the crumb runs on one line.
  final bool crumbStacks;

  /// The tools grow to fill the rail wider than 1024 (a page that passes its
  /// own field — Search; web `.dp.dp-f .dp-tools { flex: 1 1 640px }`).
  final bool growTools;

  /// The crumb's key, for the sheet's way back (§29, 5.60.0, ADR-214): the
  /// page watches where the crumb is in its own scroller. Web's `crumbRef`.
  final GlobalKey? crumbKey;

  /// The title's key: the phone's bar shows the title once this has gone
  /// under it (§30.1, ADR-309).
  final GlobalKey? titleKey;

  /// Where the page's line starts (§54).
  final GlobalKey? ruleKey;

  const KitMasthead({
    super.key,
    required this.folio,
    required this.title,
    this.back,
    this.tools,
    this.stand,
    this.standLink,
    this.titleWidget,
    this.byline,
    this.crumbStacks = false,
    this.crumbKey,
    this.titleKey,
    this.ruleKey,
    this.growTools = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // §26's phone metrics are a phone's AND a short screen's (a phone on its
    // side, ADR-308); the source page's stacked crumb is a phone's alone.
    // A short screen TIGHTENS them (2026-12-14): its height is what is short,
    // and at the phone's metrics a two-line title, the source page's byline
    // and notice, or Search's field filled a 375-tall screen.
    final phone = KitD.phoneMast(context);
    final short = KitD.short(context);
    final narrow = KitD.phone(context);
    return LayoutBuilder(
      builder: (context, c) {
        final cw = c.maxWidth;
        // D writes the folio's separator as a no-break space before the dot
        // (web c62733f): a folio that wraps on a phone never starts a line
        // with `·`. Applied here, once, for every D page's folio.
        final folioText = Text(
          kitFolioText(folio),
          maxLines: phone ? null : 1,
          overflow: phone ? null : TextOverflow.ellipsis,
          style: KitText.label(context)
              .copyWith(height: phone ? 18 / 13.5 : null),
        );
        // The crumb: the back control's 8px of side padding is taken back out,
        // as web's `margin: -14px -8px` does, so its text sits on the edge.
        final stacked = back != null && narrow && crumbStacks;
        final lead = back == null
            ? folioText
            : stacked
            // The back control's 44px hit area overhangs the line it draws
            // on by 14 above and below (web's `margin: -14px -8px`), so its
            // visible line is 16 tall and the folio wraps under it.
            ? Stack(
                clipBehavior: Clip.none,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 22),
                    // A source that could not be read has no folio: the back
                    // control stands alone.
                    child: folio.isEmpty
                        ? const SizedBox(width: double.infinity)
                        : SizedBox(width: double.infinity, child: folioText),
                  ),
                  Positioned(left: -8, top: -14, child: back!),
                ],
              )
            : (back is KitDBackControl &&
                  (back as KitDBackControl).trail.isNotEmpty)
            // A crumb with ancestors after its back control (a shelf's,
            // §Nested shelves) wraps as one flow with the folio, as web's
            // `.rx-crumb { flex-wrap: wrap }` does: a deep shelf's crumb
            // takes a second line rather than pushing the folio off it.
            ? Transform.translate(
                offset: const Offset(-8, 0),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 0,
                  children: [
                    back!,
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: folioText,
                    ),
                  ],
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.translate(offset: const Offset(-8, 0), child: back),
                  Flexible(child: folioText),
                ],
              );
        final keyedLead = back != null && crumbKey != null
            ? KeyedSubtree(key: crumbKey, child: lead)
            : lead;
        Widget rail;
        final tl = tools;
        if (tl == null) {
          rail = keyedLead;
        } else if (cw >= 960) {
          // Web: the folio (or crumb) is `flex: 0 0 auto` up to `100% -
          // 364px` — its own width, never a share of the line — and the
          // tools take what is left at the right, `0 1 600px` (a page with
          // its own field, `1 1 640px`: they grow), at least 340. Until F-143
          // the lead was a flex third of the line, so a shelf's crumb and
          // folio wrapped with 180px to spare.
          rail = Row(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: math.max(0, cw - 364)),
                child: keyedLead,
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: growTools ? double.infinity : 600,
                      minWidth: 340,
                    ),
                    child: tl,
                  ),
                ),
              ),
            ],
          );
        } else {
          rail = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              keyedLead,
              SizedBox(
                height: math.max(
                  0,
                  (phone ? 10 : 14) - (back != null && !stacked ? 13 : 0),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: growTools || cw <= KitD.regNarrow
                      ? cw
                      : math.min(600, cw),
                  child: tl,
                ),
              ),
            ],
          );
        }
        // A crumb's 44 is its hit area, over a line 18 tall: the 13 above and
        // below come back out of the rail (web's negative margins), but for
        // where it stands beside the tools, which are 44 themselves.
        final over = back != null && !stacked && (tl == null || cw < 960)
            ? 13.0
            : 0.0;
        final pad = short ? 10.0 : (stacked ? 16.0 : (phone ? 18.0 : 28.0));
        final titleSize = short
            ? 34.0
            : (phone
                ? 40.0
                : (KitD.chrome(context) ? (0.05 * cw).clamp(44.0, 60.0) : 60.0));
        // A phone's title keeps tracking of its own, tighter than the role's
        // (`.hx-d .ed-title` at 680 and under, and on a short screen).
        final titleTracking = short
            ? -0.026 * titleSize
            : (phone ? -0.028 * titleSize : null);
        final titleStyle = AppTheme.serif(
          SerifRole.display,
          t,
          fontSize: titleSize,
          height: phone ? 1.02 : 1.04,
          letterSpacing: titleTracking,
          color: t.fg,
        );
        final standStyle = KitText.said(
          context,
          fontSize: short ? 16 : 17,
          height: short ? 24 / 16 : (phone ? 27 / 17 : 1.55),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.only(
                bottom: math.max(0, pad - (tl == null ? 2 * over : over)),
              ),
              child: Transform.translate(
                offset: Offset(0, -over),
                child: rail,
              ),
            ),
            KeyedSubtree(
              key: titleKey,
              child: titleWidget ??
                  Semantics(
                    header: true,
                    // Its lines are of about one length on every page but a
                    // source's own (`.dp .ed-title`).
                    child: crumbStacks
                        ? Text(title, style: titleStyle)
                        : KitBalance(child: Text(title, style: titleStyle)),
                  ),
            ),
            if ((stand ?? '').isNotEmpty || standLink != null)
              Padding(
                padding: EdgeInsets.only(top: short ? 8 : (phone ? 14 : 18)),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 68 * KitText.ch(context, standStyle),
                    ),
                    child: KitBalance(
                      child: standLink == null
                        ? Text(stand!, style: standStyle)
                        : Text.rich(TextSpan(
                            style: standStyle,
                            children: [
                              // No standfirst: the link stands in its place
                              // (a shelf's *Add a description*).
                              if ((stand ?? '').isNotEmpty)
                                TextSpan(text: '${stand!} '),
                              WidgetSpan(
                                alignment: PlaceholderAlignment.baseline,
                                baseline: TextBaseline.alphabetic,
                                child: _StandLink(
                                  standLink!,
                                  (stand ?? '').isEmpty
                                      ? standStyle.copyWith(color: t.link)
                                      : standStyle,
                                ),
                              ),
                            ],
                          )),
                    ),
                  ),
                ),
              ),
            ?byline,
            // Where the page's line starts (§54): 12 of room and no rule.
            Padding(
              padding: EdgeInsets.only(top: short ? 14 : (phone ? 22 : 24)),
              child: SizedBox(
                key: ruleKey,
                height: 12,
                child: const SizedBox.expand(key: ValueKey('d-mast-rule')),
              ),
            ),
          ],
        );
      },
    );
  }
}


class _StandLink extends StatelessWidget {
  final KitStandLink link;
  final TextStyle style;
  const _StandLink(this.link, this.style);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Semantics(
      link: true,
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: link.onTap,
          child: KitUnderline(
            color: t.linkDecor,
            child: Text(link.label, style: style),
          ),
        ),
      ),
    );
  }
}
// ── §27 The one toolbar ─────────────────────────────────────────────────────

/// §27 — the rail's tools in their one order: Search (or the page's own field,
/// on Search itself), any extra rail actions, the page's one action, its
/// settings. Drawn only wider than 1024 ([KitDPage] decides).
class KitPageToolbar extends StatelessWidget {
  final VoidCallback? onSearch;
  final Widget? field;
  final List<Widget> actions;
  final KitPageAction? action;
  final KitSettingsHandle? settings;
  final Key? settingsKey;

  const KitPageToolbar({
    super.key,
    this.onSearch,
    this.field,
    this.actions = const [],
    this.action,
    this.settings,
    this.settingsKey,
  });

  @override
  Widget build(BuildContext context) {
    final lead =
        field ?? (onSearch == null ? null : KitSearchField(onOpen: onSearch!));
    final rest = <Widget>[
      ...actions,
      if (action != null) KitActionButton(action: action!),
      if (settings != null)
        KitSettingsButton(key: settingsKey, settings: settings!),
    ];
    return Row(
      children: [
        if (lead != null) Expanded(child: lead) else const Spacer(),
        for (final w in rest) ...[const SizedBox(width: 10), w],
      ],
    );
  }
}

/// §27's Search: a control shaped like a field (not an input) that opens quick
/// search — a leading glyph and the placeholder in the sans. This client
/// binds no keys, so it draws no `⌘K` hint (touch copy, CLAUDE.md).
class KitSearchField extends StatelessWidget {
  final VoidCallback onOpen;
  final String placeholder;

  const KitSearchField({
    super.key,
    required this.onOpen,
    this.placeholder = 'Search your library by meaning…',
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return KitDTap(
      onTap: onOpen,
      label: placeholder,
      builder: (context, hover, focus) => AnimatedContainer(
        duration: KitD.dur(context, AppMotion.durBase),
        curve: AppMotion.easeOut,
        height: 44,
        padding: const EdgeInsets.fromLTRB(15, 0, 9, 0),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: AppRadius.controlR(44),
          border: Border.all(
            color: focus ? t.accent : (hover ? t.borderStrong : t.border),
            width: focus ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            KitIcon(Icons.search, size: 17, color: t.fgMuted),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                placeholder,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTheme.fontSans,
                  fontSize: 14.5,
                  height: 1.4,
                  color: t.fgSubtle,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// §27's page action: the ONLY §6.1 primary on the page — 44 tall, its glyph
/// (15) and label. Held at `--held-opacity` while disabled, here and at the
/// tab bar's centre alike.
class KitActionButton extends StatelessWidget {
  final KitPageAction action;
  const KitActionButton({super.key, required this.action});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Opacity(
      opacity: action.disabled ? AppSpacing.heldOpacity : 1,
      child: KitDTap(
        lift: KitLiftFace.ground,
        liftRadius: AppRadius.controlR(44),
        onTap: action.disabled
            ? null
            : () => (KitPageTools.instance.action ?? action).onPressed(),
        label: action.label,
        builder: (context, hover, focus) => Container(
          height: 44,
          padding: const EdgeInsets.fromLTRB(14, 0, 16, 0),
          decoration: BoxDecoration(
            color: hover ? t.solidHover : t.solid,
            borderRadius: AppRadius.controlR(44),
            border: focus ? Border.all(color: t.accent, width: 2) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              KitGlyph(action.icon, size: 15, color: t.solidFg),
              const SizedBox(width: 8),
              Text(
                action.label,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: AppTheme.fontSans,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: t.solidFg,
                ),
              ),
              if (action.busy) KitBusyMark(size: 14, color: t.solidFg),
            ],
          ),
        ),
      ),
    );
  }
}

/// §27 item 2 — an extra rail action, drawn quieter than the page's one
/// action: the settings control's ring on `--surface` (`.btn.dp-map-act`,
/// the Shelves index's *Shelf map*, 5.107.0): `--border-strong` inset 1px,
/// `--fg-muted` and `--shadow-1` on hover.
class KitToolButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const KitToolButton(
    this.label, {
    super.key,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return KitDTap(
      lift: KitLiftFace.ground,
      liftRadius: AppRadius.controlR(44),
      onTap: onTap,
      label: label,
      builder: (context, hover, focus) => Container(
        height: 44,
        padding: const EdgeInsets.fromLTRB(14, 0, 16, 0),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: AppRadius.controlR(44),
          border: Border.all(
            color: focus ? t.accent : (hover ? t.fgMuted : t.borderStrong),
            width: focus ? 2 : 1,
          ),
          boxShadow: hover ? AppShadows.s1 : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            KitGlyph(icon, size: 15, color: t.fg),
            const SizedBox(width: 8),
            Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontFamily: AppTheme.fontSans,
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: t.fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// §27's page settings: a gear named by the settings' label. It never
/// navigates — it opens the page's §28 panel. Open: the glyph and its ring wear
/// the part's color. Held: the whole control at `--held-opacity`, no pointer events.
/// [chrome]: the app header's 36px form on the plum chrome (§30), raised while
/// the panel is open.
class KitSettingsButton extends StatelessWidget {
  final KitSettingsHandle settings;
  final bool chrome;

  /// The phone's bar form (§30.1, ADR-309): a 40 square on the paper, its
  /// glyph 22 `--fg`, raised `--hover-strong` while the panel is open; a
  /// finger dims it as it does any glyph.
  final bool bar;

  const KitSettingsButton({
    super.key,
    required this.settings,
    this.chrome = false,
    this.bar = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    void press() => (KitPageTools.instance.settings ?? settings).toggle();
    final tap = KitDTap(
      key: bar ? const ValueKey('d-bar-settings') : null,
      lift: bar ? KitLiftFace.ghost : KitLiftFace.ground,
      liftRadius: chrome || bar ? AppRadius.smR : AppRadius.controlR(44),
      onTap: settings.held ? null : press,
      label: settings.label,
      expanded: settings.leaves ? null : settings.open,
      builder: (context, hover, focus) {
        if (bar) {
          return Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: settings.open ? t.hoverStrong : (hover ? t.hover : null),
              borderRadius: AppRadius.smR,
              border: focus ? Border.all(color: t.accent, width: 2) : null,
            ),
            child: KitIcon(
              settings.icon,
              size: 22,
              color: t.fg,
            ),
          );
        }
        if (chrome) {
          return Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: settings.open
                  ? t.chromeFill
                  : (hover ? t.chromeHoverStrong : null),
              borderRadius: AppRadius.smR,
              border: focus ? Border.all(color: t.chromeFg, width: 2) : null,
            ),
            child: KitIcon(
              settings.icon,
              size: 20,
              color: settings.open || hover ? t.chromeFg : t.chromeMuted,
            ),
          );
        }
        final ring = settings.open ? t.accent : t.borderStrong;
        return Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: hover ? Color.alphaBlend(t.hover, t.surface) : t.surface,
            borderRadius: AppRadius.controlR(44),
            border: Border.all(
              color: focus ? t.accent : ring,
              width: focus ? 2 : 1,
            ),
          ),
          child: KitIcon(
            settings.icon,
            size: 18,
            color: settings.open ? t.accent : (hover ? t.fg : t.fgMuted),
          ),
        );
      },
    );
    return Opacity(
      opacity: settings.held ? AppSpacing.heldOpacity : 1,
      child: tap,
    );
  }
}

// ── §28 Settings panel ──────────────────────────────────────────────────────

/// §28 — the settings panel: a dialog named by the settings' label, a head
/// (that label in serif, then *Close*) over a rule, then the body's groups,
/// each under a [KitDLabel] (the first one `top: 18`). Escape, the scrim and
/// the close button close it — the layer [KitDPage] draws it in owns those.
class KitSettingsPanel extends StatelessWidget {
  final String title;
  final VoidCallback onClose;
  final Widget child;

  const KitSettingsPanel({
    super.key,
    required this.title,
    required this.onClose,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: title,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.borderStrong)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: AppTheme.serif(
                        SerifRole.title,
                        t,
                        fontSize: 19,
                        height: 1.2,
                        color: t.fg,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // `margin-right: -10px`: the close button's ring sits 10 into
                // the panel's padding, so its glyph aligns with the edge.
                Transform.translate(
                  offset: const Offset(10, 0),
                  child: KitDTap(
                    // §49's ghost face (`.d-pnl-x`, F-227): the round hitbox,
                    // its `--hover` included, shows while it is up.
                    lift: KitLiftFace.ghost,
                    liftRadius: BorderRadius.circular(999),
                    onTap: onClose,
                    label: 'Close',
                    builder: (context, hover, focus) => Container(
                      key: const ValueKey('d-panel-close'),
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: focus
                            ? Border.all(color: t.accent, width: 2)
                            : null,
                      ),
                      child: KitIcon(
                        Icons.close,
                        size: 18,
                        color: hover ? t.fg : t.fgMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Flexible(child: child),
        ],
      ),
    );
  }
}

/// Escape closes what is open: a D overlay's key handler.
///
/// [on] turns it off and leaves [child] mounted where it was: wrapping a thing
/// only while it is open mounts it anew each time, so nothing in it is ever
/// seen to open or close (the bar's sheet, until 2026-12-23).
class _EscapeCloses extends StatefulWidget {
  final VoidCallback onEscape;
  final bool on;
  final Widget child;
  const _EscapeCloses({
    required this.onEscape,
    this.on = true,
    required this.child,
  });

  @override
  State<_EscapeCloses> createState() => _EscapeClosesState();
}

class _EscapeClosesState extends State<_EscapeCloses> {
  final _node = FocusNode(debugLabel: 'EscapeCloses');

  @override
  void didUpdateWidget(_EscapeCloses old) {
    super.didUpdateWidget(old);
    if (widget.on == old.on) return;
    // It takes the keyboard when it opens, and gives it back when it closes.
    _node.canRequestFocus = widget.on;
    widget.on ? _node.requestFocus() : _node.unfocus();
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _node,
    autofocus: widget.on,
    canRequestFocus: widget.on,
    skipTraversal: !widget.on,
    onKeyEvent: (node, e) {
      if (widget.on &&
          e is KeyDownEvent &&
          e.logicalKey == LogicalKeyboardKey.escape) {
        widget.onEscape();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: widget.child,
  );
}

// ── §29 Sheet and its parts ─────────────────────────────────────────────────

/// What a page puts in its sheet (§29): its accessible [label] (Home's *On this
/// page*), the [peek] its phone form says — declared, never derived — and the
/// [body] (the lead, Figures, Also, in that order). [foldOnPick]: choosing a
/// Contents or Facet row folds the running head (web `foldOn`).
class KitDSheet {
  final String label;
  final Widget peek;
  final Widget body;
  final bool foldOnPick;

  /// Drawn along the running head line's foot, inset 18 each side — the
  /// source page's 2px reading-progress rule (`screens/reader.md`; web
  /// `.d-peek-prog`). The page's own; nothing else draws one.
  final Widget? foot;

  /// The line already names the page (Ask's open conversation, a shelf, a
  /// study program, For your review): the phone's bar sets no title over it
  /// (§30.1).
  final bool namesPage;

  /// The sheet only names the page's own sections, or holds what the page
  /// draws itself on a computer: wider than 1024 nothing stands beside the
  /// column, which is the page's width (Home, the Library, Shelves, Letters,
  /// Study — ADR-319).
  final bool phoneOnly;

  const KitDSheet({
    required this.label,
    required this.peek,
    required this.body,
    this.foldOnPick = false,
    this.foot,
    this.namesPage = false,
    this.phoneOnly = false,
  });
}

/// The sheet's form, for the parts inside it: [lines] (Facet rows run as
/// lines — a stacked sheet or the dropped running head), [dock] (the running
/// head: Contents rows 11, Facet rows 10), and [pick], which folds the
/// running head when the page asked.
class KitSheetScope extends InheritedWidget {
  final bool lines;
  final bool dock;
  final VoidCallback? onPick;

  const KitSheetScope({
    super.key,
    this.lines = false,
    this.dock = false,
    this.onPick,
    required super.child,
  });

  static KitSheetScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitSheetScope>();

  static void pick(BuildContext context) =>
      context.getInheritedWidgetOfExactType<KitSheetScope>()?.onPick?.call();

  @override
  bool updateShouldNotify(KitSheetScope old) =>
      old.lines != lines || old.dock != dock || old.onPick != onPick;
}

/// §29 — which section the reader is in, and the way to one (web
/// `useSections`). Give each [KitSecHead] (or section) `key: keyOf(id)`;
/// [current] is the section nearest the top of the page's scroller — the
/// last once the scroll reaches its end — and [jump] scrolls the primary
/// scroller smoothly to a section, 24px above it. [KitDPage] attaches it.
///
/// **Mounting on approach** (the source page, `screens/reader.md` §Continuous
/// scroll; web `useSectionRail`): given [eager], only those sections are
/// mounted at first, and every other one mounts once its top comes within
/// [near] of the viewport's foot — never on a click, so scrolling guarantees
/// it. It only ever grows. A jump mounts everything up to and including its
/// target BEFORE it scrolls: a section whose predecessors are still reserves
/// is at the wrong offset.
///
/// **A landed jump is held** until the reader's own hand scrolls: a browser
/// keeps a landed jump where it landed when content ABOVE it changes size
/// (scroll anchoring) and Flutter does not, so a page whose sections answer
/// late calls [reanchor] when one changes size, and [release] on a drag
/// (F-77 found the target ~90px off after Original's answer grew).
class KitSections extends ChangeNotifier {
  KitSections(this._ids, {Iterable<String>? eager})
    : _mounted = eager == null ? null : {...eager};

  List<String> _ids;
  final Map<String, GlobalKey> _keys = {};
  String? _current;
  ScrollController? _sc;
  bool _pending = false;
  bool _still = false;

  /// Null: every section is mounted (a page with no lazy sections).
  final Set<String>? _mounted;

  /// How far below the viewport a section starts mounting (web `NEAR`).
  static const double near = 800;

  /// The section a jump landed on, held until [release].
  String? _held;

  bool isMounted(String id) => _mounted == null || _mounted.contains(id);

  /// Mount [ids] now (a jump, a deep link into a section).
  void mount(Iterable<String> ids) {
    final m = _mounted;
    if (m == null) return;
    final before = m.length;
    m.addAll(ids);
    if (m.length != before) {
      notifyListeners();
      _schedule();
    }
  }

  /// The reader's own hand moved the page: a held jump is let go.
  void release() => _held = null;

  /// Something above a held jump changed size: put its section back 24 under
  /// the top, at once (never mid-animation).
  void reanchor() {
    final id = _held;
    final sc = _sc;
    if (id == null || sc == null || !sc.hasClients) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (_held != id || !sc.hasClients) return;
      if (sc.position.isScrollingNotifier.value) return;
      final top = _top(id);
      if (top == null) return;
      final p = sc.position;
      final to = (p.pixels + top - 24 - _inset).clamp(
        p.minScrollExtent,
        p.maxScrollExtent,
      );
      if ((to - p.pixels).abs() > 0.5) sc.jumpTo(to);
    });
  }

  List<String> get ids => _ids;
  set ids(List<String> v) {
    _ids = v;
    _schedule();
  }

  String? get current => _current != null && _ids.contains(_current)
      ? _current
      : (_ids.isEmpty ? null : _ids.first);

  int get index => math.max(0, _ids.indexOf(current ?? ''));

  GlobalKey keyOf(String id) =>
      _keys.putIfAbsent(id, () => GlobalKey(debugLabel: 'dsec-$id'));

  /// What the phone's bar covers at the top of the view ([KitBarInset]).
  double _inset = 0;

  void attach(ScrollController sc, {bool still = false, double inset = 0}) {
    _still = still;
    _inset = inset;
    if (identical(_sc, sc)) return;
    _sc?.removeListener(_schedule);
    _sc = sc;
    sc.addListener(_schedule);
    _schedule();
  }

  void detach(ScrollController sc) {
    if (!identical(_sc, sc)) return;
    sc.removeListener(_schedule);
    _sc = null;
  }

  void _schedule() {
    if (_pending) return;
    _pending = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _pending = false;
      _read();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  RenderBox? _viewport() {
    final sc = _sc;
    if (sc == null || !sc.hasClients) return null;
    final ro = sc.position.context.storageContext.findRenderObject();
    return ro is RenderBox && ro.attached ? ro : null;
  }

  double? _top(String id) {
    final vp = _viewport();
    final ro = _keys[id]?.currentContext?.findRenderObject();
    if (vp == null || ro is! RenderBox || !ro.attached) return null;
    return ro.localToGlobal(Offset.zero, ancestor: vp).dy;
  }

  void _read() {
    final sc = _sc;
    if (sc == null || !sc.hasClients) return;
    final m = _mounted;
    if (m != null) {
      final reach = sc.position.viewportDimension + near;
      final grow = [
        for (final id in _ids)
          if (!m.contains(id) && (_top(id) ?? double.infinity) < reach) id,
      ];
      if (grow.isNotEmpty) {
        // A section that just mounted moves every one below it: measure
        // again against the new layout, or the cascade stops at whatever
        // fitted first.
        mount(grow);
      }
    }
    final have = _ids.where((id) => _top(id) != null).toList();
    String? on = have.isNotEmpty
        ? have.first
        : (_ids.isEmpty ? null : _ids.first);
    for (final id in have) {
      if (_top(id)! <= 160 + _inset) on = id;
    }
    final p = sc.position;
    if (have.isNotEmpty &&
        p.pixels >= p.maxScrollExtent - 4 &&
        p.maxScrollExtent > 0) {
      on = have.last;
    }
    // The section a jump chose, while the page rests where the jump left it. A
    // short page ends before a late section reaches the line, so its foot would
    // name the last one: whoever chose the second of three was told the third.
    final held = _held;
    if (held != null && have.contains(held)) {
      final to = (p.pixels + _top(held)! - 24 - _inset).clamp(
        p.minScrollExtent,
        p.maxScrollExtent,
      );
      if ((to - p.pixels).abs() <= 2) on = held;
    }
    if (on != _current) {
      _current = on;
      notifyListeners();
    }
  }

  /// Scroll the page's primary scroller to [id], 24 above it — after
  /// mounting everything up to it, when the page mounts on approach.
  void jump(String id) {
    final m = _mounted;
    if (m != null) {
      final upto = _ids.sublist(0, _ids.indexOf(id) + 1);
      if (!upto.every(m.contains)) {
        mount(upto);
        _held = id;
        _current = id;
        notifyListeners();
        // Laid out first: the offset aimed at is the one it lands in.
        SchedulerBinding.instance.addPostFrameCallback((_) => _scrollTo(id));
        SchedulerBinding.instance.ensureVisualUpdate();
        return;
      }
    }
    _held = id;
    _scrollTo(id);
    _current = id;
    notifyListeners();
  }

  Future<void> _scrollTo(String id) async {
    final sc = _sc;
    final top = _top(id);
    if (sc == null || top == null || !sc.hasClients) return;
    final p = sc.position;
    final to = (p.pixels + top - 24 - _inset).clamp(
      p.minScrollExtent,
      p.maxScrollExtent,
    );
    if (_still) {
      sc.jumpTo(to);
    } else {
      await sc.animateTo(
        to,
        duration: AppMotion.durSlow,
        curve: AppMotion.easeQuill,
      );
    }
    // Whatever grew above it while the scroll ran, it lands where it said.
    reanchor();
  }

  @override
  void dispose() {
    _sc?.removeListener(_schedule);
    super.dispose();
  }
}

/// One row of [KitContents]: a section the page ACTUALLY draws.
class KitContentsItem {
  final String id;
  final String label;
  final String? count;
  const KitContentsItem(this.id, this.label, {this.count});
}

/// §29's lead where the page has sections — **Contents**: one row per section,
/// its upright numeral, its title in serif, an optional count; the current one
/// `--fg` 600 with a 6px accent dot in its leading margin. A row scrolls the
/// page to its section (and folds the running head where the page asked).
class KitContents extends StatelessWidget {
  final List<KitContentsItem> items;
  final KitSections sections;
  final String label;

  /// The page's own jump, when it does more than [KitSections.jump] (the
  /// source page counts a deliberate move to a section: `reader_mode_used`).
  final ValueChanged<String>? onJump;

  const KitContents({
    super.key,
    required this.items,
    required this.sections,
    this.label = 'Contents',
    this.onJump,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final dock = KitSheetScope.maybeOf(context)?.dock ?? false;
    return ListenableBuilder(
      listenable: sections,
      builder: (context, _) => Semantics(
        container: true,
        explicitChildNodes: true,
        label: label,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < items.length; i++)
              Builder(
                builder: (context) {
                  final it = items[i];
                  final on = sections.current == it.id;
                  return KitDTap(
                    // §49's row face (F-227): a line of the contents lifts as
                    // a surface card with the edge, 10 of side room past its
                    // words, its rule giving way while it is up.
                    lift: KitLiftFace.row,
                    liftRoom: 10,
                    liftRule: t.rule,
                    // A hold or a device run finds a row by its section id.
                    key: ValueKey('d-contents-${it.id}'),
                    label: '${KitD.numeral(i)} ${it.label}',
                    selected: on,
                    onTap: () {
                      final j = onJump;
                      j == null ? sections.jump(it.id) : j(it.id);
                      KitSheetScope.pick(context);
                    },
                    builder: (context, hover, focus) => Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          // The rule's 1px under the text, as its border was.
                          padding: EdgeInsets.only(
                            top: dock ? 11 : 9,
                            bottom: (dock ? 11 : 9) + 1,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 24,
                                // Web's cell is `flex: 0 0 24px` and CSS lets a
                                // long numeral (VIII, Settings' eighth group)
                                // run past it; a Text would wrap it in two.
                                child: Text(
                                  KitD.numeral(i),
                                  softWrap: false,
                                  overflow: TextOverflow.visible,
                                  style: AppTheme.serif(
                                    on ? SerifRole.title : SerifRole.reading,
                                    t,
                                    fontSize: 15,
                                    height: 24 / 15,
                                    color: t.fgMuted,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: AnimatedDefaultTextStyle(
                                  duration: KitD.dur(
                                    context,
                                    AppMotion.durBase,
                                  ),
                                  style: AppTheme.serif(
                                    on ? SerifRole.title : SerifRole.reading,
                                    t,
                                    fontSize: 16,
                                    height: 24 / 16,
                                    color: on || hover ? t.fg : t.fgMuted,
                                  ),
                                  child: Text(it.label),
                                ),
                              ),
                              if (it.count != null)
                                Container(
                                  // The name keeps its room: a long one takes
                                  // a second line, never the count's place.
                                  margin: const EdgeInsets.only(left: 12),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  // The theme's ink as an overlay (web
                                  // 199f338): `--surface-sunken` is darker
                                  // than the dark page and sheet, so the
                                  // chips drew as black squares in dark.
                                  decoration: BoxDecoration(
                                    color: t.hoverStrong,
                                    borderRadius: AppRadius.controlR(20),
                                  ),
                                  child: Text(
                                    it.count!,
                                    // The count of the current one is bold
                                    // with it.
                                    style: KitText.count(
                                      context,
                                      height: 2,
                                      weight: (on ? SerifRole.title : SerifRole.reading).weight(t),
                                      color: t.fgMuted,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (on)
                          Positioned(
                            left: -14,
                            top: 0,
                            bottom: 0,
                            child: Center(child: _Dot(color: t.accent)),
                          ),
                        if (focus)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  border: Border.all(color: t.accent, width: 2),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  const _Dot({required this.color});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: KitD.dur(context, AppMotion.durBase),
    curve: AppMotion.easeQuill,
    builder: (context, v, _) => Transform.scale(
      scale: v,
      child: Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    ),
  );
}

/// The running head's line for a Contents sheet (web `SecPeek`):
/// `§ II · Recently added · 2 of 4` — the numeral in muted serif, the
/// section's title in serif, an optional [meta], the count in the sans with
/// ` of {n}` subtler.
class KitSecPeek extends StatelessWidget {
  final List<KitContentsItem> items;
  final KitSections sections;
  final String? meta;

  const KitSecPeek({
    super.key,
    required this.items,
    required this.sections,
    this.meta,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return ListenableBuilder(
      listenable: sections,
      builder: (context, _) {
        final i = math.max(
          0,
          items.indexWhere((s) => s.id == sections.current),
        );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              '§ ${KitD.numeral(i)}',
              style: AppTheme.serif(
                SerifRole.title,
                t,
                fontSize: 16.5,
                letterSpacing: 0.06 * 16.5,
                color: t.fgMuted,
              ),
            ),
            const SizedBox(width: 9),
            // The section's title takes the line; the count sits at its
            // trailing edge, beside the chevron (`.d-peek-n{margin-left:auto}`).
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(
                    child: Text(
                      items.isEmpty ? '' : items[i].label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.serif(
                        SerifRole.title,
                        t,
                        fontSize: 16.5,
                        height: 22 / 16.5,
                        color: t.fg,
                      ),
                    ),
                  ),
                  if (meta != null) ...[
                    const SizedBox(width: 9),
                    Flexible(
                      child: Text(
                        meta!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KitText.ui(
                          context,
                          color: t.fgMuted,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 6),
            Text.rich(
              TextSpan(
                text: '${i + 1}',
                style: KitText.count(
                  context,
                  color: t.fg,
                  fontSize: 13,
                  weight: FontWeight.w500,
                ),
                children: [
                  TextSpan(
                    text: ' of ${items.length}',
                    style: TextStyle(color: t.fgSubtle),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// One choice of a [KitFacet].
class KitFacetItem {
  final String id;
  final String label;
  final String? count;
  final bool disabled;

  /// Drawn before the name in a [KitPickRow] (a shelf's mark).
  final Widget? mark;
  const KitFacetItem(
    this.id,
    this.label, {
    this.count,
    this.disabled = false,
    this.mark,
  });
}

/// §29's lead where the page narrows what it shows — **Filters**: an optional
/// label, then one serif row per choice with an optional count in the sans;
/// exactly one chosen (`--fg` 600, the accent dot). A choice may be held.
/// Pressing the chosen one does nothing. A stacked sheet and the dropped
/// running head run the rows as lines.
class KitFacet extends StatelessWidget {
  final String? label;
  final List<KitFacetItem> items;
  final String value;
  final ValueChanged<String> onChanged;
  final bool first;

  const KitFacet({
    super.key,
    this.label,
    required this.items,
    required this.value,
    required this.onChanged,
    this.first = true,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final scope = KitSheetScope.maybeOf(context);
    final lines = scope?.lines ?? false;
    final dock = scope?.dock ?? false;
    Widget row(KitFacetItem it) {
      final on = it.id == value;
      return Opacity(
        opacity: it.disabled ? AppSpacing.heldOpacity : 1,
        child: KitDTap(
          // §49's row face (`.lx-tab`, F-227): a line of a filter list lifts
          // as a surface card with the edge, 10 of side room past its words;
          // a ruled line's rule gives way while it is up.
          lift: KitLiftFace.row,
          liftRoom: 10,
          liftRule: lines ? null : t.rule,
          label: it.label,
          selected: on,
          enabled: !it.disabled,
          onTap: () {
            if (on) return;
            onChanged(it.id);
            KitSheetScope.pick(context);
          },
          builder: (context, hover, focus) {
            final text = Row(
              mainAxisSize: lines ? MainAxisSize.min : MainAxisSize.max,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  fit: lines ? FlexFit.loose : FlexFit.tight,
                  child: AnimatedDefaultTextStyle(
                    duration: KitD.dur(context, AppMotion.durBase),
                    style: AppTheme.serif(
                      on ? SerifRole.title : SerifRole.reading,
                      t,
                      fontSize: 16,
                      color: on || hover ? t.fg : t.fgMuted,
                    ),
                    child: Text(it.label),
                  ),
                ),
                if (it.count != null) ...[
                  const SizedBox(width: 10),
                  Text(
                    it.count!,
                    style: KitText.count(
                      context,
                      weight: (on ? SerifRole.title : SerifRole.reading).weight(t),
                    ),
                  ),
                ],
              ],
            );
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  // A ruled line keeps its rule's 1px under the text.
                  padding: EdgeInsets.only(
                    top: lines ? (dock ? 10 : 6) : 8,
                    bottom: lines ? (dock ? 10 : 6) : 8 + 1,
                  ),
                  child: text,
                ),
                if (on)
                  Positioned(
                    left: -16,
                    top: 0,
                    bottom: 0,
                    child: Center(child: _Dot(color: t.accent)),
                  ),
                if (focus)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: t.accent, width: 2),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      );
    }

    final rows = lines
        ? Wrap(spacing: 22, children: [for (final it in items) row(it)])
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final it in items) row(it)],
          );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label != null)
            KitDLabel(
              label!,
              first: first,
              top: dock ? 16 : 22,
              bottom: dock ? 0 : 8,
            ),
          // The words start on the label's edge; the chosen dot hangs in the
          // margin beside them.
          rows,
        ],
      ),
    );
  }
}

/// §29.1 — the filters over a listing, on a computer (web `PickRow`): one row
/// of names to each choice (Kind, Shelf), its label in a column of 62 at the
/// left; the chosen one in `--fg` 600 with a straight 2px line in the part's
/// color under it. A phone's sheet has the same choices as lists ([KitFacet]).
/// Pressing the chosen one does nothing. [child] stands in the options' place:
/// words, for a row that only says something.
class KitPickRow extends StatelessWidget {
  final String label;
  final List<KitFacetItem> items;
  final String value;
  final ValueChanged<String>? onChanged;
  final Widget? child;

  const KitPickRow({
    super.key,
    required this.label,
    this.items = const [],
    this.value = '',
    this.onChanged,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    TextStyle type(bool on, Color color) => TextStyle(
      fontFamily: AppTheme.fontSans,
      fontSize: 14.5,
      height: 1.3,
      fontWeight: on ? FontWeight.w600 : FontWeight.w500,
      color: color,
    );
    Widget option(KitFacetItem it) {
      final on = it.id == value;
      return Opacity(
        opacity: it.disabled ? AppSpacing.heldOpacity : 1,
        child: KitDTap(
          key: ValueKey('d-pick-$label-${it.id}'),
          // §49's words face: a name of the row lifts as its own words.
          lift: KitLiftFace.ghost,
          liftRadius: BorderRadius.circular(3),
          label: it.label,
          selected: on,
          enabled: !it.disabled,
          onTap: on ? () {} : () => onChanged?.call(it.id),
          builder: (context, hover, focus) => Container(
            constraints: const BoxConstraints(minHeight: 32),
            decoration: focus
                ? BoxDecoration(
                    border: Border.all(
                      color: t.accent,
                      width: 2,
                      strokeAlign: BorderSide.strokeAlignOutside,
                    ),
                    borderRadius: BorderRadius.circular(3),
                  )
                : null,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (it.mark != null) ...[
                      it.mark!,
                      const SizedBox(width: 7),
                    ],
                    Flexible(
                      child: Text(
                        it.label,
                        style: type(on, on || hover ? t.fg : t.fgMuted),
                      ),
                    ),
                    if (it.count != null) ...[
                      const SizedBox(width: 7),
                      Text(
                        it.count!,
                        style: KitText.count(
                          context,
                          height: 1,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
                if (on)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 1,
                    height: 2,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: t.partLine,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 62,
            child: Container(
              constraints: const BoxConstraints(minHeight: 32),
              alignment: Alignment.centerLeft,
              child: Text(label, style: KitText.label(context)),
            ),
          ),
          Expanded(
            child: child == null
                ? Wrap(
                    spacing: 20,
                    runSpacing: 4,
                    children: [for (final it in items) option(it)],
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(
                        fontFamily: AppTheme.fontSans,
                        fontSize: 14.5,
                        height: 1.5,
                        color: t.fgMuted,
                      ),
                      child: child!,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// A filter page's running head (web `FigurePeek`): `41 sources · 6 shelves` —
/// each figure in the serif, upright in `--fg`, its noun in sans; a null figure
/// is left out, never drawn as 0.
class KitFigurePeek extends StatelessWidget {
  final List<(String?, String)> items;
  const KitFigurePeek({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final shown = items.where((e) => e.$1 != null).toList();
    final noun = TextStyle(
      fontFamily: AppTheme.fontSans,
      fontSize: 13.5,
      color: t.fgMuted,
    );
    return Text.rich(
      TextSpan(
        children: [
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0)
              TextSpan(
                text: '  ·  ',
                style: noun.copyWith(color: t.fgSubtle),
              ),
            TextSpan(
              text: '${shown[i].$1} ',
              style: AppTheme.serif(
                SerifRole.figure,
                t,
                fontSize: 21,
                height: 1,
                color: t.fg,
              ),
            ),
            TextSpan(text: shown[i].$2, style: noun),
          ],
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// One row of [KitFigures]: a [term] beside a serif [value]; [of]
/// is a subtler tail on the value (` of 64`); [meter] a hairline under the
/// row filled in the accent to one count over its own total (the source
/// page's *Passages read 20 of 64*) — never a share of counts that overlap.
class KitFigureRow {
  final String term;
  final String value;
  final String? of;
  final double? meter;

  /// A value that is a widget, drawn in the value's type role in place of
  /// [value] — the reader's service row, whose figure is §53's mark and a
  /// word that follows the integrations read (5.118.0). [value] stays its
  /// words for whatever reads the row as text.
  final Widget? child;
  const KitFigureRow(this.term, this.value, {this.of, this.meter, this.child});
}

/// §29's **Figures** — a small ledger of facts about what is open: a `label`
/// term beside a serif value, ruled. Every value is a measurement (ADR-109):
/// pass `'—'` for unmeasured, and leave out a row the page cannot support.
/// [ledger] takes the rows that carry a tail or a meter (W2's Figures meter).
class KitFigures extends StatelessWidget {
  final List<(String, String)> rows;
  final List<KitFigureRow>? ledger;
  final String? label;

  /// The room above: by default a [label]'s 26 (`.d-l`), and none without one,
  /// where the figures follow a label of their own. 0 where they ARE the
  /// sheet's lead; 28 in web's `.d-figs`.
  final double? top;

  const KitFigures({super.key, required this.rows, this.label, this.top})
    : ledger = null;

  const KitFigures.ledger({
    super.key,
    required List<KitFigureRow> this.ledger,
    this.label,
    this.top,
  }) : rows = const [];

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final all = ledger ?? [for (final r in rows) KitFigureRow(r.$1, r.$2)];
    final valueStyle = AppTheme.serif(SerifRole.reading, t, fontSize: 15.5, height: 24 / 15.5, color: t.fg).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Padding(
      padding: EdgeInsets.only(top: top ?? (label == null ? 0 : 26)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label != null) KitDLabel(label!, first: true),
          for (final r in all)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 7),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: t.rule)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _FigureLine(
                    term: Text(
                      r.term,
                      style: KitText.label(context, color: t.fgSubtle),
                    ),
                    value: r.child != null
                        ? DefaultTextStyle.merge(
                            style: valueStyle,
                            child: r.child!,
                          )
                        : KitPretty(
                            child: Text.rich(
                              TextSpan(
                                text: r.value,
                                children: [
                                  if (r.of != null)
                                    TextSpan(
                                      text: r.of,
                                      style: AppTheme.serif(
                                        SerifRole.reading,
                                        t,
                                        fontSize: 14,
                                        color: t.fgSubtle,
                                      ),
                                    ),
                                ],
                              ),
                              textAlign: TextAlign.end,
                              style: valueStyle,
                            ),
                          ),
                  ),
                  if (r.meter != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: ExcludeSemantics(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: SizedBox(
                            height: 3,
                            child: ColoredBox(
                              color: t.surfaceSunken,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor: r.meter!.clamp(0.0, 1.0),
                                  heightFactor: 1,
                                  child: ColoredBox(color: t.accent),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A figure's term and its value: beside each other on one baseline while both
/// fit, else the value under its term — at the line's end where it takes
/// several lines of its own (`.rx-ledger>div`, a flex line that wraps).
class _FigureLine extends MultiChildRenderObjectWidget {
  _FigureLine({required Widget term, required Widget value})
    : super(children: [term, value]);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFigureLine();
}

class _FigureLineData extends ContainerBoxParentData<RenderBox> {}

class _RenderFigureLine extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FigureLineData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FigureLineData> {
  static const _beside = 12.0;
  static const _under = 4.0;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FigureLineData) {
      child.parentData = _FigureLineData();
    }
  }

  @override
  double computeMinIntrinsicWidth(double height) => math.max(
    firstChild!.getMinIntrinsicWidth(height),
    lastChild!.getMinIntrinsicWidth(height),
  );

  @override
  double computeMaxIntrinsicWidth(double height) =>
      firstChild!.getMaxIntrinsicWidth(height) +
      _beside +
      lastChild!.getMaxIntrinsicWidth(height);

  @override
  double computeMinIntrinsicHeight(double width) =>
      getDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final loose = BoxConstraints(maxWidth: constraints.maxWidth);
    final term = firstChild!.getDryLayout(loose);
    final value = lastChild!.getDryLayout(loose);
    final one = term.width + _beside + value.width;
    return constraints.constrain(
      one <= constraints.maxWidth
          ? Size(one, math.max(term.height, value.height))
          : Size(
              math.max(term.width, value.width),
              term.height + _under + value.height,
            ),
    );
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final loose = BoxConstraints(maxWidth: width);
    final term = firstChild!..layout(loose, parentUsesSize: true);
    final value = lastChild!..layout(loose, parentUsesSize: true);
    final termAt = term.parentData! as _FigureLineData;
    final valueAt = value.parentData! as _FigureLineData;
    final double height;
    if (term.size.width + _beside + value.size.width <= width) {
      const line = TextBaseline.alphabetic;
      final a = term.getDistanceToBaseline(line)!;
      final b = value.getDistanceToBaseline(line)!;
      final base = math.max(a, b);
      termAt.offset = Offset(0, base - a);
      valueAt.offset = Offset(width - value.size.width, base - b);
      height = math.max(
        base - a + term.size.height,
        base - b + value.size.height,
      );
    } else {
      final lines = value.getMaxIntrinsicWidth(double.infinity) > width;
      termAt.offset = Offset.zero;
      valueAt.offset = Offset(
        lines ? width - value.size.width : 0,
        term.size.height + _under,
      );
      height = valueAt.offset.dy + value.size.height;
    }
    size = constraints.constrain(Size(width, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// §29's **Also** — the page's quieter actions under *Also*, as full-width
/// ghost rows; a deletion ([KitAlsoButton.danger]) is the only one in
/// `--critical-text` and always last. With no actions nothing is drawn.
class KitSheetAlso extends StatelessWidget {
  final List<Widget> children;
  final String label;

  const KitSheetAlso({super.key, required this.children, this.label = 'Also'});

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [KitDLabel(label), ...children],
    );
  }
}

/// One quiet action in [KitSheetAlso]: 40 tall, sans 13.5 `--fg-muted`, a
/// rule under; hover `--hover` and `--fg`. Held while [onTap] is null (a
/// cooldown, a write in flight) at `--held-opacity`.
class KitAlsoButton extends StatelessWidget {
  final IconData? icon;
  final String label;
  final VoidCallback? onTap;
  final bool danger;

  /// §6.1 Busy (ADR-237): its own request is in flight, and the mark takes the
  /// icon's place. The caller holds it, as it does for any other reason.
  final bool busy;

  const KitAlsoButton(
    this.label, {
    super.key,
    this.icon,
    this.onTap,
    this.danger = false,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Opacity(
      opacity: onTap == null ? AppSpacing.heldOpacity : 1,
      child: KitRowHover(
        onTap: onTap,
        label: label,
        // A sheet is as narrow as 192 on a tablet: the words take a second line
        // there.
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: t.rule)),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                KitGlyph(
                  icon!,
                  size: 15,
                  color: danger ? t.criticalText : t.fgMuted,
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Row(children: [
                Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: AppTheme.fontSans,
                    fontSize: 13.5,
                    height: 18 / 13.5,
                    fontWeight: FontWeight.w500,
                    color: danger ? t.criticalText : t.fgMuted,
                  ),
                ),),
                if (busy)
                  KitBusyMark(
                    size: 13.5,
                    color: danger ? t.criticalText : t.fgMuted,
                  ),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// §29's sheet beside the main column: a raised surface card with an
/// accessible name, scrolling inside itself when taller than [maxHeight].
class KitSheetCard extends StatelessWidget {
  final String label;
  final Widget child;
  final double? maxHeight;
  final bool narrow;

  /// What stands above the body and never scrolls with it: the way back
  /// ([KitSheetBack], §29, 5.60.0). Pinned by being outside the body's
  /// scroller, which on web took a sticky `top`.
  final Widget? head;

  /// [head] is showing: 20 from its rule to the body, not the card's own 26.
  final bool headed;

  const KitSheetCard({
    super.key,
    required this.label,
    required this.child,
    this.maxHeight,
    this.narrow = false,
    this.head,
    this.headed = false,
  });

  Widget _scrolling(Widget body) => maxHeight == null
      ? body
      : KitScrollView.secondary(
          reason: 'the sheet scrolls inside itself (§29)',
          child: body,
        );

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final body = AnimatedPadding(
      duration: KitD.dur(context, AppMotion.durBase),
      curve: AppMotion.easeQuill,
      padding: narrow
          ? const EdgeInsets.symmetric(horizontal: 18, vertical: 22)
          : EdgeInsets.fromLTRB(24, headed ? 20 : 26, 24, 24),
      child: child,
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight ?? double.infinity),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: AppRadius.xlR,
          boxShadow: AppShadows.s2,
        ),
        child: ClipRRect(
          borderRadius: AppRadius.xlR,
          child: head == null
              ? _scrolling(body)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    head!,
                    Flexible(child: _scrolling(body)),
                  ],
                ),
        ),
      ),
    );
  }
}

// ── §29 + §39 · the sheet's way back (5.60.0, ADR-214) ───────────────────────

/// The page's own back control at the head of the sheet, while the masthead's
/// crumb is off the screen (web `SheetBack`). [KitDPage] draws it, so no page
/// names it. It is mounted only while [on] and for a beat after, so a page at
/// its top draws one back control, and the row folds rather than jumps; while
/// folding it answers nothing. The same label, the same tap, and a sub-shelf's
/// whole trail; no separator after the last link. [dock]: the running head's
/// dropped sheet, whose sides are its gutter ([KitD.dockX]) rather than 24.
class KitSheetBack extends StatefulWidget {
  final bool on;
  final KitDBackControl back;
  final bool dock;

  /// How long the row stays while it folds (web `BACK_FOLD_MS`).
  static const fold = Duration(milliseconds: 240);

  const KitSheetBack({
    super.key,
    required this.on,
    required this.back,
    this.dock = false,
  });

  @override
  State<KitSheetBack> createState() => _KitSheetBackState();
}

class _KitSheetBackState extends State<KitSheetBack> {
  late bool _here = widget.on;
  Timer? _timer;

  @override
  void didUpdateWidget(KitSheetBack old) {
    super.didUpdateWidget(old);
    if (widget.on == old.on) return;
    _timer?.cancel();
    if (widget.on) {
      _here = true;
    } else {
      _timer = Timer(KitSheetBack.fold, () {
        if (mounted) setState(() => _here = false);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.on && !_here) return const SizedBox.shrink();
    final t = Tokens.of(context);
    final b = widget.back;
    final side = widget.dock ? KitD.dockX(context) : 24.0;
    return ClipRect(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: widget.on ? 1 : 0),
        duration: KitD.dur(context, AppMotion.durBase),
        curve: AppMotion.easeQuill,
        builder: (context, v, child) =>
            Align(alignment: Alignment.topCenter, heightFactor: v, child: child),
        child: IgnorePointer(
          ignoring: !widget.on,
          child: ExcludeSemantics(
            excluding: !widget.on,
            child: ExcludeFocus(
              excluding: !widget.on,
              child: Container(
                key: const ValueKey('d-sheet-back'),
                width: double.infinity,
                // Web's row starts 12 inside the card and keeps 14 round a
                // line of 16: the control's own 44, under that 12.
                padding: EdgeInsets.fromLTRB(side - 8, 12, side, 0),
                decoration: BoxDecoration(
                  color: t.surface,
                  border: Border(bottom: BorderSide(color: t.rule)),
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: KitDBackControl(
                    b.label,
                    onTap: b.onTap,
                    trail: b.trail,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── §30 Phone (native) — the phone's bar (ADR-309) ──────────────────────────

/// The reader's own text scale, times [factor]: the bar's second line draws a
/// page's running line smaller without overriding the size the reader chose.
class _TimesScaler extends TextScaler {
  final TextScaler base;
  final double factor;
  const _TimesScaler(this.base, this.factor);

  @override
  double scale(double fontSize) => base.scale(fontSize) * factor;

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => base.textScaleFactor * factor;
}

/// The phone's header, as a native app draws one (§30 *Phone (native)*,
/// ADR-309), at a window of 1024 or less: it replaces the plum app header and
/// the running head's line, which together held 100 points of every screen.
///
/// The page's masthead is the LARGE TITLE. The bar is 44 under the status bar,
/// over the page, which scrolls under it:
///
/// - **At rest** it is clear: the paper shows through, and it carries only its
///   controls — the way back (a chevron and the screen it names) or the menu
///   (the drawer, with §1.2's attention dot), and at its trailing edge the
///   page's sheet (when it has one), Search and the page's settings.
/// - **Once the page runs under it** it is paper, 86% over a 20-point blur,
///   with a hairline at its foot; **once the title has gone under it** the bar
///   shows the title in its middle.
/// - **On a page with a sheet it then takes a second row** ([lineHeight]): the
///   running head's line, across the whole bar under the controls, which drops
///   the sheet as the line did. Title and line shared the one 44-point row
///   between the way back and the tools until 2026-12-22 (Xavier: *"Does it
///   make sense for the headers on scroll to go to two lines so that it's less
///   cramped at the top?"*). A page whose line names it ([KitDSheet.namesPage])
///   keeps its first row to its controls, the way back with its words.
/// - **The sheet drops from the bar**: the bar goes solid, its foot rounds
///   (`--r-xl`) and casts `--shadow-3`, the body runs under it to the cap, and
///   the scrim covers the rest (the tab bar too). The bar, the scrim, Escape
///   or a row the page names folds it.
///
/// The status bar's glyphs follow the page's theme here (dark on paper), not
/// the plum chrome's.
class KitPhoneBar extends StatefulWidget {
  final String title;
  final bool titleOn;
  final double under;

  /// The page's settings panel is open under the bar: the bar is solid paper,
  /// as the panel it heads is.
  final bool solid;
  final KitDBackControl? back;
  final bool attention;
  final VoidCallback? onSearch;
  final KitSettingsHandle? settings;
  final KitDSheet? sheet;
  final double maxBodyHeight;

  /// The bar's height under the status bar.
  static const double height = 44;

  /// The second row, on a page with a sheet once its title has gone under the
  /// bar. It is drawn OVER the page: the viewport still starts at the first
  /// row's foot, so nothing moves as it comes, and whatever scrolls a part of
  /// the page to the top leaves this much more ([KitBarInset]).
  static const double lineHeight = 38;

  const KitPhoneBar({
    super.key,
    required this.title,
    required this.titleOn,
    required this.under,
    required this.maxBodyHeight,
    this.solid = false,
    this.back,
    this.attention = false,
    this.onSearch,
    this.settings,
    this.sheet,
  });

  /// The status bar's inset plus the bar: where a page's content starts.
  static double extent(BuildContext context) =>
      MediaQuery.paddingOf(context).top + height;

  @override
  State<KitPhoneBar> createState() => _KitPhoneBarState();
}

/// How much of the page's viewport the bar's second row covers once it shows
/// ([KitPhoneBar.lineHeight] on a page with a sheet, else 0). Read by whatever
/// brings a part of the page to the top of the view, or holds one there: the
/// sections' jump, a passage a link opened, a refusal brought into view, the
/// catalog's sticky letter. Without it each lands its first line under the row.
class KitBarInset extends InheritedWidget {
  final double top;
  const KitBarInset({super.key, required this.top, required super.child});

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitBarInset>()?.top ?? 0;

  /// The same, for a callback: no dependency.
  static double read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<KitBarInset>()?.top ?? 0;

  @override
  bool updateShouldNotify(KitBarInset old) => old.top != top;
}

/// The page's scroller: whatever is brought INTO VIEW in it — a refusal under
/// its control, a note a link opened, a field that takes the cursor — comes to
/// rest under the bar's second row's foot, never under the row
/// ([KitBarInset]).
class KitPageScrollController extends ScrollController {
  KitPageScrollController({super.initialScrollOffset});

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _KitPagePosition(
    physics: physics,
    context: context,
    initialPixels: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    oldPosition: oldPosition,
    debugLabel: debugLabel,
  );
}

class _KitPagePosition extends ScrollPositionWithSingleContext {
  _KitPagePosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  /// The framework's own, less what the bar covers at the leading edge.
  @override
  Future<void> ensureVisible(
    RenderObject object, {
    double alignment = 0.0,
    Duration duration = Duration.zero,
    Curve curve = AppMotion.easeOut,
    ScrollPositionAlignmentPolicy alignmentPolicy =
        ScrollPositionAlignmentPolicy.explicit,
    RenderObject? targetRenderObject,
  }) async {
    final box = context.notificationContext ?? context.storageContext;
    final inset = KitBarInset.read(box);
    final viewport = RenderAbstractViewport.maybeOf(object);
    if (inset == 0 ||
        viewport == null ||
        alignmentPolicy == ScrollPositionAlignmentPolicy.keepVisibleAtEnd) {
      return super.ensureVisible(
        object,
        alignment: alignment,
        duration: duration,
        curve: curve,
        alignmentPolicy: alignmentPolicy,
        targetRenderObject: targetRenderObject,
      );
    }
    final rect = targetRenderObject != null && targetRenderObject != object
        ? MatrixUtils.transformRect(
            targetRenderObject.getTransformTo(object),
            object.paintBounds.intersect(targetRenderObject.paintBounds),
          )
        : null;
    final explicit = alignmentPolicy == ScrollPositionAlignmentPolicy.explicit;
    final at = explicit ? alignment : 0.0;
    final to =
        (viewport.getOffsetToReveal(object, at, rect: rect, axis: axis).offset -
                inset * (1 - at))
            .clamp(minScrollExtent, maxScrollExtent)
            .toDouble();
    if (to == pixels || (!explicit && to > pixels)) return;
    if (duration == Duration.zero) return jumpTo(to);
    return animateTo(to, duration: duration, curve: curve);
  }
}

/// The same for what asks to be SHOWN rather than scrolled to — the cursor as
/// it is typed at, the element a screen reader lands on: the room it asks for
/// above itself includes the row.
class _KitInsetReveal extends SingleChildRenderObjectWidget {
  final double inset;
  const _KitInsetReveal({required this.inset, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderInsetReveal(inset);

  @override
  void updateRenderObject(BuildContext context, _RenderInsetReveal ro) =>
      ro.inset = inset;
}

class _RenderInsetReveal extends RenderProxyBox {
  _RenderInsetReveal(this.inset);
  double inset;

  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = AppMotion.easeOut,
  }) {
    var r = rect;
    if (inset > 0 && descendant != null) {
      final b = rect ?? descendant.paintBounds;
      r = Rect.fromLTRB(b.left, b.top - inset, b.right, b.bottom);
    }
    super.showOnScreen(
      descendant: descendant,
      rect: r,
      duration: duration,
      curve: curve,
    );
  }
}

class _KitPhoneBarState extends State<KitPhoneBar> {
  bool _open = false;

  void _set(bool open) {
    if (open == _open) return;
    setState(() => _open = open);
    final tools = KitPageTools.instance;
    if (open) {
      tools.scrim.value = (_fold, AppColorsScrim.sheet);
    } else if (tools.scrim.value?.$1 == _fold) {
      tools.scrim.value = null;
    }
  }

  void _fold() => _set(false);

  @override
  void didUpdateWidget(KitPhoneBar old) {
    super.didUpdateWidget(old);
    if (widget.sheet == null && _open) _fold();
  }

  @override
  void dispose() {
    final tools = KitPageTools.instance;
    if (tools.scrim.value?.$1 == _fold) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (tools.scrim.value?.$1 == _fold) tools.scrim.value = null;
      });
    }
    super.dispose();
  }

  /// The sheet's glyph at the bar's trailing edge: web's sliders for a page
  /// whose sheet filters, web's `…` (the native *more for this page* mark)
  /// for every other — web's set has no contents glyph.
  static IconData _sheetGlyph(String label) =>
      label == 'Filters' || label == 'What you can add'
      ? Icons.tune
      : Icons.more_horiz;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final slow = KitD.dur(context, AppMotion.durSlow);
    final base = KitD.dur(context, AppMotion.durBase);
    final inset = MediaQuery.paddingOf(context).top;
    // A phone on its side: the fill and the hairline run to the screen's
    // edges, the controls and the words stand inside the safe area.
    final sides = KitShellCompact.sidesOf(context);
    final x = KitD.dockX(context);
    final sheet = widget.sheet;
    final under = _open || widget.solid ? 1.0 : widget.under.clamp(0.0, 1.0);
    final back = widget.back;

    Widget barButton({
      required IconData icon,
      required String label,
      required VoidCallback onTap,
      bool raised = false,
      bool dot = false,
      bool? expanded,
      Key? key,
    }) => KitDTap(
      key: key,
      lift: KitLiftFace.ghost,
      liftRadius: AppRadius.smR,
      label: label,
      expanded: expanded,
      onTap: onTap,
      builder: (context, hover, focus) => AnimatedContainer(
        duration: base,
        curve: AppMotion.easeOut,
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: raised ? t.hoverStrong : (hover ? t.hover : null),
          borderRadius: AppRadius.smR,
          border: focus ? Border.all(color: t.accent, width: 2) : null,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            KitIcon(icon, size: 22, color: t.fg),
            if (dot)
              Positioned(
                top: 7,
                right: 7,
                child: Container(
                  key: const ValueKey('menu-attention-dot'),
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: t.solid,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: t.bg,
                      width: 1.5,
                      strokeAlign: BorderSide.strokeAlignOutside,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    final title = widget.title;
    final on = widget.titleOn || _open;
    // The title's row, and the line's under it. A line that already names the
    // page stands alone, so the first row keeps to its controls. While the
    // settings panel is open the line steps aside: the panel drops from the
    // bar, not from under a second row.
    final titled = on && title.isNotEmpty && !(sheet?.namesPage ?? false);
    final lined = on && sheet != null && (_open || !widget.solid);

    final Widget leading = back != null
        ? KitDBackControl(
            back.label,
            key: const ValueKey('d-bar-back'),
            onTap: back.onTap,
            bar: true,
            // Its words give the title the room, as a native back's do.
            showLabel: !(titled && sheet != null),
          )
        : barButton(
            key: const ValueKey('d-bar-menu'),
            icon: Icons.menu,
            label: widget.attention
                ? 'Menu — something is waiting for your review'
                : 'Menu',
            dot: widget.attention,
            onTap: () => Scaffold.maybeOf(context)?.openDrawer(),
          );

    Widget rises(Widget child, Animation<double> a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 0.25),
              end: Offset.zero,
            ).animate(a),
            child: child,
          ),
        );

    // In the tree only while it shows: the masthead holds the page's title
    // until it goes under the bar.
    final Widget middle = AnimatedSwitcher(
      duration: base,
      switchInCurve: AppMotion.easeQuill,
      switchOutCurve: kitLeaveCurve,
      transitionBuilder: rises,
      child: !titled
          ? const SizedBox.shrink(key: ValueKey('d-bar-middle-off'))
          : Text(
              title,
              key: const ValueKey('d-bar-title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTheme.serif(
                SerifRole.title,
                t,
                fontSize: 16.5,
                color: t.fg,
              ),
            ),
    );

    // The second row: the running line across the bar, on the page's own
    // column. Under a title it is set at 0.86 of its size — every peek's words
    // scale with the reader's own text size, so a page's peek needs no second
    // form; where it names the page it is the title, at its own.
    final Widget line = AnimatedSwitcher(
      duration: base,
      switchInCurve: AppMotion.easeQuill,
      switchOutCurve: kitLeaveCurve,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, a) => SizeTransition(
        sizeFactor: a,
        alignment: Alignment.bottomCenter,
        child: FadeTransition(opacity: a, child: child),
      ),
      child: !lined
          ? const SizedBox(
              key: ValueKey('d-bar-line-off'), width: double.infinity)
          : GestureDetector(
              key: const ValueKey('d-peek'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _set(!_open),
              child: Container(
                height: KitPhoneBar.lineHeight,
                // Nearer the title it goes with than the hairline under it.
                padding: EdgeInsets.fromLTRB(
                    x + sides.left, 0, x + sides.right, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          textScaler: titled
                              ? _TimesScaler(
                                  MediaQuery.textScalerOf(context), 0.86)
                              : null,
                        ),
                        child: sheet.peek,
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedRotation(
                      turns: _open ? 0.5 : 0,
                      duration: slow,
                      curve: AppMotion.easeQuill,
                      child: KitIcon(
                        Icons.keyboard_arrow_down,
                        size: 18,
                        color: t.fgMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );

    final trailing = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The line, once it shows, is the way to the sheet (its chevron
        // turns as it drops), as the running head's was: the button steps
        // aside.
        if (sheet != null && !lined)
          barButton(
            key: const ValueKey('d-bar-sheet'),
            icon: _sheetGlyph(sheet.label),
            label: sheet.label,
            raised: _open,
            expanded: _open,
            onTap: () => _set(!_open),
          ),
        if (widget.onSearch != null)
          barButton(
            key: const ValueKey('d-bar-search'),
            icon: Icons.search,
            label: 'Search your library',
            onTap: widget.onSearch!,
          ),
        if (widget.settings case final s?)
          KitSettingsButton(settings: s, bar: true),
      ],
    );

    final row = SizedBox(
      height: KitPhoneBar.height,
      child: Padding(
        padding: EdgeInsets.only(
          left: math.max(4, x - 14) + sides.left,
          right: math.max(4, x - 14) + sides.right,
        ),
        child: NavigationToolbar(
          leading: leading,
          middle: middle,
          trailing: trailing,
          // A title centres, as a native bar's does.
          centerMiddle: true,
          middleSpacing: 8,
        ),
      ),
    );

    final body = sheet == null
        ? null
        : ClipRect(
            child: AnimatedAlign(
              duration: slow,
              curve: _open ? AppMotion.easeQuill : kitLeaveCurve,
              alignment: Alignment.topCenter,
              heightFactor: _open ? 1 : 0,
              child: ExcludeFocus(
                excluding: !_open,
                child: ExcludeSemantics(
                  excluding: !_open,
                  child: IgnorePointer(
                    ignoring: !_open,
                    child: Container(
                      constraints: BoxConstraints(
                        maxHeight: widget.maxBodyHeight,
                      ),
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: t.rule)),
                      ),
                      child: KitScrollView.secondary(
                        reason: 'the dropped sheet scrolls inside (§30)',
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            x + sides.left,
                            20,
                            x + sides.right,
                            24,
                          ),
                          child: KitSheetScope(
                            lines: true,
                            dock: true,
                            onPick: sheet.foldOnPick ? _fold : null,
                            child: sheet.body,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );

    final radius = _open
        ? const BorderRadius.vertical(bottom: Radius.circular(AppRadius.xl))
        : BorderRadius.zero;
    Widget bar = AnimatedContainer(
      key: const ValueKey('d-bar-fill'),
      duration: slow,
      curve: _open ? AppMotion.easeQuill : kitLeaveCurve,
      decoration: BoxDecoration(
        color: _open || widget.solid
            ? t.bg
            : t.bg.withValues(alpha: 0.86 * under),
        borderRadius: radius,
        boxShadow: _open ? AppShadows.s3 : null,
      ),
      // The hairline's own point. A border that comes and goes takes its
      // padding with it, and the container then mounts all it holds anew: the
      // sheet jumped open and shut.
      padding: const EdgeInsets.only(bottom: 1),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: inset),
          if (sheet?.foot case final foot?)
            Stack(
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [row, line],
                ),
                Positioned(
                  left: 18 + sides.left,
                  right: 18 + sides.right,
                  bottom: 0,
                  height: 2,
                  child: IgnorePointer(child: foot),
                ),
              ],
            )
          else ...[
            row,
            line,
          ],
          ?body,
        ],
      ),
    );
    bar = Stack(
      children: [
        bar,
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 1,
          child: IgnorePointer(
            child: ColoredBox(
              color: t.border.withValues(
                  alpha: _open ? 0 : t.border.a * under),
            ),
          ),
        ),
      ],
    );
    // The blur only while the page runs under the bar: a clear bar at rest
    // costs no backdrop pass. Turned off, never taken away: the bar would be
    // mounted anew around it.
    bar = ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        enabled: under > 0 &&
            !(MediaQuery.maybeDisableAnimationsOf(context) ?? false),
        filter: ImageFilter.blur(sigmaX: 20 * under, sigmaY: 20 * under),
        child: bar,
      ),
    );
    bar = Semantics(
      container: true,
      explicitChildNodes: true,
      child: bar,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: KitD.statusBarOnGround(t.brightness),
      child: Stack(
        children: [
          if (sheet != null)
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !_open,
                child: AnimatedOpacity(
                  opacity: _open ? 1 : 0,
                  duration: slow,
                  curve: AppMotion.easeOut,
                  child: GestureDetector(
                    key: const ValueKey('d-bar-scrim'),
                    behavior: HitTestBehavior.opaque,
                    onTap: _fold,
                    child: ColoredBox(color: t.scrim),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: _EscapeCloses(on: _open, onEscape: _fold, child: bar),
          ),
        ],
      ),
    );
  }
}

// ── The page ────────────────────────────────────────────────────────────────

/// §26–§30 — the D frame every page composes: the masthead (folio or crumb,
/// title, standfirst, rule) with the one toolbar, the sheet beside the main
/// column (one column, the sheet above, when the container is 640 or
/// narrower; dropped from the phone's bar at a window of 1024 or less,
/// ADR-308 and ADR-309), the
/// settings panel, and the page's
/// tools registered for the chrome. The primary scroller ends with the shell's
/// support footer (INV-22) and is the one [sections] follows.
class KitDPage extends StatefulWidget {
  final String folio;
  final KitDBackControl? back;
  final String title;
  final String? stand;
  /// A link after the standfirst ([KitStandLink], Study's *How deep study works*).
  final KitStandLink? standLink;

  /// Search in the toolbar (default) — false hides it.
  final bool search;

  /// Replaces Search with the page's own field (Search's own page).
  final Widget? field;
  final List<Widget> actions;
  final KitPageAction? action;
  final KitPageSettings? settings;

  /// A panel the page opens from a control of its own rather than the gear
  /// (the camera roll's row opens *Camera roll settings*, sources.md §Camera
  /// roll; web renders a second `Panel`): drawn in the gear's layer and
  /// place while non-null. [onPanelClose] is its Escape, scrim and Close.
  final KitPageSettings? panel;
  final VoidCallback? onPanelClose;

  /// A node between the masthead and the grid.
  final Widget? under;
  final KitDSheet? sheet;
  final KitSections? sections;
  /// The page's own, when the caller scrolls it: a [KitPageScrollController],
  /// so what it brings into view clears the bar — except where a route hands
  /// one over (the letter's sheet).
  final ScrollController? controller;
  final Widget child;

  /// [KitMasthead.titleWidget], [KitMasthead.byline], [KitMasthead.crumbStacks].
  final Widget? titleWidget;
  final Widget? byline;
  final bool crumbStacks;

  /// The grid's distance under the masthead wider than a phone (§29's 36;
  /// the source page stands its grid 40 under).
  final double gridTop;

  /// What docks at the main column's foot (web `.dp-dock`: Ask's composer,
  /// Support's): 32 under the column's content, `14px 0 24px` (12 under on a
  /// phone), on the page's own paper faded in above it. It rests as CSS
  /// `position: sticky; bottom: 0` does inside the column — held at the foot
  /// of the scroller's viewport while the column runs past it, and at the
  /// column's own end, above the support footer, once the scroll reaches it.
  /// With a dock the column is at least the window's height less 120 (none on
  /// a phone), so it rests at the column's foot (`.dp-ask .d-main`,
  /// `.dp-sup .d-main`). On a phone the scroller ends above the tab bar, so
  /// that is where it docks.
  final Widget? dock;

  const KitDPage({
    super.key,
    required this.folio,
    required this.title,
    required this.child,
    this.back,
    this.titleWidget,
    this.byline,
    this.crumbStacks = false,
    this.gridTop = 36,
    this.stand,
    this.standLink,
    this.search = true,
    this.field,
    this.actions = const [],
    this.action,
    this.settings,
    this.panel,
    this.onPanelClose,
    this.under,
    this.sheet,
    this.sections,
    this.controller,
    this.dock,
  });

  @override
  State<KitDPage> createState() => _KitDPageState();
}

class _KitDPageState extends State<KitDPage> {
  ScrollController? _own;
  ScrollController get _sc =>
      widget.controller ?? (_own ??= KitPageScrollController());
  final GlobalKey _gear = GlobalKey(debugLabel: 'd-gear');
  final GlobalKey _stack = GlobalKey(debugLabel: 'd-page');
  final GlobalKey _grid = GlobalKey(debugLabel: 'd-grid');
  final GlobalKey _crumb = GlobalKey(debugLabel: 'd-crumb');
  final GlobalKey _title = GlobalKey(debugLabel: 'd-title');
  final GlobalKey _rule = GlobalKey(debugLabel: 'd-rule');
  final GlobalKey _main = GlobalKey(debugLabel: 'd-main');

  /// What stands in the main column that the page's line goes by (§54).
  final PageMarkList _marks = PageMarkList();
  bool _open = false;

  /// §30.1 (ADR-309): how far the page has run under the phone's bar (0 → 1
  /// over its first 24 points of scroll), and whether the masthead's title
  /// has gone under it. Read from the page's own scroller.
  double _under = 0;
  bool _titleGone = false;
  ScrollController? _barWatched;

  void _rewatchBar() {
    if (identical(_barWatched, _sc)) return;
    _barWatched?.removeListener(_onBar);
    _barWatched = _sc;
    _sc.addListener(_onBar);
  }

  void _onBar() {
    if (!mounted || !_sc.hasClients || !KitD.chrome(context)) return;
    final under = (_sc.offset / 24).clamp(0.0, 1.0);
    var gone = _sc.offset > 120;
    final box = _title.currentContext?.findRenderObject();
    final vp = _sc.position.context.storageContext.findRenderObject();
    if (box is RenderBox && vp is RenderBox && box.attached && vp.attached &&
        box.hasSize) {
      final top = box.localToGlobal(Offset.zero, ancestor: vp).dy;
      gone = top + box.size.height <= 0;
    }
    if (under != _under || gone != _titleGone) {
      setState(() {
        _under = under;
        _titleGone = gone;
      });
    }
  }

  /// The masthead's crumb is off the screen (§29 + §39, 5.60.0, ADR-214; web
  /// `useCrumbGone`): read from where the crumb stands in the page's own
  /// scroller, so it holds at any depth and through a layout change. Watched
  /// only with a back control AND a sheet to carry it; the row it shows is the
  /// desk's sheet's (at 1024 and under the bar carries the way back).
  bool _crumbGone = false;
  ScrollController? _watched;

  bool get _watch =>
      widget.back != null &&
      widget.sheet != null &&
      !widget.sheet!.phoneOnly;

  void _rewatch() {
    final next = _watch ? _sc : null;
    if (identical(next, _watched)) return;
    _watched?.removeListener(_onCrumb);
    _watched = next;
    _watched?.addListener(_onCrumb);
    if (next == null && _crumbGone) _crumbGone = false;
  }

  void _onCrumb() {
    if (!mounted || !_watch || !_sc.hasClients) return;
    final box = _crumb.currentContext?.findRenderObject();
    final vp = _sc.position.context.storageContext.findRenderObject();
    if (box is! RenderBox || vp is! RenderBox) return;
    if (!box.attached || !vp.attached || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero, ancestor: vp).dy;
    final gone = top + box.size.height <= 0 || top >= vp.size.height;
    if (gone != _crumbGone) setState(() => _crumbGone = gone);
  }

  void _setOpen(bool v) {
    if (v == _open) return;
    setState(() => _open = v);
    final tools = KitPageTools.instance;
    if (v && KitD.chrome(context)) {
      tools.scrim.value = (_close, AppColorsScrim.panel);
    } else if (!v && tools.scrim.value?.$1 == _close) {
      tools.scrim.value = null;
    }
  }

  void _close() => _setOpen(false);

  void _closePanel() => widget.onPanelClose?.call();

  /// The page's own panel covers the tab bar as the gear's does.
  void _scrimPanel() {
    final tools = KitPageTools.instance;
    if (widget.panel != null && KitD.chrome(context)) {
      tools.scrim.value = (_closePanel, AppColorsScrim.panel);
    } else if (widget.panel == null && tools.scrim.value?.$1 == _closePanel) {
      tools.scrim.value = null;
    }
  }

  double get _barInset => KitD.chrome(context) && widget.sheet != null
      ? KitPhoneBar.lineHeight
      : 0;

  KitSettingsHandle? _handle() {
    final s = widget.settings;
    if (s == null) return null;
    final own = s.onOpen;
    if (own != null) {
      return KitSettingsHandle(
        label: s.label,
        icon: s.icon,
        leaves: true,
        open: false,
        held: s.held,
        toggle: own,
        show: own,
      );
    }
    return KitSettingsHandle(
      label: s.label,
      icon: s.icon,
      open: _open,
      held: s.held,
      toggle: () => _setOpen(!_open),
      show: () => _setOpen(true),
    );
  }

  @override
  void initState() {
    super.initState();
    _rewatch();
    _rewatchBar();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.sections?.attach(
      _sc,
      still: KitD.still(context),
      inset: _barInset,
    );
  }

  @override
  void didUpdateWidget(KitDPage old) {
    super.didUpdateWidget(old);
    if ((old.panel == null) != (widget.panel == null)) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrimPanel();
      });
    }
    if (old.sections != widget.sections) old.sections?.detach(_sc);
    // Every time: a page gains its sheet when its read answers, and with it
    // the bar's second row.
    widget.sections?.attach(
      _sc,
      still: KitD.still(context),
      inset: _barInset,
    );
    _rewatch();
    _rewatchBar();
  }

  @override
  void dispose() {
    _watched?.removeListener(_onCrumb);
    _barWatched?.removeListener(_onBar);
    widget.sections?.detach(_sc);
    final tools = KitPageTools.instance..clear(this);
    if (tools.scrim.value?.$1 == _close || tools.scrim.value?.$1 == _closePanel) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        final mine = tools.scrim.value?.$1;
        if (mine == _close || mine == _closePanel) tools.scrim.value = null;
      });
    }
    _own?.dispose();
    super.dispose();
  }

  /// The panel's place: dropped from the phone's bar at 1024 and under; under
  /// the masthead's gear wider than that. It comes and goes by [a].
  Widget _panelLayer(
    BuildContext context,
    BoxConstraints c,
    KitPageSettings s,
    VoidCallback close,
    Animation<double> a,
  ) {
    final t = Tokens.of(context);
    final chrome = KitD.chrome(context);
    final sides = KitShellCompact.sidesOf(context);
    final w = c.maxWidth;
    final h = c.maxHeight;
    // At 1024 and under the panel drops from the phone's bar (§30.1).
    double top = chrome ? KitPhoneBar.extent(context) : 0;
    double right = 0, width = w, maxH = h - top;
    if (!chrome) {
      final gear = _gear.currentContext?.findRenderObject() as RenderBox?;
      final stack = _stack.currentContext?.findRenderObject() as RenderBox?;
      if (gear != null && stack != null && gear.attached) {
        final r = gear.localToGlobal(Offset.zero, ancestor: stack) & gear.size;
        top = r.bottom + 10;
        right = math.max(16, w - r.right);
      } else {
        top = 96;
        right = 32;
      }
      width = math.min(400, w - 32);
      maxH = math.max(200, h - top - 24);
    }
    final panel = KitComes(
      a: a,
      by: 4,
      child: Container(
        key: const ValueKey('d-panel'),
        width: width,
        constraints: BoxConstraints(maxHeight: maxH),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: chrome
              ? const BorderRadius.vertical(
                  bottom: Radius.circular(AppRadius.xl),
                )
              : AppRadius.xlR,
          boxShadow: AppShadows.s3,
        ),
        // Dropped from the bar it spans the screen, as the bar does; its
        // words stand inside the safe area.
        padding: chrome
            ? EdgeInsets.fromLTRB(20 + sides.left, 12, 20 + sides.right, 24)
            : const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: KitSettingsPanel(
          title: s.label,
          onClose: close,
          child: KitScrollView.secondary(
            reason: 'the settings panel scrolls inside itself (§28)',
            child: KitPanelScope(child: s.body!(context, close)),
          ),
        ),
      ),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: FadeTransition(
            opacity: a,
            child: GestureDetector(
              key: const ValueKey('d-panel-scrim'),
              behavior: HitTestBehavior.opaque,
              onTap: close,
              child: ColoredBox(color: t.scrimSoft),
            ),
          ),
        ),
        Positioned(
          top: top,
          right: chrome ? 0 : right,
          left: chrome ? 0 : null,
          child: _EscapeCloses(onEscape: close, child: panel),
        ),
      ],
    );
  }

  KitStayBuilder _layer(KitPageSettings s, VoidCallback close) =>
      (context, a) => LayoutBuilder(
            builder: (context, c) => _panelLayer(context, c, s, close, a),
          );

  @override
  Widget build(BuildContext context) {
    final handle = _handle();
    if (kitRouteIsCurrent(context)) {
      KitPageTools.instance.register(this, widget.action, handle);
    }
    final shell = KitDShell.maybeOf(context);
    final size = MediaQuery.sizeOf(context);
    final phone = size.width <= KitD.phoneMax;
    final chrome = size.width <= KitD.chromeMax;
    // §26's phone metrics: a phone, or a short screen (ADR-308).
    final mast = KitD.phoneMast(context);
    final sheet = widget.sheet;
    final padH = phone ? 18.0 : (0.032 * size.width).clamp(20.0, 64.0);
    // §30.1: the page spans the screen so its bar can; its column stands
    // inside a phone's side insets (KitShellCompact hands them here).
    final sides = KitShellCompact.sidesOf(context);
    return KitDScope(
      // §40: a page with nothing beneath it goes the way its back control
      // names; a pushed one moves under the finger (its route's own swipe).
      child: KitBackSwipe(
        onBack: widget.back?.onTap,
        child: LayoutBuilder(
        key: _stack,
        builder: (context, c) {
          final cw =
              math.min(c.maxWidth - sides.horizontal, 1760.0) - 2 * padH;
          final hasTools =
              widget.search ||
              widget.field != null ||
              widget.action != null ||
              handle != null ||
              widget.actions.isNotEmpty;
          final tools = chrome && widget.field == null
              ? null
              : (hasTools
                    ? KitPageToolbar(
                        // Outside a shell the verb is inert, as web's default
                        // context's is — the field still draws.
                        onSearch: widget.search
                            ? (shell?.openSearch ?? () {})
                            : null,
                        field: widget.field,
                        actions: chrome ? const [] : widget.actions,
                        action: chrome ? null : widget.action,
                        settings: chrome ? null : handle,
                        settingsKey: _gear,
                      )
                    : null);
          // At 1024 and under the bar carries the way back (§30.1), so the
          // masthead draws no crumb — unless the crumb has a trail (a nested
          // shelf's ancestors), which the bar's one name cannot hold.
          final barBack = chrome && (widget.back?.trail.isEmpty ?? true);
          final masthead = KitMasthead(
            folio: widget.folio,
            back: widget.back == null || barBack
                ? null
                : KitDBackControl(
                    widget.back!.label,
                    onTap: widget.back!.onTap,
                    separator: !mast,
                    trail: widget.back!.trail,
                  ),
            tools: tools,
            title: widget.title,
            stand: widget.stand,
            standLink: widget.standLink,
            titleWidget: widget.titleWidget,
            byline: widget.byline,
            crumbStacks: widget.crumbStacks,
            growTools: widget.field != null,
            crumbKey: _crumb,
            titleKey: _title,
            ruleKey: _rule,
          );
          // The way back at the sheet's head, while the crumb is off the
          // screen (§29 + §39). A stacked sheet scrolls away with the crumb,
          // so it carries none.
          final way = widget.back;
          final Widget main = widget.dock == null
              ? widget.child
              : _DockColumn(
                  controller: _sc,
                  minHeight: phone ? 0 : math.max(0, size.height - 120),
                  phone: phone,
                  dock: widget.dock!,
                  child: widget.child,
                );
          // Wherever the phone's bar is drawn — a window of 1024 or less
          // (ADR-308; 680 until then) — the sheet is not in the page and the
          // main column takes the grid's whole width. Wider, the sheet stays
          // beside the column down to a 640 container.
          // A sideways scroller in the column runs to the screen's edge
          // through the gutter (§1.4, [KitBleed]): both gutters where the
          // column spans the frame, the trailing one beside the sheet.
          Widget column(double left) => KeyedSubtree(
                key: _main,
                child: PageMarks(
                  list: _marks,
                  child: KitBleedScope(left: left, right: padH, child: main),
                ),
              );
          double? beside;
          Widget grid;
          if (sheet == null || chrome || sheet.phoneOnly) {
            grid = column(padH);
          } else if (cw <= KitD.stackMax) {
            grid = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KitSheetCard(
                  label: sheet.label,
                  narrow: cw <= 560,
                  child: KitSheetScope(lines: true, child: sheet.body),
                ),
                const SizedBox(height: 32),
                column(padH),
              ],
            );
          } else {
            // A desk is as it was (272–340, gap 32–56); a tight container
            // (861 down to 641: an iPad on its side) keeps the sheet beside the
            // column at 240, gap 24–56 (ADR-308, web's @container hx ≤860).
            final tight = cw <= KitD.tightMax;
            final sheetW = tight ? 240.0 : (0.24 * cw).clamp(272.0, 340.0);
            final gap = (0.034 * cw).clamp(tight ? 24.0 : 32.0, 56.0);
            beside = padH + sheetW;
            grid = Row(
              key: _grid,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StickyCell(
                  width: sheetW,
                  child: _Sticky(
                    controller: _sc,
                    gridKey: _grid,
                    viewport: c.maxHeight,
                    child: KitSheetCard(
                      label: sheet.label,
                      maxHeight: math.max(240, c.maxHeight - 48),
                      head: way == null
                          ? null
                          : KitSheetBack(on: _crumbGone, back: way),
                      headed: way != null && _crumbGone,
                      child: KitSheetScope(child: sheet.body),
                    ),
                  ),
                ),
                SizedBox(width: gap),
                Expanded(child: column(0)),
              ],
            );
          }
          final over = chrome ? KitPhoneBar.extent(context) : 0.0;
          final margin =
              math.max(0.0, (c.maxWidth - sides.horizontal - 1760) / 2);
          final content = Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1760),
              // The gutter is this padding: a touch there reaches the bleed
              // drawn in it (§1.4).
              child: KitBleedHost(
                child: KitPageLine(
                  controller: _sc,
                  window: c.maxHeight,
                  over: over,
                  left: margin + sides.left,
                  right: margin + sides.right,
                  rule: _rule,
                  column: _main,
                  beside: beside,
                  marks: _marks,
                  child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    padH,
                    // a short screen's masthead is the phone's tightened (§26);
                    // at 1024 and under the bar's 44 stands over it (§30.1)
                    KitD.short(context)
                        ? (chrome ? 4 : 16)
                        : (chrome ? (mast ? 10 : 24) : 40),
                    padH,
                    // room for the page line's quill to come to rest in (§54)
                    chrome ? 150 : 190,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      masthead,
                      ?widget.under,
                      SizedBox(height: mast ? 26 : widget.gridTop),
                      grid,
                    ],
                  ),
                  ),
                ),
              ),
            ),
          );
          final panelOpen =
              widget.panel != null || (_open && widget.settings?.body != null);
          return Stack(
            children: [
              // At 1024 and under the viewport starts at the bar's foot, so a
              // scroll-to, a reveal or a section jump lands below it; the
              // content paints past that edge and runs under the bar (§30.1).
              Padding(
                padding: EdgeInsets.only(
                  top: over,
                  left: sides.left,
                  right: sides.right,
                ),
                child: KitBarInset(
                  top: _barInset,
                  child: KitScrollView(
                    controller: _sc,
                    clip: chrome ? Clip.none : Clip.hardEdge,
                    child: _KitInsetReveal(inset: _barInset, child: content),
                  ),
                ),
              ),
              Positioned.fill(
                child: KitStay(
                  duration: AppMotion.durBase,
                  reverseDuration: AppMotion.durSlow,
                  builder: switch ((widget.panel, widget.settings)) {
                    (final KitPageSettings p, _) => _layer(p, _closePanel),
                    (_, final KitPageSettings s) when _open && s.body != null =>
                      _layer(s, _close),
                    _ => null,
                  },
                ),
              ),
              // §30.1: over the page and its panel, so its controls answer
              // while the panel is open.
              if (chrome)
                Positioned.fill(
                  child: KitPhoneBar(
                    title: widget.title,
                    titleOn: _titleGone,
                    under: _under,
                    solid: panelOpen,
                    back: widget.back,
                    attention: shell?.attention ?? false,
                    onSearch: widget.search && widget.field == null
                        ? shell?.openSearch
                        : null,
                    settings: handle,
                    sheet: sheet,
                    maxBodyHeight: math.max(
                      160,
                      c.maxHeight -
                          KitPhoneBar.extent(context) -
                          KitPhoneBar.lineHeight -
                          24,
                    ),
                  ),
                ),
            ],
          );
        },
        ),
      ),
    );
  }
}

/// [KitDPage.dock]'s column: the page's content, then — 32 under it, at the
/// column's foot — the dock on its ground, which rests as `position: sticky;
/// bottom: 0`. The dock's natural place is measured after layout (in the
/// scroller's own coordinates, so a scroll needs no re-measure) and it is
/// translated up to the viewport's foot while that place is below it, never
/// above the column's top. The translation is a [Transform], whose hit test
/// follows the paint, and the dock is the column's last child, so it paints
/// and answers over the content it covers.
class _DockColumn extends StatefulWidget {
  final ScrollController controller;
  final double minHeight;
  final bool phone;
  final Widget dock;
  final Widget child;

  const _DockColumn({
    required this.controller,
    required this.minHeight,
    required this.phone,
    required this.dock,
    required this.child,
  });

  @override
  State<_DockColumn> createState() => _DockColumnState();
}

class _DockColumnState extends State<_DockColumn> {
  final GlobalKey _column = GlobalKey(debugLabel: 'd-dock-column');
  final GlobalKey _foot = GlobalKey(debugLabel: 'd-dock');
  bool _queued = false;

  // The dock's natural top and the column's top, in the scroller's content
  // coordinates, and the ground's height.
  double? _top;
  double _columnTop = 0;
  double _height = 0;

  // The viewport height the shift was last built for. The shift is computed
  // at BUILD from the last frame's layout, so when the viewport alone changes
  // (the on-screen keyboard settling, kit §44) nothing else rebuilds it and
  // the dock stayed placed for a taller viewport, under the keyboard (F-210).
  double _viewport = 0;

  void _onScroll() {
    if (_queued) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      _measure();
    });
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(_DockColumn old) {
    super.didUpdateWidget(old);
    if (!identical(old.controller, widget.controller)) {
      old.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    super.dispose();
  }

  void _measure() {
    if (!mounted || !widget.controller.hasClients) return;
    final column = _column.currentContext?.findRenderObject();
    // The foot's render object is the Transform itself, whose translation
    // applies to its CHILD — so its own origin is the natural place,
    // whatever the shift is now. The ground stands 32 under it.
    final foot = _foot.currentContext?.findRenderObject();
    final vp = widget.controller.position.context.storageContext
        .findRenderObject();
    if (column is! RenderBox || foot is! RenderBox || vp is! RenderBox) {
      return;
    }
    if (!column.attached || !foot.attached || !vp.attached) return;
    final o = widget.controller.offset;
    final top = foot.localToGlobal(Offset.zero, ancestor: vp).dy + o + 32;
    final columnTop = column.localToGlobal(Offset.zero, ancestor: vp).dy + o;
    final h = math.max(0.0, foot.size.height - 32);
    final viewport = widget.controller.position.viewportDimension;
    if (_top == null ||
        (top - _top!).abs() > .5 ||
        (columnTop - _columnTop).abs() > .5 ||
        h != _height ||
        (viewport - _viewport).abs() > .5) {
      setState(() {
        _top = top;
        _columnTop = columnTop;
        _height = h;
        _viewport = viewport;
      });
    }
    // The dock never rises past the column's top, so a field written in with
    // the keyboard up could grow down under it: its last lines and its Send
    // were covered from the fourth line on. The page moves up instead, by what
    // is covered, and only while something in the dock is being edited.
    if (_editing) {
      final p = widget.controller.position;
      final under = columnTop + h - (o + viewport);
      if (under > .5 && o < p.maxScrollExtent) {
        widget.controller.jumpTo(math.min(o + under, p.maxScrollExtent));
      }
    }
  }

  /// The focus is inside the dock.
  bool get _editing {
    final foot = _foot.currentContext;
    final at = FocusManager.instance.primaryFocus?.context;
    if (foot == null || at == null || !at.mounted) return false;
    var inside = false;
    at.visitAncestorElements((e) {
      inside = identical(e, foot);
      return !inside;
    });
    return inside;
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final t = Tokens.of(context);
    // The page's own paper, faded in over the 32 above the dock and its 14 of
    // head: what scrolls under the composer dissolves, and nothing is drawn
    // where there is nothing to cover.
    final ground = Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          top: -32,
          child: IgnorePointer(
            child: ShaderMask(
              key: const ValueKey('d-dock-ground'),
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                // A mask, never a color: only its alpha is read.
                colors: [t.fg.withValues(alpha: 0), t.fg.withValues(alpha: 1)],
                stops: [0, math.min(1, 46 / math.max(46, r.height))],
              ).createShader(r),
              child: ColoredBox(
                color: t.bg,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: 14, bottom: widget.phone ? 12 : 24),
          child: widget.dock,
        ),
      ],
    );
    final column = ConstrainedBox(
      key: _column,
      constraints: BoxConstraints(minHeight: widget.minHeight),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizeChangedLayoutNotifier(child: widget.child),
          // The Transform is the column's own child: a translated box answers
          // a tap where it is drawn only if nothing between it and the column
          // checks the tap against the box's natural place.
          KeyedSubtree(
            key: _foot,
            child: AnimatedBuilder(
              animation: widget.controller,
              builder: (context, child) {
                final top = _top;
                var shift = 0.0;
                if (top != null && widget.controller.hasClients) {
                  final p = widget.controller.position;
                  final below =
                      top + _height - (p.pixels + p.viewportDimension);
                  shift = below.clamp(0.0, math.max(0.0, top - _columnTop));
                }
                return Transform.translate(
                  offset: Offset(0, -shift),
                  child: child,
                );
              },
              child: Padding(
                padding: const EdgeInsets.only(top: 32),
                child: SizeChangedLayoutNotifier(
                  child: _HoldReveal(child: ground),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    // A size that changes without this widget rebuilding — the composer
    // growing a line as the reader types, a turn's answer landing — moves the
    // dock's natural place; it is measured again after that frame.
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _onScroll();
        return true;
      },
      child: column,
    );
  }
}

/// The dock is always on screen, so a descendant asking to be revealed — a
/// focused field's caret, on every keystroke, padded by a touch platform's
/// handle — must not scroll the column under it: while the dock is pinned the
/// reveal can never be satisfied, and it nudged the transcript on each key.
class _HoldReveal extends SingleChildRenderObjectWidget {
  const _HoldReveal({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHoldReveal();
}

class _RenderHoldReveal extends RenderProxyBox {
  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = AppMotion.easeOut,
  }) {
    if (descendant != null) return;
    super.showOnScreen(rect: rect, duration: duration, curve: curve);
  }
}

/// The sheet's grid cell: [width] wide, as tall as the sheet. The stuck
/// sheet is translated down inside the grid, past the bottom of this cell, and
/// a box only answers a tap inside its own size — so a plain `SizedBox` here
/// left every control on a stuck sheet dead once the page had scrolled further
/// than the sheet is tall (found by F-161: the way back, which exists only
/// once the page has scrolled, could not be pressed). It tests its child
/// wherever the child is drawn; the grid's own size still bounds it.
class _StickyCell extends SingleChildRenderObjectWidget {
  final double width;
  const _StickyCell({required this.width, super.child});

  BoxConstraints get _c => BoxConstraints.tightFor(width: width);

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderStickyCell(_c);

  @override
  void updateRenderObject(BuildContext context, _RenderStickyCell r) {
    r.additionalConstraints = _c;
  }
}

class _RenderStickyCell extends RenderConstrainedBox {
  _RenderStickyCell(BoxConstraints c) : super(additionalConstraints: c);

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (hitTestChildren(result, position: position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }
}

/// The sheet sticks 24 from the top of the page's scroller once the masthead
/// has scrolled past (§29's `position: sticky; top: 24px`), never past the
/// end of its grid. Read from the controller's own offset, so it moves on the
/// frame the scroll does.
class _Sticky extends StatefulWidget {
  final ScrollController controller;
  final GlobalKey gridKey;
  final double viewport;
  final Widget child;

  const _Sticky({
    required this.controller,
    required this.gridKey,
    required this.viewport,
    required this.child,
  });

  @override
  State<_Sticky> createState() => _StickyState();
}

class _StickyState extends State<_Sticky> {
  final GlobalKey _self = GlobalKey();
  bool _queued = false;

  // The column can grow (a read lands) without this widget rebuilding, so the
  // grid is re-measured after any frame the page scrolled in, too.
  void _onScroll() {
    if (_queued) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      _measure();
    });
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(_Sticky old) {
    super.didUpdateWidget(old);
    if (!identical(old.controller, widget.controller)) {
      old.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    super.dispose();
  }

  double? _gridTop;
  double _gridH = 0;
  double _selfH = 0;

  void _measure() {
    if (!mounted || !widget.controller.hasClients) return;
    final grid = widget.gridKey.currentContext?.findRenderObject();
    final self = _self.currentContext?.findRenderObject();
    final vp = widget.controller.position.context.storageContext
        .findRenderObject();
    if (grid is! RenderBox || self is! RenderBox || vp is! RenderBox) return;
    if (!grid.attached || !vp.attached) return;
    final top =
        grid.localToGlobal(Offset.zero, ancestor: vp).dy +
        widget.controller.offset;
    final changed =
        _gridTop == null ||
        (top - _gridTop!).abs() > .5 ||
        grid.size.height != _gridH ||
        self.size.height != _selfH;
    if (changed) {
      setState(() {
        _gridTop = top;
        _gridH = grid.size.height;
        _selfH = self.size.height;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, child) {
        final gt = _gridTop;
        var shift = 0.0;
        if (gt != null && widget.controller.hasClients) {
          shift = (widget.controller.offset + 24 - gt).clamp(
            0.0,
            math.max(0.0, _gridH - _selfH),
          );
        }
        return Transform.translate(offset: Offset(0, shift), child: child);
      },
      child: KeyedSubtree(key: _self, child: widget.child),
    );
  }
}
