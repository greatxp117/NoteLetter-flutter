import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';

import '../../models/document.dart';
import '../../shared/hyphenate.dart';
import '../../shared/shelf_pick.dart' show noShelfWord;
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../theme/oklab.dart';
import '../../theme/tokens.dart';
import 'kit_controls.dart' show kKindByType, kitDocKind, kitKindLabel;
import 'kit_d_library.dart' show KitCoverColumns;
import 'kit_lift.dart';
import 'kit_shell.dart' show KitQuill;
import 'kit_shelf_chips.dart' show KitShelvesRead;
import 'kit_source_link.dart';
import 'kit_icon.dart';
import 'kit_sync_mark.dart';
import '../../state/integrations_read.dart';

// ── component-kit §33 — Covers (direction D) ─────────────────────────────────
//
// In Grid each source draws as THE OBJECT ITS TYPE IS — painted, no images, no
// thumbnails — in its shelf's cloth. Web reference: `kit/d/Cover.jsx` (COVERS,
// coverOf, typeLabel, Cover, CoverItem, CoverStrip) and the `Covers` section of
// `styles/app-home-shelves.css` (`.cvs-strip`, `.cvi*`, `.cv*`), whose geometry
// is in % of the cover and in `em`, where 1em = 10.4% of the item's width
// (`10.4cqi`). Every object below is laid out in those two units, so a cover
// is the same drawing at 116px on Home and at 52px on the source page's sheet.
//
// Color: a cover does NOT flip — it keeps its cloth and what is printed on it in
// both themes ([KitCloth]). Every raw step it paints with is one of AppColors'
// `cover*` and `cloth*` constants (one value, no dark twin, so no pair half is
// ever named); the white and black below are the reference's rgba shades and
// sheens.

// ── The type vocabulary ──────────────────────────────────────────────────────

/// `COVERS[type] = (object, label)` — normative (§33's table). Every key of
/// [kKindByType] has an entry and every entry is a [kKindByType] key: both
/// directions are asserted by `test/kit/d_covers_test.dart` (umbrella trap: a
/// bucket nothing enumerates is a bucket that vanishes). `social_video`
/// (5.32.0, ADR-189) takes the film strip and reads *Video*.
const Map<String, (String, String)> kCovers = {
  'epub': ('epub', 'Book'),
  'pdf': ('pdf', 'Document'),
  'article': ('web', 'Web clip'),
  'url': ('web', 'Web clip'),
  'plain': ('note', 'Note'),
  'notes': ('note', 'Notes'),
  'docx': ('type', 'Typescript'),
  'pptx': ('slides', 'Slides'),
  'image': ('photo', 'Image'),
  'image_set': ('prints', 'Images'),
  'youtube': ('screen', 'YouTube'),
  'instagram': ('print', 'Instagram'),
  'tiktok': ('vertical', 'TikTok'),
  'podcast': ('sleeve', 'Podcast'),
  'audio': ('tape', 'Recording'),
  'video': ('reel', 'Video'),
  'social_video': ('reel', 'Video'),
};

// A type no release has heard of falls back through its KIND ([kitDocKind],
// which defaults to `note`), so it still draws an object and a word — web's
// OBJECT_OF_KIND / LABEL_OF_KIND.
const _objectOfKind = <String, String>{
  'pdf': 'pdf',
  'epub': 'epub',
  'web': 'web',
  'note': 'note',
  'youtube': 'screen',
  'instagram': 'print',
  'tiktok': 'vertical',
  'podcast': 'sleeve',
  'video': 'reel',
};
const _labelOfKind = <String, String>{
  'pdf': 'Document',
  'epub': 'Book',
  'web': 'Web clip',
  'note': 'Note',
  'youtube': 'YouTube',
  'instagram': 'Instagram',
  'tiktok': 'TikTok',
  'podcast': 'Recording',
  'video': 'Video',
};

/// The object and the label a source's `type` draws as (web `coverOf`).
(String, String) kitCoverOf(String type) {
  final known = kCovers[type];
  if (known != null) return known;
  final kind = kitDocKind(type);
  return (
    _objectOfKind[kind] ?? 'note',
    _labelOfKind[kind] ?? kitKindLabel(type),
  );
}

/// The one word for a source's type wherever D names it — the cover's eyebrow,
/// rows, folios, intake (web `typeLabel`).
String kitTypeLabel(String type) => kitCoverOf(type).$2;

/// Every type the kit knows (the kind map's vocabulary; web `KNOWN_TYPES`).
List<String> get kitKnownTypes => kKindByType.keys.toList(growable: false);

/// A stable small number from a string — a cover's cloth depth is
/// `kitCoverHash(id) % 4`. Web `hash()` (`kit/d/format.js`):
/// `h = (h * 31 + charCode) >>> 0` over UTF-16 code units, unsigned 32-bit.
int kitCoverHash(String s) {
  var h = 0;
  for (final c in s.codeUnits) {
    h = (h * 31 + c) & 0xFFFFFFFF;
  }
  return h;
}

// ── The binding ──────────────────────────────────────────────────────────────

/// What a shelf's color paints on a thing that is bound (web `shelfPaint`): the
/// cloth, what is printed on it, and for the two pale cloths a deep one, which is
/// that color as ink on paper and as the dark round a film.
///
/// **One value in both themes.** A cover was bound, and the lamp does not change
/// it. So it is made from the color as it is STORED, a name (or, from before the
/// names, a hex), and never from [AppColors.shelfColor], which is that name
/// resolved for a page.
@immutable
class KitCloth {
  final Color cloth, print;
  final Color? _deep;

  const KitCloth._(this.cloth, this.print, [this._deep]);

  /// A source on no shelf.
  static const none = KitCloth._(AppColors.clothNone, AppColors.coverPaper50);

  factory KitCloth.of(String? stored) {
    final name = stored?.trim();
    if (name == null) return none;
    final cloth = AppColors.coverCloths[name];
    if (cloth != null) {
      return AppColors.paleCloths.contains(name)
          ? KitCloth._(cloth, AppColors.clothDark,
              mixOklab(cloth, AppColors.clothDark, 0.46))
          : KitCloth._(cloth, AppColors.coverPaper50);
    }
    // A legacy hex has no cloth of its own: it is pressed into the ink until
    // paper reads on it.
    final hex = AppColors.legacyHex(name);
    return hex == null
        ? none
        : KitCloth._(mixOklab(hex, AppColors.coverInk700, 0.38),
            AppColors.coverPaper50);
  }

  Color get deep => _deep ?? cloth;
  bool get pale => _deep != null;

  // `data-tone`: only the lightness moves, so a deep one is never a gray one.
  static const _tones = [0.0, -0.03, 0.018, -0.06];

  /// The same dye a little deeper or lighter by [tone] (`kitCoverHash(id) % 4`),
  /// so ten volumes of one shelf are ten volumes.
  KitCloth toned(int tone) => tone % 4 == 0
      ? this
      : KitCloth._(stepLightness(cloth, _tones[tone % 4]), print, _deep);

  @override
  bool operator ==(Object other) =>
      other is KitCloth &&
      other.cloth == cloth &&
      other.print == print &&
      other._deep == _deep;

  @override
  int get hashCode => Object.hash(cloth, print, _deep);
}

/// How wide [title]'s longest word is, in ems of the title's face (web
/// `longestWordEms`). A word stands whole on its cover: each object knows its room
/// and sets the title down to it, where one a letter too long dropped that letter
/// onto a line of its own (*Fundamental / s*).
double kitLongestWordEms(String title) {
  var most = 1.0;
  for (final word in title.split(RegExp(r'[\s/–—-]+'))) {
    var sum = 0.0;
    for (final rune in word.runes) {
      final c = String.fromCharCode(rune);
      sum += _wide[c] ??
          (_capOrDigit.hasMatch(c)
              ? 0.68
              : _narrow.hasMatch(c)
                  ? 0.38
                  : 0.55);
    }
    most = math.max(most, sum);
  }
  return (most * 100).round() / 100;
}

const _wide = {'m': 0.92, 'w': 0.92, 'M': 0.95, 'W': 1.05};
final _capOrDigit = RegExp(r'[A-Z0-9]');
final _narrow = RegExp(r"[iljtfrI.,'’:;!()]");

// ── Raw colour the cover prints with ─────────────────────────────────────────

const _paper = AppColors.coverPaper50;
const _ink = AppColors.coverInk700;
const _inkSoft = AppColors.coverInk400;
const _ink800 = AppColors.coverInk800;
const _black = Color(0xFF000000); // literal-ok: the reference's rgba(0,0,0,a) shades on the cover's cloth — only ever used under an alpha, as a scrim
const _white = Color(0xFFFFFFFF); // literal-ok: the reference's rgba(255,255,255,a) sheens on the cover's cloth — only ever used under an alpha, as a scrim

Color _shade(double a) => _black.withValues(alpha: a);
Color _sheen(double a) => _white.withValues(alpha: a);
Color _a(Color c, double a) => c.withValues(alpha: a);

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Web `fmt.short` (`Oct 30`), local time; '' where nothing was stamped.
String _short(int? ms) {
  if (ms == null || ms == 0) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${_months[d.month - 1]} ${d.day}';
}

String _titleOf(Document d) => d.title.isEmpty ? 'Untitled' : d.title;

// `.cv` 2/5/5/2, `.cv-flat` 4, `.cv-print` 2.
const _flat = {
  'type', 'slides', 'photo', 'prints', 'screen', 'vertical', 'sleeve', //
  'tape', 'reel',
};
BorderRadius _radiusOf(String k, [double grow = 0]) {
  if (k == 'print') return BorderRadius.circular(2 + grow);
  if (_flat.contains(k)) return BorderRadius.circular(4 + grow);
  return BorderRadius.only(
    topLeft: Radius.circular(2 + grow),
    bottomLeft: Radius.circular(2 + grow),
    topRight: Radius.circular(5 + grow),
    bottomRight: Radius.circular(5 + grow),
  );
}

// ── The cover ────────────────────────────────────────────────────────────────

/// One source as the object its type is (§33): aspect 7/10, filling its width.
/// Hidden from assistive technology — the item around it names it.
class KitCover extends StatelessWidget {
  final Document doc;

  /// The home shelf's color as it is stored ([KitCloth.of]); null → the plain
  /// cloth.
  final String? shelf;

  // 0..1 — the item's hover lift, which deepens the cover's own shadow.
  final double _lift;

  // §53's sync seal on the object's lower right (Grid's cover item only).
  final Widget? _mark;

  /// How much is printed on it.
  final KitCoverPrint print;

  const KitCover({
    super.key,
    required this.doc,
    this.shelf,
    this.print = KitCoverPrint.whole,
  }) : _lift = 0,
       _mark = null;

  const KitCover._lifted({
    required this.doc,
    this.shelf,
    required double lift,
    Widget? mark,
    this.print = KitCoverPrint.whole,
  }) : _lift = lift,
       _mark = mark;

  @override
  Widget build(BuildContext context) {
    final dark = Tokens.of(context).isDark;
    final (k, label) = kitCoverOf(doc.type);
    final bind = KitCloth.of(shelf).toned(kitCoverHash(doc.id));
    final author = doc.author;
    final date = _short(doc.createdAt);
    return ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: 7 / 10,
        child: LayoutBuilder(builder: (context, box) {
          final f = _F(
            w: box.maxWidth,
            bind: bind,
            label: label,
            title: _titleOf(doc),
            by: (author == null || author.isEmpty) ? label : author,
            // The author's place on a note, an image and a set; the label
            // where nothing was stamped.
            date: date.isEmpty ? label : date,
            print: print,
            t: Tokens.of(context),
          );
          return _frame(f, k,
              dark: dark,
              lift: _lift,
              unread: doc.viewCount == 0 && print == KitCoverPrint.whole,
              mark: _mark);
        }),
      ),
    );
  }
}

/// How much of a cover is printed (§33). Beside a passage of a letter it says
/// where the words came from and no more: its title and author, without the
/// kind, the feather or a ribbon. In a sent letter's row it is 26 wide, and is
/// only its cloth and its shape.
enum KitCoverPrint { whole, name, none }

/// §33 Cover lead's three widths (ADR-306) — one per host, web `CoverLead`'s
/// `size` (`.cvl`, `.cvl-s`, `.cvl-l`).
enum KitCoverLeadSize {
  /// 30 — a row that names a source: an import row, a held import, a file in
  /// the cloud picker, Quick Add's and onboarding's rows, the source sheet's
  /// head, an Ask citation, a program's picks and sources, the map
  /// inspector's identity.
  row(30),

  /// 22 — a dense row or one line of text: a Quick Search result, a Search
  /// passage's meta row, a readings day's passage head, an Activity line, a
  /// volume in the map's lists and hover card.
  small(22),

  /// 16 — only inside a pill: the map's relation chips.
  line(16);

  const KitCoverLeadSize(this.width);
  final double width;
}

/// §33 **Cover lead** (5.59.0, ADR-213; every host since ADR-306; web
/// `CoverLead`) — the object at a row's size, and **the one mark for a
/// source** wherever a row, a line or a chip names one without being §32's
/// register row. §6.4's plate is retired: nothing else stands for a source.
///
/// Its words are hidden, because they cannot be read at these widths and the
/// row says them, but its **title is set**: two short lines where the title
/// stands, so a cloth object reads as a book with its title on it and never
/// as a blank block in its shelf's colour (in a brick shelf, the red box
/// again). Its ribbon is not drawn. Below 30 the radii and the shadow shrink
/// and the seal is not drawn.
///
/// [shelf] is a home shelf's color the host already holds, as it is stored. Left
/// null, the document's home shelf is looked up app-wide ([KitHomeShelf]), so
/// a host that reads no shelves still draws it; a source on no shelf, and a
/// row whose document does not exist yet, take the plain cloth. Before a document exists
/// [type] is what it will become (`uploadSourceType`, `mimeSourceType`,
/// `pendingCoverType`); once one does, the document's own `type`.
class KitCoverLead extends StatelessWidget {
  final String id;
  final String type;
  final String? shelf;
  final KitCoverLeadSize size;

  const KitCoverLead({
    super.key,
    required this.id,
    required this.type,
    this.shelf,
    this.size = KitCoverLeadSize.row,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Tokens.of(context).isDark;
    final (k, label) = kitCoverOf(type);
    final bind = KitCloth.of(shelf ?? KitHomeShelf.of(context, id))
        .toned(kitCoverHash(id));
    final w = size.width;
    // Web hands the cover `{id, type}` alone, so its hidden words are
    // "Untitled", the label for the author and no date — laid out, as
    // `visibility: hidden` lays them out, so the set title stands where web's
    // does.
    final f = _F(
        w: w, bind: bind, label: label, title: 'Untitled', by: label,
        date: '', lead: true, t: Tokens.of(context));
    return ExcludeSemantics(
      child: SizedBox(
        width: w,
        height: f.h,
        child: _frame(f, k, dark: dark, lift: 0, unread: false),
      ),
    );
  }
}

/// The shelf each document lives on, for a §33 Cover lead not handed its
/// cloth (ADR-306; web `shared/homeShelf.js`). A row that names a source — a
/// search result, a citation, an activity line, a program's pick — draws it
/// in its home shelf's cloth, and none of those screens holds the shelves:
/// `HomeShelfScope` (`widgets/home_shelf_scope.dart`) fills this once, at the
/// app's root, from `kitShelfModel(…).homeOf`. Outside it (a bare widget
/// test) every lead takes the plain cloth, as §33 says of a source with no home.
class KitHomeShelf extends InheritedWidget {
  /// Document id → its home shelf's stored colour NAME (null: a shelf with
  /// none). Unshelved documents, and ids that are no document, are absent.
  final Map<String, String?> colorOf;

  const KitHomeShelf({super.key, required this.colorOf, required super.child});

  /// The home shelf's color for [docId], as it is stored; null is none.
  static String? of(BuildContext context, String docId) => context
      .dependOnInheritedWidgetOfExactType<KitHomeShelf>()
      ?.colorOf[docId];

  // A documents snapshot rebuilds the scope; a lead redraws only when a home
  // actually moved.
  @override
  bool updateShouldNotify(KitHomeShelf old) => !mapEquals(old.colorOf, colorOf);
}

/// The documents the app holds, by id, for what names a source by its id alone:
/// a letter's passages, and the letters already sent (web `useHeldDocs`).
/// `HomeShelfScope` fills it beside [KitHomeShelf].
class KitHeldDocs extends InheritedWidget {
  /// Id → the document; absent: deleted since, or past the window. Null: the
  /// read has not answered (or was refused), and nothing is known of any.
  final Map<String, Document>? docs;

  const KitHeldDocs({super.key, required this.docs, required super.child});

  static Map<String, Document>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitHeldDocs>()?.docs;

  @override
  bool updateShouldNotify(KitHeldDocs old) => !identical(old.docs, docs);
}

/// The cover of a source named by its id alone, bound in its home shelf's
/// cloth (web `SourceCover`): a passage in a letter, a letter already sent.
/// [title] is what the letter calls it, for a source the library no longer
/// holds: a plain volume with its name on it. Until the library has been read
/// it is an empty one, so a cover that is another source's, or another shelf's
/// color, is never seen first. No ribbon: it says where words came from, and
/// not what is left to read.
class KitSourceCover extends StatelessWidget {
  final String? id;
  final String title;
  final KitCoverPrint print;

  /// 0..1 — as [KitCoverObject.lift].
  final double lift;

  const KitSourceCover({
    super.key,
    required this.id,
    this.title = '',
    this.print = KitCoverPrint.name,
    this.lift = 0,
  });

  @override
  Widget build(BuildContext context) {
    final held = KitHeldDocs.of(context);
    if (held == null) {
      return ExcludeSemantics(
        child: AspectRatio(
          aspectRatio: 7 / 10,
          child: DecoratedBox(
            key: const ValueKey('cover-wait'),
            decoration: BoxDecoration(
              // `currentColor` is the words' beside it.
              color: tint(
                DefaultTextStyle.of(context).style.color ??
                    Tokens.of(context).fg,
                0.12,
              ),
              borderRadius: print == KitCoverPrint.none
                  ? _rowRadius
                  : _besideRadius,
            ),
          ),
        ),
      );
    }
    final doc = held[id] ??
        Document(
          id: id ?? title,
          userId: '',
          title: title,
          type: 'epub',
          status: DocumentStatus.complete,
          author: '\u00a0',
          viewCount: 1,
        );
    return KitCover._lifted(
      doc: doc,
      shelf: KitHomeShelf.of(context, doc.id),
      lift: lift,
      print: print,
    );
  }
}

/// What a sent letter drew from (web `LetterCovers`): the first three sources
/// it names, 26 wide and 5 apart — their cloth and their shape. Nothing where it
/// names none.
class KitLetterCovers extends StatelessWidget {
  final List<String> ids;
  const KitLetterCovers(this.ids, {super.key});

  @override
  Widget build(BuildContext context) {
    if (ids.isEmpty) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, id) in ids.take(3).indexed) ...[
            if (i > 0) const SizedBox(width: 5),
            SizedBox(
              width: 26,
              child: KitSourceCover(id: id, print: KitCoverPrint.none),
            ),
          ],
        ],
      ),
    );
  }
}

/// A cover's geometry and words: `w` the cover's width, `h` its height, `em`
/// the reference's `10.4cqi`. [lead]: a §33 Cover lead — the words hidden,
/// the title set, the ribbon never drawn.
class _F {
  final double w;
  final KitCloth bind;
  final String label, title, by, date;
  final bool lead;
  final KitCoverPrint print;

  /// The theme, for the serif's weight ([SerifRole]); a cover's colours are
  /// its own in both.
  final Tokens t;

  const _F({
    required this.w,
    required this.bind,
    required this.label,
    required this.title,
    required this.by,
    required this.date,
    this.lead = false,
    this.print = KitCoverPrint.whole,
    required this.t,
  });

  double get h => w * 10 / 7;
  double get em => w * 0.104;

  Color get cloth => bind.cloth;

  /// What is printed on the cloth, and the line round it (`--cv-line`).
  Color get ink => bind.print;
  Color get line => tint(ink, 0.28);

  /// The kind, the feather and a book's short rule are drawn.
  bool get dressed => print == KitCoverPrint.whole;

  /// The title and the author are drawn.
  bool get named => print != KitCoverPrint.none;

  /// `--cv-fit`: what share of its size the title is set at, so that its longest
  /// word fits [room], in ems (`--cv-w`).
  double fit(double room) =>
      (room / kitLongestWordEms(title)).clamp(0.66, 1.0);

  /// A lead below a row's 30 (`.cvl-s`, `.cvl-l`): the radii and the shadow
  /// shrink, and the seal (a 2px speck) is not drawn.
  bool get small => lead && w < 30;
}

// `.cvl-s .cv` 1/3/3/1, `.cvl-s .cv-flat` 2 (a print is flat too).
BorderRadius _smallRadiusOf(String k) =>
    k == 'print' || _flat.contains(k)
        ? BorderRadius.circular(2)
        : const BorderRadius.only(
            topLeft: Radius.circular(1),
            bottomLeft: Radius.circular(1),
            topRight: Radius.circular(3),
            bottomRight: Radius.circular(3),
          );

Widget _frame(_F f, String k,
    {required bool dark,
    required double lift,
    required bool unread,
    Widget? mark}) {
  final radius = switch (f.print) {
    KitCoverPrint.whole => f.small ? _smallRadiusOf(k) : _radiusOf(k),
    KitCoverPrint.name => _besideRadius,
    KitCoverPrint.none => _rowRadius,
  };
  // On the dark page a deep cloth is close to the page itself, so a hair of light
  // goes round every one; by day a §33 Cover lead has one small shadow.
  final rest = f.lead
      ? [
          if (dark)
            BoxShadow(color: _sheen(0.13), spreadRadius: 1)
          else
            BoxShadow(
                color: _a(_ink, f.small ? 0.26 : 0.28),
                offset: const Offset(0, 1),
                blurRadius: f.small ? 1.5 : 2),
        ]
      : dark
      ? [
          BoxShadow(color: _sheen(0.13), spreadRadius: 1),
          BoxShadow(
              color: _shade(0.7),
              offset: const Offset(0, 12),
              blurRadius: 22,
              spreadRadius: -12),
        ]
      : [
          BoxShadow(
              color: _a(_ink800, 0.08),
              offset: const Offset(0, 1),
              blurRadius: 1),
          BoxShadow(
              color: _a(_ink800, 0.5),
              offset: const Offset(0, 12),
              blurRadius: 20,
              spreadRadius: -12),
        ];
  // `--lift-up`.
  final lifted = dark
      ? [
          BoxShadow(color: _sheen(0.13), spreadRadius: 1),
          BoxShadow(
              color: _shade(0.8),
              offset: const Offset(0, 22),
              blurRadius: 30,
              spreadRadius: -14),
        ]
      : [
          BoxShadow(
              color: _a(_ink800, 0.08),
              offset: const Offset(0, 1),
              blurRadius: 1),
          BoxShadow(
              color: _a(_ink800, 0.55),
              offset: const Offset(0, 22),
              blurRadius: 28,
              spreadRadius: -14),
        ];
  final shadows = !f.named
      ? const <BoxShadow>[]
      : lift <= 0
      ? rest
      : BoxShadow.lerpList(rest, lifted, lift.clamp(0, 1))!;

  // Below a legible size a cover has nothing to draw but the cloth. A lead
  // draws its object at every width (ADR-306): a document's band, a
  // notebook's page, a cassette — at 22 and 16 as at 30, or the bare cloth is
  // the plain block in its shelf's colour the plate's retirement removed.
  final drawn = f.lead || f.w >= 24;
  return DecoratedBox(
    decoration: BoxDecoration(borderRadius: radius, boxShadow: shadows),
    child: ClipRRect(
      borderRadius: radius,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ..._ground(f, k),
          // `inset -1px 0 0 rgba(255,255,255,.06)` — the fore-edge catch.
          if (f.named)
            Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: 1,
                child: ColoredBox(color: _sheen(0.06))),
          if (drawn) ..._parts(f, k),
          // `.lt-cv .cv` casts nothing: a hair of light inside its own edge.
          if (!f.named)
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: _sheen(0.08)),
              ),
            ),
          if (unread)
            Positioned(
              top: 0,
              right: 0.12 * f.w,
              width: 0.11 * f.w,
              height: 0.17 * f.h,
              child: ClipPath(
                key: const ValueKey('cover-ribbon'),
                clipper: const _RibbonClip(),
                child: const ColoredBox(color: AppColors.coverRibbon),
              ),
            ),
          // §53's seal (`.sync-cover`): 22 round at right 7%, bottom 5%,
          // inside the object so it lifts with it.
          if (mark != null)
            Positioned(
              right: 0.07 * f.w,
              bottom: 0.05 * f.h,
              height: 22,
              child: mark,
            ),
        ],
      ),
    ),
  );
}

// `.lc-p-c .cv`, `.lf-c .cv` 1/4/4/1; `.lt-cv .cv` 1/3/3/1.
const _besideRadius = BorderRadius.horizontal(
    left: Radius.circular(1), right: Radius.circular(4));
const _rowRadius = BorderRadius.horizontal(
    left: Radius.circular(1), right: Radius.circular(3));

// The ground each object is printed on.
List<Widget> _ground(_F f, String k) {
  final cloth = f.cloth;
  switch (k) {
    case 'epub':
    case 'pdf':
    case 'web':
      // `.cv` — cloth, with the spine's shade and catch at the hinge.
      return [
        ColoredBox(color: cloth),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [_shade(0.24), _shade(0.06), _sheen(0.08), _sheen(0)],
              stops: const [0, 0.05, 0.075, 0.12],
            ),
          ),
        ),
      ];
    case 'note':
      // `.cv-note` — ruled paper with a cloth spine.
      return [
        const ColoredBox(color: AppColors.coverPaper100),
        CustomPaint(painter: _RulesPainter(1.9 * f.em, _a(_ink, 0.09))),
        Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 0.09 * f.w,
            child: ColoredBox(color: cloth)),
        Positioned(
            left: 0.09 * f.w,
            top: 0,
            bottom: 0,
            width: 0.008 * f.w,
            child: ColoredBox(color: _shade(0.14))),
      ];
    case 'print':
      // `.cv-print` — a white print, warming toward its foot.
      return [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                _paper,
                mixOklab(_paper, AppColors.coverInk300, 0.88),
              ],
            ),
          ),
        ),
      ];
    case 'vertical':
      return [
        ColoredBox(color: mixOklab(cloth, _ink800, 0.5)),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_sheen(0.05), _shade(0.14)],
            ),
          ),
        ),
      ];
    case 'reel':
      return [
        ColoredBox(
            color: f.bind.pale ? f.bind.deep : mixOklab(cloth, _ink800, 0.7)),
      ];
    default:
      // `.cv-flat` — cloth under a top-lit sheen.
      return [
        ColoredBox(color: cloth),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_sheen(0.07), _shade(0.1)],
            ),
          ),
        ),
      ];
  }
}

List<Widget> _parts(_F f, String k) {
  switch (k) {
    case 'epub':
      return _epub(f);
    case 'pdf':
      return _pdf(f);
    case 'web':
      return _web(f);
    case 'type':
      return _typescript(f);
    case 'slides':
      return _slides(f);
    case 'photo':
      return _photo(f);
    case 'prints':
      return _prints(f);
    case 'screen':
      return _screen(f);
    case 'print':
      return _print(f);
    case 'vertical':
      return _vertical(f);
    case 'sleeve':
      return _sleeve(f);
    case 'tape':
      return _tape(f);
    case 'reel':
      return _reel(f);
    default:
      return _note(f);
  }
}

// ── The printed words ────────────────────────────────────────────────────────

/// `.cv-eb` — mono caps .56em, 0.2em tracking, opacity .94 (§33: the smallest
/// dim that clears 4.5:1 on every cloth), one line.
Widget _eyebrow(_F f, {Color? color, double opacity = 0.94, IconData? icon}) {
  if (!f.dressed) return const SizedBox.shrink();
  final size = 0.56 * f.em;
  final ink = color ?? f.ink;
  final c = _a(ink, ink.a * opacity);
  final text = Text(
    f.label.toUpperCase(),
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.clip,
    textScaler: TextScaler.noScaling,
    // Its line is a share of its own size, so a cover is one drawing at every size.
    style: AppTheme.mono(
            fontSize: size, letterSpacing: 0.2 * size, height: 2.42, color: c)
        .copyWith(leadingDistribution: TextLeadingDistribution.even),
  );
  if (icon == null) return _hidden(f, text);
  return _hidden(
    f,
    Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        KitIcon(icon, size: size, color: c),
        SizedBox(width: 0.4 * size),
        Flexible(child: text),
      ],
    ),
  );
}

/// `.cvl .cv-eb, .cvl .cv-a { visibility: hidden }` — a lead's words keep
/// their place and draw nothing. An empty one takes no place at all, as an
/// empty flex item has no height (web's lead has no date to print).
Widget _hidden(_F f, Widget words, {bool empty = false}) {
  if (!f.named) return const SizedBox.shrink();
  if (!f.lead) return words;
  if (empty) return const SizedBox.shrink();
  return Opacity(opacity: 0, child: words);
}

/// ADR-306: a lead's title is SET (`.cvl .cv-t::after`) — the words hidden in
/// their place, and over their top a box `max(3px, 15%)` of the cover's width
/// tall holding two bars `max(1px, 30%)` of it thick: 84% of the title's
/// width at its top, 56% at its foot, from the start (centred on a book).
/// Paper at .8 on cloth; ink at .4 on a paper face ([onPaper]: a notebook's
/// page, a document's band, a typescript, a slide, a print's margin, a
/// cassette's label — the objects whose title is printed in ink).
Widget _set(_F f, Widget title,
    {required bool onPaper, bool centred = false}) {
  if (!f.named) return const SizedBox.shrink();
  if (!f.lead) return title;
  final box = math.max(3.0, 0.15 * f.w);
  final bar = math.max(1.0, 0.3 * box);
  final color = onPaper ? _a(_ink, 0.4) : _a(_paper, 0.8);
  Widget line(double share) => FractionallySizedBox(
        widthFactor: share,
        child: SizedBox(height: bar, child: ColoredBox(color: color)),
      );
  return LayoutBuilder(builder: (context, c) {
    final hidden = Opacity(opacity: 0, child: title);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // The title spans its column as web's block does; a book's centres
        // and shrinks to its words (`.cv-epub .cv-in { align-items: center }`).
        if (centred || !c.maxWidth.isFinite)
          hidden
        else
          SizedBox(width: c.maxWidth, child: hidden),
        Positioned(
          key: const ValueKey('cover-set-title'),
          top: 0,
          left: 0,
          right: 0,
          height: box,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment:
                centred ? CrossAxisAlignment.center : CrossAxisAlignment.start,
            children: [line(0.84), line(0.56)],
          ),
        ),
      ],
    );
  });
}

/// `.cv-t` — serif `title`, line-height 1.16, clamped (5 lines; 3 in a caption),
/// set down to what its longest word has [room] for. Its lines are of about one
/// length (`text-wrap: balance`) but on a document's band ([balance] off:
/// web sets that one `pretty`).
Widget _title(
  _F f, {
  double size = 1,
  required double room,
  int lines = 5,
  double height = 1.16,
  Color? color,
  bool italic = false,
  SerifRole role = SerifRole.title,
  TextAlign align = TextAlign.start,
  bool balance = true,
}) {
  // `.cv` sets no tracking: web's title is `letter-spacing: normal`. Left
  // null, it took the page's body tracking (0.3) — 5px wider over a caption's
  // line, enough to push "book, three pages" to a third.
  final style = AppTheme.serif(
    role,
    f.t,
    fontSize: size * f.em * f.fit(room),
    height: height,
    color: color ?? f.ink,
    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    letterSpacing: 0,
  );
  return _set(
      f,
      _Clamp(f.title,
          style: style, lines: lines, align: align, balance: balance),
      onPaper: color == _ink, centred: align == TextAlign.center);
}

/// `.cv-a` — serif italic .8em, one line, ellipsis.
Widget _authorSerif(_F f, String s,
        {double size = 0.8,
        Color? color,
        TextAlign align = TextAlign.start}) =>
    _hidden(
      f,
      _oneLine(
        s,
        AppTheme.serif(
            SerifRole.aside,
            f.t,
            fontSize: size * f.em,
            fontStyle: FontStyle.italic,
            height: 1.25,
            letterSpacing: 0, // `.cv` sets none, as the title
            color: color ?? f.ink),
        align: align,
      ),
      empty: s.isEmpty,
    );

/// `.cv-a` set in mono — `.cv-flat .cv-a` (.54em, .1em, caps, opacity .94, §33)
/// and the note's and broadside's variants.
Widget _authorMono(
  _F f,
  String s, {
  double size = 0.54,
  double tracking = 0.1,
  bool caps = true,
  Color? color,
  double opacity = 0.94,
}) =>
    _hidden(
      f,
      _oneLine(
        caps ? s.toUpperCase() : s,
        AppTheme.mono(
          fontSize: size * f.em,
          letterSpacing: tracking * size * f.em,
          height: 1.25,
          color: tint(color ?? f.ink, opacity),
        ),
      ),
      empty: s.isEmpty,
    );

Widget _oneLine(String s, TextStyle style, {TextAlign align = TextAlign.start}) =>
    Text(
      s,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      textAlign: align,
      textScaler: TextScaler.noScaling,
      style: style,
    );

/// `.cv-seal` — the feather, 1em, at .7. Not drawn on a lead below 30
/// (`.cvl-s .cv-seal { display: none }`): a 2px speck.
Widget _seal(_F f) => f.small || !f.dressed
    ? const SizedBox.shrink()
    : KitQuill(size: f.em, color: _a(f.ink, 0.7));

/// A title clamped to [lines] AND to the lines its slot can hold: CSS clips an
/// overfull flex column silently, where a Flutter column would overflow — so a
/// title in a flexible slot takes whole lines only.
class _Clamp extends StatelessWidget {
  final String text;
  final TextStyle style;
  final int lines;
  final TextAlign align;
  final bool balance;

  const _Clamp(this.text,
      {required this.style,
      required this.lines,
      required this.align,
      this.balance = false});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final line = (style.fontSize ?? 12) * (style.height ?? 1.2);
      var n = lines;
      if (box.maxHeight.isFinite && line > 0) {
        n = math.max(1, math.min(lines, (box.maxHeight / line + 1e-6).floor()));
      }
      // `.cv-t { hyphens: auto }`: the kit breaks the lines (see
      // shared/hyphenate.dart), so the title keeps web's line count — an
      // image set's "Kitchen note-/book, three pages" is two lines, not three
      // climbing into its prints.
      final merged = DefaultTextStyle.of(context).style.merge(style);
      final set = box.maxWidth.isFinite
          ? _broken(merged, box.maxWidth, n)
          : (said: text, width: box.maxWidth);
      final words = Text(
        set.said,
        maxLines: n,
        overflow: TextOverflow.ellipsis,
        textAlign: align,
        textScaler: TextScaler.noScaling,
        style: style,
      );
      if (set.width >= box.maxWidth) return words;
      // Balanced, the title is still as wide as its column: a lead's bars are
      // a share of it.
      return Align(
        alignment: align == TextAlign.center
            ? Alignment.topCenter
            : Alignment.topLeft,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: set.width),
          child: words,
        ),
      );
    });
  }

  // Keyed by everything the layout reads: a wall rebuilds every cover on
  // each frame of a lift, and the answer does not move.
  static final Map<String, ({String said, double width})> _seen = {};

  /// The title as it is set, and the width it is set to.
  ({String said, double width}) _broken(TextStyle merged, double width, int n) {
    final key = '${merged.hashCode}|$width|$n|$balance|$text';
    final hit = _seen[key];
    if (hit != null) return hit;
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    );
    // A line fits when the engine, at this width, keeps it on one line.
    bool fits(String line) {
      tp.text = TextSpan(text: line, style: merged);
      tp.layout(maxWidth: width);
      return tp.computeLineMetrics().length == 1;
    }

    // Only a hyphen in the lines shown changes the title: without one the
    // engine's own greedy wrap is the same lines, and the text stays the
    // title, byte for byte.
    final lines = hyphenatedLines(text, fits);
    var out = (
      said:
          lines.take(n).any((l) => l.broke) ? clampHyphenated(lines, n) : text,
      width: width,
    );
    if (balance && lines.length > 1 && lines.length <= 10) {
      // The narrowest the title goes in as many lines, no word overrunning —
      // as many as it takes, also where fewer are shown. Safari's lines, title
      // for title; Chrome differs where a word could be hyphenated.
      // Asked by each line's own width, kept, so the search measures little.
      final wide = <String, double>{};
      double of(String line) => wide[line] ??= () {
            tp.text = TextSpan(text: line, style: merged);
            tp.layout();
            return tp.width;
          }();
      var lo = 0.0, hi = width;
      while (hi - lo > 1) {
        final mid = (lo + hi) / 2;
        final at = hyphenatedLines(text, (l) => of(l) <= mid);
        if (at.length > lines.length || at.any((l) => of(l.text) > mid)) {
          lo = mid;
        } else {
          hi = mid;
          out = (
            said: at.take(n).any((l) => l.broke)
                ? clampHyphenated(at, n)
                : text,
            width: mid,
          );
        }
      }
    }
    tp.dispose();
    if (_seen.length > 512) _seen.clear();
    return _seen[key] = out;
  }
}

// A title that takes the slot's remaining height, from its top.
Widget _fill(Widget title) =>
    Expanded(child: Align(alignment: Alignment.topLeft, child: title));

// ── The fourteen objects ─────────────────────────────────────────────────────

/// `.cv-epub` — a cloth book: framed binding, title, a short rule, author, the
/// feather seal.
List<Widget> _epub(_F f) {
  final e = f.em;
  return [
    Positioned(
      left: 0.11 * f.w,
      top: 0.06 * f.h,
      right: 0.07 * f.w,
      bottom: 0.06 * f.h,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: f.line),
          borderRadius: BorderRadius.circular(1),
        ),
        child: Padding(
          padding:
              EdgeInsets.fromLTRB(0.06 * f.w, 0.12 * f.w, 0.06 * f.w, 0.09 * f.w),
          child: Column(
            children: [
              _eyebrow(f),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                        child: _title(f,
                            size: 1.1, room: 5.7, align: TextAlign.center)),
                    if (f.dressed)
                      Padding(
                        padding:
                            EdgeInsets.only(top: 0.7 * e, bottom: 0.55 * e),
                        child: FractionallySizedBox(
                          widthFactor: 0.16,
                          child: SizedBox(
                              height: 1,
                              child: ColoredBox(color: _a(f.ink, 0.55))),
                        ),
                      )
                    else if (f.named)
                      // `.lc-p-c .cv-epub .cv-a { margin-top: .5em }`
                      SizedBox(height: 0.5 * 0.8 * e),
                    _authorSerif(f, f.by, align: TextAlign.center),
                  ],
                ),
              ),
              // `.cv-epub .cv-seal { margin-top: .4em }` — the margin is the
              // seal's own, and goes with it below 30.
              if (!f.small && f.dressed) ...[
                SizedBox(height: 0.4 * e),
                _seal(f),
              ],
            ],
          ),
        ),
      ),
    ),
  ];
}

/// `.cv-pdf` — a paper band across the cloth, the seal at its foot.
List<Widget> _pdf(_F f) {
  final e = f.em;
  return [
    Positioned(top: 0.09 * f.h, left: 0.13 * f.w, child: _eyebrow(f)),
    Positioned(
      left: 0,
      right: 0,
      top: 0.27 * f.h,
      height: 0.46 * f.h,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _paper,
          border: Border.symmetric(
              horizontal: BorderSide(color: _shade(0.1))),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(0.13 * f.w, 0, 0.09 * f.w, 0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: _title(f,
                    size: 1.02,
                    room: 6.95,
                    lines: 4,
                    color: _ink,
                    balance: false),
              ),
              SizedBox(height: 0.35 * 0.78 * e),
              _authorSerif(f, f.by, size: 0.78, color: _inkSoft),
            ],
          ),
        ),
      ),
    ),
    Positioned(bottom: 0.08 * f.h, left: 0.13 * f.w, child: _seal(f)),
  ];
}

/// `.cv-web` — a broadside: link-glyph eyebrow, title, author under a rule.
List<Widget> _web(_F f) {
  final e = f.em;
  return [
    Positioned.fill(
      child: Padding(
        padding:
            EdgeInsets.fromLTRB(0.14 * f.w, 0.12 * f.w, 0.10 * f.w, 0.10 * f.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _eyebrow(f, icon: Icons.link),
            SizedBox(height: 0.75 * 1.16 * e * f.fit(5.95)),
            _fill(_title(f, size: 1.16, room: 5.95, height: 1.1)),
            if (f.named)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: f.line)),
                ),
                child: Padding(
                  padding: EdgeInsets.only(top: 0.6 * 0.56 * e),
                  child: _authorMono(f, f.by,
                      size: 0.56, tracking: 0.12, opacity: 1),
                ),
              ),
          ],
        ),
      ),
    ),
  ];
}

/// `.cv-note` — a ruled notebook with a cloth spine (the ground draws both).
List<Widget> _note(_F f) {
  final e = f.em;
  return [
    Positioned.fill(
      child: Padding(
        padding:
            EdgeInsets.fromLTRB(0.19 * f.w, 0.13 * f.w, 0.09 * f.w, 0.10 * f.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _eyebrow(f, color: f.bind.deep, opacity: 1),
            SizedBox(height: 0.6 * 1.12 * e * f.fit(6)),
            _fill(_title(f,
                size: 1.12,
                room: 6,
                italic: true,
                role: SerifRole.name,
                color: _ink)),
            _authorMono(f, f.date,
                size: 0.56, tracking: 0.1, color: _inkSoft, opacity: 1),
          ],
        ),
      ),
    ),
  ];
}

/// `.cv-type` — a typed page in its cloth folder, the corner turned.
List<Widget> _typescript(_F f) {
  final e = f.em;
  final cut = 1.3 * e;
  return [
    Positioned(
      left: 0.08 * f.w,
      right: 0.08 * f.w,
      top: 0.07 * f.h,
      bottom: 0,
      child: ClipPath(
        clipper: _CornerCutClip(cut),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: _paper),
            Positioned(
              top: 0,
              right: 0,
              width: cut,
              height: cut,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [
                      _a(_ink, 0),
                      _a(_ink, 0.2),
                      AppColors.coverPaper200,
                    ],
                    stops: const [0.5, 0.5, 0.64],
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                  0.11 * f.w, 0.18 * f.w, 0.11 * f.w, 0.12 * f.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _eyebrow(f, color: _inkSoft, opacity: 1),
                  SizedBox(height: 0.55 * e),
                  _fill(_set(
                    f,
                    _Clamp(
                      f.title.toUpperCase(),
                      lines: 5,
                      align: TextAlign.start,
                      style: AppTheme.mono(
                        fontSize: 0.72 * e * f.fit(6.1),
                        fontWeight: FontWeight.w500,
                        height: 1.42,
                        letterSpacing: 0.05 * 0.72 * e * f.fit(6.1),
                        color: _ink,
                      ),
                    ),
                    onPaper: true,
                  )),
                  SizedBox(height: 0.55 * e),
                  _authorMono(f, f.by, color: _inkSoft, opacity: 1),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  ];
}

/// `.cv-slides` — the title slide on its deck of two offset cards.
List<Widget> _slides(_F f) {
  final e = f.em;
  final dw = 0.76 * f.w;
  final card = BorderRadius.circular(0.28 * e);
  Widget under(double off, double paper) => Positioned.fill(
        child: Transform.translate(
          offset: Offset(off, -off),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: mixOklab(_paper, f.cloth, paper),
              borderRadius: card,
            ),
          ),
        ),
      );
  return [
    Positioned(
      left: 0.11 * f.w,
      top: 0.20 * f.h,
      width: dw,
      height: dw * 10 / 16,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          under(e, 0.34),
          under(0.5 * e, 0.64),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _paper,
                borderRadius: card,
                boxShadow: [
                  BoxShadow(
                    color: _a(_ink800, 0.45),
                    offset: Offset(0, 0.2 * e),
                    blurRadius: 0.5 * e,
                    spreadRadius: -0.1 * e,
                  ),
                ],
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 0.75 * e),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(
                      child: _title(f,
                          size: 0.84,
                          room: 6.5,
                          height: 1.15,
                          lines: 3,
                          color: _ink),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    _caption(f, [_eyebrow(f), _authorMono(f, f.by)]),
  ];
}

/// `.cv-cap` — the foot of a flat object.
Widget _caption(_F f, List<Widget> parts,
    {double left = 0.11,
    double right = 0.10,
    double bottom = 0.08,
    double gap = 0.38}) {
  return Positioned(
    left: left * f.w,
    right: right * f.w,
    bottom: bottom * f.h,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0) SizedBox(height: gap * f.em),
          parts[i],
        ],
      ],
    ),
  );
}

/// `.cv-ph` / `.cv-stk > i` — a print: a paper border, the cloth washed pale.
Widget _printFace(_F f) => DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: _paper, width: 0.32 * f.em),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          transform: const GradientRotation(-math.pi / 12), // 165deg
          colors: [
            mixOklab(f.cloth, _paper, 0.36),
            mixOklab(f.cloth, _paper, 0.62),
          ],
        ),
      ),
    );

/// `.cv-photo` — a photograph mounted on the cloth leaf by four corners.
List<Widget> _photo(_F f) {
  final e = f.em;
  final pw = 0.76 * f.w;
  return [
    Positioned(top: 0.085 * f.h, left: 0.11 * f.w, child: _eyebrow(f)),
    Positioned(
      top: 0.20 * f.h,
      left: 0.12 * f.w,
      width: pw,
      height: pw * 3 / 4,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: _printFace(f)),
          Positioned.fill(
            child: CustomPaint(
              painter: _MountCornersPainter(
                  size: e, inset: 0.32 * e - 0.52 * e, color: _a(_ink800, 0.62)),
            ),
          ),
        ],
      ),
    ),
    _caption(f, [
      _title(f, room: 7.4, italic: true, role: SerifRole.name, lines: 3),
      _authorMono(f, f.date),
    ]),
  ];
}

/// `.cv-prints` — prints in a loose stack.
List<Widget> _prints(_F f) {
  final e = f.em;
  final sw = 0.72 * f.w;
  // (rotation°, dx em, dy em, brightness lost)
  const sheets = [(-9.0, -0.2, 0.3, 0.1), (6.0, 0.3, -0.15, 0.05), (0.0, 0.0, 0.0, 0.0)];
  return [
    Positioned(top: 0.085 * f.h, left: 0.11 * f.w, child: _eyebrow(f)),
    Positioned(
      top: 0.22 * f.h,
      left: 0.14 * f.w,
      width: sw,
      height: sw * 3 / 4,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (deg, dx, dy, dim) in sheets)
            Positioned.fill(
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.rotationZ(deg * math.pi / 180)
                  ..multiply(Matrix4.translationValues(dx * e, dy * e, 0)),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: _a(_ink800, 0.35),
                        offset: Offset(0, 0.1 * e),
                        blurRadius: 0.35 * e,
                      ),
                    ],
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _printFace(f),
                      // `filter: brightness(.9)` is a black wash of .1.
                      if (dim > 0) ColoredBox(color: _shade(dim)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
    _caption(f, [
      _title(f, room: 7.4, italic: true, role: SerifRole.name, lines: 3),
      _authorMono(f, f.date),
    ]),
  ];
}

/// `.cv-screen` — a lit screen with a play mark, above its title.
List<Widget> _screen(_F f) {
  final e = f.em;
  final r = BorderRadius.circular(0.35 * e);
  return [
    Positioned.fill(
      child: Padding(
        padding:
            EdgeInsets.fromLTRB(0.10 * f.w, 0.10 * f.w, 0.09 * f.w, 0.09 * f.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                        color: _a(_ink800, 0.5), borderRadius: r),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: r,
                      gradient: RadialGradient(
                        center: Alignment.topCenter,
                        radius: 1.2,
                        colors: [_sheen(0.14), _sheen(0)],
                        stops: const [0, 0.7],
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: r,
                      border: Border.all(color: _a(_paper, 0.14)),
                    ),
                  ),
                  Center(
                    child: SizedBox(
                      width: 1.9 * e,
                      height: 1.9 * e,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                            color: _a(_paper, 0.92), shape: BoxShape.circle),
                        child: CustomPaint(
                            painter:
                                _PlayPainter(f.bind.deep, 0.62 * e, 0.72 * e)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 0.95 * e),
            _eyebrow(f),
            SizedBox(height: 0.45 * 1.04 * e * f.fit(7.1)),
            _fill(_title(f, size: 1.04, room: 7.1, lines: 3)),
            _authorMono(f, f.by),
          ],
        ),
      ),
    ),
  ];
}

/// `.cv-print` — a square print, its caption on the broad lower margin.
List<Widget> _print(_F f) {
  final e = f.em;
  final iw = 0.84 * f.w;
  return [
    Positioned(
      top: 0.07 * f.h,
      left: 0.08 * f.w,
      width: iw,
      height: iw,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: f.cloth),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.44, -0.64), // at 28% 18%
                radius: 1.0,
                colors: [_sheen(0.2), _sheen(0)],
                stops: const [0, 0.62],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
                border: Border.all(color: _a(_ink800, 0.08))),
          ),
          Positioned(
            left: 0.75 * 0.56 * e,
            bottom: 0.65 * 0.56 * e,
            child: _eyebrow(f),
          ),
        ],
      ),
    ),
    _caption(
      f,
      [
        _title(f,
            size: 0.94,
            room: 8.2,
            height: 1.18,
            italic: true,
            role: SerifRole.name,
            lines: 2,
            color: _ink),
        _authorMono(f, f.by,
            tracking: 0.04, caps: false, color: _inkSoft, opacity: 1),
      ],
      left: 0.09,
      right: 0.08,
      bottom: 0.07,
      gap: 0.3,
    ),
  ];
}

/// `.cv-vertical` — a tall frame with its segment bars, the caption over its foot.
List<Widget> _vertical(_F f) {
  final e = f.em;
  final fw = 0.70 * f.w, fh = 0.88 * f.h;
  final r = BorderRadius.circular(0.85 * e);
  return [
    Positioned(
      top: 0.06 * f.h,
      left: 0.15 * f.w,
      width: fw,
      height: fh,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: r,
          boxShadow: [
            BoxShadow(color: _a(_ink800, 0.55), spreadRadius: 0.18 * e),
          ],
        ),
        child: ClipRRect(
          borderRadius: r,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: f.bind.deep),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      _sheen(0.1),
                      _sheen(0),
                      _a(_ink800, 0),
                      _a(_ink800, 0.5),
                    ],
                    stops: const [0, 0.38, 0.38, 1],
                  ),
                ),
              ),
              Positioned(
                top: 0.05 * fh,
                left: 0.10 * fw,
                right: 0.10 * fw,
                child: Row(
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) SizedBox(width: 0.22 * e),
                      Expanded(
                        child: Container(
                          height: 0.13 * e,
                          decoration: BoxDecoration(
                            color: _a(_paper, i == 0 ? 0.9 : 0.32),
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Positioned(
                left: 0.10 * fw,
                right: 0.10 * fw,
                bottom: 0.07 * fh,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _eyebrow(f, color: _paper),
                    SizedBox(height: 0.3 * e),
                    _title(f, size: 0.84, room: 6.05, lines: 4, color: _paper),
                    SizedBox(height: 0.3 * e),
                    _authorMono(f, f.by,
                        tracking: 0.04, caps: false, color: _paper),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  ];
}

/// `.cv-sleeve` — a die-cut sleeve, the record showing.
List<Widget> _sleeve(_F f) {
  final e = f.em;
  final d = 0.58 * f.w;
  // `circle` gradients size to the farthest corner: half the square's diagonal.
  const corner = 0.7071;
  final label = mixOklab(f.cloth, _paper, 0.58);
  return [
    Positioned(
      top: 0.08 * f.h,
      left: 0.21 * f.w,
      width: d,
      height: d,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.coverInk600,
              boxShadow: [
                BoxShadow(
                  color: mixOklab(f.cloth, _ink800, 0.78),
                  spreadRadius: 0.3 * e,
                ),
              ],
            ),
          ),
          // The grooves: `repeating-radial-gradient(ink-700 0 1.3%, ink-600 1.3% 2.2%)`.
          const DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                radius: 0.022 * corner,
                tileMode: TileMode.repeated,
                colors: [
                  AppColors.coverInk700,
                  AppColors.coverInk700,
                  AppColors.coverInk600,
                  AppColors.coverInk600,
                ],
                stops: [0, 1.3 / 2.2, 1.3 / 2.2, 1],
              ),
            ),
          ),
          // The spindle, the label and its edge.
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                radius: corner,
                colors: [
                  _ink800,
                  _ink800,
                  label,
                  label,
                  _a(_ink800, 0.85),
                  _a(_ink800, 0.85),
                  _a(_ink800, 0),
                  _a(_ink800, 0),
                ],
                stops: const [0, 0.022, 0.026, 0.25, 0.256, 0.27, 0.274, 1],
              ),
            ),
          ),
        ],
      ),
    ),
    _caption(f, [
      _eyebrow(f),
      _title(f, size: 0.98, room: 7.3, lines: 3),
      _authorMono(f, f.by),
    ]),
  ];
}

/// `.cv-tape` — a cassette with a hand-written label and two reel windows.
List<Widget> _tape(_F f) {
  final e = f.em;
  final cw = 0.82 * f.w;
  final stripe = mixOklab(f.cloth, _paper, 0.7);
  Widget reel() => SizedBox(
        width: 1.35 * e,
        height: 1.35 * e,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              radius: 0.7071,
              colors: [
                _a(_ink800, 0.95),
                _a(_ink800, 0.95),
                _a(_paper, 0.82),
                _a(_paper, 0.82),
                _a(_paper, 0.2),
                _a(_paper, 0.2),
              ],
              stops: const [0, 0.26, 0.28, 0.44, 0.46, 1],
            ),
          ),
        ),
      );
  return [
    Positioned(top: 0.085 * f.h, left: 0.11 * f.w, child: _eyebrow(f)),
    Positioned(
      top: 0.19 * f.h,
      left: 0.09 * f.w,
      width: cw,
      height: cw / 1.3,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _a(_ink800, 0.42),
          borderRadius: BorderRadius.circular(0.45 * e),
          border: Border.all(color: _a(_paper, 0.12)),
        ),
        child: Padding(
          padding: EdgeInsets.all(0.5 * e),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(0.18 * e),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const ColoredBox(color: _paper),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 0.45 * e,
                        child: ColoredBox(color: stripe),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                            0.5 * e, 0.35 * e, 0.5 * e, 0.35 * e),
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: _title(f,
                              size: 0.8,
                              room: 7.1,
                              height: 1.2,
                              italic: true,
                              role: SerifRole.name,
                              lines: 2,
                              color: _ink),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 0.4 * e),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 0.6 * e),
                child: Container(
                  height: 1.9 * e,
                  decoration: BoxDecoration(
                    color: _a(_ink800, 0.55),
                    borderRadius: BorderRadius.circular(0.95 * e),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [reel(), reel()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    _caption(f, [_authorMono(f, f.by)]),
  ];
}

/// `.cv-reel` — a strip of film, sprockets down both edges.
List<Widget> _reel(_F f) {
  final e = f.em;
  final holes = _SprocketPainter(0.9 * e, _a(_paper, 0.7));
  return [
    Positioned(
        top: 0,
        bottom: 0,
        left: 0.035 * f.w,
        width: 0.08 * f.w,
        child: CustomPaint(painter: holes)),
    Positioned(
        top: 0,
        bottom: 0,
        right: 0.035 * f.w,
        width: 0.08 * f.w,
        child: CustomPaint(painter: holes)),
    Positioned(
      top: 0.08 * f.h,
      bottom: 0.08 * f.h,
      left: 0.16 * f.w,
      right: 0.16 * f.w,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(0.2 * e),
          border: Border.all(color: _a(_paper, 0.1)),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.alphaBlend(_sheen(0.1), f.cloth),
              Color.alphaBlend(_sheen(0.03), f.cloth),
            ],
          ),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(0.55 * e, 0.7 * e, 0.55 * e, 0.6 * e),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _eyebrow(f),
              SizedBox(height: 0.55 * 0.96 * e * f.fit(5.35)),
              _fill(_title(f, size: 0.96, room: 5.35, lines: 5)),
              _authorMono(f, f.by),
            ],
          ),
        ),
      ),
    ),
  ];
}

// ── Painters ─────────────────────────────────────────────────────────────────

/// `.cv-ribbon` — `polygon(0 0, 100% 0, 100% 100%, 50% 76%, 0 100%)`.
class _RibbonClip extends CustomClipper<Path> {
  const _RibbonClip();

  @override
  Path getClip(Size s) => Path()
    ..moveTo(0, 0)
    ..lineTo(s.width, 0)
    ..lineTo(s.width, s.height)
    ..lineTo(s.width / 2, s.height * 0.76)
    ..lineTo(0, s.height)
    ..close();

  @override
  bool shouldReclip(_RibbonClip old) => false;
}

/// `.cv-pg`'s `clip-path` — the top-right corner cut at [cut].
class _CornerCutClip extends CustomClipper<Path> {
  final double cut;

  const _CornerCutClip(this.cut);

  @override
  Path getClip(Size s) => Path()
    ..moveTo(0, 0)
    ..lineTo(s.width - cut, 0)
    ..lineTo(s.width, cut)
    ..lineTo(s.width, s.height)
    ..lineTo(0, s.height)
    ..close();

  @override
  bool shouldReclip(_CornerCutClip old) => old.cut != cut;
}

/// The note's rules: a 1px line at the foot of every [period].
class _RulesPainter extends CustomPainter {
  final double period;
  final Color color;

  const _RulesPainter(this.period, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (period <= 1) return;
    final p = Paint()..color = color;
    for (var y = period; y <= size.height; y += period) {
      canvas.drawRect(Rect.fromLTWH(0, y - 1, size.width, 1), p);
    }
  }

  @override
  bool shouldRepaint(_RulesPainter old) =>
      old.period != period || old.color != color;
}

/// `.cv-ph > i` — four dark mounting corners, [size] square, set [inset]
/// from the print's edge (negative: they reach past it).
class _MountCornersPainter extends CustomPainter {
  final double size;
  final double inset;
  final Color color;

  const _MountCornersPainter(
      {required this.size, required this.inset, required this.color});

  @override
  void paint(Canvas canvas, Size box) {
    final o = inset, e = size, w = box.width, h = box.height;
    final p = Paint()..color = color;
    void tri(Offset a, Offset b, Offset c) => canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(c.dx, c.dy)
          ..close(),
        p);
    tri(Offset(o, o), Offset(o + e, o), Offset(o, o + e));
    tri(Offset(w - o - e, o), Offset(w - o, o), Offset(w - o, o + e));
    tri(Offset(w - o, h - o - e), Offset(w - o, h - o), Offset(w - o - e, h - o));
    tri(Offset(o, h - o - e), Offset(o + e, h - o), Offset(o, h - o));
  }

  @override
  bool shouldRepaint(_MountCornersPainter old) =>
      old.size != size || old.inset != inset || old.color != color;
}

/// `.cv-play::after` — the play triangle, centred at 54% / 50%.
class _PlayPainter extends CustomPainter {
  final Color color;
  final double w, h;

  const _PlayPainter(this.color, this.w, this.h);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.54, cy = size.height * 0.5;
    canvas.drawPath(
      Path()
        ..moveTo(cx - w / 2, cy - h / 2)
        ..lineTo(cx + w / 2, cy)
        ..lineTo(cx - w / 2, cy + h / 2)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_PlayPainter old) =>
      old.color != color || old.w != w || old.h != h;
}

/// `.cv-spk` — an ellipse (36% × 26% radii) per [period] tile, down the strip.
class _SprocketPainter extends CustomPainter {
  final double period;
  final Color color;

  const _SprocketPainter(this.period, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (period <= 1) return;
    final p = Paint()..color = color;
    final rx = 0.36 * size.width, ry = 0.26 * period;
    for (var y = 0.0; y < size.height; y += period) {
      canvas.drawOval(
        Rect.fromCenter(
            center: Offset(size.width / 2, y + period / 2),
            width: 2 * rx,
            height: 2 * ry),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_SprocketPainter old) =>
      old.period != period || old.color != color;
}

// ── The cover, whole ─────────────────────────────────────────────────────────

/// One source's whole object as Grid draws it: the [KitCover] with §53's seal
/// at its foot. The cover item lifts it; a shelf's card draws it still. It is a
/// picture: whoever draws it says its words ([wordsOf]).
class KitCoverObject extends StatelessWidget {
  final Document doc;

  /// As [KitCover.shelf].
  final String? shelf;

  /// 0..1 — the item's lift, which deepens the cover's shadow.
  final double lift;

  const KitCoverObject({super.key, required this.doc, this.shelf, this.lift = 0});

  /// What the object shows, in words: *Taxes (unread) — From Google Drive*.
  static String wordsOf(Document doc) =>
      '${_titleOf(doc)}${doc.viewCount == 0 ? ' (unread)' : ''}'
      '${kitSyncWords(doc)}';

  @override
  Widget build(BuildContext context) => KitCover._lifted(
    doc: doc,
    shelf: shelf,
    lift: lift,
    mark: kitFromService(doc)
        ? KitSyncMark(doc: doc, size: KitSyncMarkSize.cover)
        : null,
  );
}

// ── The cover item ───────────────────────────────────────────────────────────

/// A cover as a link to its source (§6.4.3) with a line under it (§33's
/// cover item, web `CoverItem`). The cover is hidden from assistive technology;
/// the item reads the title, *(unread)* while `view_count` is 0, and its
/// service ([KitCoverObject.wordsOf]).
class KitCoverItem extends StatefulWidget {
  final Document doc;

  /// As [KitCover.shelf].
  final String? shelf;

  /// The line under the cover — its words (absent, never 0, when uncounted)
  /// or the shelf: sans 12 at `--fg-subtle`, one line.
  final Widget? meta;

  /// The in-app open; null → [KitSourceLink]'s default (push the reader).
  final VoidCallback? onOpen;

  /// The item's width (web `--cv-w`); the cover fills it.
  final double width;

  /// Between the cover and the line under it: 10, or the Library's Grid 8
  /// (`.lx-cvi`).
  final double gap;

  const KitCoverItem({
    super.key,
    required this.doc,
    this.shelf,
    this.meta,
    this.onOpen,
    this.width = 116,
    this.gap = 10,
  });

  @override
  State<KitCoverItem> createState() => _KitCoverItemState();
}

class _KitCoverItemState extends State<KitCoverItem> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final doc = widget.doc;
    final ring = _radiusOf(kitCoverOf(doc.type).$1, 5);

    return KitSourceLink(
      docId: doc.id,
      onOpen: widget.onOpen,
      builder: (context, open) => ListenableBuilder(
        // The cover is hidden from assistive technology, so the item's label
        // says §53's words after the title (*Taxes — Kept in sync with
        // Google Drive*), and follows the read's answer.
        listenable: IntegrationsRead.instance,
        builder: (context, _) => MergeSemantics(
        child: Semantics(
          link: true,
          label: KitCoverObject.wordsOf(doc),
          child: FocusableActionDetector(
            mouseCursor: SystemMouseCursors.click,
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  open();
                  return null;
                },
              ),
            },
            onShowFocusHighlight: (v) => setState(() => _focus = v),
            onShowHoverHighlight: (v) => setState(() => _hover = v),
            child: GestureDetector(
              onTap: open,
              behavior: HitTestBehavior.opaque,
              // §49: the item is the press target and the cover inside it is
              // what lifts — 5 up, −0.5°, its cloth pair deepening — under a
              // hover, keyboard focus or a held press; under reduced motion
              // only the shadow comes.
              child: KitLift.builder(
                moves: false,
                builder: (context, v, _) => SizedBox(
                width: widget.width,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    KitLift.move(
                      context,
                      v,
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          KitCoverObject(
                              doc: doc, shelf: widget.shelf, lift: v),
                          // Focus: a 2px --accent outline 3px off the cover.
                          if (_focus)
                            Positioned(
                              left: -5,
                              top: -5,
                              right: -5,
                              bottom: -5,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                        color: t.accent, width: 2),
                                    borderRadius: ring,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (widget.meta != null) ...[
                      SizedBox(height: widget.gap),
                      DefaultTextStyle(
                        style: TextStyle(
                          fontFamily: AppTheme.fontSans,
                          fontSize: 12,
                          height: 2,
                          // In the middle of its line, where the mark beside
                          // it is.
                          leadingDistribution: TextLeadingDistribution.even,
                          color: _hover ? t.fgMuted : t.fgSubtle,
                        ),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        child: widget.meta!,
                      ),
                    ],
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

// ── The cover strip ──────────────────────────────────────────────────────────

/// Home's *Recently added* in Grid (§33's cover strip): the newest volumes
/// face-out in ONE row — `repeat(auto-fill, minmax(124px, 1fr))`, column gap
/// 26; three on a phone ([KitCoverColumns]), six 28 apart on a window wider
/// than 1024 — 12 above, as many of [items] as fit, the rest not drawn. Each
/// cover in its own home shelf's cloth, each line its shelf (its mark and the
/// name, or *Unshelved* — *—* for a shelved source while the shelves read is
/// refused, F-201).
class KitCoverStrip extends StatelessWidget {
  final List<Document> items;

  /// A source's home shelf — its title and its color as it is stored — or null
  /// when it is on none.
  final ({String title, String? color})? Function(Document) homeOf;

  final void Function(Document)? onOpen;

  const KitCoverStrip({
    super.key,
    required this.items,
    required this.homeOf,
    this.onOpen,
  });

  static const double _minColumn = 124;
  static const double _gap = 26;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final width = box.maxWidth.isFinite
          ? box.maxWidth
          : math.max(1, items.length) * (_minColumn + _gap) - _gap;
      // Three to a row on a phone, as every grid of covers is (§33); a
      // computer's column holds six.
      final wide = MediaQuery.sizeOf(context).width > 1024;
      final row = KitCoverColumns.of(context, width,
          min: _minColumn, colGap: _gap);
      final columns = wide ? 6 : row.n;
      final gap = wide ? 28.0 : row.colGap;
      final shown = items.take(columns).toList();

      Widget item(Document doc) {
        final home = homeOf(doc);
        final cb = onOpen;
        return KitCoverItem(
          doc: doc,
          shelf: home?.color,
          width: double.infinity,
          onOpen: cb == null ? null : () => cb(doc),
          meta: Row(
            children: [
              KitShelfMark(
                AppColors.shelfColor(home?.color,
                    dark: Tokens.of(context).isDark),
                size: 12,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  home?.title ??
                      noShelfWord(doc, KitShelvesRead.refused(context)),
                ),
              ),
            ],
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: SizedBox(
          width: width,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < columns; i++) ...[
                if (i > 0) SizedBox(width: gap),
                Expanded(
                  child: i < shown.length
                      ? item(shown[i])
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    });
  }
}
