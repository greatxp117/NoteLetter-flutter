import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_controls.dart';
import 'kit_d_parts.dart' show KitD;
import 'kit_lift.dart';
import 'kit_pdf_stage.dart';
import 'kit_shell.dart' show KitGlyph;
import 'kit_text.dart';

/// §15.1 and §15.2 — the two viewers for a document's own bytes, and the
/// full-size image view they both open into.
///
/// §15's overlay **sheet** ([KitOverlaySheet]) lands here at F-13, in the
/// commit that first composes it — the tray is its consumer, and a kit widget
/// nothing mounts is read by the next person as a spec (the dead-CSS class
/// trap, 4.43.2). The reader keeps drawing the two viewers **inline** in its
/// Original panel, exactly as the reference reader does: the sheet is how the
/// Sources tray shows a source, not a second home for the viewers.

/// One member of a `set`-shaped document — a page, as uploaded.
///
/// [signedUrl] is null **at its own index** for a page whose bytes have not
/// landed. That is a state, not an omission: `members` is the full set in page
/// order and is never compacted, because compacting it renumbers every page
/// after the gap and tells the reader their 12-page set is 11 pages long
/// (§6.4.2 rule 3, §15.2 rule 1).
/// §15 · **Overlay sheet** (4.37.0) — the container.
///
/// A panel that opens **over** the current screen without leaving it, for
/// something the reader wants beside what they are already doing: an add flow,
/// a reference sheet, a source they are about to retry.
///
/// Required parts, in order: a **scrim** covering the viewport, which closes on
/// press · a **panel** (`--surface`, 1px `--border`, `--r-xl`, `--shadow-3`,
/// clipped, a column that scrolls **inside its body** and never the page) · a
/// **head** — a 36px iconbox on `--accent-soft`, a serif title, a sans
/// subtitle, and a close control on the trailing side · a **body**, the only
/// part that scrolls · an optional **foot** on `--surface-raised` behind a 1px
/// `--rule`.
///
/// **Esc closes it, and so does the scrim** — a sheet with only a button to
/// close it is a sheet a keyboard cannot leave. `showDialog`'s barrier is both,
/// which is why this is a dialog rather than a hand-rolled Stack (rule 4: one
/// shape; the second overlay shape on this app lived from 2.35.0 to 4.56.0).
///
/// **A sheet is not a route**: nothing behind it unmounts, and closing restores
/// exactly the scroll position the reader left.
class KitOverlaySheet extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget child;

  /// Replaces the icon tile at the head — the source sheet leads with the
  /// document's FILE BADGE (`.sf-mark`), which says what the source is before
  /// the title does; a generic file glyph said nothing.
  final Widget? lead;

  /// Per-instance width and height — the only two values §15 lets an instance
  /// choose. The source viewers are the 860/88% pair.
  final double width;
  final double heightFactor;

  /// True while a write the sheet started is in flight. The sheet then cannot
  /// be dismissed — not by the scrim, Esc, the back gesture or its own close —
  /// so a filing cannot be closed into looking like it never ran (§15, the
  /// reference's `busy` hold).
  final ValueListenable<bool>? holding;

  /// A head that moves on with the flow inside it — one sheet that begins as
  /// a form and continues into a review (`screens/library.md` §Creating a
  /// shelf: "the same sheet continues"). Overrides [title]/[subtitle] while
  /// set; the sheet is not closed and reopened, so nothing behind it moves.
  final ValueListenable<KitSheetHeading>? heading;

  /// §15's optional **foot**, on `--surface-raised` behind a 1px `--rule`,
  /// outside the scrolling body (quick add's *What can I add?* and *More
  /// options →*, `.qa-foot`).
  final Widget? foot;

  /// Drawn as a sheet docked at the foot of a phone screen rather than a
  /// floating panel — see [show]'s `phoneSheet`.
  final bool docked;

  /// The head's 36px mark ([icon], or [lead]). False for a sheet whose head
  /// is its words alone — Compare (5.51.0), whose `.qa-head` draws no
  /// `.qa-mark`.
  final bool mark;

  const KitOverlaySheet({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.subtitle,
    this.width = 860,
    this.heightFactor = 0.88,
    this.holding,
    this.heading,
    this.lead,
    this.foot,
    this.docked = false,
    this.mark = true,
  });

  /// [phoneSheet]: on a phone (`KitD.phone`, at most 680 wide) the panel rises
  /// from the foot as a modal sheet over the current page — the same head,
  /// body and foot, its top corners `--r-xl`, a grab handle above the head —
  /// and is dismissed by a swipe down, the scrim, or its close control
  /// (F-152, quick add: a recorded Flutter deviation from §15's one floating
  /// shape, which web keeps at every width). Wider, it is §15's panel.
  static Future<void> show(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    required WidgetBuilder builder,
    double width = 860,
    double heightFactor = 0.88,
    ValueListenable<bool>? holding,
    ValueListenable<KitSheetHeading>? heading,
    Widget? lead,
    Widget? foot,
    bool phoneSheet = false,
    bool mark = true,
  }) {
    if (phoneSheet && KitD.phone(context)) {
      return showModalBottomSheet<void>(
        context: context,
        // Over the whole screen, as §15's scrim and web's are: on the shell's
        // own navigator the sheet sat between the app header and a live tab
        // bar (kit §30: an open overlay's scrim covers the bar), and the
        // shorter space clipped its body.
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        enableDrag: holding == null,
        backgroundColor: Colors.transparent,
        elevation: 0,
        barrierColor: Tokens.of(context).scrim,
        builder: (ctx) => KitOverlaySheet(
          icon: icon,
          title: title,
          subtitle: subtitle,
          width: width,
          heightFactor: heightFactor,
          holding: holding,
          heading: heading,
          lead: lead,
          foot: foot,
          docked: true,
          mark: mark,
          child: Builder(builder: builder),
        ),
      );
    }
    return showDialog<void>(
        context: context,
        barrierColor: Tokens.of(context).scrim,
        // §15's scrim is tinted AND blurred 3px; the barrier alone is the tint,
        // so the screen behind read sharp through it.
        builder: (ctx) => BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
          child: KitOverlaySheet(
            icon: icon,
            title: title,
            subtitle: subtitle,
            width: width,
            heightFactor: heightFactor,
            holding: holding,
            heading: heading,
            lead: lead,
            foot: foot,
            mark: mark,
            child: Builder(builder: builder),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final head = heading;
    if (head == null) return _held(context, title, subtitle);
    return ValueListenableBuilder<KitSheetHeading>(
      valueListenable: head,
      builder: (context, h, _) => _held(context, h.title, h.subtitle),
    );
  }

  Widget _held(BuildContext context, String title, String? subtitle) {
    final hold = holding;
    if (hold == null) return _sheet(context, false, title, subtitle);
    return ValueListenableBuilder<bool>(
      valueListenable: hold,
      builder: (context, held, _) => PopScope(
          canPop: !held, child: _sheet(context, held, title, subtitle)),
    );
  }

  Widget _sheet(
      BuildContext context, bool held, String title, String? subtitle) {
    final t = Tokens.of(context);
    final size = MediaQuery.sizeOf(context);
    const top = BorderRadius.vertical(top: Radius.circular(AppRadius.xl));

    final panel = Container(
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: docked ? top : AppRadius.xlR,
            border: docked
                ? Border(
                    top: BorderSide(color: t.border),
                    left: BorderSide(color: t.border),
                    right: BorderSide(color: t.border))
                : Border.all(color: t.border),
            boxShadow: AppShadows.s3,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (docked)
                // The grab handle: what says a swipe down closes it.
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 8),
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: t.borderStrong,
                      borderRadius: AppRadius.pillR(4),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
                // `.qa-head` is `align-items: flex-start`: a subtitle that
                // wraps grows DOWN from the mark, it does not re-centre it.
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (mark) ...[
                      lead ??
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: t.accentSoft,
                              borderRadius: AppRadius.smR,
                            ),
                            // `.qa-mark` draws its glyph at --seal, not
                            // --accent-text (the same value today, the wrong
                            // name — F-81 (6)).
                            child: KitGlyph(icon, size: 18, color: t.seal),
                          ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // `.qa-title` serif 21/1.1 600 and `.qa-sub` sans
                          // 13 at `--fg-muted`, 3px under it. Both WRAP on the
                          // web: a one-line ellipsis cut "Fill <shelf>"'s
                          // subtitle mid-sentence on a phone.
                          Text(title,
                              style: AppTheme.serif(
                                fontSize: 21,
                                height: 1.1,
                                fontWeight: FontWeight.w600,
                                color: t.fg,
                              )),
                          if (subtitle != null) ...[
                            const SizedBox(height: 3),
                            Text(subtitle,
                                style: KitText.ui(context, color: t.fgMuted)),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    KitIconButton(
                      Icons.close,
                      tooltip: 'Close',
                      onPressed:
                          held ? null : () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Container(height: 1, color: t.rule),
              // **The body scrolls, the page does not.**
              Flexible(child: SingleChildScrollView(child: child)),
              if (foot != null) ...[
                Container(height: 1, color: t.rule),
                Container(
                  color: t.surfaceRaised,
                  // Docked, the foot sits on the home indicator's inset.
                  padding: EdgeInsets.only(
                      bottom: docked ? MediaQuery.paddingOf(context).bottom : 0),
                  child: foot,
                ),
              ],
            ],
          ),
        );

    if (docked) {
      // The keyboard lifts the sheet, so the link field stays in view.
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: size.height * heightFactor),
          child: panel,
        ),
      );
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: width,
          maxHeight: size.height * heightFactor,
        ),
        child: panel,
      ),
    );
  }
}

/// The head of a [KitOverlaySheet] whose flow moves on inside it.
class KitSheetHeading {
  final String title;
  final String? subtitle;
  const KitSheetHeading(this.title, [this.subtitle]);
}

class KitSetMember {
  final String name;
  final String? signedUrl;

  const KitSetMember({required this.name, this.signedUrl});

  factory KitSetMember.fromJson(Map<String, dynamic> j) => KitSetMember(
        name: j['name'] as String? ?? '',
        signedUrl: j['signed_url'] as String?,
      );
}

/// What a client can draw of a stored object. Everything else is **named** and
/// pointed at the toolbar — a stage that renders nothing reads as a broken
/// viewer, which is the dead end DOCX used to hit (§15.1 rule 1).
enum KitStage { image, video, audio, pdf, none }

KitStage kitStageFor({String? type, String? mimeType}) {
  final m = mimeType ?? '';
  if (type == 'image' || m.startsWith('image/')) return KitStage.image;
  // 4.13.0 (ADR-049). The picture is shown here and was never READ: a video is
  // indexed from its audio track alone. Rendering the source is not a claim
  // that anything in it was indexed.
  if (type == 'video' || m.startsWith('video/')) return KitStage.video;
  if (type == 'audio' || m.startsWith('audio/')) return KitStage.audio;
  // A PDF is drawn (F-124), page by page, as web's `.pdf-stage` frames it. The
  // Flutter WEB build has no renderer here and keeps the sentence.
  if (!kIsWeb && (type == 'pdf' || m == 'application/pdf')) return KitStage.pdf;
  return KitStage.none;
}

/// Component kit §15.1 · Source file view (4.37.0, ADR-075) — the document's
/// own bytes, rendered.
///
/// **This is the `file` shape's viewer, and only that** (§6.4.2). A `set` has n
/// stored objects and gets [KitSourceSetGallery]; a `link` has none and gets no
/// viewer at all.
///
/// It draws the stored object and **nothing else** (§15.1 rule 3). The
/// extraction — chunks, captured HTML, the pre-distillation original — belongs
/// to the panel that composes this one, which is why the reader shows both and
/// a processing tray shows only this.
class KitSourceFileView extends StatelessWidget {
  /// The toolbar's leading text: the document title, in the mono face.
  final String title;

  /// The signed URL. Never null here — a null URL is a **state** the composing
  /// panel renders as its own sentence, not a failure and not an empty stage
  /// (§15.1 rule 2).
  final String url;

  final KitStage stage;

  /// The two trailing controls. Both take the same URL; the composing screen
  /// owns launching, because this widget knows nothing about how a platform
  /// opens a file.
  final ValueChanged<String>? onDownload;
  final ValueChanged<String>? onOpen;

  /// Shares the original file out (F-124) — a device capability web lacks,
  /// recorded in CLAUDE.md's deviations. Null on the web build. Given the
  /// toolbar's own context, so a share sheet can anchor to the control.
  final void Function(BuildContext anchor, String url)? onShare;

  /// Names the type in the fallback sentence (`A DOCX can't be displayed…`).
  final String typeLabel;

  /// A stitched scroll's frame count (5.10.0, ADR-170; `documents.stitch`):
  /// the stage is captioned "Joined from N screenshots of one scroll." — the
  /// one place the picture is explained. Null for every other document.
  final int? stitchedFrames;

  /// The picture's size when the document already says it (`stitch.width` /
  /// `stitch.height`), so §15.1 rule 4 can draw it tall before the bytes land.
  final int? knownWidth;
  final int? knownHeight;

  const KitSourceFileView({
    super.key,
    required this.title,
    required this.url,
    required this.stage,
    this.onDownload,
    this.onOpen,
    this.onShare,
    this.typeLabel = 'file',
    this.stitchedFrames,
    this.knownWidth,
    this.knownHeight,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: AppRadius.mdR,
        // `--border-strong` (web 0ad8858): a card inside a card, and in dark
        // `--border` left the frame's sides nearly invisible.
        border: Border.all(color: t.borderStrong),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.rule)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.mono(fontSize: 13, color: t.fg),
                  ),
                ),
                if (onDownload != null)
                  KitIconButton(
                    Icons.download_outlined,
                    tooltip: 'Download original',
                    onPressed: () => onDownload!(url),
                  ),
                if (onOpen != null)
                  KitIconButton(
                    Icons.open_in_new,
                    tooltip: 'Open in a new tab',
                    onPressed: () => onOpen!(url),
                  ),
                if (onShare != null)
                  Builder(
                    builder: (anchor) => KitIconButton(
                      Icons.ios_share,
                      tooltip: 'Share original',
                      onPressed: () => onShare!(anchor, url),
                    ),
                  ),
              ],
            ),
          ),
          if (stage == KitStage.image && stitchedFrames != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: t.rule)),
              ),
              child: Text(
                'Joined from $stitchedFrames screenshots of one scroll.',
                style: KitText.small(context, height: 18),
              ),
            ),
          _stage(context, t),
        ],
      ),
    );
  }

  Widget _stage(BuildContext context, Tokens t) {
    switch (stage) {
      case KitStage.image:
        return _KitImageStage(
            url: url, knownWidth: knownWidth, knownHeight: knownHeight);
      case KitStage.video:
        // No player is embedded here, and the matte is not drawn over nothing:
        // the frame says what it holds and the toolbar opens it. A black box
        // with no controls is the blank stage §15.1 rule 1 refuses.
        return _sentence(context, t,
            'A video opens in the system player — open or download it above.');
      case KitStage.audio:
        return _sentence(context, t,
            'An audio file opens in the system player — open or download it '
            'above. The Listen panel plays the same recording in place.');
      case KitStage.pdf:
        return KitPdfStage(url: url);
      case KitStage.none:
        return _sentence(context, t,
            'A $typeLabel can’t be displayed here — open or download '
            'it above.');
    }
  }

  Widget _sentence(BuildContext context, Tokens t, String text) => Container(
        width: double.infinity,
        color: t.surfaceSunken,
        padding: const EdgeInsets.all(AppSpacing.s4),
        child: KitProcNote(text, padding: EdgeInsets.zero),
      );
}

/// The §15.1 image stage. An ordinary picture is fitted inside the stage, as
/// it always was. A TALL one — more than twice as tall as wide; a stitched
/// scroll is 5-20x — is READ, not fitted (§15.1 rule 4, 5.10.0, ADR-170): at
/// the stage's width, never past its own pixels, in a stage that scrolls
/// (web's `.pdf-stage` caps at 720 and scrolls; so does this). Fitted, a 1:15
/// picture is a sliver nobody can read.
///
/// Decoded at the width it is DRAWN at (`cacheWidth`): a 1290x40000 PNG is
/// 200 MB of pixels at full size, and `Image.network` decodes at full size
/// unless told otherwise. Tallness comes from the document's own record when
/// it has one, and otherwise from the image once it resolves.
class _KitImageStage extends StatefulWidget {
  final String url;
  final int? knownWidth;
  final int? knownHeight;

  const _KitImageStage({required this.url, this.knownWidth, this.knownHeight});

  @override
  State<_KitImageStage> createState() => _KitImageStageState();
}

class _KitImageStageState extends State<_KitImageStage> {
  static const double _maxStage = 720;
  Size? _natural;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  bool get _knownTall =>
      widget.knownWidth != null &&
      widget.knownHeight != null &&
      widget.knownHeight! > 2 * widget.knownWidth!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Measured only when the record says nothing: a stitched document already
    // knows its size, and a second network decode to learn it would be waste.
    if (_stream == null && !_knownTall) {
      _stream = NetworkImage(widget.url)
          .resolve(createLocalImageConfiguration(context));
      _listener = ImageStreamListener((info, _) {
        if (!mounted) return;
        setState(() => _natural = Size(
            info.image.width.toDouble(), info.image.height.toDouble()));
      }, onError: (_, __) {});
      _stream!.addListener(_listener!);
    }
  }

  @override
  void dispose() {
    if (_listener != null) _stream?.removeListener(_listener!);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final tall = _knownTall ||
        (_natural != null && _natural!.height > 2 * _natural!.width);
    // `.orig-imagefile`: the image is its own page on the stage — `--r-sm`
    // corners and `--shadow-2`, not a bare rectangle.
    Widget framed(Widget img) => DecoratedBox(
          decoration: const BoxDecoration(
            borderRadius: AppRadius.smR,
            boxShadow: AppShadows.s2,
          ),
          child: ClipRRect(borderRadius: AppRadius.smR, child: img),
        );
    if (!tall) {
      return Container(
        width: double.infinity,
        color: t.surfaceSunken,
        padding: const EdgeInsets.all(AppSpacing.s4),
        child: Center(child: framed(Image.network(widget.url, fit: BoxFit.contain))),
      );
    }
    return Container(
      width: double.infinity,
      color: t.surfaceSunken,
      constraints: const BoxConstraints(maxHeight: _maxStage),
      child: LayoutBuilder(builder: (context, box) {
        final own = (widget.knownWidth ?? _natural?.width)?.toDouble();
        final avail = box.maxWidth - 2 * AppSpacing.s4;
        final w = own == null ? avail : (own < avail ? own : avail);
        // Device pixels, but no more than 2x: past that the picture is sharper
        // than a phone shows and costs half again the memory.
        final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0);
        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.s4),
          child: Center(
            child: framed(Image.network(
              widget.url,
              width: w,
              fit: BoxFit.fitWidth,
              cacheWidth: (w * dpr).round(),
            )),
          ),
        );
      }),
    );
  }
}

/// Component kit §15.2 · Source set gallery (4.38.0, ADR-076) — an
/// `image_set`'s **pages**, as uploaded.
///
/// A separate pattern rather than a mode of §15.1, because §15.1 rule 3 is
/// *the renderer draws the stored object* and "the" is load-bearing: a set has
/// n. One name over two anatomies is the `docKind()`/`KIND_ORDER` split with
/// pictures.
///
/// These are the **uploaded originals**. The rehosted `<figure>` per page is
/// the Manuscript's, and the two legitimately differ — a page that failed
/// extraction still has a tile here (§15.2 rule 3).
///
/// The toolbar carries **no title**: every surface that composes this one draws
/// it already, and the first web render printed it twice, one line apart, at
/// the same weight. The count is the fact that has nowhere else to live.
class KitSourceSetGallery extends StatelessWidget {
  final List<KitSetMember> members;
  final void Function(int index, KitSetMember member)? onOpenPage;

  const KitSourceSetGallery({
    super.key,
    required this.members,
    this.onOpenPage,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);

    // Not an empty state and not a failure: `members: []` is the backend
    // answering "a set with no members", which differs from `null` (not a set)
    // and from a request that failed — the caller renders those.
    if (members.isEmpty) {
      return const KitProcNote('This image set has no pages stored.');
    }

    final landed = members.where((m) => m.signedUrl != null).length;
    final count = landed < members.length
        ? '$landed of ${members.length} uploaded'
        : '${members.length} ${members.length == 1 ? 'page' : 'pages'}';

    // `.srcset` (app-kit.css): `--r-lg` on `--surface`, its bar on
    // `--surface-raised`; count, placeholder sentence and caption all sans 11-12
    // in `--fg-muted` — the map of the set, not a page of prose.
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: AppRadius.lgR,
        border: Border.all(color: t.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(
              color: t.surfaceRaised,
              border: Border(bottom: BorderSide(color: t.rule)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Eyebrow('Pages'),
                Text(count,
                    style: TextStyle(
                        fontFamily: AppTheme.fontSans,
                        fontSize: 12,
                        color: t.fgMuted)),
              ],
            ),
          ),
          Padding(
            // `.srcset-grid { padding: 14px; gap: 12px }`.
            padding: const EdgeInsets.all(14),
            child: LayoutBuilder(
              builder: (context, c) {
                // `auto-fill` from a 150px minimum, so a 2-page set does not
                // stretch to fill the sheet.
                final columns = (c.maxWidth / 150).floor().clamp(1, 6);
                final tileW =
                    (c.maxWidth - (columns - 1) * AppSpacing.s3) / columns;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: members.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: AppSpacing.s3,
                    mainAxisSpacing: AppSpacing.s3,
                    // The FRAME is a fixed 3:4 (`.srcset-frame`), and the
                    // caption line sits under it — not inside the ratio. A
                    // ratio over the whole cell squeezed the frame to fit the
                    // caption (F-77 10). A grid that honoured each page's own
                    // ratio would be ragged, and this grid is the MAP of the
                    // set; the full-size view is where a page is seen
                    // uncropped.
                    mainAxisExtent: tileW * 4 / 3 + _Tile.captionExtent(context),
                  ),
                  itemBuilder: (context, i) => _Tile(
                    index: i,
                    member: members[i],
                    onOpen: members[i].signedUrl == null || onOpenPage == null
                        ? null
                        : () => onOpenPage!(i, members[i]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final int index;
  final KitSetMember member;
  final VoidCallback? onOpen;

  const _Tile({required this.index, required this.member, this.onOpen});

  /// The 6px gap and the one caption line (`.srcset-cap`, 11 / 1.4) under the
  /// 3:4 frame, at the reader's text scale.
  static double captionExtent(BuildContext context) =>
      6 + MediaQuery.textScalerOf(context).scale(11) * 1.4 + 1;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final pending = member.signedUrl == null;
    final small = TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 11,
        height: 1.4,
        color: t.fgMuted);
    final frame = Container(
      // `.srcset-pending .srcset-frame`: a DASHED border on `--surface-sunken`
      // — the footprint of a page that is not there, not a blank page.
      foregroundDecoration: pending
          ? _DashedBorder(color: t.border, radius: AppRadius.md)
          : null,
      decoration: BoxDecoration(
        color: pending ? t.surfaceSunken : t.surfaceRaised,
        borderRadius: AppRadius.mdR,
        border: pending ? null : Border.all(color: t.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: pending
          // §15.2 rule 1 — a page whose bytes have not landed draws a
          // placeholder in the SAME FOOTPRINT, never an omission.
          ? Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  'This page hasn’t finished uploading yet.',
                  textAlign: TextAlign.center,
                  style: small,
                ),
              ),
            )
          : Image.network(member.signedUrl!, fit: BoxFit.cover),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 3 / 4,
          child: onOpen == null
              ? frame
              : GestureDetector(
                  onTap: onOpen,
                  // §49: a page of the set lifts toward the hand (ground). A
                  // page still uploading has no open, so it never lifts.
                  child: KitLift(
                    radius: AppRadius.mdR,
                    child: SizedBox(width: double.infinity, child: frame),
                  ),
                ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text('${index + 1}',
                style: AppTheme.mono(fontSize: 11, color: t.fgSubtle)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(member.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: small),
            ),
          ],
        ),
      ],
    );
  }
}

/// One image, full size, over whatever opened it.
///
/// Deliberately **not a carousel** (§15.2 rule 2): a manuscript image has
/// nothing to page to, and a set's grid is one press behind this — and is the
/// only place the whole set is visible at once.
class KitLightbox extends StatelessWidget {
  final String url;
  final String? caption;

  const KitLightbox({super.key, required this.url, this.caption});

  static Future<void> show(BuildContext context,
          {required String url, String? caption}) =>
      showDialog<void>(
        context: context,
        // The scrim is the dialog's own barrier, and pressing it closes —
        // a sheet with only a button to close it is one a gesture cannot leave.
        barrierColor: Tokens.of(context).scrim,
        builder: (_) => KitLightbox(url: url, caption: caption),
      );

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(AppSpacing.s4),
      child: Stack(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).maybePop(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(
                  child: ClipRRect(
                    borderRadius: AppRadius.mdR,
                    child: InteractiveViewer(
                      child: Image.network(url, fit: BoxFit.contain),
                    ),
                  ),
                ),
                if (caption != null && caption!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(caption!,
                      style: KitText.meta(context).copyWith(color: t.chromeFg)),
                ],
              ],
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: KitIconButton(
              Icons.close,
              tooltip: 'Close',
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
        ],
      ),
    );
  }
}

/// A dashed rounded border, painted over its box (`border-style: dashed`).
class _DashedBorder extends Decoration {
  final Color color;
  final double radius;

  const _DashedBorder({required this.color, required this.radius});

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _DashedBorderPainter(this);
}

class _DashedBorderPainter extends BoxPainter {
  final _DashedBorder d;

  _DashedBorderPainter(this.d);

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
      for (var at = 0.0; at < metric.length; at += 7) {
        canvas.drawPath(metric.extractPath(at, at + 4), paint);
      }
    }
  }
}

// ── §15.1 rule 3: what the panel that composes the renderer adds (F-185) ────

/// The extraction as NoteLetter read it (`.pdf-viewer` over `.orig-stage
/// .orig-render`; reader.md §Original, F-185): the same frame as
/// [KitSourceFileView] — a toolbar naming it, with [onOpenLive] for a source
/// that has a live page — over the rendered [html] on `--surface`, set in
/// the reading serif 16/27 within 68ch, the stage capped at 720 and scrolled.
/// §15.1 rule 3: the extraction belongs to the panel that composes the
/// renderer, never to the renderer, which is why this is its own part.
class KitExtractionPreview extends StatelessWidget {
  final String title;
  final String html;
  final VoidCallback? onOpenLive;

  const KitExtractionPreview({
    super.key,
    required this.title,
    required this.html,
    this.onOpenLive,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final phone = MediaQuery.sizeOf(context).width < 768;
    final body = AppTheme.serif(fontSize: 16, color: t.fg);
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: AppRadius.mdR,
        border: Border.all(color: t.borderStrong),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.rule)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.mono(fontSize: 13, color: t.fg),
                  ),
                ),
                if (onOpenLive != null)
                  KitIconButton(
                    Icons.open_in_new,
                    tooltip: 'Open the live page',
                    onPressed: onOpenLive,
                  ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 720),
            child: SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints:
                      BoxConstraints(maxWidth: 68 * KitText.ch(context, body)),
                  child: Padding(
                    // `.orig-render` 34/32/40; at ≤720 22/18/28 — this
                    // client's one breakpoint, 768.
                    padding: phone
                        ? const EdgeInsets.fromLTRB(18, 22, 18, 28)
                        : const EdgeInsets.fromLTRB(32, 34, 32, 40),
                    child: AppTheme.htmlOpticalSize(
                      18,
                      child: Html(
                        data: html,
                        extensions: AppTheme.htmlExtensions,
                        style: {
                          ...AppTheme.htmlStyles(
                            t,
                            body: Style(
                              margin: Margins.zero,
                              fontFamily: AppTheme.fontSerif,
                              fontSize: FontSize(16),
                              lineHeight: LineHeight(27 / 16),
                              color: t.fg,
                            ),
                          ),
                          'p': Style(margin: Margins.only(top: 0, bottom: 16)),
                          'h1': _head(t, 25),
                          'h2': _head(t, 21),
                          'h3': _head(t, 18),
                          'h4': _head(t, 16),
                          'li': Style(margin: Margins.only(bottom: 6)),
                          'blockquote': Style(
                            margin: Margins.only(left: 0, bottom: 16),
                            padding: HtmlPaddings.only(left: 16),
                            border: Border(
                                left: BorderSide(color: t.border, width: 2)),
                            color: t.fgLede,
                            fontStyle: FontStyle.italic,
                          ),
                          'a': Style(color: t.accentText),
                          'figcaption': Style(
                            fontFamily: AppTheme.fontSans,
                            fontSize: FontSize(12),
                            color: t.fgSubtle,
                          ),
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Style _head(Tokens t, double size) => Style(
        fontFamily: AppTheme.fontSerif,
        fontSize: FontSize(size),
        lineHeight: LineHeight(1.25),
        margin: Margins.only(top: 28, bottom: 10),
        color: t.fg,
      );
}

/// The extraction as plain text, exactly as stored (`.orig-raw`, F-185):
/// collapsed — the same words as the render above, offered for checking
/// rather than reading. The summary is the [label] in mono caps with the
/// measured word count beside it; open, the [note] and the text on
/// `--surface-sunken` in mono 12.5/21, capped at 520 and scrolled. Draws
/// nothing for a text with no words.
class KitRawText extends StatefulWidget {
  final String text;
  final String label;
  final String? note;

  const KitRawText({
    super.key,
    required this.text,
    required this.label,
    this.note,
  });

  @override
  State<KitRawText> createState() => _KitRawTextState();
}

class _KitRawTextState extends State<KitRawText> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final words = widget.text
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    if (words == 0) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 20),
      padding: const EdgeInsets.only(top: 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _open,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _open = !_open),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(_open ? '▾' : '▸',
                      style: KitText.capsLabel(context, color: t.fgSubtle)),
                  const SizedBox(width: 10),
                  Text(widget.label.toUpperCase(),
                      style: KitText.capsLabel(context)),
                  const SizedBox(width: 10),
                  Text('$words ${words == 1 ? 'word' : 'words'}',
                      style: KitText.monoMeta(context, letterSpacing: 0)),
                ],
              ),
            ),
          ),
          if (_open) ...[
            if (widget.note != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(widget.note!, style: KitText.note(context)),
              ),
            Container(
              margin: const EdgeInsets.only(top: 12),
              constraints: const BoxConstraints(maxHeight: 520),
              decoration: BoxDecoration(
                color: t.surfaceSunken,
                borderRadius: AppRadius.mdR,
                border: Border.all(color: t.border),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                child: Text(
                  widget.text,
                  style: AppTheme.mono(fontSize: 12.5, color: t.fgLede)
                      .copyWith(height: 21 / 12.5),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A poster frame for a link (`.orig-poster`, F-185): the provider's
/// `thumbnail_url`, or the captured page's lead image, framed on
/// `--surface-sunken` up to 640 wide. Offered when it loads and gone when it
/// does not — a provider's poster expires (Instagram's `oe=`), and a broken
/// image standing in for the original is worse than none.
class KitPoster extends StatelessWidget {
  final String url;
  final String? alt;

  const KitPoster(this.url, {super.key, this.alt});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Image.network(
      url,
      semanticLabel: alt ?? 'Preview of the original',
      frameBuilder: (context, child, frame, sync) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Container(
          margin: const EdgeInsets.only(bottom: 18),
          decoration: BoxDecoration(
            color: t.surfaceSunken,
            borderRadius: AppRadius.mdR,
            border: Border.all(color: t.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      ),
      errorBuilder: (context, error, stack) => const SizedBox.shrink(),
      fit: BoxFit.fitWidth,
    );
  }
}
