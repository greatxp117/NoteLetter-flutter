import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/tag.dart';
import '../../shared/chosen_shelves.dart';
import '../../shared/priority.dart';
import '../../shared/shelf_pick.dart';
import '../../shared/shelf_tree.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_controls.dart' show KitCheckRow;
import 'kit_d_parts.dart'
    show KitDScope, KitShelfTag, KitSlideOption, KitSlideSwitch, KitSlideVariant;
import 'kit_failure.dart';
import 'kit_keyboard.dart' show KitKeyboardRegion;
import 'kit_busy_mark.dart';
import '../../theme/app_motion.dart';
import 'kit_icon.dart';
import 'kit_leave.dart';

/// One chip in a §20 row: the shelf, and whether the item has it only because
/// its document does (the muted weight).
class KitShelfChip {
  final Tag shelf;
  final bool inherited;
  const KitShelfChip(this.shelf, {this.inherited = false});
}

/// §20 · Shelf chip editor (4.83.0, ADR-117) with its §20.1 Shelf picker
/// (4.104.0, ADR-137). Mirrors the reference's `shared/ShelfChipEditor.jsx`.
///
/// **Presentational.** The host owns every write, and the chips it passes are
/// what the last READ said: write before you move, so nothing here changes
/// until the host's call resolves and it rebuilds with new chips. While a write
/// is in flight ([busy]) every control is disabled.
///
/// Required parts: an optional mono caps [label] ·
/// one chip per shelf — a 6px dot in its stored colour, hairline-bordered, the
/// title, a remove control whose accessible name says what comes off what · the
/// dashed `+ Shelf` add control, **always present** · the §14.2 inline
/// rejection in its dense form beside the row.
///
/// The add control opens §20.1 — a search field, the shelves not on the item
/// ranked by `shared/shelf_pick.dart`, and a create row that is always last.
/// Choosing a shelf calls [onAdd]; the create row calls [onCreate] with the
/// query, and the host opens the create form with it.
class KitShelfChipEditor extends StatefulWidget {
  final String? label;
  final List<KitShelfChip> chips;
  final List<Tag> addable;
  final ValueChanged<String> onAdd;
  final ValueChanged<String> onRemove;
  final ValueChanged<String> onCreate;
  final bool busy;

  /// Every control held with no mark on any of them, for a host whose row writes
  /// nothing itself (§20.3): its add is in flight, and no chip was pressed. A
  /// press key that [busy] read here spun the last chip touched.
  final bool disabled;

  /// §20.3 at its cap: the add control alone is held, and every chip can still
  /// be taken off.
  final bool addHeld;
  final String? error;
  final String Function(Tag shelf) removeLabel;

  /// Every shelf, for the picker's tree order and path prefix (5.28.0,
  /// ADR-185). Defaults to [addable].
  final List<Tag>? allShelves;

  /// The picker takes the phone's width, 16 inside each edge, rather than §20.1's
  /// 288 (`screens/share-sheet.md` §Shelves: full-width over the card).
  final bool fillPhone;

  const KitShelfChipEditor({
    super.key,
    this.label,
    required this.chips,
    required this.addable,
    required this.onAdd,
    required this.onRemove,
    required this.onCreate,
    required this.removeLabel,
    this.busy = false,
    this.disabled = false,
    this.addHeld = false,
    this.error,
    this.allShelves,
    this.fillPhone = false,
  });

  /// `.shelf-pick` width. The panel never exceeds the viewport less 32.
  static const double panelWidth = 288;

  @override
  State<KitShelfChipEditor> createState() => _KitShelfChipEditorState();
}

class _KitShelfChipEditorState extends State<KitShelfChipEditor>
    with _PickerAnchor<KitShelfChipEditor> {
  /// Which control [KitShelfChipEditor.busy] is (§6.1 Busy): a shelf's `×`, or
  /// `add`. Read only while busy, so a press that held nothing is never drawn.
  String? _pressed;

  final _plusFocus = FocusNode(debugLabel: 'KitShelfChipEditor.add');

  @override
  void dispose() {
    _plusFocus.dispose();
    super.dispose();
  }

  void _open() => _openPicker(widget.addable.length, fillPhone: widget.fillPhone);

  void _close({bool refocus = true}) {
    if (!_pickerOpen) return;
    _hidePicker();
    if (refocus) _plusFocus.requestFocus();
  }

  bool get _live => !widget.busy && !widget.disabled;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final label = widget.label;
    // Direction D (kit §35, the Filing form; web `.hx-d .ms-shelves`): on a D
    // page every chip is §35's cloth label with its remove control inside, and
    // the add control is the label's height, dashed, italic `+ Shelf`.
    final d = KitDScope.of(context);
    return Wrap(
      spacing: d ? 8 : 5,
      runSpacing: d ? 6 : 5,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(right: 5),
            child: Text(label.toUpperCase(),
                style: d ? _labelStyleD(t) : _labelStyle(t)),
          ),
        for (final c in widget.chips)
          d ? _tag(context, t, c) : _chip(context, t, c),
        _addControl(t, d: d),
        if (widget.error != null) KitFailureInline(widget.error!, dense: true),
      ],
    );
  }

  Widget _chip(BuildContext context, Tokens t, KitShelfChip c) {
    final colour = AppColors.shelfColor(c.shelf.color, dark: t.isDark); // pair-ok: a shelf's stored colour is a fixed data token
    final direct = !c.inherited;
    return Container(
      height: 20,
      padding: const EdgeInsets.only(left: 7, right: 4),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(AppRadius.control(20)),
        border: Border.all(
            color: direct ? (colour ?? t.borderStrong) : t.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Opacity(
            opacity: direct ? 1 : 0.55,
            child: _Dot(size: 6, color: colour ?? t.fgSubtle, hairline: t.border),
          ),
          const SizedBox(width: 5),
          Text(c.shelf.title,
              style: _chipStyle(direct ? t.fg : t.fgMuted)),
          const SizedBox(width: 3),
          Semantics(
            button: true,
            label: widget.removeLabel(c.shelf),
            excludeSemantics: true,
            child: _RoundTap(
              size: 16,
              enabled: _live,
              onTap: () {
                _pressed = c.shelf.id;
                widget.onRemove(c.shelf.id);
              },
              child: widget.busy && _pressed == c.shelf.id
                  ? KitBusyMark(size: 10, color: t.fgSubtle, solo: true)
                  : KitIcon(Icons.close, size: 10, color: t.fgSubtle),
            ),
          ),
        ],
      ),
    );
  }

  /// §35's form of a chip (web `.hx-d .ms-shelf`): the label with its remove
  /// control inside, last. A shelf the passage inherits from its source sits
  /// at .62, the whole label — its spine, tint and ring are the shelf's colour,
  /// which no text tier can carry.
  Widget _tag(BuildContext context, Tokens t, KitShelfChip c) {
    final colour = AppColors.shelfColor(c.shelf.color, dark: t.isDark); // pair-ok: a shelf's stored colour is a fixed data token
    return Opacity(
      opacity: c.inherited ? 0.62 : 1,
      child: KitShelfTag(
        title: c.shelf.title,
        color: colour,
        trailing: Semantics(
          button: true,
          label: widget.removeLabel(c.shelf),
          excludeSemantics: true,
          child: _RoundTap(
            size: 16,
            enabled: _live,
            onTap: () {
              _pressed = c.shelf.id;
              widget.onRemove(c.shelf.id);
            },
            child: widget.busy && _pressed == c.shelf.id
                ? KitBusyMark(size: 10, color: t.fgSubtle, solo: true)
                : KitIcon(Icons.close, size: 10, color: t.fgSubtle),
          ),
        ),
      ),
    );
  }

  Widget _addControl(Tokens t, {bool d = false}) {
    final open = _pickerOpen;
    return _anchored(
      onOutside: () => _close(refocus: false),
      panel: (context) => _ShelfPickerPanel(
        onItem: [for (final c in widget.chips) c.shelf],
        addable: widget.addable,
        allShelves: widget.allShelves,
        onPick: (id) {
          _close();
          _pressed = 'add';
          widget.onAdd(id);
        },
        onCreate: (name) {
          _close(refocus: false);
          widget.onCreate(name);
        },
        onEscape: _close,
      ),
      child: Semantics(
        button: true,
        expanded: open,
        label: 'Add a shelf',
        excludeSemantics: true,
        child: Focus(
          focusNode: _plusFocus,
          child: _DashedTap(
            key: _anchorKey,
            enabled: _live && !widget.addHeld,
            label: d,
            onTap: () => open ? _close(refocus: false) : _open(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                KitIcon(Icons.add, size: 11, color: d ? t.fgMuted : t.fgSubtle),
                const SizedBox(width: 4),
                Text('Shelf', style: d ? _tagStyleD(t) : _chipStyle(t.fgSubtle)),
                if (widget.busy && _pressed == 'add')
                  KitBusyMark(size: 11, color: d ? t.fgMuted : t.fgSubtle),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// INV-24 (ADR-071) for the shelves a §20 host lists (F-196; web
/// `shared/shelvesRead.js`). The app holds the tags subscription once and
/// hands each host its rows; a refused read hands them the rows it read
/// before — none, on a first read — which every host read as an answer:
/// §20.1's panel said *No shelves yet.* of a library nobody had read, §20.3's
/// row offered its choice over nothing, the reader showed a shelved source as
/// *Unshelved*. The read's STATE travels here, provided once at the app's root
/// (`ShelvesReadScope`, over `TagsNotifier`), so every host of the picker — the
/// chip editors, §20.2's selects, Shelves at add — knows it without each one
/// threading it through. Outside a scope the read reads as answered.
class KitShelvesRead extends InheritedWidget {
  final ShelvesRead read;

  /// §14.3's sentence for the refusal; null unless [read] is failed.
  final String? error;

  const KitShelvesRead({
    super.key,
    required this.read,
    this.error,
    required super.child,
  });

  static ({ShelvesRead read, String? error}) of(BuildContext context) {
    final w = context.dependOnInheritedWidgetOfExactType<KitShelvesRead>();
    return w == null
        ? (read: ShelvesRead.answered, error: null)
        : (read: w.read, error: w.error);
  }

  /// Whether the read is refused — what [noShelfWord] asks (F-201).
  static bool refused(BuildContext context) =>
      of(context).read == ShelvesRead.failed;

  /// The one line a host draws for a refused read, or null.
  static String? lineOf(BuildContext context) {
    final r = of(context);
    return r.read == ShelvesRead.failed
        ? shelvesReadLine(r.error ??
            'This could not be read right now. Please try again.')
        : null;
  }

  @override
  bool updateShouldNotify(KitShelvesRead oldWidget) =>
      oldWidget.read != read || oldWidget.error != error;
}

/// §20.3 · Shelves at add (5.73.0, ADR-238) — §20 over a LOCAL choice, for a
/// host that adds something that does not exist yet (web `shared/AddShelves.jsx`).
///
/// Required parts: the caps label *Shelves* · the §20 row, with §20.1's picker
/// and its create row · [sentence], verbatim, or at [max] chosen [sentenceFull]
/// with the add control held · the host's own §14.2 line, which this does not
/// draw · a refused tags read's line ([KitShelvesRead]) in the sentence's
/// place, since there is no list to choose from (F-196). Nothing is written until the host adds, so a chip comes
/// and goes at once and none is ever busy; [disabled] holds the row while a sheet
/// with one add is in flight. The host keeps [chosen] for its own life and reads
/// `chosen.ids` when an add is pressed.
class KitAddShelves extends StatelessWidget {
  final ChosenShelves chosen;

  /// What the tags read last delivered.
  final List<Tag> shelves;

  /// The create row, with the query: the host opens the form.
  final ValueChanged<String> onCreate;
  final bool disabled;
  final bool fillPhone;

  const KitAddShelves({
    super.key,
    required this.chosen,
    required this.shelves,
    required this.onCreate,
    this.disabled = false,
    this.fillPhone = false,
  });

  static const sentence = 'Optional. NoteLetter still adds its own as it reads.';

  /// What the four endpoints take (`_CHOSEN_SHELVES_MAX`). An eleventh is held
  /// here rather than refused there, and [sentenceFull] says why.
  static const max = 10;
  static const sentenceFull = 'Ten is the most one add can carry.';

  /// §20.1's subtitle for the form the create row opens.
  static const createSubtitle = 'It goes on what you add next.';

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return ListenableBuilder(
      listenable: chosen,
      builder: (context, _) {
        chosen.read(shelves);
        final on = chosen.ids.toSet();
        final full = on.length >= max;
        final refused = KitShelvesRead.lineOf(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // The label sits above the row here (`.add-shelves-l`), not beside
            // it as the reader's does, so it is not the editor's own [label].
            Text('SHELVES',
                style: AppTheme.mono(
                    fontSize: 10, letterSpacing: 1.3, color: t.fgSubtle)),
            const SizedBox(height: 6),
            KitShelfChipEditor(
              chips: [for (final s in chosen.chips) KitShelfChip(s)],
              addable: [
                for (final s in shelves)
                  if (!on.contains(s.id)) s,
              ],
              allShelves: shelves,
              disabled: disabled,
              addHeld: full,
              fillPhone: fillPhone,
              removeLabel: (s) => 'Take ${s.title} off',
              onAdd: chosen.add,
              onRemove: chosen.remove,
              onCreate: onCreate,
            ),
            const SizedBox(height: 6),
            if (refused != null)
              KitFailureInline(refused)
            else
              Text(full ? sentenceFull : sentence,
                  style: TextStyle(
                      fontFamily: AppTheme.fontSans,
                      fontSize: 12,
                      height: 16 / 12,
                      color: t.fgMuted)),
          ],
        );
      },
    );
  }
}

/// Kit §20.4 — Priority and pin at add (5.101.0, ADR-294; web
/// `shared/AddPriority.jsx`). Drawn under [KitAddShelves] in its column, by the
/// host that holds [chosen]: the caps label, §34's switch in its priority
/// variant (Default · Low · Normal · High), the sentence, and §6.10's check
/// row. A draft: the switch moves with the press and the box ticks at once —
/// nothing is written until the host adds, which reads [ChosenWeight.weight].
///
/// [disabled] is a single-add host holding both while its add is in flight
/// (the share sheet). The host spaces the block from what is above it (web
/// `.add-priority { margin-top: 12px }`; quick add's column gap, 14).
class KitAddPriority extends StatelessWidget {
  final ChosenWeight chosen;
  final bool disabled;

  const KitAddPriority({super.key, required this.chosen, this.disabled = false});

  static const sentence =
      'How much it weighs in search and your letters — a nudge, not a guarantee.';
  static const pinTitle = 'Pin for the next letter';
  static const pinSub = 'Jumps the queue, ahead of older passages.';

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return ListenableBuilder(
      listenable: chosen,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // §20.3's label (`.add-shelves-l`), 6 above the switch.
          Text('PRIORITY',
              style: AppTheme.mono(
                  fontSize: 10, letterSpacing: 1.3, color: t.fgSubtle)),
          const SizedBox(height: 6),
          // At its own width, from the leading edge (`justify-items: start`).
          // A column narrower than the track — a large text scale on the
          // narrowest phone — shrinks it whole rather than clipping High; at
          // the app's sizes it never scales.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: KitSlideSwitch<String>(
              label: 'Priority',
              variant: KitSlideVariant.priority,
              held: disabled,
              value: chosen.priority,
              options: [
                for (final c in priorityChoices)
                  KitSlideOption(c.id, c.label, disabled: disabled),
              ],
              onChanged: chosen.setPriority,
            ),
          ),
          const SizedBox(height: 6),
          // §20.3's sentence (`.add-shelves-s`).
          Text(sentence,
              style: TextStyle(
                  fontFamily: AppTheme.fontSans,
                  fontSize: 12,
                  height: 16 / 12,
                  color: t.fgMuted)),
          // `.add-priority .add-pin { margin-top: 4px }` over the block's 6.
          const SizedBox(height: 10),
          KitCheckRow(
            value: chosen.pin,
            title: pinTitle,
            subtitle: pinSub,
            onChanged: disabled ? null : chosen.setPin,
          ),
        ],
      ),
    );
  }
}

/// Where §20.1's panel goes, for both of its hosts (§20's add control, §20.2's
/// trigger): OVER the page in the overlay, never inside the host — hung from
/// the control, a host that scrolls or clips cut it (ADR-138) — flush to the
/// control's leading edge, slid back only as far as keeps it 16px inside the
/// viewport, 6px below it, or **above** it when the viewport has no room below
/// (§20.1 Stay in the viewport). Measured on the PRESS, before the panel
/// exists, which is when the reference measures too.
mixin _PickerAnchor<W extends StatefulWidget> on State<W> {
  final _link = LayerLink();
  final _portal = OverlayPortalController();
  final _anchorKey = GlobalKey();
  final _group = Object();

  /// The panel's slide from the control's leading edge.
  double _shift = 0;
  double _width = KitShelfChipEditor.panelWidth;
  bool _above = false;

  bool _pickerOpen = false;

  /// [listRows] — the rows the list opens with, to know the panel's height
  /// before it exists.
  void _openPicker(int listRows, {bool fillPhone = false}) {
    final box = _anchorKey.currentContext?.findRenderObject() as RenderBox?;
    final view = MediaQuery.sizeOf(context);
    final at = box?.localToGlobal(Offset.zero) ?? Offset.zero;
    final controlH = box?.size.height ?? 0;
    final w = fillPhone && view.width <= 680
        ? view.width - 32
        : math.min(KitShelfChipEditor.panelWidth, view.width - 32);
    var x = math.min(0.0, view.width - 16 - w - at.dx);
    if (at.dx + x < 16) x = 16 - at.dx;
    final h = _ShelfPickerPanel.heightFor(view.width, listRows);
    final roomBelow = at.dy + controlH + 6 + h <= view.height - 16;
    final roomAbove = at.dy - 6 - h >= 16;
    setState(() {
      _pickerOpen = true;
      _shift = x;
      _width = w;
      _above = !roomBelow && roomAbove;
    });
    _portal.show();
  }

  /// Closed at once; hidden once it has gone (§40 *Leaving*).
  void _hidePicker() => setState(() => _pickerOpen = false);

  Widget _anchored({
    required WidgetBuilder panel,
    required VoidCallback onOutside,
    required Widget child,
  }) =>
      TapRegion(
        groupId: _group,
        child: CompositedTransformTarget(
          link: _link,
          child: OverlayPortal(
            controller: _portal,
            overlayChildBuilder: (context) => Positioned(
              left: 0,
              top: 0,
              width: _width,
              child: CompositedTransformFollower(
                link: _link,
                targetAnchor:
                    _above ? Alignment.topLeft : Alignment.bottomLeft,
                followerAnchor:
                    _above ? Alignment.bottomLeft : Alignment.topLeft,
                offset: Offset(_shift, _above ? -6 : 6),
                child: _AboveKeyboard(child: KitStay(
                  onGone: _portal.hide,
                  builder: !_pickerOpen
                      ? null
                      : (context, a) => KitComes(
                            a: a,
                            from: _above ? KitComing.rise : KitComing.drop,
                            by: 4,
                            child: TapRegion(
                              groupId: _group,
                              onTapOutside: (_) => onOutside(),
                              // Kit §44 rule 6: the field and its list are one
                              // region, so scrolling the list or touching its
                              // ground keeps the keyboard up and the picker
                              // open.
                              child: KitKeyboardRegion(child: panel(context)),
                            ),
                          ),
                )),
              ),
            ),
            child: child,
          ),
        ),
      );
}

/// §20.1 Stay in the viewport, with the keyboard up: the panel's own field
/// raises it, so the panel stands on it (8 clear), its field and list in reach,
/// as far up as 8 under the status bar. Measured where the panel IS, after each
/// change of the window's metrics: the control it hangs from can sit anywhere,
/// low on a page's dropped sheet included.
class _AboveKeyboard extends StatefulWidget {
  final Widget child;
  const _AboveKeyboard({required this.child});

  @override
  State<_AboveKeyboard> createState() => _AboveKeyboardState();
}

class _AboveKeyboardState extends State<_AboveKeyboard>
    with WidgetsBindingObserver {
  double _lift = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _measureNext();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() => _measureNext();

  void _measureNext() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    WidgetsBinding.instance.scheduleFrame();
  }

  void _measure() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final view = View.of(context);
    final dpr = view.devicePixelRatio;
    final keyboard = view.viewInsets.bottom / dpr;
    var lift = 0.0;
    if (keyboard > 0) {
      final top = box.localToGlobal(Offset.zero).dy;
      final over = top + box.size.height + 8 -
          (view.physicalSize.height / dpr - keyboard);
      final room = top - view.padding.top / dpr - 8;
      lift = math.max(0, math.min(over, room));
    }
    if (lift != _lift) setState(() => _lift = lift);
  }

  @override
  Widget build(BuildContext context) => Transform.translate(
        offset: Offset(0, -_lift),
        child: NotificationListener<SizeChangedLayoutNotification>(
          onNotification: (_) {
            _measureNext();
            return true;
          },
          child: SizeChangedLayoutNotifier(child: widget.child),
        ),
      );
}

/// §20.2 · Shelf select (4.105.0, ADR-138) — §20.1 in its single-choice form,
/// for a host that picks one shelf or none (the re-shelve review's per-source
/// choice). Mirrors the reference's `shared/ShelfSelect.jsx`.
///
/// Required parts: a **trigger** — the chosen shelf's §35 label (a dot and a
/// title until 2026-12-13), or the
/// host's [none] label in `--fg-muted`, and a trailing chevron; its accessible
/// name is [label] ("Shelf for {source}") · pressing it opens §20.1's panel
/// over **every** shelf, the chosen one checked · a **none row** first while
/// nothing is typed · the **create row** last, which calls [onCreate] with the
/// query: the host opens the create form, and once `fn_create_tag` resolved
/// hands the new id to [onChanged] itself.
///
/// A [value] that resolves to no shelf (deleted meanwhile) draws the none
/// label: the choice is what the host will send, and it cannot send a shelf
/// that is gone.
class KitShelfSelect extends StatefulWidget {
  /// A tag id, or `''` for none.
  final String value;
  final List<Tag> shelves;
  final String none;
  final String label;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onCreate;
  final bool disabled;

  /// Every shelf, for the path prefix when [shelves] is a subset — Move into
  /// lists only valid parents (5.28.0, ADR-185). Defaults to [shelves].
  final List<Tag>? allShelves;

  const KitShelfSelect({
    super.key,
    required this.value,
    required this.shelves,
    required this.none,
    required this.label,
    required this.onChanged,
    required this.onCreate,
    this.disabled = false,
    this.allShelves,
  });

  /// `.shelf-select-trigger` — 32 high, at least 180 wide.
  /// 36 (32 until 2026-12-13): it holds the chosen shelf's 26px §35 label
  /// 4 in from its border (`features/shelf-chooser-label.md`).
  static const double height = 36;
  static const double minWidth = 180;

  @override
  State<KitShelfSelect> createState() => _KitShelfSelectState();
}

class _KitShelfSelectState extends State<KitShelfSelect>
    with _PickerAnchor<KitShelfSelect> {
  final _focus = FocusNode(debugLabel: 'KitShelfSelect.trigger');
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() => setState(() {});

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _focus.dispose();
    super.dispose();
  }

  Tag? get _chosen => widget.value.isEmpty
      ? null
      : widget.shelves.where((s) => s.id == widget.value).firstOrNull;

  void _close({bool refocus = true}) {
    if (!_pickerOpen) return;
    _hidePicker();
    if (refocus) _focus.requestFocus();
  }

  void _toggle() =>
      _pickerOpen ? _close(refocus: false) : _openPicker(widget.shelves.length + 1);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final chosen = _chosen;
    final enabled = !widget.disabled;
    final focused = _focus.hasFocus && FocusManager.instance.highlightMode ==
        FocusHighlightMode.traditional;
    return _anchored(
      onOutside: () => _close(refocus: false),
      panel: (context) => _ShelfPickerPanel(
        onItem: const [],
        addable: widget.shelves,
        allShelves: widget.allShelves ?? widget.shelves,
        none: widget.none,
        selected: chosen?.id ?? '',
        onPick: (id) {
          _close();
          widget.onChanged(id);
        },
        onCreate: (name) {
          _close(refocus: false);
          widget.onCreate(name);
        },
        onEscape: _close,
      ),
      child: Semantics(
        button: true,
        enabled: enabled,
        expanded: _pickerOpen,
        label: widget.label,
        value: chosen?.title ?? widget.none,
        excludeSemantics: true,
        child: Focus(
          focusNode: _focus,
          canRequestFocus: enabled,
          onKeyEvent: (_, e) {
            if (e is KeyDownEvent &&
                (e.logicalKey == LogicalKeyboardKey.enter ||
                    e.logicalKey == LogicalKeyboardKey.space ||
                    e.logicalKey == LogicalKeyboardKey.arrowDown)) {
              if (!_pickerOpen) _toggle();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: MouseRegion(
            cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
            onEnter: (_) => setState(() => _hover = true),
            onExit: (_) => setState(() => _hover = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: enabled ? _toggle : null,
              // §6.1 Held — it was 0.55 (`.shelf-select-trigger:disabled`,
              // ruled 2026-10-13).
              child: Opacity(
                opacity: enabled ? 1 : AppSpacing.heldOpacity,
                // Content-sized between 180 and the host's width, the value
                // taking what is left and ellipsising (`.shelf-select-value
                // { flex: 1 }`); a host that stretches it fills the line.
                child: IntrinsicWidth(
                 child: Container(
                  key: _anchorKey,
                  height: KitShelfSelect.height,
                  constraints:
                      const BoxConstraints(minWidth: KitShelfSelect.minWidth),
                  padding: const EdgeInsets.only(left: 4, right: 10),
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius:
                        AppRadius.controlR(KitShelfSelect.height),
                    border: Border.all(
                        color: focused
                            ? t.accent
                            : (_hover && enabled ? t.borderStrong : t.border)),
                    boxShadow: focused
                        ? [BoxShadow(color: t.accentSoft, spreadRadius: 4)]
                        : null,
                  ),
                  // The chosen shelf's §35 label, or the label's unshelved
                  // state under the host's none word (2026-12-13).
                  child: Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: chosen != null
                              ? KitShelfTag(
                                  title: chosen.title,
                                  bounded: true,
                                  color: AppColors.shelfColor(chosen.color, dark: t.isDark)) // pair-ok: a shelf's stored colour is a fixed data token
                              : KitShelfTag(
                                  noneWord: widget.none,
                                  inset: true,
                                  bounded: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      KitIcon(Icons.keyboard_arrow_down,
                          size: 14, color: t.fgSubtle),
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
}

/// A Notes volume's shelf (5.105.0, ADR-297 §7; web `.doc-shelves-fixed`): the
/// sentence that says which one — fixed, so no chips and no add control (sans
/// 13/19 `--fg-muted`). The sheet's *Shelf* label is the host's.
class KitFixedShelfRow extends StatelessWidget {
  final String sentence;
  const KitFixedShelfRow(this.sentence, {super.key});

  @override
  Widget build(BuildContext context) => Text(
        sentence,
        style: TextStyle(
          fontFamily: AppTheme.fontSans,
          fontSize: 13,
          height: 19 / 13,
          color: Tokens.of(context).fgMuted,
        ),
      );
}

TextStyle _labelStyle(Tokens t) => AppTheme.mono(
    fontSize: 10, letterSpacing: 1, color: t.fgSubtle);

TextStyle _chipStyle(Color c) =>
    TextStyle(fontFamily: AppTheme.fontSans, fontSize: 11, color: c);

/// The D page's row label (web `.rx .doc-shelves-label`): mono 10.5, `.12em`.
TextStyle _labelStyleD(Tokens t) => AppTheme.mono(
    fontSize: 10.5, letterSpacing: 0.12 * 10.5, color: t.fgSubtle);

/// The add control beside §35's labels (web `.hx-d .ms-shelf-plus`): serif
/// 15/1, italic, `--fg-muted`.
TextStyle _tagStyleD(Tokens t) => AppTheme.serif(
    SerifRole.reading,
    t,
    fontSize: 15, height: 1, fontStyle: FontStyle.italic, color: t.fgMuted);

/// §20.1's panel. A combobox: focus stays in the search field, one row is
/// active, ↑/↓ move it through the list and on to the create row (stopping at
/// the ends), Enter chooses it, Esc closes. Typing resets it to the first.
///
/// In §20.2's select form it takes [none] — the none row's label, first while
/// nothing is typed, choosing `''` — and [selected], the value (`''` = none):
/// the chosen row carries a check and is the active row on open.
class _ShelfPickerPanel extends StatefulWidget {
  final List<Tag> onItem;
  final List<Tag> addable;
  final ValueChanged<String> onPick;
  final ValueChanged<String> onCreate;
  final VoidCallback onEscape;
  final String? none;
  final String? selected;

  const _ShelfPickerPanel({
    required this.onItem,
    required this.addable,
    required this.onPick,
    required this.onCreate,
    required this.onEscape,
    this.none,
    this.selected,
    this.allShelves,
  });

  /// Every shelf — the tree the rows are ordered and prefixed by.
  final List<Tag>? allShelves;

  static double rowHeight(double viewWidth) => viewWidth <= 680 ? 40 : 32;

  /// The panel's height with [listRows] rows listed: the 42px field, the list
  /// (5px padding, 1px between rows, at most 240) and its rule, the create row
  /// in its own 5px padding, and the 1px border.
  static double heightFor(double viewWidth, int listRows) {
    final r = rowHeight(viewWidth);
    final list = math.min(240.0, listRows * (r + 1) - 1 + 10);
    return 42 + list + 1 + r + 10 + 2;
  }

  @override
  State<_ShelfPickerPanel> createState() => _ShelfPickerPanelState();
}

class _ShelfPickerPanelState extends State<_ShelfPickerPanel> {
  final _q = TextEditingController();
  final _focus = FocusNode(debugLabel: 'ShelfPicker.search');

  /// Tree order (5.28.0, ADR-185; kit §20.1): depth first, siblings in
  /// subscription order, which `pickRows` keeps for its ties. The ranking
  /// still reads the title alone, so "Mary" ranks Mary first.
  late final ShelfTree _tree = ShelfTree(widget.allShelves ?? widget.addable);
  late final List<Tag> _addable = () {
    final order = {
      for (final (i, r) in _tree.ordered().indexed) r.shelf.id: i,
    };
    int at(Tag s) => order[s.id] ?? 1 << 30;
    return [...widget.addable]..sort((a, b) => at(a).compareTo(at(b)));
  }();
  final _scroll = ScrollController();
  int _active = 0;
  bool _in = false;

  /// 32px, 40 at ≤ 680 — a phone's touch target (§20.1 reference metrics).
  double get _rowH =>
      _ShelfPickerPanel.rowHeight(MediaQuery.sizeOf(context).width);

  /// The none row leads while nothing is typed (§20.2).
  int _lead(String q) => widget.none != null && q.trim().isEmpty ? 1 : 0;

  @override
  void initState() {
    super.initState();
    // The active row on open is the chosen one (§20.2).
    final sel = widget.selected;
    if (sel != null && sel.isNotEmpty) {
      final i = pickRows(_addable, '').indexWhere((r) => r.shelf.id == sel);
      if (i != -1) _active = _lead('') + i;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      setState(() => _in = true);
    });
  }

  @override
  void dispose() {
    _q.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _choose(List<PickRow> rows, PickState st, int i) {
    final lead = _lead(_q.text);
    if (i < lead) {
      widget.onPick('');
    } else if (i < lead + rows.length) {
      widget.onPick(rows[i - lead].shelf.id);
    } else if (st.createName != null) {
      widget.onCreate(st.createName!);
    }
  }

  void _keepInView(int i, int rowCount) {
    if (!_scroll.hasClients || i >= rowCount) return;
    final top = i * (_rowH + 1);
    final pos = _scroll.position;
    if (top < pos.pixels) {
      _scroll.jumpTo(top);
    } else if (top + _rowH > pos.pixels + pos.viewportDimension) {
      _scroll.jumpTo(top + _rowH - pos.viewportDimension);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final rows = pickRows(_addable, _q.text);
    // INV-24 (F-196): the tags read's state. Refused, no §20.1 sentence and
    // no create row, and §14.2's line where the sentence would be; rows read
    // before the refusal stay.
    final read = KitShelvesRead.of(context);
    final refused = KitShelvesRead.lineOf(context);
    final st = pickState(
        onItem: widget.onItem,
        addable: _addable,
        q: _q.text,
        rows: rows,
        read: read.read);
    final lead = _lead(_q.text);
    final listed = lead + rows.length;
    final create = st.createName;
    // The create row is last, when there is one. With no option at all no
    // row is active, and Enter chooses nothing.
    final count = listed + (create != null ? 1 : 0);
    final at = count == 0 ? -1 : math.min(_active, count - 1);

    KeyEventResult onKey(FocusNode _, KeyEvent e) {
      if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
        return KeyEventResult.ignored;
      }
      final k = e.logicalKey;
      if (count == 0 &&
          (k == LogicalKeyboardKey.arrowDown ||
              k == LogicalKeyboardKey.arrowUp ||
              k == LogicalKeyboardKey.enter ||
              k == LogicalKeyboardKey.numpadEnter)) {
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowDown) {
        final n = math.min(at + 1, count - 1);
        setState(() => _active = n);
        _keepInView(n, listed);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowUp) {
        final n = math.max(at - 1, 0);
        setState(() => _active = n);
        _keepInView(n, listed);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.enter ||
          k == LogicalKeyboardKey.numpadEnter) {
        _choose(rows, st, at);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.escape) {
        widget.onEscape();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    return AnimatedOpacity(
      opacity: _in ? 1 : 0,
      duration: AppMotion.durFast,
      curve: AppMotion.easeOut,
      child: AnimatedSlide(
        offset: _in ? Offset.zero : const Offset(0, -0.02),
        duration: AppMotion.durFast,
        curve: AppMotion.easeOut,
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            decoration: BoxDecoration(
              color: t.surfaceRaised,
              borderRadius: AppRadius.mdR,
              border: Border.all(color: t.border),
              boxShadow: AppShadows.s2,
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _field(t, onKey),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: Container(
                    // The rule closes the list above the create row; with no
                    // create row the list is the panel's last part.
                    decoration: create == null
                        ? null
                        : BoxDecoration(
                            border: Border(bottom: BorderSide(color: t.rule))),
                    child: ListView(
                      controller: _scroll,
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(5),
                      children: [
                        if (lead > 0)
                          Padding(
                            padding:
                                EdgeInsets.only(bottom: rows.isEmpty ? 0 : 1),
                            child: _row(t, at == 0, 0,
                                onTap: () => _choose(rows, st, 0),
                                child: _noneRow(t)),
                          ),
                        for (var i = 0; i < rows.length; i++)
                          Padding(
                            padding: EdgeInsets.only(
                                bottom: i == rows.length - 1 ? 0 : 1),
                            child: _row(t, lead + i == at, lead + i,
                                onTap: () => _choose(rows, st, lead + i),
                                child: _shelfRow(t, rows[i])),
                          ),
                        if (st.empty != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 7, 8, 8),
                            child: Text(st.empty!, style: _emptyStyle(t)),
                          ),
                        // `.shelf-pick-fail { padding: 7px 8px 8px }`.
                        if (refused != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 7, 8, 8),
                            child: KitFailureInline(refused),
                          ),
                      ],
                    ),
                  ),
                ),
                if (create != null)
                  Padding(
                    padding: const EdgeInsets.all(5),
                    child: _row(t, at == listed, listed,
                        onTap: () => _choose(rows, st, listed),
                        child: _createRow(t, create)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(Tokens t, FocusOnKeyEventCallback onKey) => Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration:
            BoxDecoration(border: Border(bottom: BorderSide(color: t.rule))),
        child: Row(
          children: [
            KitIcon(Icons.search, size: 14, color: t.fgSubtle),
            const SizedBox(width: 9),
            Expanded(
              child: Focus(
                onKeyEvent: onKey,
                child: TextField(
                  key: const ValueKey('shelf-pick-search'),
                  controller: _q,
                  focusNode: _focus,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) {
                    // A soft keyboard's Done arrives here, not as a key event.
                    final rows = pickRows(_addable, _q.text);
                    final st = pickState(
                        onItem: widget.onItem,
                        addable: _addable,
                        q: _q.text,
                        rows: rows,
                        read: KitShelvesRead.of(context).read);
                    final count = _lead(_q.text) +
                        rows.length +
                        (st.createName != null ? 1 : 0);
                    if (count == 0) return;
                    _choose(rows, st, math.min(_active, count - 1));
                  },
                  onChanged: (_) => setState(() => _active = 0),
                  style: AppTheme.serif(SerifRole.reading, t, fontSize: 16, height: 22 / 16, color: t.fg),
                  cursorColor: t.fg,
                  // Every border named, not `InputDecoration.collapsed`:
                  // collapsed clears the RESTING border only, and the app
                  // theme's focusedBorder drew a rounded outline round a field
                  // that is always focused (the first device frame). §20.1's
                  // field is a bare input on the panel, closed by its rule.
                  decoration: InputDecoration(
                    isCollapsed: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    hintText: 'Find or create a shelf…',
                    hintStyle: AppTheme.serif(
                        SerifRole.aside,
                        t,
                        fontSize: 16,
                        height: 22 / 16,
                        fontStyle: FontStyle.italic,
                        color: t.fgSubtle),
                  ),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _row(Tokens t, bool on, int i,
          {required VoidCallback onTap, required Widget child}) =>
      Semantics(
        button: true,
        selected: on,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onHover: (_) {
            if (_active != i) setState(() => _active = i);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              key: ValueKey('shelf-pick-row-$i'),
              constraints: BoxConstraints(minHeight: _rowH),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: on ? t.hoverStrong : null,
                borderRadius: BorderRadius.circular(AppRadius.control(_rowH)),
              ),
              alignment: Alignment.centerLeft,
              child: child,
            ),
          ),
        ),
      );

  /// Each shelf is its §35 label (2026-12-13, `shelf-chooser-label`): the
  /// label the choice puts on the item. The ancestor path stays a muted
  /// prefix OUTSIDE it, and gives way first; the matched run is 700 on the
  /// label's 500.
  Widget _shelfRow(Tokens t, PickRow r) {
    final title = r.shelf.title;
    final m = r.match;
    final path = _tree.parent[r.shelf.id] != null
        ? '${_tree.pathLabel(r.shelf.id)}$shelfPathSep'
        : null;
    final tag = KitShelfTag(
      title: title,
      bounded: true,
      color: AppColors.shelfColor(r.shelf.color, dark: t.isDark), // pair-ok: a shelf's stored colour is a fixed data token
      name: Text.rich(TextSpan(children: [
        TextSpan(text: title.substring(0, m.start)),
        TextSpan(
            text: title.substring(m.start, m.end),
            style: const TextStyle(fontWeight: FontWeight.w700)),
        TextSpan(text: title.substring(m.end)),
      ])),
    );
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              // `--fg-muted` for the count's reason below; muted, never
              // matched (5.28.0). Capped, so a deep path gives way before
              // the shelf's own label does.
              if (path != null) ...[
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 112),
                  child: Text(path,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: _rowStyle(t).copyWith(color: t.fgMuted)),
                ),
                const SizedBox(width: 4),
              ],
              Flexible(child: tag),
            ],
          ),
        ),
        // Only a stored count is a figure (ADR-109). `--fg-muted`, not
        // `--fg-subtle`: it sits on the active row's `--hover-strong`, where
        // the quieter tier measured under the 11px text floor on the web.
        if (r.shelf.documentCountStored) ...[
          const SizedBox(width: 9),
          Text('${r.shelf.documentCount}',
              style: AppTheme.mono(fontSize: 11, color: t.fgMuted)),
        ],
        if (widget.selected == r.shelf.id) ..._check(t),
      ],
    );
  }

  /// §20.2's none row: the none word as the label's unshelved state, its
  /// hollow spine in line with the shelves' (2026-12-13).
  Widget _noneRow(Tokens t) => Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: KitShelfTag(
                  noneWord: widget.none!, inset: true, bounded: true),
            ),
          ),
          if (widget.selected == '') ..._check(t),
        ],
      );

  /// The chosen row's trailing check — 14px at `--fg-muted`.
  List<Widget> _check(Tokens t) => [
        const SizedBox(width: 9),
        KitIcon(Icons.check, key: const ValueKey('shelf-pick-check'), size: 14, color: t.fgMuted),
      ];

  Widget _createRow(Tokens t, String name) => Row(
        children: [
          Container(
            width: 18,
            height: 18,
            decoration:
                BoxDecoration(color: t.accentSoft, shape: BoxShape.circle),
            child: KitIcon(Icons.add, size: 12, color: t.accentText),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text.rich(
              name.isEmpty
                  ? const TextSpan(text: 'New shelf…')
                  : TextSpan(children: [
                      const TextSpan(text: 'Create '),
                      TextSpan(
                          text: '“$name”',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
              style: _rowStyle(t),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
}

TextStyle _rowStyle(Tokens t) => TextStyle(
    fontFamily: AppTheme.fontSans, fontSize: 13, height: 1.3, color: t.fg);

TextStyle _emptyStyle(Tokens t) => AppTheme.serif(
    SerifRole.aside,
    t,
    fontSize: 14, height: 20 / 14, fontStyle: FontStyle.italic, color: t.fgMuted);

/// A shelf's dot — its stored colour with the hairline every swatch carries
/// (§6.2), because a legacy hex can sit anywhere, the dark page included.
class _Dot extends StatelessWidget {
  final double size;
  final Color color;
  final Color hairline;
  const _Dot({required this.size, required this.color, required this.hairline});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: hairline, width: 1),
        ),
      );
}

/// The chip's remove control: 16px round, `--hover` under the pointer.
class _RoundTap extends StatefulWidget {
  final double size;
  final bool enabled;
  final VoidCallback onTap;
  final Widget child;
  const _RoundTap(
      {required this.size,
      required this.enabled,
      required this.onTap,
      required this.child});

  @override
  State<_RoundTap> createState() => _RoundTapState();
}

class _RoundTapState extends State<_RoundTap> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return MouseRegion(
      cursor: widget.enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        // §6.1 Held — it was 0.4 (ruled 2026-10-13).
        child: Opacity(
          opacity: widget.enabled ? 1 : AppSpacing.heldOpacity,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: _hover && widget.enabled ? t.hover : null,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// The dashed `+ Shelf` control — 20px, `0 8px`, 1px dashed `--border-strong`.
class _DashedTap extends StatefulWidget {
  final bool enabled;
  final VoidCallback onTap;
  final Widget child;

  /// §35's form: still dashed, the label's height (26), `0 10px 0 8px`, its
  /// radius.
  final bool label;
  const _DashedTap(
      {super.key,
      required this.enabled,
      required this.onTap,
      required this.child,
      this.label = false});

  @override
  State<_DashedTap> createState() => _DashedTapState();
}

class _DashedTapState extends State<_DashedTap> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final r = AppRadius.control(widget.label ? 24 : 20);
    return MouseRegion(
      cursor: widget.enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        // §6.1 Held — it was 0.4 (ruled 2026-10-13).
        child: Opacity(
          opacity: widget.enabled ? 1 : AppSpacing.heldOpacity,
          child: Container(
            height: widget.label ? 26 : 20,
            padding: widget.label
                ? const EdgeInsets.only(left: 8, right: 10)
                : const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: _hover && widget.enabled ? t.hover : null,
              borderRadius: BorderRadius.circular(r),
            ),
            foregroundDecoration: _Dashed(color: t.borderStrong, radius: r),
            // No `alignment`: a Container with one takes all the width it is
            // offered, and in the row's Wrap that is a whole line — the add
            // control dropped under the chips at full width (the first frame).
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _Dashed extends Decoration {
  final Color color;
  final double radius;
  const _Dashed({required this.color, required this.radius});

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _DashedPainter(this);
}

class _DashedPainter extends BoxPainter {
  final _Dashed d;
  _DashedPainter(this.d);

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration cfg) {
    final size = cfg.size;
    if (size == null) return;
    final rect = (offset & size).deflate(0.5);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(d.radius)));
    final paint = Paint()
      ..color = d.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 5) {
        canvas.drawPath(metric.extractPath(at, at + 3), paint);
      }
    }
  }
}

/// The shelf page's breadcrumb (5.28.0, ADR-185 — library.md §Nested
/// shelves): each ancestor, root first, as a link in `--fg-muted` (`--fg` on
/// hover), each followed by a `›`.
class KitShelfCrumbs extends StatelessWidget {
  final List<Tag> crumbs;
  final ValueChanged<String> onOpen;
  const KitShelfCrumbs({super.key, required this.crumbs, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final style = TextStyle(
        fontFamily: AppTheme.fontSans, fontSize: 13, color: t.fgMuted);
    return Semantics(
      container: true,
      label: 'Inside',
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final c in crumbs) ...[
            _CrumbLink(c.title.isEmpty ? 'Untitled' : c.title,
                onTap: () => onOpen(c.id)),
            Text('›', style: style),
          ],
        ],
      ),
    );
  }
}

class _CrumbLink extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  const _CrumbLink(this.label, {required this.onTap});
  @override
  State<_CrumbLink> createState() => _CrumbLinkState();
}

class _CrumbLinkState extends State<_CrumbLink> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Semantics(
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontFamily: AppTheme.fontSans,
                    fontSize: 13,
                    color: _hover ? t.fg : t.fgMuted)),
          ),
        ),
      ),
    );
  }
}

/// One chip of the shelf page's *Sub-shelves* row (5.28.0, ADR-185): the
/// child's §6.2 dot, its title and its rolled-up volume count (mono, null
/// draws `—`); [isNew] is the row's closing *New sub-shelf* chip. 32 high,
/// `--r-c-32`, `--surface` with a 1px `--border`, `--hover` on hover — web
/// `.shelf-sub-chip`.
class KitSubShelfChip extends StatefulWidget {
  final Tag? shelf;
  final int? count;
  final VoidCallback onTap;
  final bool isNew;
  const KitSubShelfChip(
      {super.key, required this.shelf, required this.count, required this.onTap})
      : isNew = false;
  const KitSubShelfChip.create({super.key, required this.onTap})
      : shelf = null,
        count = null,
        isNew = true;

  @override
  State<KitSubShelfChip> createState() => _KitSubShelfChipState();
}

class _KitSubShelfChipState extends State<KitSubShelfChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final s = widget.shelf;
    final label = widget.isNew
        ? 'New sub-shelf'
        : (s!.title.isEmpty ? 'Untitled' : s.title);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: _hover ? t.hover : t.surface,
              borderRadius: BorderRadius.circular(AppRadius.control(32)),
              border: Border.all(color: t.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.isNew)
                  KitIcon(Icons.add, size: 12, color: t.fgMuted)
                else
                  _Dot(
                      size: 9,
                      color: AppColors.shelfColor(s!.color, dark: t.isDark) ?? t.fgSubtle, // pair-ok: a shelf's stored colour is a fixed data token
                      hairline: t.border),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontFamily: AppTheme.fontSans,
                          fontSize: 13,
                          color: widget.isNew ? t.fgMuted : t.fg)),
                ),
                if (!widget.isNew) ...[
                  const SizedBox(width: 8),
                  Text(widget.count == null ? '—' : '${widget.count}',
                      style: AppTheme.mono(fontSize: 11, color: t.fgMuted)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
