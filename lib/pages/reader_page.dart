import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher_string.dart';

import '../shared/reader_origin.dart';
import '../shared/shelf_pick.dart' show ShelvesRead, shelvesReadLine;
import '../shared/source_host.dart';
import '../shared/stalled.dart' show stalledMessage;
import '../models/chunk.dart';
import '../models/document.dart';
import '../models/tag.dart';
import '../services/firestore_service.dart';
import '../shared/extraction_markers.dart';
import '../state/documents_notifier.dart';
import '../state/tags_notifier.dart';
import 'reader/notes_panel.dart';
import 'reader/content_form_action.dart';
import 'reader/delete_source.dart';
import 'reader/echoes_panel.dart';
import 'reader/history_panel.dart';
import 'reader/listen_panel.dart';
import 'reader/manuscript_panel.dart';
import 'reader/original_panel.dart';
import 'reader/reader_prefs.dart';
import 'reader/reader_ui.dart';
import 'reader/reading_cost.dart';
import 'reader/reprocess_action.dart';
import 'reader/source_freshness.dart';
import 'reader/source_priority.dart';
import 'reader/speed_read_panel.dart';
import 'reader/summary_panel.dart';
import 'tags/shelf_sheet.dart';
import '../services/api.dart';
import '../services/api_service.dart';
import '../widgets/app_layout.dart';
import '../widgets/app_toast.dart';
import 'study/program_editor.dart' show StudySeed, studyThisOffered;
import '../widgets/kit/kit.dart';
import '../widgets/sidebar.dart' show shellAiOn, shellAiUnread;
import '../services/analytics.dart';
import '../services/error_text.dart';
import '../services/now_playing.dart';

/// The source page (the Reader) — one-shot doc + chunks (`chunk_index` asc),
/// fires `logReadEvent` on open (INV-03). See `screens/reader.md`.
///
/// **One document on one scroll** (4.64.0, ADR-100). Summary · Manuscript ·
/// Echoes · Speed read · Listen · Original · History are all present and
/// reached by scrolling, in that order — which is normative, because the
/// Contents' positions mean nothing across clients otherwise. Echoes joined
/// third at 5.83.0 (ADR-255). The others were six TABS until
/// 4.64.0, and the manuscript — which `?p=` and `[data-shared]` scroll into —
/// was not mounted on a cold open, so neither jump had ever fired from a link.
///
/// **Direction D** (`screens/reader.md` §Composition; web `ReaderHybrid` +
/// `SecD` in `pages/ReaderView.jsx`): the D frame ([KitDPage]) — the masthead
/// (a crumb whose back control names the screen the Reader was opened FROM,
/// §The way back, then the folio; the title; the byline and the freshness
/// notice in the standfirst's place), the one toolbar (*Add to letter*, short
/// *To letter*), the sheet *In this volume* (the identity block, Contents,
/// Shelves, Priority, the catalog card, Finish, Also) — on a
/// phone the running head, with its reading-progress rule — and the seven
/// sections in the column, each under its §31 head, mounting on approach.
/// Until D this was a Reading frame under a §2.1 chapter opening with the
/// actions, shelves, priority and stat rows above a sticky §19 rail.
///
/// It is routed OUTSIDE the rail-and-pane shell (its unsaved-edit guard hangs
/// on its own route) and wraps itself in [AppLayout], so it stands inside the
/// shell's chrome at every width, as web's does; INV-22's footer is composed
/// by `SupportShell` above both and ends the primary scroll.
class ReaderPage extends StatefulWidget {
  final String docId;

  /// `?p={chunkId}` — the passage the link pointed at (INV-21). The manuscript
  /// is mounted on open (ADR-100), so this scrolls the one scroll to it.
  final String? passageId;

  /// `?from={path}` — the screen this Reader was opened from (ADR-101). Null
  /// on a cold open: a newsletter link, a notification, a shared URL.
  final String? from;

  const ReaderPage({super.key, required this.docId, this.passageId, this.from});

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

/// The seven sections, in the order `screens/reader.md` §Continuous scroll
/// makes normative, with the label each one's §31 head and Contents row read.
/// Echoes (5.83.0, ADR-255) follows the text it answers: a reader who has just
/// finished it is the one who asks what else says it. Its Contents row names
/// the section only — a count there would be a figure drawn before its read
/// had answered.
const List<(String, String)> readerSections = [
  ('summary', 'Summary'),
  ('manuscript', 'Manuscript'),
  ('echoes', 'Echoes'),
  ('speedread', 'Speed read'),
  ('listen', 'Listen'),
  ('original', 'Original'),
  ('history', 'History'),
];

/// Rendered on open, never deferred: the summary because it is the top of the
/// page, and the manuscript because `?p=` (ADR-051) and `[data-shared]`
/// (ADR-095) scroll to elements inside it. The five below mount on approach —
/// Echoes among them, so opening the reader costs no `fn_find_echoes` call.
const List<String> _eager = ['summary', 'manuscript', 'notes'];

/// A Notes volume (5.105.0, ADR-297; reader.md §A Notes volume) has no
/// summary, no manuscript to edit and no original to open: its Notes stand
/// first, where the Manuscript would, and the sections that read any
/// passages follow.
const List<(String, String)> notesSections = [
  ('notes', 'Notes'),
  ('echoes', 'Echoes'),
  ('speedread', 'Speed read'),
  ('listen', 'Listen'),
  ('history', 'History'),
];

/// The section list a document HAS: a Notes volume's, or the reader's with
/// the Summary only while generative AI is on.
List<String> readerSectionIds(Document doc, {bool aiOn = true}) =>
    doc.type == 'notes'
        ? [for (final (id, _) in notesSections) id]
        : [
            for (final (id, _) in readerSections)
              if (aiOn || id != 'summary') id,
          ];

/// The sheet's Contents: one row per section this source HAS (kit §29) — the
/// Summary is absent while generative AI is off (5.29.0, ADR-186, INV-34),
/// and the Manuscript is then § I. *Original* carries the document's kind as
/// its count (`PDF`, `NOTE` — §6.4.1's word, never the raw `type`: an image
/// set's row read "IMAGE_SET" once, web 938a2f4). The section list and this
/// one are the same list, read once: a section Contents never names is a
/// section that disappears with no error (the `KIND_ORDER` shape).
@visibleForTesting
List<KitContentsItem> readerContentsItems(Document doc, {bool aiOn = true}) => [
  for (final (id, label) in doc.type == 'notes' ? notesSections : readerSections)
    if (doc.type == 'notes' || aiOn || id != 'summary')
      KitContentsItem(
        id,
        label,
        count: id == 'original' ? kitKindLabel(doc.type) : null,
      ),
];

/// `toLocaleString()` — 1,234.
String _grouped(int n) =>
    '$n'.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

/// A Notes volume's catalogue card (ADR-297): its notes' figures — no
/// reading coverage, since its entries are the reader's own and nothing marks
/// one read.
@visibleForTesting
List<KitFigureRow> notesLedger(Document doc, List<Chunk> chunks) => [
      KitFigureRow('Notes', '${chunks.length}'),
      KitFigureRow('Words',
          doc.wordCount == null ? '—' : _grouped(doc.wordCount!)),
      KitFigureRow(
          'First',
          chunks.isEmpty || chunks.first.createdAt == null
              ? '—'
              : readerDate(chunks.first.createdAt!)),
      KitFigureRow(
          'Latest',
          chunks.isEmpty || chunks.last.createdAt == null
              ? '—'
              : readerDate(chunks.last.createdAt!)),
      KitFigureRow('Views', '${doc.viewCount}'),
    ];

/// The sheet's *Shelf* for a Notes volume: the one it is on, fixed.
@visibleForTesting
String notesVolumeShelfSentence(Document doc, List<Tag> shelves) {
  final id = doc.notesVolumeTagId;
  if (id == null) {
    return 'None — these notes are on no shelf. A note moves from its own '
        'Shelves, in Notes.';
  }
  final title = shelves.where((s) => s.id == id).firstOrNull?.title;
  return '${title ?? 'Its shelf'}. A note moves from its own Shelves, in Notes.';
}

/// The masthead's folio: `{shelf} · {kind} · Added {Mon D, YYYY}` — the first
/// of the shelves the document is on (*Unshelved* without), the kind as §33's
/// word for its type (*Document*, *Web clip*, *Video*…), the added date.
///
/// With the tags read [refused], a source with `tag_ids` is a dash, never
/// *Unshelved* (F-196, web `shelfWord`).
@visibleForTesting
String readerFolio(Document doc, Tag? shelf, {bool refused = false}) => [
  kitShelfWord(doc, shelf, refused: refused),
  kitTypeLabel(doc.type),
  if (doc.createdAt != null) 'Added ${readerDate(doc.createdAt!)}',
].join(' · ');

/// The loading masthead's folio, `{shelf} · {kind}`, drawn from the listing's
/// row while the source is read: the same shelf word the loaded folio and the
/// identity say, so a shelved source is *—*, never *Unshelved*, while the tags
/// read is refused (F-201, web `ReaderLoading`). The refusal is the
/// [KitShelvesRead] scope's, read where the masthead is built.
@visibleForTesting
String readerLoadingFolio(BuildContext context, Document row, Tag? shelf) => [
  kitShelfWord(row, shelf, refused: KitShelvesRead.refused(context)),
  kitTypeLabel(row.type),
].join(' · ');

/// The Shelves row's §14.2 slot (web DocumentShelves, F-196): its own refused
/// write, which is the newer, else a refused tags read's line — the read
/// leaves every id unresolved, and a row of no chips says this source is on
/// no shelf.
@visibleForTesting
String? readerFilingError(String? writeError, String? readError) =>
    writeError ?? (readError == null ? null : shelvesReadLine(readError));

/// `Jul 1, 2026` (web `toLocaleDateString('en-US', {month: 'short', day:
/// 'numeric', year: 'numeric'})`).
String readerDate(int ts) {
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${months[d.month - 1]} ${d.day}, ${d.year}';
}

/// The document's first shelf among those the library holds (web `shelfOf`).
Tag? _shelfOf(Document doc, List<Tag> shelves) {
  for (final t in shelves) {
    if (doc.tagIds.contains(t.id)) return t;
  }
  return null;
}

/// One Listen line: what is spoken, and when it starts (null → the panel falls
/// back to word-count-proportional timing).
class _ListenLine {
  final String text;
  final double? start;
  const _ListenLine(this.text, this.start);
}

class _ReaderPageState extends State<ReaderPage> {
  /// Where a recipe step's time chip asked Listen to start (§Step jump).
  double? _listenSeek;

  bool _finishBusy = false;
  String? _finishError;

  /// §Document shelves: one write at a time, and its refusal beside the row.
  bool _shelvesBusy = false;
  String? _shelvesError;
  bool _loading = true;
  String? _error;
  String? _errorRequestId;
  bool _notFound = false;

  /// The detailed reading breakdown is **opt-in and off by default** (4.1.0):
  /// the reader is a reading surface, and instrumentation shown to someone who
  /// did not ask for it is noise on the one screen that should be quiet. The
  /// toggle is the manuscript's Aa → Reading stats (F-74), stored with the
  /// typography — a client-local display preference, never contract state.
  bool get _showStats => ReaderPrefs.current.value.stats;
  Document? _document;
  List<Chunk> _chunks = const [];

  /// This source's row in the documents subscription: the one live word on a
  /// source that is being read AGAIN (web `ReaderView` `row`). Null when it is
  /// older than that window, and then nothing here can tell when a run ends.
  Document? _row;

  static bool _isMoving(Document? d) =>
      d?.status == DocumentStatus.queued ||
      d?.status == DocumentStatus.processing;

  /// The passages on this page are about to be replaced: nothing that needs a
  /// settled source is offered, and the manuscript takes no edits.
  bool get _held => _isMoving(_row ?? _document);

  /// The document as the page draws it: what was read, under its row's status
  /// while that moves.
  Document? get _shown {
    final doc = _document, row = _row;
    return doc != null && row != null && _held
        ? doc.withStatus(row.status)
        : doc;
  }

  /// The run that was watched has settled, or one came and went between two
  /// looks: the text on this page is the old one.
  bool _newText = false;

  /// Answers whether the manuscript holds words the reader has not saved.
  final ManuscriptEdits _edits = ManuscriptEdits();

  /// A stalled run crosses its moment with no write behind it, so the page
  /// looks again then.
  Timer? _stallsAt;

  void _followRow(List<Document> documents) {
    final row = documents.where((d) => d.id == widget.docId).firstOrNull;
    if (identical(row, _row)) return;
    // Opened by its address, the page can be read before the list answers: the
    // first row is then measured against what the page read.
    final was = _row ?? _document;
    _row = row;
    _watchStall();
    if (row == null || was == null || _isMoving(row)) return;
    if (_isMoving(was) ||
        (row.status == DocumentStatus.complete &&
            row.processedAt != was.processedAt)) {
      _newText = true;
      _takeNewText();
    }
  }

  void _watchStall() {
    _stallsAt?.cancel();
    final at = _held ? (_row ?? _document)?.processingStallsAt : null;
    if (at == null) return;
    final left = at - DateTime.now().millisecondsSinceEpoch;
    if (left < 0) return;
    _stallsAt = Timer(Duration(milliseconds: left + 50), () {
      if (mounted) setState(() {});
    });
  }

  /// The new text is loaded once, and never over words the reader has not
  /// saved: the save dock says so, and its Discard lets the new text in.
  void _takeNewText() {
    if (!_newText || _held || _loading || _edits.unsaved) return;
    unawaited(_reloadOrSay());
  }

  /// After a 202 the row says the rest; without one, read what the server holds.
  void _onQueued() {
    if (_row == null) unawaited(_reloadOrSay());
  }

  /// The page's primary scroller: the sections follow it, and the running
  /// head's reading-progress rule is its fraction.
  final KitPageScrollController _scroll = KitPageScrollController();

  /// Which section the reader is in (REPORTED from the scroll, never set by a
  /// tap), which have mounted, and the way to one (kit §29, web
  /// `useSectionRail`). Rebuilt when the section list changes (AI on/off).
  KitSections? _sections;
  List<String>? _sectionIds;

  /// Echoes' passage head asks the Manuscript for one of this source's own
  /// passages: scrolled to and flashed on the `?p=` anchor, never navigated.
  final PassageJumps _passageJumps = PassageJumps();

  KitSections _sectionsFor(Document doc, bool aiOn) {
    final ids = readerSectionIds(doc, aiOn: aiOn);
    final have = _sections;
    if (have != null && listEquals(_sectionIds, ids)) return have;
    have?.dispose();
    _sectionIds = ids;
    return _sections = KitSections(ids, eager: _eager);
  }

  /// The Now playing bar's title opened a source (component-kit §45,
  /// 5.102.0): this reader, if it is that source, lands on its Listen
  /// section, whose card shows the app's player where it is. Asked once the
  /// page has its sections; taken once, so a later visit opens at the top.
  bool _openIntentWaiting = true;

  void _onOpenIntent() {
    if (mounted) setState(() => _openIntentWaiting = true);
  }

  @override
  void initState() {
    super.initState();
    _load();
    ReaderPrefs.current.addListener(_onReaderPrefs);
    ReaderPrefs.ensureLoaded();
    NowPlaying.instance.openIntents.addListener(_onOpenIntent);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _followRow(context.watch<DocumentsNotifier>().documents);
  }

  @override
  void dispose() {
    _stallsAt?.cancel();
    NowPlaying.instance.openIntents.removeListener(_onOpenIntent);
    ReaderPrefs.current.removeListener(_onReaderPrefs);
    _sections?.dispose();
    _passageJumps.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onReaderPrefs() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _errorRequestId = null;
      _notFound = false;
    });
    try {
      final result = await FirestoreService.instance.getReaderDocument(
        widget.docId,
      );
      if (!mounted) return;
      if (result == null) {
        // 404 / foreign document — never leak existence (reader.md §States).
        setState(() {
          _notFound = true;
          _loading = false;
        });
        return;
      }
      setState(() {
        _document = result.$1;
        _chunks = result.$2;
        _loading = false;
      });
      _watchStall();
      // A run that ended while this was being read: the answer may be the text
      // before it.
      _takeNewText();
      // WHAT was opened, in the §6.4.1 kind vocabulary — never which document.
      // Here rather than in `_reload`, for the same reason `_load` is the only
      // path that logs `doc_opened`: a content edit rewriting the chunks under
      // the reader is not a second opening.
      final kind = kitDocKind(result.$1.type);
      Analytics.track('reader_opened', {'kind': kind});
      // The document above is the PRE-INCREMENT snapshot: `doc_opened` is
      // logged after it is read. Fold in what the write actually committed,
      // once it confirms — never optimistically before (ADR-022). A null
      // resolution means the log failed and the stored values stand.
      final logged = await result.$3;
      if (!mounted || logged == null || _document == null) return;
      setState(
        () => _document = _document!.withReadLogged(
          viewCount: logged.viewCount,
          lastViewedAt: logged.lastViewedAt,
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _errorRequestId = e.requestId;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeSdkError(e);
        _loading = false;
      });
    }
  }

  // Reload without re-firing the doc_opened read event (used after content
  // edits / reorganization rewrites chunks under the reader).
  //
  // Only the latest read may land: one asked for as a run settles can overlap
  // the read before it, whose answer is the old text. The one before is done
  // when the latest is.
  Future<void> _reload() => _reading = _readAgain();
  Future<void>? _reading;
  int _readSeq = 0;

  Future<void> _readAgain() async {
    final seq = ++_readSeq;
    // Still waiting, whatever this read brings, while unsaved words stand.
    if (!_edits.unsaved) _newText = false;
    final (Document, List<Chunk>)? result;
    try {
      result = await FirestoreService.instance.getReaderDocumentQuietly(
        widget.docId,
      );
    } catch (_) {
      if (seq != _readSeq) return _reading;
      rethrow;
    }
    if (seq != _readSeq) return _reading;
    if (!mounted) return;
    if (result == null) {
      // Gone since it was opened.
      setState(() => _notFound = true);
      return;
    }
    final (doc, chunks) = result;
    setState(() {
      _document = doc;
      _chunks = chunks;
      _error = null;
      _errorRequestId = null;
    });
    _watchStall();
  }

  /// [_reload] where the page is the only one to say that it failed (§14.1):
  /// what stands here is text that has been replaced. Over unsaved words it is
  /// a toast, or the failure would take them with it.
  Future<void> _reloadOrSay() async {
    try {
      await _reload();
    } catch (e) {
      if (!mounted) return;
      final said = e is ApiException ? e.message : describeSdkError(e);
      if (_edits.unsaved) {
        AppToast.show(context, 'This source could not be loaded. $said',
            type: ToastType.error);
        return;
      }
      setState(() {
        _error = said;
        _errorRequestId = e is ApiException ? e.requestId : null;
      });
    }
  }

  /// Fold a CONFIRMED batch of `chunk_read` writes into the chunks already in
  /// memory, so *Passages read* and the 4.1.0 breakdown move as you read. The
  /// reader holds chunks as a one-shot read (INV-02), so nothing else would
  /// notice — and a figure that only changes on reload reads as broken. Only
  /// ids the write confirmed arrive here, and each moves a chunk 0 → 1 once.
  void _foldInChunksRead(List<String> ids) {
    if (!mounted || ids.isEmpty) return;
    final set = ids.toSet();
    setState(() {
      _chunks = [
        for (final c in _chunks)
          set.contains(c.chunkId) ? c.withChunkRead() : c,
      ];
    });
  }

  /// What a reader that SPEAKS says. A marker's channel name and body, never
  /// its brackets — `"On screen: you."`, not `"bracket on screen colon you
  /// bracket"` (4.52.0, ADR-089 §17).
  List<String> get _paras =>
      _chunks.map((c) => markersForSpeech(c.text)).toList();

  /// Listen lines (4.11.0, ADR-047; reader.md §Listen follow-along).
  ///
  /// A transcript chunk keeps ONE `<p data-start>` per sentence, so it
  /// contributes one line per timed paragraph. A chunk with ≤1 of them — every
  /// transcript indexed before 4.11.0, which is never backfilled, and every
  /// non-transcript document — contributes a single line for the whole chunk.
  /// Decided PER CHUNK on what the html actually holds, never per document and
  /// never on the contract version: one library holds both shapes permanently.
  ///
  /// A chunk carrying OTHER blocks (a mixed carousel's photo figures between
  /// `<hr>`-joined slides, ADR-019 §Amendment) stays whole — splitting it to
  /// its timed paragraphs would drop the photo slides out of the transcript
  /// list entirely. A keyframe `<figure>` (4.82.0, ADR-116) is the exception:
  /// it follows its sentence and has no words of its own, so a reel with one
  /// keeps its per-sentence lines. Mirrors the web ReaderView's `listenLines`.
  List<_ListenLine> get _listenLines {
    final out = <_ListenLine>[];
    for (final c in _chunks) {
      final body = html_parser.parseFragment(c.html ?? '');
      final blocks = body.children;
      final timed = blocks
          .where(
            (el) => el.localName == 'p' && el.attributes['data-start'] != null,
          )
          .toList();
      final allParagraphs =
          blocks.isNotEmpty &&
          blocks.every((el) => el.localName == 'p' || el.localName == 'figure');
      if (timed.length > 1 && allParagraphs) {
        for (final p in timed) {
          out.add(
            _ListenLine(
              markersForSpeech(p.text),
              double.tryParse(p.attributes['data-start'] ?? ''),
            ),
          );
        }
      } else {
        out.add(
          _ListenLine(
            markersForSpeech(c.text),
            timed.isNotEmpty
                ? double.tryParse(timed.first.attributes['data-start'] ?? '')
                : null,
          ),
        );
      }
    }
    return out;
  }

  List<String> get _listenParas => _listenLines.map((l) => l.text).toList();
  List<double?> get _lineStarts => _listenLines.map((l) => l.start).toList();

  /// The page's ONE action (kit §27): *Add to letter*, the tab bar's *To
  /// letter* — it goes to Letter settings. Held while the source is read.
  KitPageAction _toLetter({bool disabled = false}) => KitPageAction(
    label: 'Add to letter',
    short: 'To letter',
    icon: Icons.mail_outlined,
    disabled: disabled,
    onPressed: disabled ? () {} : () => context.go('/letters/settings'),
  );

  @override
  Widget build(BuildContext context) => AppLayout(child: _page(context));

  Widget _page(BuildContext context) {
    final doc = _shown;
    if (_notFound || _error != null) return _notReadable();
    // The switch is read before any section renders (INV-34): a Summary
    // inserted above a Manuscript the reader was already scrolled into (a
    // letter's passage link) would move the passage out from under the jump.
    if (_loading || doc == null || shellAiUnread(context)) {
      return _readerLoading();
    }
    return _readerPage(doc);
  }

  /// §The way back's control, as the crumb's §39 back control: it NAMES the
  /// screen the Reader was opened from and returns there (ADR-101); a cold
  /// open, and any `?from=` this app does not recognise, say `Library` and go
  /// to Sources. Every state draws it — loaded, loading and NOT FOUND —
  /// because the failure state is the one a reader most needs a way out of.
  KitDBackControl _backControl() {
    final origin = readerOrigin(
      widget.from,
      tags: context.watch<TagsNotifier>().tags,
      // A source origin is named by its title (ADR-212).
      documents: context.watch<DocumentsNotifier>().documents,
    );
    return KitDBackControl(origin.label, onTap: _goBack);
  }

  /// While the source is read, D already stands (reader.md §Composition,
  /// Loading): the masthead's crumb, folio and title, the sheet's identity
  /// block and its cover are drawn from the row the documents listing already
  /// holds — so a tapped cover has somewhere to land — and everything that
  /// waits on the document's own read is skeleton lines. With no row (a cold
  /// open from a letter link before the listing answers) the title and the
  /// identity block are skeleton lines too: nothing unread is drawn.
  Widget _readerLoading() {
    final shelves = context.watch<TagsNotifier>().tags;
    Document? row;
    for (final d in context.watch<DocumentsNotifier>().documents) {
      if (d.id == widget.docId) {
        row = d;
        break;
      }
    }
    final shelf = row == null ? null : _shelfOf(row, shelves);
    final author = row?.author?.trim();
    return KitDPage(
      key: const ValueKey('rx-loading'),
      back: _backControl(),
      crumbStacks: true,
      gridTop: 40,
      folio: row == null ? '' : readerLoadingFolio(context, row, shelf),
      title: row == null ? '' : (row.title.isEmpty ? 'Untitled' : row.title),
      titleWidget: row == null
          ? const KitSkeletonLines(lines: [KitSkelLine(0.6, true)], top: 0)
          : null,
      byline: author != null && author.isNotEmpty
          ? KitReaderByline(author: author)
          : const KitSkeletonLines(lines: [KitSkelLine(0.3)], top: 14),
      action: _toLetter(disabled: true),
      controller: _scroll,
      sheet: KitDSheet(
        label: 'In this volume',
        peek: const KitPeekWait('In this volume'),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (row != null) KitReaderIdentity(doc: row, shelf: shelf),
            const KitSkeletonLines(
              lines: [
                KitSkelLine(0.4), KitSkelLine(), KitSkelLine(), //
                KitSkelLine(0.6), KitSkelLine(), KitSkelLine(),
                KitSkelLine(0.5),
              ],
              top: 20,
            ),
          ],
        ),
      ),
      child: const KitSkeletonLines(
        lines: [
          KitSkelLine(0.4, true), KitSkelLine(), KitSkelLine(), //
          KitSkelLine(0.7), KitSkelLine(), KitSkelLine(), KitSkelLine(0.6),
        ],
        top: 0,
      ),
    );
  }

  /// A 404 is the only one of these the heading was ever telling the truth
  /// about: it is the D page titled *Source not found* with the read's own
  /// sentence as its standfirst. Every other refusal is the D page titled
  /// *Source* with §14.1 in the column (component-kit §14, ADR-070). Both keep
  /// the crumb, and neither leaks a foreign document's existence.
  Widget _notReadable() {
    final missing = _notFound;
    return KitDPage(
      key: const ValueKey('rx-failed'),
      back: _backControl(),
      crumbStacks: true,
      gridTop: 40,
      folio: '',
      title: missing ? 'Source not found' : 'Source',
      // web api.js `getDocument`'s 404 sentence.
      stand: missing ? 'Document not found' : null,
      controller: _scroll,
      child: missing
          ? const SizedBox.shrink()
          : KitFailureBlock(
              sentence: 'This source could not be loaded.',
              detail: _error!,
              requestId: _errorRequestId,
              // Read once already: another open is not another reading.
              onRetry: _document == null ? _load : _reloadOrSay,
            ),
    );
  }

  Widget _readerPage(Document doc) {
    final shelves = context.watch<TagsNotifier>().tags;
    final shelf = _shelfOf(doc, shelves);
    // INV-24 (F-196): a refused tags read leaves every id unresolved.
    final shelvesRead = KitShelvesRead.of(context);
    final shelvesRefused = shelvesRead.read == ShelvesRead.failed;
    final aiOn = shellAiOn(context);
    final sections = _sectionsFor(doc, aiOn);
    final isNotes = doc.type == 'notes';
    // §45: taken once the section list is settled (the AI switch read), so
    // the jump lands in the sections the page keeps.
    if (_openIntentWaiting && !shellAiUnread(context)) {
      _openIntentWaiting = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (NowPlaying.instance.takeOpenIntent('doc:${widget.docId}') != null) {
          _sections?.jump('listen');
        }
      });
    }
    final items = readerContentsItems(doc, aiOn: aiOn);
    final complete = doc.status == DocumentStatus.complete;
    final total = _chunks.length;
    final readCount = _chunks.where((c) => c.viewCount > 0).length;

    // Byline & reading cost (2.13.0, ADR-020 — §Header): what the document IS
    // before what the system did to it. Every part optional.
    final author = doc.author?.trim();
    final host = sourceHost(doc.sourceUrl);
    final byline = KitReaderByline(
      // Rendered AS STORED — never reformatted, re-cased or split.
      author: author == null || author.isEmpty ? null : doc.author,
      // publish_date is an ISO `YYYY-MM-DD` STRING: a calendar date with NO
      // timezone conversion, and never `created_at` in its place.
      published: _fmtPublishDate(doc.publishDate),
      host: host,
      onSource: doc.sourceUrl == null
          ? null
          : () => launchUrlString(
              doc.sourceUrl!,
              mode: LaunchMode.externalApplication,
            ),
      // max(1, ceil(word_count / 220)) from the STORED count; omitted for a
      // document with its own audio (ADR-143) and where none is stored.
      readingTime: readingTimeLabel(doc),
    );

    // Shelves and priority (§Document shelves, §Source priority): what a reader
    // sets on this one source, on the sheet between its sections and its
    // catalog card. They were in a settings panel behind a gear, beside a copy
    // of Settings' summary style (Xavier, 2026-12-23).
    final filing = <Widget>[
      if (complete) ...[
        KitDLabel(isNotes ? 'Shelf' : 'Shelves'),
        // A volume's shelf is fixed (ADR-297 §7): its notes move, one by one,
        // from each entry's Shelves.
        if (isNotes)
          KitFixedShelfRow(notesVolumeShelfSentence(doc, shelves))
        else
          _documentShelves(
            shelves,
            shelvesRefused ? shelvesRead.error : null,
          ),
        SourcePriorityRow(
          docId: widget.docId,
          doc: _document ?? doc,
          onSaved: (v) => setState(
            () => _document = _document?.withSourcePriority(v),
          ),
        ),
      ],
    ];

    // Also: the quieter actions, destructive last (kit §29). Each carries its
    // own §18 confirm where it re-derives or deletes. Only what this source
    // can do is listed, so the label never stands over nothing.
    final canReorganize = !isNotes && complete && total >= 2;
    // *Study this* (5.49.0, F-154; reader.md §Study this): only for a source a
    // program may hold — complete, with a counted passage — and whether
    // generative AI is on or off (study runs without a model, ADR-186). The
    // tap writes NOTHING: the new-program editor is PUSHED over this page with
    // the source as its seed, so its back control, Cancel and the platform
    // back all pop to this very page, its own way back intact.
    final canStudy = studyThisOffered(doc);
    final also = <Widget>[
      if (aiOn)
        // web `IcoChat` — the speech bubble Support draws.
        KitAlsoButton(
          'Ask about this',
          icon: Icons.chat_bubble_outline,
          onTap: () => context.go('/ask'),
        ),
      // web `IcoLayers` (= `IcoStack`): the kit's stack glyph.
      if (canStudy)
        KitAlsoButton(
          'Study this',
          icon: KitStackGlyph.icon,
          onTap: () => context.push('/study/new', extra: StudySeed(doc)),
        ),
      // 4.103.0 (ADR-136): the analysis runs in the background and its plan
      // waits in For your review, where the sheet opens over it.
      if (canReorganize)
        KitAlsoButton(
          _reorganizing ? 'Asking' : 'Reorganize',
          icon: Icons.title,
          busy: _reorganizing,
          onTap: _reorganizing ? null : () => _requestReorganize(doc),
        ),
      // reader.md §Supersession confirm (4.6.0, ADR-042).
      if (!isNotes && ContentFormAction.offeredFor(doc))
        ContentFormAction(
          docId: widget.docId,
          doc: doc,
          chunks: _chunks,
          onQueued: _onQueued,
        ),
      // reader.md §Re-process (5.27.0, ADR-183): after the content-form
      // action, before Delete.
      if (!isNotes && ReprocessAction.offeredFor(doc))
        ReprocessAction(
          docId: widget.docId,
          doc: doc,
          chunks: _chunks,
          onQueued: _onQueued,
        ),
      // reader.md §Deleting a source (4.105.0, ADR-138).
      if (!isNotes && DeleteSourceAction.offeredFor(doc))
        DeleteSourceAction(
          docId: widget.docId,
          doc: doc,
          passages: total,
          shelves: shelves,
          onDeleted: _goBack,
        ),
    ];

    final finished = doc.finishedAt != null;
    void jump(String id) {
      // Which section the reader actually reads in: a jump is a use of a
      // mode; the scroll that reaches the same section is not, and neither is
      // a tap on the section already current.
      if (id != sections.current) {
        Analytics.track('reader_mode_used', {'mode': id});
      }
      sections.jump(id);
    }

    final sheetBody = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KitReaderIdentity(doc: doc, shelf: shelf),
        const KitReaderSheetLabel('In this volume'),
        KitContents(
          items: items,
          sections: sections,
          label: 'Sections of this source',
          onJump: jump,
        ),
        ...filing,
        // The catalogue card: every figure comes from the document this
        // screen already loaded. Two may be the dash: Words where the indexer
        // stored no count, Listen where a document with its own audio has no
        // stored length; a document WITHOUT its own audio draws no Listen row
        // (ADR-143). Coverage is rendered here and only here: every chunk is
        // in memory, so it costs no extra read, and its meter is that one
        // count over the total — never a share of the overlapping ways.
        KitFigures.ledger(
          label: 'The catalog card',
          ledger: isNotes
              ? notesLedger(doc, _chunks)
              : [
            KitFigureRow('Passages', '$total'),
            KitFigureRow(
              'Words',
              doc.wordCount == null ? '—' : _grouped(doc.wordCount!),
            ),
            if (showsListen(doc))
              KitFigureRow('Listen', listenValue(doc) ?? '—'),
            KitFigureRow(
              'Added',
              doc.createdAt == null ? '—' : readerDate(doc.createdAt!),
            ),
            // A source from a connected service (5.118.0, ADR-311): a row
            // named for the service, its figure §53's mark and its state.
            if (kitSyncFigureTerm(doc) case final sync?)
              KitFigureRow(
                sync.term,
                '',
                child: KitSyncFigure(
                  doc: doc,
                  edited: _chunks.any((c) => c.userEdited),
                ),
              ),
            KitFigureRow('Views', '${doc.viewCount}'),
            KitFigureRow(
              'Last read',
              doc.lastViewedAt == null
                  ? 'Never'
                  : readerDate(doc.lastViewedAt!),
            ),
            KitFigureRow(
              'Passages read',
              '$readCount',
              of: ' of $total',
              meter: total == 0 ? 0 : readCount / total,
            ),
          ],
        ),
        if (_showStats && !isNotes) _breakdown(),
        // Finish / un-finish (3.1.0, ADR-039): the control says which it will
        // do, and says what "finished" is worth. Quiet on the sheet: the
        // page's one brick button is its action.
        // A Notes volume is never finished (ADR-297): it is a journal that
        // grows, and nothing marks its entries read.
        if (!isNotes)
        KitReaderFinish(
          label: _finishBusy
              ? (finished ? 'Un-finishing' : 'Marking')
              : (finished ? 'Mark unfinished' : 'Mark finished'),
          note: finished
              ? 'You finished this on ${readerDate(doc.finishedAt!)}.'
              : 'Reaching the end marks this for you — this is for when you '
                    'got there another way.',
          busy: _finishBusy,
          onPressed: _finishBusy ? null : () => _setFinished(!finished),
          error: _finishError,
        ),
        KitSheetAlso(children: also),
      ],
    );

    return NotificationListener<ScrollStartNotification>(
      // The reader's own hand ends a held jump.
      onNotification: (n) {
        if (n.dragDetails != null) sections.release();
        return false;
      },
      child: KitDPage(
        key: const ValueKey('rx-page'),
        back: _backControl(),
        crumbStacks: true,
        gridTop: 40,
        folio: readerFolio(doc, shelf, refused: shelvesRefused),
        title: doc.title.isEmpty ? 'Untitled' : doc.title,
        byline: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            byline,
            KitReaderMastNote(
              child: _rereadNote == null
                  ? SourceFreshness(
                      docId: widget.docId,
                      doc: doc,
                      top: KitReaderMastNote.gap(context),
                    )
                  : _rereadNotice(context, _rereadNote!),
            ),
          ],
        ),
        action: _toLetter(),
          controller: _scroll,
        sections: sections,
        sheet: KitDSheet(
          label: 'In this volume',
          foldOnPick: true,
          peek: KitSecPeek(items: items, sections: sections),
          foot: KitReadProgress(controller: _scroll),
          body: sheetBody,
        ),
        // A section that answers late (Original's signed URL, Listen) grows
        // the page above a held jump: put the jump back.
        child: NotificationListener<SizeChangedLayoutNotification>(
          onNotification: (_) {
            sections.reanchor();
            return false;
          },
          child: ListenableBuilder(
            listenable: sections,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < items.length; i++)
                  KitReaderSection(
                    sectionKey: sections.keyOf(items[i].id),
                    n: i,
                    title: items[i].label,
                    mounted: sections.isMounted(items[i].id),
                    builder: (context) => SizeChangedLayoutNotifier(
                      child: ReaderSectionScope(
                        child: _section(items[i].id),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _reorganizing = false;

  /// A refusal is said as a toast — the action has no panel to hold it.
  Future<void> _requestReorganize(Document doc) async {
    setState(() => _reorganizing = true);
    final title = doc.title.isEmpty ? 'this document' : doc.title;
    try {
      await Api.instance.requestReorgPlan(widget.docId);
      if (mounted) {
        AppToast.show(
          context,
          'Drafting a reorganization of “$title” in the background. '
          "You'll find it in For your review.",
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        AppToast.show(
          context,
          'This document could not be reorganized. ${e.message}',
          type: ToastType.error,
        );
      }
    } catch (_) {
      // Not swallowed: said as the error toast, with no envelope to quote.
      if (mounted) {
        AppToast.show(
          context,
          'This document could not be reorganized.',
          type: ToastType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _reorganizing = false);
    }
  }

  /// §The way back. A PUSHED reader (a citation's Open, ADR-101) pops back to
  /// the screen that pushed it, which is the same place `origin.path` names and
  /// keeps that screen's own state. Only a reader with no stack behind it — a
  /// cold open — navigates. A deleted source leaves the same way.
  void _goBack() {
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
      return;
    }
    context.go(
      readerOrigin(
        widget.from,
        tags: context.read<TagsNotifier>().tags,
        documents: context.read<DocumentsNotifier>().documents,
      ).path,
    );
  }

  /// §Document shelves (4.83.0, ADR-117; 4.104.0, ADR-137): a §20 editor over
  /// the whole document's `tag_ids` — each drawn as a §35 shelf tag in D —
  /// shown for every complete document; with no shelves at all it is the add
  /// control alone, and its picker is where a first shelf is made from here.
  /// It stands on the page's sheet, under Contents.
  ///
  /// [readError] is a refused tags read's §14.3 sentence: the row says so
  /// rather than show a shelved source on no shelf ([readerFilingError]).
  Widget _documentShelves(List<Tag> tags, String? readError) {
    final byId = {for (final t in tags) t.id: t};
    final current = _document?.tagIds ?? const <String>[];
    return KitShelfChipEditor(
      chips: [
        for (final id in current)
          if (byId[id] != null) KitShelfChip(byId[id]!),
      ],
      addable: [
        for (final t in tags)
          if (!current.contains(t.id)) t,
      ],
      busy: _shelvesBusy,
      error: readerFilingError(_shelvesError, readError),
      removeLabel: (s) => 'Take this source off ${s.title}',
      onAdd: (id) => _writeShelves([...current, id]),
      onRemove: (id) => _writeShelves([
        for (final x in current)
          if (x != id) x,
      ]),
      // The sheet hands the new id back once `fn_create_tag` resolved, and
      // the add runs then — built from the list last READ at that moment,
      // not the one this row was drawn from.
      onCreate: (name) => showShelfSheet(
        context,
        // The document is complete, so the library holds a source to scan.
        canBackfill: true,
        land: null,
        initialName: name,
        createSubtitle: 'This source goes on it as soon as it is created.',
        onCreated: (id) {
          final read = _document?.tagIds ?? current;
          if (!read.contains(id)) _writeShelves([...read, id]);
        },
      ),
    );
  }

  /// One `fn_update_document {tagIds}`. The list sent is the one this screen
  /// last READ plus or minus one id, and the chips move only once the server
  /// accepted it — on success the document commits exactly the list it sent.
  /// A refusal stays beside the row (§14.2) and the chips stay as they were.
  Future<void> _writeShelves(List<String> next) async {
    setState(() {
      _shelvesBusy = true;
      _shelvesError = null;
    });
    try {
      await Api.instance.updateDocument(widget.docId, {'tagIds': next});
      if (!mounted) return;
      setState(() => _document = _document?.withTagIds(next));
    } on ApiException catch (e) {
      if (mounted) setState(() => _shelvesError = e.message);
    } catch (e) {
      if (mounted) setState(() => _shelvesError = describeSdkError(e));
    } finally {
      if (mounted) setState(() => _shelvesBusy = false);
    }
  }

  /// What a source being read AGAIN says, at the head of the page and at the
  /// manuscript whose editing it holds (web `rereadNote`). A first read has no
  /// passages to replace, and a Notes volume no manuscript.
  String? get _rereadNote {
    final row = _row, doc = row ?? _document;
    if (doc == null || !_held || _chunks.isEmpty) return null;
    if (_document?.type == 'notes') return null;
    if (doc.isStalled()) return stalledMessage(doc);
    return row != null
        ? 'This source is being read again. Its content will refresh when '
            'processing finishes.'
        : 'This source is being read again. Open it again later to see the '
            'new text.';
  }

  Widget _rereadNotice(BuildContext context, String note) => Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KitProcNote(
              note,
              padding: EdgeInsets.only(top: KitReaderMastNote.gap(context)),
            ),
            if ((_row ?? _document)!.isStalled())
              KitSettingLink(
                'For your review',
                onTap: () => context.go('/review'),
              ),
          ],
        ),
      );

  Widget _section(String id) {
    switch (id) {
      case 'notes':
        return NotesPanel(
          docId: widget.docId,
          doc: _shown!,
          chunks: _chunks,
          shelves: context.read<TagsNotifier>().tags,
          anchorChunkId: widget.passageId,
          onChanged: _reloadOrSay,
          onEmptied: _goBack,
        );
      case 'manuscript':
        return ManuscriptPanel(
          docId: widget.docId,
          doc: _shown!,
          chunks: _chunks,
          onSaved: _reloadOrSay,
          edits: _edits,
          held: _held,
          heldNote: _rereadNote,
          newText: _newText,
          onDiscarded: _takeNewText,
          onChunksRead: _foldInChunksRead,
          anchorChunkId: widget.passageId,
          passageJumps: _passageJumps,
          // §Step jump branch 1, keyed on **type OR field**: an uploaded
          // recording and an uploaded video both carry `source_audio_url:
          // null` by design, so a client that tests only the field draws a
          // dead chip on every voice memo and every video.
          onSeekAudio: hasOwnAudio(_document!)
              ? (start) {
                  // §Step jump: the chip asks Listen to start at a time — a
                  // JUMP, which mounts Listen if the reader has not reached
                  // it. The seek is set first, so a mounted section does not
                  // play from the top while the scroll runs.
                  setState(() => _listenSeek = start);
                  _sections?.jump('listen');
                }
              : null,
          onOpenLink: (url) =>
              launchUrlString(url, mode: LaunchMode.externalApplication),
          // A Notion page link whose page is in the library opens it here
          // (5.58.0, ADR-212): PUSHED, so Back pops to this source, and with
          // `?from=` naming it, so the pushed Reader's back control says this
          // source's title (§The way back).
          onOpenSource: (docId) => context.push(KitSourceLink.readerHref(
              docId,
              'from=${Uri.encodeComponent('/reader/${widget.docId}')}')),
          // The documents the app holds, so the lookup reads only the
          // candidates it does not (ADR-212).
          heldDocIds: {
            for (final d in context.read<DocumentsNotifier>().documents) d.id,
          },
        );
      case 'echoes':
        // Present with generative AI on or off: nothing in it is a model's.
        return EchoesPanel(
          docId: widget.docId,
          // PUSHED, as a Notion page link is (ADR-212), so Back pops to this
          // source, and `?from=` names it on the echo's back control (§The
          // way back); `?p=` opens it at the passage (§Deep link).
          onOpenEcho: (docId, chunkId) => context.push(
              KitSourceLink.readerHref(
                  docId, echoReaderQuery(chunkId, widget.docId))),
          onShowPassage: (chunkId) {
            // A jump the reader held on Echoes would put the page back there
            // as soon as a section above changed size: this is a new place.
            _sections?.release();
            _passageJumps.show(chunkId);
          },
        );
      case 'speedread':
        return SpeedReadPanel(paras: _paras);
      case 'listen':
        return ListenPanel(
          docId: widget.docId,
          doc: _shown!,
          paras: _listenParas,
          lineStarts: _lineStarts,
          seekTo: _listenSeek,
        );
      case 'original':
        return OriginalPanel(
            docId: widget.docId, doc: _shown!, chunks: _chunks);
      case 'history':
        return HistoryPanel(docId: widget.docId, chunks: _chunks);
      case 'summary':
      default:
        return SummaryPanel(
          doc: _shown!,
          // The response body is the update path — the document was loaded
          // with a one-shot get, so nothing else will deliver the new fields
          // and re-fetching would only ask for what we were just told.
          onRegenerated: (res) => setState(
            () => _document = _document!.withRegeneratedSummary(res),
          ),
        );
    }
  }

  /// `YYYY-MM-DD` → "3 January 2026". Returns null rather than guessing when
  /// the string is not the shape the contract promises.
  static String? _fmtPublishDate(String? iso) {
    if (iso == null) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(iso.trim());
    if (m == null) return null;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final month = int.parse(m[2]!);
    if (month < 1 || month > 12) return null;
    return '${months[month - 1]} ${int.parse(m[3]!)}, ${m[1]}';
  }


  /// Detailed reading stats (4.1.0) — every figure a filter over chunks
  /// already in memory, so the whole breakdown costs **zero extra reads**.
  /// The categories overlap and are never presented as a partition; absent
  /// means zero, never unknown.
  Widget _breakdown() => KitReadingBreakdown(
    read: _chunks.where((c) => c.viewCount > 0).length,
    searched: _chunks.where((c) => c.searchViewCount > 0).length,
    lettered: _chunks.where((c) => c.lastIncludedInNewsletter != null).length,
    untouched: _chunks
        .where(
          (c) =>
              c.viewCount == 0 &&
              c.searchViewCount == 0 &&
              c.lastIncludedInNewsletter == null,
        )
        .length,
  );

  /// Finish / un-finish (3.1.0, ADR-039). NOT optimistic: `finished_at` comes
  /// back from a re-read rather than being minted locally.
  Future<void> _setFinished(bool finished) async {
    setState(() {
      _finishBusy = true;
      _finishError = null;
    });
    try {
      await Api.instance.setReadState(widget.docId, finished);
      // Only the finishing direction, as the reference has it: un-finishing is
      // a correction, and counting it as a completion would make the number
      // read the wrong way.
      if (finished && _document != null) {
        Analytics.track('doc_finished', {'kind': kitDocKind(_document!.type)});
      }
      // Re-read rather than mint a timestamp locally: the endpoint is the sole
      // writer of finished_at and the server clock is the one that counts.
      await _reload();
    } on ApiException catch (e) {
      if (mounted) setState(() => _finishError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _finishError = 'That did not save. Try again.');
      }
    } finally {
      if (mounted) setState(() => _finishBusy = false);
    }
  }
}
