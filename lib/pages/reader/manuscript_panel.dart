import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:provider/provider.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import '../../models/chunk.dart';
import '../../models/document.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../services/error_text.dart' show describeSdkError;
import '../../shared/extraction_markers.dart';
import '../../shared/leave_guard.dart';
import '../../shared/notion_links.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';
import 'reader_ui.dart';
import 'supersession_confirm.dart' show SupersessionBody;
import 'passage_boundary.dart';
import 'passage_mark.dart';
import 'passage_shelves.dart';
import 'reader_prefs.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'dwell.dart';
import '../../services/firestore_service.dart';
import '../../state/tags_notifier.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_motion.dart';

/// One editable passage. `chunkId == null` marks a passage created by a split
/// (sent to `fn_update_content` with `chunkId: null` so the backend mints one).
class _EditChunk {
  String? chunkId;
  String html;
  String text;

  /// The chunk's STORED `text` — INV-11's derivation of its html, and the unit
  /// the dwell rule counts (see [passageWords]). Empty for a split-created
  /// passage, which has nothing stored yet.
  final String storedText;

  /// img/table/figure/pre — read-only, deletable only. Not final: moving a
  /// passage boundary can carry an atomic block into or out of a passage.
  bool atomic;
  bool userEdited;
  bool dirty;
  bool deleted = false;
  bool isNew;
  _EditChunk({
    required this.chunkId,
    required this.html,
    required this.text,
    this.storedText = '',
    required this.atomic,
    required this.userEdited,
    this.dirty = false,
    this.isNew = false,
  });
}

/// Reader → Manuscript panel: the extracted text (chunk `html` in order, `text`
/// fallback). Editing writes through `fn_update_content` — text passages are
/// editable/splittable/mergeable/deletable; passages containing atomic blocks
/// (image/table/…) are read-only but removable. Per reader.md / INV-04.
/// [_ManuscriptPanelState.htmlHasContent]'s rule, where a test can reach it:
/// derived text, or an `<img>` (api/documents.md; web `htmlHasContent`).
@visibleForTesting
bool passageHtmlHasContent(String html) {
  final text = html
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (text.isNotEmpty) return true;
  return RegExp(r'<img\b', caseSensitive: false).hasMatch(html);
}

/// Asks the Manuscript for one of its own passages from elsewhere on the
/// page (5.83.0, ADR-255): Echoes' passage head brings it into view and
/// flashes it as `?p=` does (web `showPassage`), on the same anchor — one
/// mechanism, so the jump and the link cannot drift apart. A request, not
/// a state: asking for the same passage twice scrolls to it twice.
class PassageJumps extends ChangeNotifier {
  String? _chunkId;

  /// The passage last asked for.
  String? get chunkId => _chunkId;

  void show(String chunkId) {
    _chunkId = chunkId;
    notifyListeners();
  }
}

/// Asks the manuscript whether it holds words the reader has not saved. The
/// panel answers from its own state when asked, as it does the leave guard; the
/// page keeps no copy.
class ManuscriptEdits {
  bool Function()? _ask;
  bool get unsaved => _ask?.call() ?? false;
}

class ManuscriptPanel extends StatefulWidget {
  final String docId;

  /// The document itself — read for the **body swap** only: a distilled
  /// document renders the §5.4 Recipe body in place of its passage cards
  /// (4.6.0, ADR-042).
  final Document doc;
  final List<Chunk> chunks;
  final Future<void> Function() onSaved;

  final ManuscriptEdits? edits;

  /// This source is being read again (web `held`): these passages are about to
  /// be replaced, so they take no edits, and [heldNote] says why.
  final bool held;
  final String? heldNote;

  /// The new text is ready and waits for unsaved words; [onDiscarded] lets it
  /// in.
  final bool newText;
  final VoidCallback? onDiscarded;

  /// The passage a link asked for — `/reader/{docId}?p={chunkId}` (INV-21).
  ///
  /// This is what makes a passage link a passage link: the daily letter, the
  /// cohesive reading and search all hand the reader a chunk id, and until
  /// 4.40.0 this client dropped it and opened the document at the top.
  /// Scrolled to once, after first layout; a chunk id that is not in this
  /// document is simply not found, which leaves the reader at the top — the
  /// same place the link used to land them.
  final String? anchorChunkId;

  /// A passage of THIS source asked for from elsewhere on the page — Echoes'
  /// passage head (5.83.0, ADR-255, kit §43) — brought into view and flashed
  /// exactly as [anchorChunkId] is. It does not navigate. Each request moves
  /// the anchor; the `?p=` the reader opened with stops being it.
  final PassageJumps? passageJumps;

  /// §Step jump branch 1 — this document has real audio, so a step's time chip
  /// switches to Listen and seeks. Null when it has none, and then the chip is
  /// not a control at all.
  final ValueChanged<double>? onSeekAudio;

  /// §Step jump branch 2 — the source opened at an offset. Also where a
  /// manuscript link opens while reading: an `http(s)` address outside the
  /// app, as the reference's `target="_blank"` (its sanitizer keeps no other
  /// scheme).
  final void Function(String url)? onOpenLink;

  /// A Notion page link whose page is in the library opens that source here
  /// (5.58.0, ADR-212; reader.md §A link to a Notion page in the library).
  /// Null where there is nowhere to open one — and then nothing is looked up.
  final ValueChanged<String>? onOpenSource;

  /// The documents subscription's ids, so the lookup reads only the
  /// candidates it does not hold (ADR-212).
  final Set<String>? heldDocIds;

  /// Passages whose `chunk_read` write CONFIRMED — the dwell rule's batch and
  /// **Mark as read** (5.27.0, ADR-184) alike — with the ids the write
  /// committed and no others. The reader folds them into its chunks (web
  /// `foldInChunksRead`: `view_count` 0 → 1, once), so "Passages read" moves
  /// while you read; the chunks come back down as [chunks] and the passage
  /// draws read. Never called for a write that was refused.
  ///
  /// It can arrive after this panel has unmounted: unmount is one of the dwell
  /// batch's flush points, and its answer comes back later.
  final void Function(List<String> chunkIds)? onChunksRead;

  const ManuscriptPanel(
      {super.key,
      required this.docId,
      required this.doc,
      required this.chunks,
      required this.onSaved,
      this.edits,
      this.held = false,
      this.heldNote,
      this.newText = false,
      this.onDiscarded,
      this.anchorChunkId,
      this.passageJumps,
      this.onSeekAudio,
      this.onOpenLink,
      this.onOpenSource,
      this.heldDocIds,
      this.onChunksRead});

  /// While true no dwell timer starts — a frame or a device test that must
  /// hold an unread passage on screen past the 10 s cap. **Mark as read**
  /// still writes on a press.
  @visibleForTesting
  static bool debugPauseDwell = false;

  @override
  State<ManuscriptPanel> createState() => _ManuscriptPanelState();
}

class _ManuscriptPanelState extends State<ManuscriptPanel> {
  /// Each passage's `tag_overrides` as this session's accepted writes left
  /// it, over what the chunks read said ([_storedOverride]).
  final Map<String, Map<String, dynamic>?> _overrides = {};

  Map<String, dynamic>? _storedOverride(String chunkId) {
    for (final c in widget.chunks) {
      if (c.chunkId == chunkId) return c.tagOverrides;
    }
    return null;
  }

  /// The shelves this passage's own words gave it (5.115.0, ADR-310): drawn
  /// inherited, since they were not the reader's choice.
  List<String> _autoShelves(String chunkId) {
    for (final c in widget.chunks) {
      if (c.chunkId == chunkId) return c.autoTagIds;
    }
    return const [];
  }

  late List<_EditChunk> _chunks;
  final Map<int, TextEditingController> _controllers = {};
  bool _editing = false;
  bool _saving = false;

  /// The passages take words and cuts only while there is somewhere for them
  /// to go: a save has already read the sheet, and its answer re-seeds it.
  bool get _canEdit => _editing && !_saving && !widget.held;

  /// Which of the two Save controls [_saving] is (§6.1 Busy).
  String? _savePressed;
  String? _error;

  /// The anchored passage's element, for [Scrollable.ensureVisible]. One key,
  /// not one per chunk: only the anchor is ever scrolled to.
  final GlobalKey _anchorKey = GlobalKey();
  final GlobalKey _sharedKey = GlobalKey();
  bool _anchorScrolled = false;

  /// `.ms-doc` — what the reading-progress rule and the resume offer measure.
  final GlobalKey _sheetKey = GlobalKey();

  /// The measured fraction of the sheet scrolled (`.ms-progress`). A notifier,
  /// so a scroll repaints the rule and nothing else — the passages are Html.
  final ValueNotifier<double> _progress = ValueNotifier(0);
  ScrollPosition? _position;

  /// Where the reader stopped last time, offered once (`.ms-resume`); null
  /// when there is nothing to offer or the offer was taken or declined.
  double? _resumed;

  /// Positions are written only once the stored one has been READ — the first
  /// measure on open says 0, and it must not be what the offer reads.
  bool _prefsLoaded = false;

  /// Notion page links that resolved to a document in the library (ADR-212),
  /// page id → document id. Looked up once per set of linked pages, when the
  /// manuscript is drawn — the reference's reason is a lookup on click opening
  /// Notion after an await, as a pop-up. A failed lookup leaves every link as
  /// written: each still opens a working page.
  Map<String, String> _notionLinks = const {};

  /// The set of page ids last looked up, so a chunk refold (a dwell write, a
  /// reload) that links the same pages reads nothing again.
  String? _notionKey;
  int _notionGen = 0;

  void _lookUpNotionLinks() {
    if (widget.onOpenSource == null) return;
    final ids = notionPageIdsIn([for (final c in widget.chunks) c.html]);
    final key = (List.of(ids)..sort()).join(',');
    if (key == _notionKey) return;
    _notionKey = key;
    final gen = ++_notionGen;
    // Called from initState and didUpdateWidget, which a build follows.
    _notionLinks = const {};
    // A source with no Notion page link reads nothing.
    if (ids.isEmpty) return;
    FirestoreService.instance
        .resolveNotionPages(ids, held: widget.heldDocIds)
        .then((links) {
      if (!mounted || gen != _notionGen) return;
      setState(() => _notionLinks = links);
    }, onError: (Object e) {
      // Deliberately nothing on screen (ADR-212 §3): a failed lookup leaves
      // every link as written, and each still opens a working page in Notion,
      // so the reader has nothing to act on. The links simply stay Notion's.
      debugPrint('reader: Notion page links could not be looked up; they '
          'open in Notion ($e)');
    });
  }

  @override
  void initState() {
    super.initState();
    _chunks = _initFrom(widget.chunks);
    _lookUpNotionLinks();
    _scheduleAnchor();
    widget.passageJumps?.addListener(_onPassageJump);
    ReaderPrefs.current.addListener(_onPrefs);
    ReaderPrefs.ensureLoaded().then((_) {
      if (!mounted) return;
      setState(() {
        _resumed = ReaderPrefs.positionOf(widget.docId);
        _prefsLoaded = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    });
    // Registered ONCE, for the life of the panel, and it answers by reading
    // `_dirty` at the moment it is asked. The alternative — pushing a dirty
    // flag up to the screen on every change — is a second copy of a fact this
    // state already holds, kept in step by a hand-written list of the places
    // that mutate it: there are seven, and the eighth is the one that gets
    // added later (C10).
    _unguard = LeaveGuard.register(_askBeforeLeaving,
        page: () => LeaveGuard.pageOf(context));
    widget.edits?._ask = () => _dirty;
  }

  VoidCallback? _unguard;

  /// The save on its way, its reload with it.
  Future<void>? _saveRun;
  bool _leaveWaits = false;

  /// §18 for leaving with unsaved edits — the same words the reference uses.
  ///
  /// It names what is lost AND what is not, and the safe choice is labelled
  /// with the alternative it takes rather than a bare "Cancel" beside a
  /// destructive verb.
  ///
  /// confirm-ok: this confirmation calls no endpoint. The destructive act IS
  /// the navigation, which nothing can refuse, so there is no rejection for
  /// §18's `error` slot to carry. That slot is required because four confirms
  /// that DID call something could not report a refusal; an empty one here
  /// would be a part of the pattern that can never fill.
  ///
  /// A leave asked for while a save is on its way waits for the answer: saved,
  /// it goes; refused, it asks. One leave waits, so one leaves.
  Future<bool> _askBeforeLeaving(BuildContext context) async {
    final save = _saveRun;
    if (save != null) {
      if (_leaveWaits) return false;
      _leaveWaits = true;
      await save;
      _leaveWaits = false;
      if (!mounted || !context.mounted) return true;
    }
    if (!_dirty) return true;
    final ok = await KitConfirm.show(
      context,
      title: 'Discard your edits?',
      bodyWidget: Builder(
        builder: (context) => Text.rich(
          TextSpan(children: [
            const TextSpan(
                text: 'Your unsaved changes to this manuscript will be lost. '
                    'Nothing has been sent yet, so the stored passages are '
                    'exactly as they were. Staying takes you back to the '
                    'manuscript, where '),
            TextSpan(
                text: 'Save & re-index',
                style: SupersessionBody.type(context)
                    .copyWith(fontWeight: FontWeight.w700)),
            const TextSpan(text: ' keeps them.'),
          ]),
          style: SupersessionBody.type(context),
        ),
      ),
      confirmLabel: 'Discard and leave',
      cancelLabel: 'Stay and keep editing',
      onConfirm: () async => null,
    );
    return ok == true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleAnchor();
    // The position is a Listenable; notifications bubble UP from a
    // Scrollable, so a listener inside its subtree would never hear them.
    final pos = Scrollable.maybeOf(context)?.position;
    if (pos != _position) {
      _position?.removeListener(_measure);
      _position = pos;
      _position?.addListener(_measure);
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    }
  }

  void _onPrefs() {
    if (mounted) setState(() {});
  }

  /// The sheet against the viewport: its top relative to the viewport's top,
  /// its height, and the viewport's height. Null before layout.
  ({double top, double height, double viewport})? _sheetGeometry() {
    final box = _sheetKey.currentContext?.findRenderObject() as RenderBox?;
    final scrollBox =
        _position?.context.storageContext.findRenderObject() as RenderBox?;
    if (box == null || scrollBox == null || !box.hasSize || !scrollBox.hasSize) {
      return null;
    }
    return (
      top: box.localToGlobal(Offset.zero, ancestor: scrollBox).dy,
      height: box.size.height,
      viewport: scrollBox.size.height,
    );
  }

  /// `.ms-progress`'s measure (web ManuscriptPanel `measure`): the fraction of
  /// the sheet scrolled past the viewport's top, of the part that does not fit
  /// — 1 when the whole sheet fits, as there is nothing to progress through.
  /// Recorded as the reading position; never a read event (ADR-020).
  void _measure() {
    if (!mounted || _editing) return;
    final g = _sheetGeometry();
    if (g == null) return;
    final readable = g.height - g.viewport;
    final ratio =
        readable <= 0 ? 1.0 : (-g.top / readable).clamp(0.0, 1.0).toDouble();
    _progress.value = ratio;
    if (_prefsLoaded) ReaderPrefs.savePosition(widget.docId, ratio);
  }

  /// Pick up where you left off: the same arithmetic backwards, then the offer
  /// goes — it is made once per open.
  void _resume() {
    final at = _resumed;
    final g = _sheetGeometry();
    final pos = _position;
    setState(() => _resumed = null);
    if (at == null || g == null || pos == null) return;
    final readable = math.max(0.0, g.height - g.viewport);
    final target = (pos.pixels + g.top + readable * at)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent)
        .toDouble();
    pos.animateTo(target,
        duration: AppMotion.durSlow, curve: AppMotion.easeOut);
  }

  /// Scroll to the anchor once, after the frame that first laid it out.
  ///
  /// Scheduled from two places because the panel is built before its chunks
  /// arrive as often as after: whichever frame first has both the id and the
  /// element wins, and `_anchorScrolled` makes the other a no-op. Never
  /// repeated — re-anchoring on a rebuild would yank a reader who has scrolled
  /// away back to the passage they arrived at.
  void _scheduleAnchor() {
    if (_anchorScrolled) return;
    // `?p=` WINS. It is the more specific statement of where to land — a letter
    // quoting one passage — and two schedulers racing to scroll one viewport
    // land on whichever frame finishes last (ADR-095, mirroring the reference).
    final toPassage = _anchorId != null;
    if (!toPassage && _sharedChunkId == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _anchorScrolled) return;
      final ctx = (toPassage ? _anchorKey : _sharedKey).currentContext;
      if (ctx == null) return;
      _anchorScrolled = true;
      final key = toPassage ? _anchorKey : _sharedKey;
      // A shared slide is where the document OPENS, not a movement to watch;
      // a letter's passage is a jump the reader should see happen.
      _reveal(ctx,
              toPassage ? AppMotion.durSlow : Duration.zero)
          .then((_) => _holdAnchor(key));
      if (toPassage) _flashAnchor();
    });
  }

  /// Where a landing puts the passage's TOP: 8% down the page scroller.
  static const double _anchorAlignment = 0.08;

  /// Scroll so [ctx]'s top sits [_anchorAlignment] of the way down its
  /// scroller. Not `Scrollable.ensureVisible(alignment: 0.08)`: Flutter's
  /// alignment places the leading edge at 0.08 × (viewport − height), so a
  /// passage TALLER than the screen — a carousel passage holds two slides and
  /// their text — landed with its top above the scroller and the marked
  /// slide's top cut off (F-209: 26 px on a phone). The reader has one page
  /// scroller, so the nearest one is the one to move; with no viewport to ask
  /// it falls back to ensureVisible.
  Future<void> _reveal(BuildContext ctx, Duration duration) {
    final ro = ctx.findRenderObject();
    final position = Scrollable.maybeOf(ctx)?.position;
    final viewport = ro == null ? null : RenderAbstractViewport.maybeOf(ro);
    if (ro == null || position == null || viewport == null) {
      return Scrollable.ensureVisible(ctx,
          duration: duration, curve: AppMotion.easeOut, alignment: _anchorAlignment);
    }
    final top = viewport.getOffsetToReveal(ro, 0.0).offset;
    // Clear of the phone's bar's second row, which stands over the page.
    final to = (top -
            KitBarInset.read(ctx) -
            _anchorAlignment * position.viewportDimension)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((to - position.pixels).abs() < 0.5) return Future.value();
    if (duration == Duration.zero) {
      position.jumpTo(to);
      return Future.value();
    }
    return position.animateTo(to, duration: duration, curve: AppMotion.easeOut);
  }

  /// Where a landing put the page, held while the page ABOVE the passage is
  /// still laying out (F-209). The landing runs once, on the first frame that
  /// has the passage — but the sections over the manuscript, and the passages
  /// before it, can still grow after it, and every pixel they grow pushes the
  /// passage down: a cold open of the seed's shared carousel scrolled 1679 px
  /// and left the marked slide 340 px below a phone's screen. Web lands once
  /// too and never drifts, because the browser's scroll anchoring keeps the
  /// element in place as content above it changes; Flutter has none, so this
  /// is that anchoring, for the landing only: every 100 ms for 3 s the passage
  /// is put back where the landing put it. The moment the reader moves the
  /// page — a drag, a fling, anything that is not this — it is theirs, and
  /// the hold ends (never yank a reader who has scrolled away, as above).
  Timer? _anchorHold;

  void _holdAnchor(GlobalKey key) {
    _anchorHold?.cancel();
    final ctx = key.currentContext;
    if (!mounted || ctx == null) return;
    final position = Scrollable.maybeOf(ctx)?.position;
    if (position == null) return;
    var expected = position.pixels;
    var ticks = 0;
    _anchorHold = Timer.periodic(const Duration(milliseconds: 100), (t) {
      final c = key.currentContext;
      if (!mounted || c == null || ++ticks > 30 || !position.hasPixels) {
        t.cancel();
        return;
      }
      if ((position.pixels - expected).abs() > 0.5 ||
          position.userScrollDirection != ScrollDirection.idle) {
        t.cancel();
        return;
      }
      _reveal(c, Duration.zero);
      expected = position.pixels;
    });
  }

  /// §Deep link's mark: a FLASH, not a state (4.15.0, ADR-051).
  ///
  /// It answers "which passage did the letter mean" and then gets out of the
  /// way; a persistent highlight would compete with the passage-extent mark.
  /// This client scrolled to the passage from 4.40.0 and never marked it, so
  /// a reader arriving from a letter landed in the right place with nothing
  /// saying which passage had been quoted.
  void _flashAnchor() {
    if (!mounted) return;
    final gen = ++_flashGen;
    setState(() => _flashing = true);
    Timer(const Duration(milliseconds: 2600), () {
      // A later jump's flash runs its own 2.6 s.
      if (mounted && gen == _flashGen) setState(() => _flashing = false);
    });
  }

  bool _flashing = false;
  int _flashGen = 0;

  /// The passage an in-page jump asked for ([ManuscriptPanel.passageJumps]),
  /// which replaces `?p=` as the anchor once there is one.
  String? _jumpChunkId;

  /// The passage the anchor rides: the last in-page jump, else `?p=`.
  String? get _anchorId => _jumpChunkId ?? widget.anchorChunkId;

  void _onPassageJump() {
    final id = widget.passageJumps?.chunkId;
    if (!mounted || id == null) return;
    setState(() {
      _jumpChunkId = id;
      _anchorScrolled = false;
    });
    _scheduleAnchor();
  }

  /// The chunk carrying the shared-slide mark, or null (4.58.0, ADR-095).
  String? get _sharedChunkId {
    for (final c in widget.chunks) {
      if ((c.html ?? '').contains('data-shared')) return c.chunkId;
    }
    return null;
  }

  /// Set the moment a save succeeds, and honoured by the reload that follows.
  ///
  /// ADR-056: after a save the in-memory list is **spent**. Its entries marked
  /// deleted name chunks that no longer exist, so a second save resends them
  /// and is refused with a 404. Re-seed from the reload rather than editing on
  /// top of it. The ordinary guard below cannot do this on its own: `onSaved()`
  /// triggers the reload while `_editing` is still true, so `!_editing` blocks
  /// exactly the re-seed that matters.
  bool _pendingResync = false;

  @override
  void didUpdateWidget(covariant ManuscriptPanel old) {
    super.didUpdateWidget(old);
    if (!identical(old.passageJumps, widget.passageJumps)) {
      old.passageJumps?.removeListener(_onPassageJump);
      widget.passageJumps?.addListener(_onPassageJump);
    }
    _lookUpNotionLinks();
    if (old.docId != widget.docId) {
      _favAnswered.clear();
      _faving.clear();
      _favFailed.clear();
    }
    if (_drag != null && !_canEdit) _stopDrag();
    // The reload's passages, not whatever rebuild came first: the source's row
    // moves as the save lands, and the old list would be seeded over the edit.
    final fresh = !identical(old.chunks, widget.chunks);
    if (_pendingResync) {
      if (!fresh) return;
      _pendingResync = false;
      _rebuildControllers();
      _chunks = _initFrom(widget.chunks);
      return;
    }
    if (_dirty) return;
    // Open for editing with nothing typed, only new TEXT is let in: a passage
    // turning read is a new list too, and it would take the caret away.
    if (!_editing || (fresh && !_sameText(old.chunks, widget.chunks))) {
      _chunks = _initFrom(widget.chunks);
    }
  }

  static bool _sameText(List<Chunk> a, List<Chunk> b) =>
      a.length == b.length &&
      [
        for (var i = 0; i < a.length; i++)
          a[i].chunkId == b[i].chunkId &&
              a[i].html == b[i].html &&
              a[i].text == b[i].text,
      ].every((same) => same);

  @override
  void dispose() {
    _anchorHold?.cancel();
    widget.passageJumps?.removeListener(_onPassageJump);
    ReaderPrefs.current.removeListener(_onPrefs);
    _position?.removeListener(_measure);
    _progress.dispose();
    ReaderPrefs.flushPositions();
    _unguard?.call();
    widget.edits?._ask = null;
    for (final t in _dwellTimers.values) {
      t.cancel();
    }
    _flushTimer?.cancel();
    _settle?.cancel();
    _stopDrag();
    _dropY.dispose();
    // Flush on the way out — unmount is one of the three flush points.
    _flush();
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  static const _atomicRe =
      r'<\s*(img|table|figure|pre)\b';

  static bool _isAtomic(String html) =>
      RegExp(_atomicRe, caseSensitive: false).hasMatch(html);

  /// A passage's editing text: one paragraph per top-level block that has
  /// text, a blank line between them — so the editor shows the passage's
  /// blocks as the blocks they are, and a boundary drag can find where each
  /// one starts. It collapsed every block into one line until F-132, which
  /// left no block anywhere to move a boundary to.
  static String _editText(String html) => passageBlocks(html)
      .map(_stripTags)
      .where((t) => t.isNotEmpty)
      .join('\n\n');

  List<_EditChunk> _initFrom(List<Chunk> chunks) {
    _controllers.clear();
    _fieldKeys.clear();
    _blockKeys.clear();
    return chunks.map((c) {
      final html = (c.html ?? '').trim();
      final atomic = html.isNotEmpty && _isAtomic(html);
      return _EditChunk(
        chunkId: c.chunkId,
        html: html.isEmpty ? '<p>${_esc(c.text)}</p>' : html,
        text: html.isEmpty ? c.text : _editText(html),
        storedText: c.text,
        atomic: atomic,
        userEdited: c.userEdited,
      );
    }).toList();
  }

  /// Accepted by the server is saved: from then until the reload seeds the
  /// sheet again, what it holds is spent, not unsaved.
  bool get _dirty =>
      !_pendingResync && _chunks.any((c) => c.dirty || c.deleted);
  List<_EditChunk> get _visible => _chunks.where((c) => !c.deleted).toList();

  TextEditingController _controllerFor(int i, _EditChunk c) {
    return _controllers.putIfAbsent(i, () => TextEditingController(text: c.text));
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  static String _stripTags(String html) => html
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// ADR-056 obligation 2 — never serialize an empty block.
  ///
  /// `<p></p>` used to be the answer for text the reader had cleared. It is a
  /// top-level block with neither text nor an atomic element, which is exactly
  /// what `fn_update_content` refuses — and it refuses the WHOLE list, so one
  /// emptied passage silently discards every other edit in the save. Emitting
  /// nothing lets the preflight below name the passage instead.
  static String _textToHtml(String text) {
    final paras = text
        .split(RegExp(r'\n\s*\n'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    if (paras.isEmpty) return '';
    return paras.map((p) => '<p>${_esc(p)}</p>').join();
  }

  /// Does this fragment carry anything `fn_update_content` will accept?
  ///
  /// The endpoint's own test, and only it (api/documents.md: "`html`
  /// sanitizes to no text and no `<img>`"; web `htmlHasContent`): derived
  /// text, or an `<img>`. So the editor refuses a passage for the reason the
  /// server would, before a request is built. A table with no text in its
  /// cells, or an `hr` alone, is refused there, so it is refused here too:
  /// until TODO L265 this called them content and sent a save the server
  /// would refuse whole. (Serializing a passage still KEEPS an `hr` or a
  /// table block with no text of its own: that is what a block is, not
  /// whether the passage is empty.)
  static bool htmlHasContent(String html) => passageHtmlHasContent(html);

  /// `fn_update_content`'s passage ceiling (ADR-056).
  static const int _maxPassages = 200;

  /// One count for the header, the per-passage label and the dwell clock —
  /// the stored text at rest, the live text once a passage is edited.
  int _words(_EditChunk c) => passageWords(
      html: c.html,
      storedText: c.storedText,
      editedText: c.dirty || c.isNew ? c.text : null);

  // Fold the live controller text back into the model before a structural op.
  void _commit() {
    for (final entry in _controllers.entries) {
      if (entry.key >= _chunks.length) continue;
      final c = _chunks[entry.key];
      if (c.atomic || c.deleted) continue;
      final t = entry.value.text;
      if (t != c.text) {
        c.text = t;
        c.html = _textToHtml(t);
        c.dirty = true;
      }
    }
  }

  void _rebuildControllers() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _controllers.clear();
  }

  void _splitAt(int visibleIdx) {
    if (!_canEdit) return;
    _commit();
    final c = _visible[visibleIdx];
    final realIdx = _chunks.indexOf(c);
    if (c.atomic) return;
    final ctrl = _controllers[realIdx];
    final text = c.text;
    var off = ctrl?.selection.baseOffset ?? -1;
    if (off <= 2 || off >= text.length - 2) {
      final mid = text.length ~/ 2;
      final after = text.indexOf('. ', mid);
      off = after > -1 ? after + 1 : mid;
    }
    final a = text.substring(0, off).trim();
    final b = text.substring(off).trim();
    if (a.isEmpty || b.isEmpty) return;
    c.text = a;
    c.html = _textToHtml(a);
    c.dirty = true;
    final second = _EditChunk(
      chunkId: null,
      html: _textToHtml(b),
      text: b,
      atomic: false,
      userEdited: false,
      dirty: true,
      isNew: true,
    );
    setState(() {
      _chunks.insert(realIdx + 1, second);
      _rebuildControllers();
    });
  }

  void _mergeUp(int visibleIdx) {
    if (visibleIdx <= 0 || !_canEdit) return;
    _commit();
    final b = _visible[visibleIdx];
    final a = _visible[visibleIdx - 1];
    if (a.atomic || b.atomic) return; // don't merge across atomic blocks
    a.text = '${a.text}\n\n${b.text}';
    a.html = _textToHtml(a.text);
    a.dirty = true;
    setState(() {
      if (b.isNew) {
        _chunks.remove(b);
      } else {
        b.deleted = true;
      }
      _rebuildControllers();
    });
  }

  void _remove(int visibleIdx) {
    _commit();
    final c = _visible[visibleIdx];
    setState(() {
      if (c.isNew) {
        _chunks.remove(c);
      } else {
        c.deleted = true;
      }
      _rebuildControllers();
    });
  }

  // ── Moving a passage boundary (reader.md §Moving a passage boundary) ─────
  // The grip on a passage moves where it begins, between whole blocks of it
  // and the visible passage before it. `passage_boundary.dart` holds the rules
  // (which cuts are offered, the re-cut); this is the gesture. The drag
  // measures the sheet's own render: a text passage's blocks are its editing
  // text's paragraphs (found in its field by caret position), an atomic
  // passage's are drawn one by one under keys of their own.

  /// Each editing field, by passage — the drag reads its RenderEditable.
  final Map<_EditChunk, GlobalKey> _fieldKeys = {};

  /// Each atomic passage's blocks while editing, by passage.
  final Map<_EditChunk, List<GlobalKey>> _blockKeys = {};

  _Drag? _drag;

  /// `.ms-dropline`'s top, in the sheet's coordinates. A notifier, so a
  /// pointer move repaints the line and nothing else.
  final ValueNotifier<double?> _dropY = ValueNotifier(null);

  /// The visible passage before [b], or null for the first.
  _EditChunk? _before(_EditChunk b) {
    final vis = _visible;
    final j = vis.indexOf(b);
    return j > 0 ? vis[j - 1] : null;
  }

  /// Re-cut [b] and the passage before it at [k], exactly as a split or a
  /// merge changes the local list: both keep their ids, both are edited, and
  /// nothing is written until Save. A cut the rules refuse changes nothing.
  void _moveBoundary(_EditChunk b, int k) {
    if (!_canEdit) return;
    _commit();
    final a = _before(b);
    if (a == null) return;
    final cut = recut(a.html, b.html, k);
    if (cut == null) return;
    setState(() {
      for (final (p, html) in [(a, cut.a), (b, cut.b)]) {
        p.html = html;
        p.text = _editText(html);
        p.atomic = _isAtomic(html);
        p.dirty = true;
      }
      _rebuildControllers();
    });
  }

  /// Up and Down on a focused grip: one offered cut at once. The grip keeps
  /// its place in the tree, so focus stays on it.
  void _stepBoundary(_EditChunk b, int dir) {
    if (!_canEdit) return;
    _commit();
    final a = _before(b);
    if (a == null) return;
    final from = currentCut(a.html);
    final k = stepCut(a.html, b.html, from, dir);
    if (k != from) _moveBoundary(b, k);
  }

  void _startDrag(_EditChunk b) {
    if (_drag != null || !_canEdit) return;
    // What the save would write now, so the drag cuts what is on screen.
    _commit();
    final a = _before(b);
    if (a == null) return;
    final origin = currentCut(a.html);
    final cuts = offeredCuts(a.html, b.html);
    if (!cuts.contains(origin)) cuts.add(origin);
    final d = _Drag(a: a, b: b, cuts: cuts, origin: origin);
    final y = _lineY(d, origin);
    if (y == null) return; // not laid out: nothing to measure against
    HardwareKeyboard.instance.addHandler(_onDragKey);
    setState(() => _drag = d);
    _dropY.value = y;
    // While the pointer sits near the scroller's top or bottom edge the page
    // scrolls by itself, so a boundary can travel further than one screen.
    d.ticker = Timer.periodic(
        const Duration(milliseconds: 16), (_) => _autoscroll(d));
  }

  /// The drop line goes to the offered cut nearest the pointer.
  void _retarget(_Drag d) {
    final y = d.pointerY;
    if (y == null) return;
    var best = d.target;
    var dist = double.infinity;
    for (final k in d.cuts) {
      final top = _nodeTop(d, k);
      if (top == null) continue;
      final gap = (top - y).abs();
      if (gap < dist) {
        dist = gap;
        best = k;
      }
    }
    d.target = best;
    final line = _lineY(d, best);
    if (line != null) _dropY.value = line;
  }

  /// The reader's primary scroller — the enclosing [Scrollable], the one the
  /// progress rule reads — scrolls 14 a tick within 64 of its edge.
  void _autoscroll(_Drag d) {
    final y = d.pointerY;
    final pos = _position;
    if (y == null || pos == null || !pos.hasPixels) return;
    final box = pos.context.storageContext.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final bottom = top + box.size.height;
    final step = y < top + 64 ? -14.0 : (y > bottom - 64 ? 14.0 : 0.0);
    if (step == 0) return;
    final next = (pos.pixels + step)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent)
        .toDouble();
    if (next == pos.pixels) return;
    pos.jumpTo(next);
    // Measured after the frame that moved the passages.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(_drag, d)) _retarget(d);
    });
  }

  /// Release ([apply]) re-cuts at the line; a release at the origin, Escape
  /// or a cancelled pointer changes nothing.
  void _endDrag(bool apply) {
    final d = _drag;
    if (d == null) return;
    _stopDrag();
    if (mounted) setState(() {});
    if (apply && d.target != d.origin) _moveBoundary(d.b, d.target);
  }

  void _stopDrag() {
    _drag?.ticker?.cancel();
    _drag = null;
    _dropY.value = null;
    HardwareKeyboard.instance.removeHandler(_onDragKey);
  }

  bool _onDragKey(KeyEvent e) {
    if (e is KeyDownEvent &&
        e.logicalKey == LogicalKeyboardKey.escape &&
        _drag != null) {
      _endDrag(false);
      return true;
    }
    return false;
  }

  /// Block [k] of the two passages joined: A's blocks, then B's.
  double? _nodeTop(_Drag d, int k) {
    final inA = passageBlocks(d.a.html).length;
    return k < inA ? _blockTop(d.a, k) : _blockTop(d.b, k - inA);
  }

  /// `lineY`: the boundary's line sits 7 above the block that would begin
  /// the passage, in the sheet's coordinates.
  double? _lineY(_Drag d, int k) {
    final top = _nodeTop(d, k);
    final sheet = _sheetKey.currentContext?.findRenderObject() as RenderBox?;
    if (top == null || sheet == null || !sheet.attached) return null;
    return top - sheet.localToGlobal(Offset.zero).dy - 7;
  }

  /// The global top of block [j] of passage [p] as it is drawn while editing.
  double? _blockTop(_EditChunk p, int j) {
    if (p.atomic) {
      final keys = _blockKeys[p];
      if (keys == null || j < 0 || j >= keys.length) return null;
      final box = keys[j].currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) return null;
      return box.localToGlobal(Offset.zero).dy;
    }
    final editable =
        _editableIn(_fieldKeys[p]?.currentContext?.findRenderObject());
    if (editable == null || !editable.attached || !editable.hasSize) {
      return null;
    }
    final offsets = _blockOffsets(p.html, p.text);
    if (j < 0 || j >= offsets.length) return null;
    final caret =
        editable.getLocalRectForCaret(TextPosition(offset: offsets[j]));
    return editable.localToGlobal(Offset(0, caret.top)).dy;
  }

  static RenderEditable? _editableIn(RenderObject? root) {
    if (root == null) return null;
    if (root is RenderEditable) return root;
    RenderEditable? found;
    root.visitChildren((child) => found ??= _editableIn(child));
    return found;
  }

  /// Where each of [html]'s blocks begins in the editing [text]: the blocks
  /// with text are its paragraphs in order (see [_editText]; an edited
  /// passage's html is built from them by [_textToHtml]), and a block with
  /// none — a rule — begins where the next paragraph does.
  static List<int> _blockOffsets(String html, String text) {
    final starts = <int>[];
    void add(int from, int to) {
      final seg = text.substring(from, to);
      final lead = seg.length - seg.trimLeft().length;
      if (seg.trim().isNotEmpty) starts.add(from + lead);
    }

    var at = 0;
    for (final m in RegExp(r'\n\s*\n').allMatches(text)) {
      add(at, m.start);
      at = m.end;
    }
    add(at, text.length);
    final out = <int>[];
    var next = 0;
    for (final block in passageBlocks(html)) {
      if (_stripTags(block).isNotEmpty && next < starts.length) {
        out.add(starts[next++]);
      } else {
        out.add(next < starts.length ? starts[next] : text.length);
      }
    }
    return out;
  }

  /// `.ms-dropline` — a 2px accent rule across the sheet, labeled at its
  /// right end in 12 on the accent.
  Widget _dropLine(Tokens t) => IgnorePointer(
        child: SizedBox(
          height: 2,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(child: ColoredBox(color: t.accent)),
            Positioned(
              right: 0,
              top: -9,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: t.accent,
                  borderRadius: AppRadius.xsR,
                ),
                child: Text('Passage begins here',
                    style: KitText.labelSmall(context, color: t.accentFg)),
              ),
            ),
          ]),
        ),
      );

  /// An atomic passage while editing, block by block under its own keys —
  /// what a boundary drag measures. The same render as at rest, per block.
  Widget _atomicBlocks(_EditChunk c, ReaderUi ui) {
    final blocks = passageBlocks(c.html);
    final keys = _blockKeys.putIfAbsent(c, () => []);
    while (keys.length < blocks.length) {
      keys.add(GlobalKey());
    }
    if (keys.length > blocks.length) keys.removeRange(blocks.length, keys.length);
    final drawn = [
      for (final b in blocks) _markShared(markSanitizedHtml(b.trim())),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var j = 0; j < drawn.length; j++)
        KeyedSubtree(
          key: keys[j],
          child: _html(
              _edgesFlush(
                drawn[j],
                // The passage's head keeps 13 under it.
                over: j == 0 ? 13 : _roomUnder(drawn[j - 1]),
                opens: j == 0,
                last: j == drawn.length - 1,
              ),
              ui),
        ),
    ]);
  }

  /// `.ms-readfoot` — Mark as read's slot (5.27.0, ADR-184; reader.md
  /// §Reading state). Drawn for EVERY passage at rest, read or not, and one
  /// control line tall either way: the dwell turns a passage read while the
  /// reader is usually already in the next one, and a slot that collapsed
  /// then moved the text they were reading up by its height. What changes is
  /// what is IN the slot, never the slot.
  ///
  /// The control — a quiet end-aligned caption at `--fg-subtle` — is always
  /// shown here: a finger has no hover to reveal it (`@media (hover: none)`).
  /// Never on a read passage; there is no mark unread.
  ///
  /// **Favorite** (5.110.0, ADR-303) holds the foot's START, so it stays put
  /// when Mark as read goes: web's `.ms-favgroup` with `margin-right: auto`.
  Widget _readFoot(ReaderUi ui, _EditChunk c, {required bool last}) {
    final t = ui.tokens;
    final id = c.chunkId;
    final read = _isRead(c);
    final marking = id != null && _marking.contains(id);
    final failed = id != null && !read && _markFailed.contains(id);
    final favorite = id != null && !c.isNew ? _favGroup(ui, id) : null;
    final mark = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.s3,
      children: [
        if (failed) const KitFailureInline(_markFailedSentence, dense: true),
        if (!read && id != null)
          KitReadFootAction(
            marking ? 'Marking' : 'Mark as read',
            key: ValueKey('ms-readmark-$id'),
            color: t.fgSubtle,
            busy: marking,
            onTap: () => _markRead(id),
          ),
      ],
    );
    return Padding(
      // Into the last paragraph's own seam, so the foot costs one caption
      // line; the last passage has none to borrow from.
      padding: EdgeInsets.only(top: last ? AppSpacing.s2 : 6),
      child: ConstrainedBox(
        // The control's own line: its 6 top and bottom, and `--lh-xs` 16.
        constraints: const BoxConstraints(minHeight: 16 + 12),
        child: favorite == null
            ? Align(alignment: AlignmentDirectional.topEnd, child: mark)
            // The full width, so `spaceBetween` puts Favorite at the start
            // and Mark as read at the end of one line.
            : SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.s3,
                  children: [favorite, mark],
                ),
              ),
      ),
    );
  }

  /// The Favorite control and its §14.2 slot (reader.md §Favorite a
  /// passage): a star and the word, Mark as read's quiet caption. A favorite
  /// fills its star in `--accent` and its word goes `--fg-muted`; on touch
  /// the offer is always shown, as Mark as read is. *Saving* with the quill
  /// ellipsis after it, held, while the call is out.
  Widget _favGroup(ReaderUi ui, String id) {
    final t = ui.tokens;
    final on = _isFavorite(id);
    final saving = _faving.contains(id);
    final fail = _favFailed[id];
    final fg = on ? t.fgMuted : t.fgSubtle;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.s3,
      children: [
        KitReadFootAction(
          saving ? 'Saving' : 'Favorite',
          key: ValueKey('ms-fav-$id'),
          glyph: on ? Icons.star_rounded : Icons.star_border_rounded,
          glyphColor: on ? t.accent : null,
          color: fg,
          toggled: on,
          busy: saving,
          onTap: () => _toggleFavorite(id),
        ),
        if (fail != null) KitFailureInline(fail, dense: true),
      ],
    );
  }

  Future<void> _save() =>
      _saveRun = _sendSave().whenComplete(() => _saveRun = null);

  Future<void> _sendSave() async {
    _commit();
    final visibleNow = _chunks.where((c) => !c.deleted).toList();

    // ADR-056 obligation 1 — preflight the closed conditions, because this
    // endpoint refuses the WHOLE list for one bad passage: a save of 200
    // passages fails on account of passage 137 and nothing else is written.
    // Checking here names the passage by its 1-BASED POSITION ON SCREEN, which
    // is the number the endpoint uses and the only one the reader can see.
    final emptyAt = visibleNow.indexWhere((c) => !htmlHasContent(c.html));
    if (emptyAt > -1) {
      setState(() => _error =
          'Passage ${emptyAt + 1} is empty. Delete it with its 🗑 button, '
          'or put some text back.');
      return;
    }
    if (visibleNow.length > _maxPassages) {
      setState(() => _error =
          'This edit has ${visibleNow.length} passages and $_maxPassages is '
          'the limit. Merge some before saving.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final payload = visibleNow
        .map((c) => {'chunkId': c.isNew ? null : c.chunkId, 'html': c.html})
        .toList();
    final deleteIds = _chunks
        .where((c) => c.deleted && c.chunkId != null)
        .map((c) => c.chunkId!)
        .toList();
    try {
      await Api.instance
          .updateContent(widget.docId, chunks: payload, deleteChunkIds: deleteIds);
      // Before the reload, not after: `onSaved()` is what delivers the new
      // chunks, and the flag has to be set when didUpdateWidget reads it.
      _pendingResync = true;
      await widget.onSaved();
      if (mounted) setState(() => _editing = false);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Failed to save.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _discard() {
    _stopDrag();
    setState(() {
      _chunks = _initFrom(widget.chunks);
      _editing = false;
      _error = null;
    });
    widget.onDiscarded?.call();
  }

  // ── Read tracking (3.1.0, ADR-039; halved 5.27.0, ADR-184) ─────────────
  // A passage is read once continuously visible for
  // `min(0.25 x words / 220 x 60, 10)` seconds ([dwellFor]). The timer RESETS
  // when it leaves, so a fast scroll to the bottom marks nothing — that is the
  // whole point of the rule, and the reason a fixed short dwell was rejected.
  //
  // The bookkeeping is shared with Mark as read below, so a press and the
  // timer can never both write one passage: `_readThisSession` (no timer arms
  // for these again this mount), `_dwellTimers` (armed), `_pendingFlush`
  // (dwelled, waiting for the batch) and `_inflight` (id → the batch write
  // carrying it).
  final Map<String, Timer> _dwellTimers = {};
  final Set<String> _readThisSession = {};
  final Set<String> _pendingFlush = {};
  final Map<String, Future<List<String>>> _inflight = {};
  Timer? _flushTimer;
  Timer? _settle;

  /// Ids whose `chunk_read` write this panel saw COMMIT. A passage draws read
  /// from the `chunks` prop (`view_count > 0`, which the reader's fold-in
  /// moves) or from here — never from a timer that fired or a press that is
  /// still in flight (write before you move).
  final Set<String> _committed = {};

  /// Mark as read (5.27.0, ADR-184): writes in flight, and writes refused.
  /// Neither is read state.
  final Set<String> _marking = {};
  final Set<String> _markFailed = {};

  static const _markFailedSentence =
      "This passage couldn't be marked read. Try again.";

  /// Favorites (5.110.0, ADR-303; reader.md §Favorite a passage). What is
  /// drawn is the STORED state: the chunk's `favoritedAt` as read, overlaid by
  /// every `fn_set_passage_favorite` answer confirmed since this document
  /// opened ([_favAnswered], chunk id → ms or null) — never by the press
  /// (write before you move). The overlay outlives a new `chunks` prop: the
  /// dwell rule's fold-in hands down fresh chunks whenever a passage turns
  /// read, still carrying the `favorited_at` read at open. [_faving] holds
  /// the passages whose call is out; [_favFailed] the sentence for one that
  /// was refused.
  final Map<String, int?> _favAnswered = {};
  final Set<String> _faving = {};
  final Map<String, String> _favFailed = {};
  List<Chunk>? _favReadFrom;
  Set<String> _favStoredIds = const {};

  bool _isFavorite(String id) {
    if (_favAnswered.containsKey(id)) return _favAnswered[id] != null;
    if (!identical(_favReadFrom, widget.chunks)) {
      _favReadFrom = widget.chunks;
      _favStoredIds = {
        for (final c in widget.chunks)
          if (c.favoritedAt != null) c.chunkId,
      };
    }
    return _favStoredIds.contains(id);
  }

  /// The state wanted is the opposite of what is drawn — never a toggle on
  /// the server — and the answer's `favoritedAt` is what lands. An answer
  /// for a document the reader has since left is dropped.
  Future<void> _toggleFavorite(String id) async {
    final want = !_isFavorite(id);
    final forDoc = widget.docId;
    setState(() {
      _faving.add(id);
      _favFailed.remove(id);
    });
    try {
      final res = await Api.instance.setPassageFavorite(id, want);
      if (!mounted || widget.docId != forDoc) return;
      final at = res['favoritedAt'];
      setState(() => _favAnswered[id] = at is num ? at.toInt() : null);
    } catch (e) {
      if (!mounted || widget.docId != forDoc) return;
      setState(() => _favFailed[id] = switch (e) {
            ApiException(:final message) => message,
            _ => describeSdkError(e),
          });
    } finally {
      if (mounted && widget.docId == forDoc) {
        setState(() => _faving.remove(id));
      }
    }
  }

  bool _isRead(_EditChunk c) {
    final id = c.chunkId;
    return id != null && (_countedIds.contains(id) || _committed.contains(id));
  }

  void _onVisibility(_EditChunk c, double fraction) {
    if (!mounted || _editing) return;   // editing is not reading
    // A split-created passage has no id yet — nothing to record against.
    final id = c.chunkId;
    if (id == null || id.isEmpty || _readThisSession.contains(id)) return;
    if (ManuscriptPanel.debugPauseDwell) return;

    // Not a fixed threshold: a passage taller than the screen can never be
    // 50% visible, so anything at all counts as on-screen and the DWELL is
    // what discriminates.
    if (fraction <= 0) {
      _dwellTimers.remove(id)?.cancel();
      return;
    }
    if (_dwellTimers.containsKey(id)) return;
    _dwellTimers[id] = Timer(dwellFor(_words(c)), () {
      _dwellTimers.remove(id);
      if (!mounted) return;
      _readThisSession.add(id);
      _pendingFlush.add(id);
      _scheduleFlush();
    });
  }

  // Batched (ADR-039 §4): accumulate and flush once, never one write per
  // scroll event. Firestore's +1 rule is per document, so many distinct
  // chunks commit together happily. A short debounce (web's `settleSoon`) so
  // the CONFIRMED read arrives seconds after the dwell rather than on the 15s
  // tick — still one commit for passages finishing together — and the 15s
  // tick as the longest a dwelled passage waits.
  void _scheduleFlush() {
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 1500), _flush);
    _flushTimer ??= Timer(const Duration(seconds: 15), _flush);
  }

  Future<void> _flush() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    _settle?.cancel();
    _settle = null;
    if (_pendingFlush.isEmpty) return;
    final ids = _pendingFlush.toList();
    _pendingFlush.clear();
    // Fire-and-forget, like every read write — but what the batch COMMITTED
    // is told to the reader, so the passage turns read and "Passages read"
    // moves as you read. Non-optimistic: a refused batch resolves `[]` and
    // moves nothing.
    final write = FirestoreService.instance.logChunksRead(widget.docId, ids);
    // Held per id while it flies, so a Mark as read pressed on one of them
    // waits for THIS write instead of sending a second +1.
    for (final id in ids) {
      _inflight[id] = write;
    }
    final committed = await write;
    for (final id in ids) {
      if (identical(_inflight[id], write)) _inflight.remove(id);
    }
    if (committed.isNotEmpty) _confirmRead(committed);
  }

  /// A write committed: these passages draw read here, and the reader folds
  /// them into its chunks.
  void _confirmRead(List<String> ids) {
    if (mounted) setState(() => _committed.addAll(ids));
    widget.onChunksRead?.call(ids);
  }

  /// **Mark as read** (5.27.0, ADR-184; reader.md §Reading state). Writes
  /// this one passage's `chunk_read` at once, through the dwell rule's own
  /// write (INV-03b) — an explicit press is not a scroll event, so one id
  /// written at once conforms to batching — and takes the passage out of the
  /// dwell's hands first: its timer cancelled, out of the pending batch,
  /// counted for this mount. A passage whose dwell batch is already in flight
  /// waits for THAT write rather than sending a second +1, and writes itself
  /// only if that one was refused.
  ///
  /// Write before you move: "Marking" and the mark while the write flies, and the passage
  /// turns read only when it commits. A refusal leaves it unread with §14.2
  /// beside the control, and hands it back to the dwell rule.
  Future<void> _markRead(String id) async {
    final riding = _inflight[id];
    _dwellTimers.remove(id)?.cancel();
    _readThisSession.add(id);
    _pendingFlush.remove(id);
    setState(() {
      _marking.add(id);
      _markFailed.remove(id);
    });
    var committed = riding == null ? const <String>[] : await riding;
    if (!committed.contains(id)) {
      committed =
          await FirestoreService.instance.logChunksRead(widget.docId, [id]);
      if (committed.contains(id)) _confirmRead(committed);
    }
    if (!mounted) return;
    setState(() {
      _marking.remove(id);
      if (!committed.contains(id)) {
        _readThisSession.remove(id);
        _markFailed.add(id);
      }
    });
  }

  /// Which passages are marked read, taken from the `chunks` PROP rather than
  /// the local edit copy (which drops counters). It therefore updates live: a
  /// confirmed `chunk_read` batch folds into the reader's state and arrives
  /// here.
  Set<String> get _countedIds => widget.chunks
      .where((c) => c.viewCount > 0)
      .map((c) => c.chunkId)
      .toSet();

  @override
  Widget build(BuildContext context) {
    final ui = ReaderUi(context);
    final visible = _visible;
    // The toolbar and footer show the document's STORED count — the
    // indexer's, canonical (4.108.0, ADR-144) — and the unmeasured dash where
    // none is stored. Never a sum over the passages (web 5228dbe): that is a
    // client deriving its own, by a rule that counts markers and separators.
    final stored = widget.doc.wordCount;
    // Counted as the reference's `counted()` does: "1 passage", "1 word".
    // Both read the raw plural until 4.109.1 ("1 PASSAGES").
    final wordsLabel = stored == null
        ? '— words'
        : '${_grouped(stored)} ${stored == 1 ? 'word' : 'words'}';
    final passagesLabel =
        '${visible.length} ${visible.length == 1 ? 'passage' : 'passages'}';

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ui.intro(
        'Manuscript · the extracted text',
        widget.heldNote ??
        (_editing
            ? 'Edit a passage, split one in two, or merge it with the one above — saving re-embeds the changed passages. Images and tables can be removed but not edited.'
            : "This is the content NoteLetter read out of your source. Switch on editing to correct the text or adjust how it’s split into passages."),
      ),
      // `.panel-bar` — the count as a label, and the edit control: a ghost
      // button at rest, the secondary while editing, so it is never louder
      // than the dock's Save & re-index.
      KitPanelBar(
        lead: Text('$passagesLabel · $wordsLabel',
            style: KitText.label(context, color: ui.subtle)),
        controls: [
          // `.ms-type` — Aa at rest only, as the reference hides it while
          // editing: the editor sets the passage in the sheet's own type.
          if (!_editing) _typeControls(),
          _editing
              ? KitButton.secondary('Done & save',
                  icon: Icons.check,
                  busy: _saving && _savePressed == 'done',
                  onPressed: _saving || widget.held
                      ? null
                      : () {
                          _savePressed = 'done';
                          _save();
                        })
              : KitButton.ghost('Edit text',
                  icon: Icons.edit_outlined,
                  onPressed: widget.held
                      ? null
                      : () => setState(() => _editing = true)),
        ],
      ),
      // ADR-056 obligation 3 — the rejection renders AT THE CONTROL THAT
      // FAILED, as component-kit §14.2's Inline form (ADR-070): the server's
      // message verbatim, no reference id, because this is a value the reader
      // can fix. It used to be a bare Text at the FOOT of the panel, below
      // every passage — and the save affordance is reachable from anywhere in
      // the document, so a reader part way through the text never scrolled to
      // the end to find out why Save had done nothing.
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: KitFailureInline(_error!),
        ),
      const SizedBox(height: 18),
      // `.ms-progress` and `.ms-resume` — at rest only.
      if (!_editing) ...[
        ValueListenableBuilder<double>(
          valueListenable: _progress,
          builder: (context, v, _) => KitProgressRule(value: v),
        ),
        const SizedBox(height: 14),
        if (_resumed != null) ...[
          KitResumeOffer(
            fraction: _resumed!,
            onResume: _resume,
            onDismiss: () => setState(() => _resumed = null),
          ),
          const SizedBox(height: 16),
        ],
      ],
      _sheet(ui, [
      ...List.generate(visible.length, (i) {
        final c = visible[i];
        final realIdx = _chunks.indexOf(c);
        // Counted state comes from the `chunks` PROP, not the local edit copy
        // (which drops counters), so a confirmed chunk_read batch lights the
        // mark up live — and from a write this panel saw commit. Never from a
        // dwell timer that merely fired: the mark said "read" for a write that
        // could still be refused until 5.27.0 (ADR-184 — the passage turns
        // read only when it commits).
        final counted = _isRead(c);

        final body =
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // 2.13.0: chunk-boundary SCAFFOLDING — the passage number, the rule,
            // the per-passage word count and the split/merge affordances — is
            // edit-mode only. Those are how the system chunked the text, not a
            // feature of the source. 4.2.0 amended this for the EXTENT alone,
            // which is why the gutter mark below is outside this gate.
            if (_editing) _chunkHead(ui, visible, i),
            // The passage's shelves (§35, ADR-034; web `ChunkShelves`, drawn
            // in its head): edit mode only, and only for a passage the server
            // knows — a passage split off in this edit has no id to file yet.
            if (_editing && !c.isNew && c.chunkId != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: PassageShelves(
                  key: ValueKey('ms-shelves-${c.chunkId}'),
                  docId: widget.doc.id,
                  chunkId: c.chunkId!,
                  docTagIds: widget.doc.tagIds,
                  autoTagIds: _autoShelves(c.chunkId!),
                  shelves: context.watch<TagsNotifier?>()?.tags ?? const [],
                  tagOverrides: _overrides.containsKey(c.chunkId)
                      ? _overrides[c.chunkId]
                      : _storedOverride(c.chunkId!),
                  onSaved: (next) =>
                      setState(() => _overrides[c.chunkId!] = next),
                ),
              ),
            if (_editing) const SizedBox(height: 13),
            if (_editing && !c.atomic)
              TextField(
                // Found again by a boundary drag, which measures where each
                // of the passage's blocks starts inside it.
                key: _fieldKeys.putIfAbsent(c, GlobalKey.new),
                controller: _controllerFor(realIdx, c),
                readOnly: !_canEdit,
                maxLines: null,
                onChanged: (_) {
                  if (!c.dirty) setState(() => c.dirty = true);
                },
                // The sheet's own reading type: the reference edits the
                // passage IN PLACE (`contentEditable`), so the text does not
                // change face or size when editing starts.
                style: _sheetType(context),
                decoration: const InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                ),
              )
            // An atomic passage while editing: its blocks one by one, so a
            // boundary drag can measure where each begins. Read-only, as
            // before.
            else if (_editing)
              _atomicBlocks(c, ui)
            // The Recipe body swap (4.6.0, ADR-042). It renders INSIDE the
            // passage container rather than instead of it, so the gutter mark,
            // the dwell rule and INV-03b read tracking behave exactly as on any
            // other document — the passages ARE the rendered recipe's chunks.
            //
            // Only at rest and only for a single-chunk document: editing edits
            // the manuscript, which is what `fn_update_content` writes, never
            // the structured field. A multi-chunk recipe falls back to plain
            // HTML, which is still a complete recipe — the chunk html IS the
            // recipe (ADR-042 §3).
            else if (_recipeBody && i == 0)
              KitRecipeBody(
                recipe: widget.doc.recipe!,
                images: _imagesFrom(c.html),
                onSeek: widget.onSeekAudio,
                deepLink: _youtubeAt,
                onOpenLink: widget.onOpenLink,
                onOpenImage: (im) => KitLightbox.show(context,
                    url: im.url, caption: im.caption),
              )
            else
              _rendered(c, ui, dropCap: i == 0),
            if (_editing && c.atomic)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Contains an image or table — remove only.',
                    style: KitText.fine(context, color: ui.muted)),
              ),
            if (_editing && !c.atomic) _splitControl(ui, i),
            // Mark as read's slot — at rest, for EVERY passage, read or not
            // (the recipe body too, which is a passage like any other).
            if (!_editing)
              _readFoot(ui, c, last: i == visible.length - 1),
          ]);

        // The anchor key rides the OUTERMOST element of the passage, so
        // `ensureVisible` scrolls to the passage and not to a span inside it.
        final isAnchor = c.chunkId != null && c.chunkId == _anchorId;
        // The shared-slide anchor is the FIRST passage carrying the mark. One
        // document has at most one, but a chunk that has been split by an edit
        // could carry it twice, and scrolling to a second one is scrolling
        // somewhere the reader did not ask to be.
        final isShared = !isAnchor &&
            _anchorId == null &&
            _sharedChunkId != null &&
            c.chunkId == _sharedChunkId;
        return KeyedSubtree(
          key: isAnchor
              ? _anchorKey
              : isShared
                  ? _sharedKey
                  : null,
          child: VisibilityDetector(
          key: Key('dwell-${c.chunkId ?? 'new-$i'}'),
          onVisibilityChanged: (info) => _onVisibility(c, info.visibleFraction),
          child: Container(
            // `.ms-chunk` — at rest the passages read as ONE continuous
            // document (the paragraph gap and no more); editing opens the
            // seams to 30, because there they are the thing being handled.
            // A passage is never a card of its own: the SHEET is the card
            // (F-43 — this drew a bordered card per passage while editing).
            // At rest the read foot (below) carries the seam: 6 over it, 4
            // under it, as web's `.ms-readfoot` borrows 8 of the last
            // paragraph's 14.
            margin: EdgeInsets.only(
                bottom: i == visible.length - 1
                    ? 0
                    : (_editing ? 30 : AppSpacing.s1)),
            decoration: _editing
                ? null
                // The letter's passage, for 2.6 seconds (4.15.0, ADR-051).
                // `--accent-soft` because it flips with the theme; a raw step
                // would stay put and read as a light wash on the dark page.
                : (isAnchor && _flashing
                    ? BoxDecoration(
                        color: ui.tokens.accentSoft,
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                      )
                    : null),
            // A Stack, not a stretched Row: in a Column the cross axis is
            // unbounded, so `CrossAxisAlignment.stretch` would hand the mark an
            // infinite height and assert. The Stack sizes to the text and the
            // positioned mark fills exactly that — which is the passage's
            // extent, the one measurement the mark exists to report.
            child: _editing
                ? body
                // The gutter is the SHEET's padding (`.ms-mark { left:
                // -26px }`), not a slice of the text column: the mark sits
                // outside the passage, and the passage keeps the measure. Where
                // the padding collapses on a phone the mark tucks in to -14,
                // or it would sit outside the card (F-77 7).
                : Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: MediaQuery.sizeOf(context).width <= 680
                            ? -14
                            : -26,
                        top: 4,
                        bottom: 4,
                        width: 4,
                        child: PassageMark(counted: counted, ui: ui),
                      ),
                      body,
                    ],
                  ),
          ),
          ),
        );
      }),
      ]),
      // `.ms-foot` — the counts again under the sheet, and whether what is on
      // it is what is saved.
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Wrap(spacing: 16, children: [
          Text(passagesLabel, style: _foot(context)),
          Text('·', style: _foot(context)),
          Text(wordsLabel, style: _foot(context)),
          _dirty
              ? Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                          color: ui.primary, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text('unsaved edits',
                      style: _foot(context, color: ui.tokens.accentText)),
                ])
              : Text('saved', style: _foot(context)),
        ]),
      ),
      if (_dirty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          // A Wrap, not a Row: on a phone the sentence and the two buttons
          // do not fit one line, and the Row overflowed by 105 the first time
          // a phone held unsaved edits on a device (F-142's batch). The
          // buttons keep the trailing edge while they fit beside it.
          //
          // `.edit-dock` — a raised slab with an edge and shadow 3, 9 round
          // its controls and 20 before its words.
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 9, 9, 9),
            decoration: BoxDecoration(
              color: ui.surface,
              borderRadius: AppRadius.pillR(54),
              border: Border.all(color: ui.border),
              boxShadow: AppShadows.s3,
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 14,
              runSpacing: 10,
              children: [
            Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Text('Text edited',
                  style: KitText.ui(context, height: 19.5, color: ui.fg)),
              Text(
                  widget.heldNote ??
                      (widget.newText
                          ? 'This source was read again. Discard your edits '
                              'to load the new text.'
                          : 'saving re-embeds changed passages'),
                  style: KitText.fine(context, color: ui.subtle)),
            ]),
            Row(mainAxisSize: MainAxisSize.min, children: [
            KitButton.ghost('Discard',
              icon: Icons.undo,
              onPressed: _saving ? null : _discard,
            ),
            const SizedBox(width: 8),
            KitButton.primary('Save & re-index',
              icon: Icons.check,
              busy: _saving && _savePressed == 'dock',
              onPressed: _saving || widget.held
                  ? null
                  : () {
                      _savePressed = 'dock';
                      _save();
                    },
            ),
            ]),
          ]),
          ),
        ),
    ]);
  }

  /// The RESTING (non-editing) render.
  ///
  /// It annotates extraction markers (§17, ADR-089); edit mode deliberately
  /// does not — an annotation in front of the cursor is one `fn_update_content`
  /// away from being stored, which is the one way a display rule becomes a data
  /// change. Sanitize first, annotate second: the spans this adds carry a
  /// `class`, which the chunk vocabulary lists under *Never*.
  ///
  /// Without this, a marker reached the reader as body copy in the reading
  /// serif — the author's voice saying what the extractor found.
  /// Turn the backend's `data-shared` into a class flutter_html can select
  /// (4.58.0, ADR-095).
  ///
  /// The attribute is the contract; the class is this client's rendering of
  /// it, added at DISPLAY time exactly as `markSanitizedHtml` adds its marker
  /// spans — nothing here changes anything stored, and `class` stays on the
  /// chunk vocabulary's *Never* list for anything written back. Edit mode does
  /// not annotate at all, for the same reason markers do not: an annotation in
  /// front of the cursor is one `fn_update_content` away from being stored.
  ///
  /// Parsed rather than regexed: the attribute appears as `data-shared=""`
  /// after the server's sanitizer and as a bare `data-shared` from the
  /// extractor, and a pattern that has to know which is a pattern that will
  /// eventually meet the other one.
  static String _markShared(String html) {
    if (!html.contains('data-shared')) return html;
    final frag = html_parser.parseFragment(html);
    for (final el in frag.querySelectorAll('[data-shared]')) {
      final existing = el.attributes['class'];
      el.attributes['class'] =
          existing == null || existing.isEmpty ? 'x-shared' : '$existing x-shared';
    }
    return frag.outerHtml;
  }

  /// A distilled document renders the §5.4 body rather than passage cards.
  bool get _recipeBody =>
      widget.doc.recipe != null &&
      !_editing &&
      _chunks.where((c) => !c.deleted).length == 1;

  /// The manuscript's own images, by `data-nl-image-id` — read out of the chunk
  /// HTML exactly as the reference does, because `images[]` stores Storage
  /// object PATHS, which do not render, while the `<img>` here carries a URL
  /// that does.
  List<RecipeImage> _imagesFrom(String html) {
    final frag = html_parser.parseFragment(html);
    return [
      for (final el in frag.querySelectorAll('img[data-nl-image-id]'))
        if ((el.attributes['src'] ?? '').isNotEmpty)
          RecipeImage(
            id: el.attributes['data-nl-image-id']!,
            url: el.attributes['src']!,
            caption: el.attributes['alt'] ?? '',
          ),
    ];
  }

  /// §Step jump branch 2 — a `source_url` on a platform that takes a time
  /// parameter. YouTube is the only one, and it is checked by HOST rather than
  /// by substring: a URL that merely mentions youtube.com is not one.
  String? _youtubeAt(double start) {
    final raw = widget.doc.sourceUrl;
    if (raw == null || raw.isEmpty) return null;
    final u = Uri.tryParse(raw);
    final host = u?.host.toLowerCase() ?? '';
    final youtube = host == 'youtu.be' ||
        host == 'youtube.com' ||
        host.endsWith('.youtube.com');
    if (u == null || !youtube) return null;
    return u.replace(queryParameters: {
      ...u.queryParameters,
      't': '${start.round()}s',
    }).toString();
  }

  /// The sheet's reading type — `.ms-sheet`'s `--ms-family` / `--ms-size` /
  /// `--ms-leading` defaults: the reading serif at 19 on 1.68. F-43: the
  /// resting render set no family at all, so the manuscript — the author's
  /// own words, the one place the reading serif matters most — drew in the
  /// UI sans at 16, and the editor in a third size.
  ///
  /// The reader's own size, leading and face replace the defaults when chosen
  /// (Aa, F-74 — web `useReaderPrefs` `--ms-*`); Medium · Serif is the above.
  static TextStyle _sheetType(BuildContext context) {
    final p = ReaderPrefs.current.value;
    return KitText.bodyReading(context,
        fontSize: p.px, height: p.px * p.leading, sans: p.sans);
  }

  /// Aa's panel (`TypeControls`): Text size · Typeface · Line width · Reading
  /// stats, each a row of the reference's own labels. The stats toggle is the
  /// reader's breakdown opt-in — its only door, as on web (F-77 (2)).
  Widget _typeControls() {
    final p = ReaderPrefs.current.value;
    int at<T>(List<T> table, bool Function(T) hit) =>
        math.max(0, table.indexWhere(hit));
    return KitTypeControls(groups: [
      KitTypeGroup(
        label: 'Text size',
        options: [for (final s in ReaderPrefs.sizes) s.$2],
        selected: at(ReaderPrefs.sizes, (s) => s.$1 == p.size),
        onChanged: (i) =>
            ReaderPrefs.set(p.copyWith(size: ReaderPrefs.sizes[i].$1)),
      ),
      KitTypeGroup(
        label: 'Typeface',
        options: [for (final f in ReaderPrefs.faces) f.$2],
        selected: at(ReaderPrefs.faces, (f) => f.$1 == p.face),
        onChanged: (i) =>
            ReaderPrefs.set(p.copyWith(face: ReaderPrefs.faces[i].$1)),
      ),
      KitTypeGroup(
        label: 'Line width',
        options: [for (final m in ReaderPrefs.measures) m.$2],
        selected: at(ReaderPrefs.measures, (m) => m.$1 == p.measure),
        onChanged: (i) =>
            ReaderPrefs.set(p.copyWith(measure: ReaderPrefs.measures[i].$1)),
      ),
      KitTypeGroup(
        label: 'Reading stats',
        options: const ['Hidden', 'Shown'],
        selected: p.stats ? 1 : 0,
        onChanged: (i) => ReaderPrefs.set(p.copyWith(stats: i == 1)),
      ),
    ]);
  }

  static TextStyle _foot(BuildContext context, {Color? color}) =>
      KitText.count(context, color: color, height: 24 / 12);

  /// `toLocaleString()` for a count: thousands grouped with commas.
  static String _grouped(int n) => n.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

  /// `.ms-sheet` — the manuscript is one card, `--shadow-1` at rest; editing
  /// rings it in the accent (`--shadow-2` plus a 4px `--accent-soft` halo)
  /// and pins the `.ms-editbadge` to its top-right corner. 52/60 padding,
  /// 30/24 on a phone, whose top opens to 62 under the badge.
  Widget _sheet(ReaderUi ui, List<Widget> chunks) {
    final t = ui.tokens;
    final narrow = MediaQuery.sizeOf(context).width <= 680;
    return Stack(children: [
      AnimatedContainer(
        duration: AppMotion.durBase,
        width: double.infinity,
        // On a phone the badge stands over the text while it is edited.
        padding: narrow
            ? EdgeInsets.fromLTRB(24, _editing ? 62 : 30, 24, 30)
            : const EdgeInsets.symmetric(horizontal: 60, vertical: 52),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: AppRadius.mdR,
          border: Border.all(color: _editing ? t.accent : t.border),
          boxShadow: _editing
              ? [
                  ...AppShadows.s2,
                  BoxShadow(color: t.accentSoft, spreadRadius: 4),
                ]
              : AppShadows.s1,
        ),
        // `.ms-body { max-width: var(--ms-measure) }` — the reader's line
        // width, which a phone's sheet never reaches.
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            key: _sheetKey,
            constraints: BoxConstraints(
                maxWidth: ReaderPrefs.current.value.measureWidth),
            // `.ms-dropline` is laid OVER the passages, never inserted into
            // them: nothing moves while a boundary is dragged except the line.
            child: Stack(clipBehavior: Clip.none, children: [
              Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: chunks),
              if (_drag != null)
                ValueListenableBuilder<double?>(
                  valueListenable: _dropY,
                  builder: (context, y, _) => y == null
                      ? const SizedBox.shrink()
                      : Positioned(
                          key: const ValueKey('ms-dropline'),
                          top: y,
                          left: 0,
                          right: 0,
                          child: _dropLine(t),
                        ),
                ),
            ]),
          ),
        ),
      ),
      if (_editing)
        Positioned(
          top: 14,
          right: 16,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: t.accentChipBg,
              borderRadius: AppRadius.pillR(20),
              border: Border.all(color: t.accentChipBorder),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              KitIcon(Icons.edit_outlined, size: 12, color: t.accentText),
              const SizedBox(width: 6),
              Text('Editing',
                  style: KitText.labelSmall(context, color: t.accentText)),
            ]),
          ),
        ),
    ]);
  }

  /// `.ms-chunk-head` — the boundary grip (every passage after the first),
  /// the passage number in an accent chip, a rule to the controls, the word
  /// count, then Merge up and the remove control.
  ///
  /// One row while it fits. Where it does not — a phone, with the grip, the
  /// EDITED mark and Merge up all present — it wraps, as web's head does
  /// under 720 (`.ms-chunk-head { flex-wrap: wrap; row-gap: 8px }`); the
  /// rule, which only fills what a row leaves over, goes. A Row there drew
  /// past the sheet's edge.
  Widget _chunkHead(ReaderUi ui, List<_EditChunk> visible, int i) {
    final t = ui.tokens;
    final c = visible[i];
    final dragging = _drag != null && identical(_drag!.b, c);
    final number = '№ ${(i + 1).toString().padLeft(2, '0')}';
    final numberStyle = KitText.count(context, color: dragging ? t.accentFg : t.accentText);
    final words = '~${_words(c)} words';
    final wordsStyle = KitText.count(context, color: t.fgMuted);
    final editedStyle = KitText.labelSmall(context, color: Tokens.of(context).fgSubtle);
    final mergeStyle =
        KitText.labelSmall(context, color: t.fgMuted);
    final canMerge = i > 0 && !c.atomic && !visible[i - 1].atomic;

    final grip = i > 0
        ? _BoundaryGrip(
            // `ms-grip-<n>`: n is the passage it moves, as its name says.
            key: ValueKey('ms-grip-${i + 1}'),
            label: 'Move where passage ${i + 1} begins',
            dragging: dragging,
            onStart: () => _startDrag(c),
            onMove: (y) {
              final d = _drag;
              if (d == null) return;
              d.pointerY = y;
              _retarget(d);
            },
            onEnd: _endDrag,
            onStep: (dir) => _stepBoundary(c, dir),
          )
        : null;
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: dragging ? t.accent : t.accentChipBg,
        borderRadius: AppRadius.xsR,
        border: Border.all(color: dragging ? t.accent : t.accentChipBorder),
      ),
      child: Text(number, style: numberStyle),
    );
    // `.ms-sheet.editing .ms-chunk-words`, at --fg-muted. Shown only while
    // editing, so always the muted step.
    final wordsLabel = Text(words, style: wordsStyle);
    // reader.md §Sections asks for the `user_edited` badge; the reference
    // draws none in the manuscript. This client keeps the spec's, said in
    // the head's own voice rather than as a pill of its own.
    final edited = c.userEdited ? Text('Edited', style: editedStyle) : null;
    final merge = canMerge ? _mergeControl(t, i, mergeStyle) : null;
    final remove = IconButton(
      tooltip: 'Remove passage',
      visualDensity: VisualDensity.compact,
      onPressed: visible.length <= 1 || !_canEdit ? null : () => _remove(i),
      icon: KitIcon(Icons.delete_outline, size: 14, color: ui.criticalText),
    );

    return LayoutBuilder(builder: (context, box) {
      final scaler = MediaQuery.textScalerOf(context);
      double w(String text, TextStyle style) {
        final tp = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout();
        final width = tp.width;
        tp.dispose();
        return width;
      }

      // Every part's own width, the rule at nothing: what one row needs.
      final need = (grip == null ? 0 : _BoundaryGrip.size + 8) +
          w(number, numberStyle) + 18 +
          24 +
          w(words, wordsStyle) +
          (edited == null ? 0 : 12 + w('Edited', editedStyle)) +
          (merge == null ? 0 : 12 + 35 + w('Merge up', mergeStyle)) +
          40;
      if (box.maxWidth.isFinite && need > box.maxWidth) {
        return Wrap(
          spacing: 12,
          runSpacing: AppSpacing.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (grip != null) ...[grip, const SizedBox(width: 8)],
              chip,
            ]),
            wordsLabel,
            if (edited != null) edited,
            if (merge != null) merge,
            remove,
          ],
        );
      }
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 24),
        child: Row(children: [
          if (grip != null) ...[grip, const SizedBox(width: 8)],
          chip,
          const SizedBox(width: 12),
          Expanded(child: Container(height: 1, color: t.rule)),
          const SizedBox(width: 12),
          wordsLabel,
          if (edited != null) ...[const SizedBox(width: 12), edited],
          if (merge != null) ...[const SizedBox(width: 12), merge],
          remove,
        ]),
      );
    });
  }

  /// `.ms-merge` — a small control on `--surface-sunken`.
  Widget _mergeControl(Tokens t, int i, TextStyle style) => Material(
        color: t.surfaceSunken,
        shape: RoundedRectangleBorder(
            borderRadius: AppRadius.xsR, side: BorderSide(color: t.border)),
        child: InkWell(
          borderRadius: AppRadius.xsR,
          onTap: _canEdit ? () => _mergeUp(i) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              KitIcon(Icons.vertical_align_top, size: 12, color: t.fgMuted),
              const SizedBox(width: 5),
              Text('Merge up', style: style),
            ]),
          ),
        ),
      );

  /// `.ms-split` — a dashed rule either side of the label. The reference
  /// reveals the label on hover; a finger has no hover, so here it is always
  /// there, at `--fg-subtle` (the same reason §16's anchor opens on tap).
  Widget _splitControl(ReaderUi ui, int i) {
    final t = ui.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 16),
      // §49's ghost face (F-227): the rule's ends touch the control's sides,
      // so its box reaches 8 past them while it is up, the rule staying put.
      child: KitDTap(
        lift: KitLiftFace.ghost,
        liftRadius: AppRadius.xsR,
        liftRoom: 8,
        label: 'Split here',
        onTap: () => _splitAt(i),
        builder: (context, hover, focus) => Row(children: [
          Expanded(child: ui.dashedRule()),
          const SizedBox(width: 10),
          KitIcon(Icons.content_cut, size: 12, color: t.fgSubtle),
          const SizedBox(width: 5),
          Text('Split here',
              style: KitText.labelSmall(context, color: Tokens.of(context).fgSubtle)),
          const SizedBox(width: 10),
          Expanded(child: ui.dashedRule()),
        ]),
      ),
    );
  }

  /// [dropCap] — this is the first passage, whose first paragraph opens with
  /// the drop cap (`.ms-chunk:first-child … p:first-child::first-letter`). The
  /// foot of the passage before any other keeps 4 under it.
  Widget _rendered(_EditChunk c, ReaderUi ui, {bool dropCap = false}) {
    // A Notion page link whose page is in the library opens it here
    // (ADR-212): drawn only, so an edit shows, and a save stores, Notion's
    // address — `c.html` is never touched.
    final html = rewriteNotionLinks(
        _markShared(markSanitizedHtml(c.html.trim())), _notionLinks);
    final type = _sheetType(context);
    if (html.isEmpty) {
      final (lead, rest) = dropCap ? _plainLead(c.text) : (null, c.text);
      if (lead == null) return KitMarkedText(c.text, style: type);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        KitDropCap(lead, style: type),
        if (rest.isNotEmpty) ...[
          const SizedBox(height: 14),
          KitMarkedText(rest, style: type),
        ],
      ]);
    }
    final (lead, rest) = dropCap ? _htmlLead(html) : (null, html);
    if (lead == null) {
      return _html(_edgesFlush(rest, over: dropCap ? 0 : 4), ui);
    }
    final body = _html(_edgesFlush(rest, over: 14, opens: false), ui);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      KitDropCap(lead, style: type),
      if (rest.trim().isNotEmpty) ...[
        const SizedBox(height: 14),
        body,
      ],
    ]);
  }

  Widget _html(String html, ReaderUi ui) {
    final p = ReaderPrefs.current.value;
    final t = ui.tokens;
    Marker mark({required bool ring}) => kitListMark(
        fontSize: p.px, line: p.px * p.leading, serif: !p.sans, ring: ring);
    final blocks = kitManuscriptBlocks(
      context,
      size: p.px,
      altStyle: _sheetType(context),
      onOpen: (url, alt) => KitLightbox.show(context, url: url, caption: alt),
    );
    return AppTheme.htmlSerif(t, child: Html(
      data: html,
      // Only while reading: editing is not reading, and nothing at rest
      // here is a field the reader could be typing into.
      onLinkTap: _editing ? null : _onLinkTap,
      extensions: [...AppTheme.htmlExtensions, ...blocks],
      style: _tableAt15({
        ...AppTheme.htmlStyles(
          t,
          body: Style(
            margin: Margins.zero,
            fontFamily: p.sans ? AppTheme.fontSans : AppTheme.fontSerif,
            // The UI sans is bundled at fixed weights: asked for the serif's
            // 430 it would answer with its Medium.
            fontWeight: p.sans ? FontWeight.w400 : null,
            fontSize: FontSize(p.px),
            // `LineHeight(n)`, never `LineHeight.number(n)`: flutter_html
            // stores `.number`, `.em` and `.rem` as n × 1.2, so 1.68 drew
            // 2.02 and every passage ran a fifth looser than web's (F-224).
            lineHeight: LineHeight(p.leading),
            color: ui.fg,
          ),
        ),
        // `.ms-body p, li, blockquote { margin: 0 0 14px }`, `li` 6, a list
        // 26 in. A block that names its bottom padding, none here, lets its
        // last child's margin meet its own, and the larger is kept.
        for (final (tag, under, inset) in const [
          ('p', 14.0, 0.0),
          ('ul', 14.0, 26.0),
          ('ol', 14.0, 26.0),
          ('li', 6.0, 0.0),
        ])
          tag: Style(
            margin: Margins.only(top: 0, bottom: under),
            padding: HtmlPaddings.only(inlineStart: inset, bottom: 0),
          ),
        // The author's own quotation: italic, a step quieter, 14 in from an
        // edge of 3.
        'blockquote': Style(
          margin: Margins.only(top: 0, bottom: 14),
          padding: HtmlPaddings.only(left: 14, bottom: 0),
          border: Border(left: BorderSide(color: t.accentChipBorder, width: 3)),
          color: t.fgMuted,
          fontStyle: FontStyle.italic,
        ),
        // A list's marks: a disc, and a ring for a list inside a list.
        'ul > li': Style(marker: mark(ring: false)),
        'ul ul > li': Style(marker: mark(ring: true)),
        'ol ul > li': Style(marker: mark(ring: true)),
        // `.ms-body img, figure { margin: 6px 0 14px }`, the picture inside a
        // figure with none of its own and its line 8 under it.
        for (final tag in const ['img', 'figure', 'pre'])
          tag: Style(
            margin: Margins.only(top: 6, bottom: 14),
            padding: HtmlPaddings.only(bottom: 0),
            display: Display.block,
          ),
        'figure img': Style(margin: Margins.zero),
        'figcaption': Style(
          margin: Margins.only(top: 8, bottom: 0),
          fontFamily: AppTheme.fontSans,
          fontWeight: FontWeight.w400,
          fontSize: FontSize(12.5),
          color: t.fgSubtle,
          display: Display.block,
        ),
        'code': Style(
          fontFamily: AppTheme.fontMono,
          fontWeight: FontWeight.w400,
          // In px: flutter_html applies an em to a tag inside a tag twice.
          fontSize: FontSize(p.px * .9),
        ),
        // A link keeps the color of the words it stands in, and the kit's
        // underline says it is one.
        'a': Style(
          color: ui.fg,
          textDecoration: TextDecoration.underline,
          textDecorationColor: t.linkDecor,
        ),
        'blockquote a': Style(color: t.fgMuted),
        // `.ms-body h1 … h4`: an author's own headings. The package's h1 is
        // twice the text around it.
        for (final (tag, size) in const [
          ('h1', 26.0),
          ('h2', 23.0),
          ('h3', 20.0),
          ('h4', 19.0),
        ])
          tag: AppTheme.htmlHeading(t, size, top: 22, bottom: 12),
        // The passage's edges ([_edgesFlush]). `Margins.only` sets a side it
        // is not given to 0, so an edge names both.
        for (final m in {
          for (final m in _edge.allMatches(html)) m[0]!: m,
        }.values)
          '.${m[0]}': Style(
            margin: Margins.only(
                top: double.parse(m[1]!), bottom: double.parse(m[2]!)),
          ),
      }),
    ));
  }

  /// A manuscript link, tapped while reading. One the lookup redrew into the
  /// Reader ([notionDocAttribute], ADR-212) opens that source here; any other
  /// `http(s)` address opens outside the app (the reference's `target=
  /// "_blank"`), Notion's own address included when its page did not resolve.
  /// flutter_html draws a link as a text span, not an anchor, so there is no
  /// modified-tap path to hand to a browser (web's `isPlainClick`).
  void _onLinkTap(
      String? url, Map<String, String> attributes, dom.Element? element) {
    final into = attributes[notionDocAttribute];
    if (into != null && into.isNotEmpty && widget.onOpenSource != null) {
      widget.onOpenSource!(into);
      return;
    }
    if (url == null) return;
    final scheme = Uri.tryParse(url)?.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return;
    widget.onOpenLink?.call(url);
  }

  /// The first block of a passage's html when it is a `<p>` of plain text —
  /// the paragraph the drop cap opens — and the html after it. A first block
  /// that is not a paragraph (a heading, a figure) takes no cap, as
  /// `p:first-child` matches none; one carrying inline markup (a link, an
  /// emphasis, a marker) keeps it and draws without a cap rather than lose it.
  static (String?, String) _htmlLead(String html) {
    final frag = html_parser.parseFragment(html);
    final first = frag.nodes.where((n) =>
        n.nodeType != 3 || (n.text ?? '').trim().isNotEmpty).firstOrNull;
    if (first is! dom.Element || first.localName != 'p') return (null, html);
    if (first.children.isNotEmpty) return (null, html);
    final text = first.text.trim();
    if (text.isEmpty) return (null, html);
    first.remove();
    return (text, frag.outerHtml);
  }

  /// What a block of the manuscript keeps above and under it (`.ms-body`).
  static (double, double) _room(dom.Element block) => switch (
          block.classes.contains('x-mark-aside') ? 'aside' : block.localName) {
        'h1' || 'h2' || 'h3' || 'h4' => (22, 12),
        'img' || 'figure' || 'pre' || 'table' => (6, 14),
        'hr' => (18, 18),
        'aside' => (10, 10),
        'li' => (0, 6),
        'p' || 'ul' || 'ol' || 'blockquote' => (0, 14),
        _ => (0, 0),
      };

  /// What the last block of [html] keeps under it.
  static double _roomUnder(String html) {
    final blocks = html_parser.parseFragment(html).children;
    return blocks.isEmpty ? 0 : _room(blocks.last).$2;
  }

  /// The class of a block that keeps so much above it and so much under it.
  static final _edge = RegExp(r'ms-edge-(\d+)-(\d+)');

  /// The room at a passage's edges. A browser takes the larger of two margins
  /// that meet, so its first block keeps only what the [over] pixels already
  /// above it do not give (the foot of the passage before, the drop cap's
  /// paragraph, the head while editing), and a heading that [opens] the
  /// passage keeps none (`.ms-body > h1:first-child`, h2 and h3 too). Its last
  /// block keeps none under it (`.ms-body > :last-child`), and in a list or a
  /// quotation nor does the last item in it, so the foot sits 6 below the last
  /// line. An atomic passage being edited draws a block at a time, so only its
  /// [last] is the passage's.
  static String _edgesFlush(String html,
      {double over = 0, bool opens = true, bool last = true}) {
    final frag = html_parser.parseFragment(html);
    final blocks = frag.children;
    if (blocks.isEmpty) return html;
    void keep(dom.Element block, double top, double bottom) => block.classes
        .add('ms-edge-${top.round()}-${bottom.round()}');
    final first = blocks.first, end = blocks.last;
    final heading =
        opens && const {'h1', 'h2', 'h3'}.contains(first.localName);
    keep(
      first,
      heading ? 0 : math.max(0, _room(first).$1 - over),
      last && identical(first, end) ? 0 : _room(first).$2,
    );
    if (last) {
      if (!identical(first, end)) keep(end, _room(end).$1, 0);
      var held = end;
      const holds = {'ul', 'ol', 'li', 'blockquote'};
      while (holds.contains(held.localName) && held.children.isNotEmpty) {
        held = held.children.last;
        keep(held, _room(held).$1, 0);
      }
    }
    return frag.outerHtml;
  }

  /// The plain-text form, when it carries no marker. The reference renders
  /// it as ONE paragraph (`<p>${text}</p>`, white space collapsed), so the
  /// whole of it is the paragraph the cap opens.
  static (String?, String) _plainLead(String text) {
    final t = KitMarkedText.collapse(text).trim();
    if (t.isEmpty || t.contains('[')) return (null, text);
    return (t, '');
  }

  /// `.ms-body table { font-size: 15px }` — a table is read as data, a size
  /// under the page's 19, which it inherited (F-77 7).
  static Map<String, Style> _tableAt15(Map<String, Style> styles) => {
        ...styles,
        'table': (styles['table'] ?? Style()).merge(Style(fontSize: FontSize(15))),
      };
}

/// A boundary drag in progress: the two passages, the cuts on offer, where
/// the boundary started and where the line now is.
class _Drag {
  final _EditChunk a;
  final _EditChunk b;
  final List<int> cuts;
  final int origin;
  int target;
  double? pointerY;
  Timer? ticker;

  _Drag({
    required this.a,
    required this.b,
    required this.cuts,
    required this.origin,
  }) : target = origin;
}

/// `.ms-grip` — the 22px handle at the start of an editing head, before the
/// passage number, on every passage after the first. A button named for the
/// passage it moves ("Move where passage {n} begins"); it takes the vertical
/// drag, so the page does not scroll under it, and Up/Down when focused.
class _BoundaryGrip extends StatefulWidget {
  static const double size = 22;

  final String label;
  final bool dragging;
  final VoidCallback onStart;
  final ValueChanged<double> onMove;
  final ValueChanged<bool> onEnd;
  final ValueChanged<int> onStep;

  const _BoundaryGrip({
    super.key,
    required this.label,
    required this.dragging,
    required this.onStart,
    required this.onMove,
    required this.onEnd,
    required this.onStep,
  });

  @override
  State<_BoundaryGrip> createState() => _BoundaryGripState();
}

class _BoundaryGripState extends State<_BoundaryGrip> {
  final FocusNode _focus = FocusNode(debugLabel: 'ms-grip');
  bool _hover = false;
  bool _cancelled = false;
  bool _focused = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final dir = e.logicalKey == LogicalKeyboardKey.arrowUp
        ? -1
        : (e.logicalKey == LogicalKeyboardKey.arrowDown ? 1 : 0);
    if (dir == 0) return KeyEventResult.ignored;
    widget.onStep(dir);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final ring = _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final lit = _hover || ring || widget.dragging;
    return Semantics(
      button: true,
      label: widget.label,
      child: Focus(
        focusNode: _focus,
        onKeyEvent: _onKey,
        onFocusChange: (f) => setState(() => _focused = f),
        child: MouseRegion(
          cursor: widget.dragging
              ? SystemMouseCursors.grabbing
              : SystemMouseCursors.grab,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          // A pointer CANCELLED after the drag was accepted reaches a drag
          // recognizer as an END, not a cancel — and §Moving a passage
          // boundary says a cancelled pointer changes nothing. The Listener
          // hears the cancel first (it is deeper in the hit path than the
          // gesture arena's router), so the end that follows applies nothing.
          child: Listener(
            onPointerDown: (_) => _cancelled = false,
            onPointerCancel: (_) => _cancelled = true,
            child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onVerticalDragStart: (_) => widget.onStart(),
            onVerticalDragUpdate: (d) => widget.onMove(d.globalPosition.dy),
            onVerticalDragEnd: (_) => widget.onEnd(!_cancelled),
            onVerticalDragCancel: () => widget.onEnd(false),
            child: Container(
              width: _BoundaryGrip.size,
              height: _BoundaryGrip.size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: lit ? t.hover : null,
                borderRadius: AppRadius.xsR,
                border: ring ? Border.all(color: t.accent, width: 2) : null,
              ),
              child: KitIcon(Icons.drag_indicator,
                  size: 15, color: lit ? t.fgMuted : t.fgSubtle),
            ),
          ),
          ),
        ),
      ),
    );
  }
}
