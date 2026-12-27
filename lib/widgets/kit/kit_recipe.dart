import 'package:flutter/material.dart';
import '../../models/document.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_headers.dart';
import 'kit_cards.dart';
import 'kit_d_reader.dart';
import 'kit_text.dart';
import 'kit_icon.dart';

/// One content image, as the manuscript rehosted it: the `data-nl-image-id`
/// content hash, the URL that draws it, and the machine caption.
///
/// Read out of the chunk HTML rather than out of `images[]`, exactly as the
/// reference does — `images[]` stores Storage object **paths**, which are not
/// renderable, while the manuscript's `<img>` already carries a URL that is.
class RecipeImage {
  final String id;
  final String url;
  final String caption;

  const RecipeImage({required this.id, required this.url, this.caption = ''});
}

/// Component kit §5.4 · Recipe body (4.6.0, ADR-042).
///
/// Not a card: a full body treatment that **replaces the passage cards** inside
/// the Reading frame, under the reader's existing header. A body swap, never a
/// new tab and never a second header.
///
/// Required parts, in this order — serif `.h1` title · lead figure · the §8
/// Stat cluster carrying **only the figures the source actually stated** ·
/// Ingredients (§3) over grouped lists · Method (§3) over an ordered list with
/// serif numerals and each step's bound figure inline · Notes · the gallery of
/// any image no step claimed.
///
/// Ingredients before Method, always: a cook reads the whole ingredient list
/// before starting, and the order is the pattern, not a preference.
///
/// Two rules that are easy to get wrong, both of them about not inventing:
///  - **Check state is client-local and unpersisted.** It is a cooking session,
///    not a fact about the document — nothing is written, no endpoint is
///    called, and it does not survive a reload. A client MUST NOT invent a
///    field for it.
///  - **A step time is never synthesised.** `start` is null far more often than
///    not (INV-20c makes the backend refuse rather than estimate) and the gap
///    is not a client's to fill.
class KitRecipeBody extends StatefulWidget {
  final Recipe recipe;

  /// The manuscript's images by content hash, for the lead, the step figures
  /// and the gallery.
  final List<RecipeImage> images;

  /// Where a step's time chip sends the reader when this document has real
  /// audio (`screens/reader.md` §Step jump, branch 1). Null when it has none —
  /// and then the chip is **not a control**: it renders as plain text rather
  /// than as something that looks live and does nothing.
  final ValueChanged<double>? onSeek;

  /// Branch 2 — a `source_url` on a platform that takes a time parameter
  /// (YouTube `?t=`). Resolved by the composing screen, which owns launching.
  final String? Function(double start)? deepLink;
  final ValueChanged<String>? onOpenLink;

  /// Opens one image full size, shared with the manuscript's own images.
  final void Function(RecipeImage image)? onOpenImage;

  const KitRecipeBody({
    super.key,
    required this.recipe,
    this.images = const [],
    this.onSeek,
    this.deepLink,
    this.onOpenLink,
    this.onOpenImage,
  });

  @override
  State<KitRecipeBody> createState() => _KitRecipeBodyState();
}

class _KitRecipeBodyState extends State<KitRecipeBody> {
  /// The cooking session. Local, unpersisted, and deliberately not a field.
  final Set<String> _checked = <String>{};

  RecipeImage? _image(String? id) {
    if (id == null) return null;
    for (final im in widget.images) {
      if (im.id == id) return im;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.recipe;
    final gallery = r.gallery.map(_image).whereType<RecipeImage>().toList();
    final lead = gallery.isNotEmpty ? gallery.first : null;
    final rest = gallery.length > 1 ? gallery.sublist(1) : const <RecipeImage>[];

    // Only the figures the source actually stated. An absent stat is ABSENT —
    // not a zero and not an em-dash, because a placeholder reads as a measured
    // value (§8).
    final stats = <KitStat>[
      if (r.yield_ != null) KitStat(r.yield_!, 'Yield'),
      if (r.prepTime != null) KitStat(r.prepTime!, 'Prep'),
      if (r.cookTime != null) KitStat(r.cookTime!, 'Cook'),
      if (r.totalTime != null) KitStat(r.totalTime!, 'Total'),
    ];

    final t = Tokens.of(context);

    // The reference's recipe stands inside the manuscript's `.ms-body`, whose
    // heading, list and figure rules outrank its own: the title is the
    // manuscript's first-level heading, a list sits 26 in, a figure has 14
    // under it. Margins that meet become the larger of the two, so a section
    // head is 32 under whatever comes before it.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 22),
        Text(r.title,
            style: AppTheme.serif(SerifRole.heading, t,
                fontSize: 26, height: 1.25, color: t.fg)),
        if (lead != null) ...[
          const SizedBox(height: 12),
          KitFigure(
            url: lead.url,
            caption: lead.caption,
            onOpen: widget.onOpenImage == null
                ? null
                : () => widget.onOpenImage!(lead),
          ),
        ],
        if (stats.isNotEmpty) ...[
          SizedBox(height: lead == null ? 12 : 14),
          // Ruled: a band across the whole measure, not a header inside a
          // frame (§8).
          KitStatCluster(stats: stats, ruled: true),
        ],
        const SectionHeader('Ingredients'),
        for (var gi = 0; gi < r.ingredients.length; gi++)
          _Group(
            group: r.ingredients[gi],
            first: gi == 0,
            // A group heading is rendered only where the SOURCE grouped: a
            // single-group recipe shows none.
            showLabel: r.ingredients.length > 1 &&
                (r.ingredients[gi].group?.isNotEmpty ?? false),
            isChecked: (i) => _checked.contains('$gi:$i'),
            onToggle: (i) => setState(() {
              final key = '$gi:$i';
              _checked.contains(key) ? _checked.remove(key) : _checked.add(key);
            }),
          ),
        const SectionHeader('Method'),
        for (var si = 0; si < r.steps.length; si++) ...[
          if (si > 0) const SizedBox(height: 20),
          _Step(
            index: si,
            step: r.steps[si],
            image: _image(r.steps[si].imageId),
            onSeek: widget.onSeek,
            deepLink: widget.deepLink,
            onOpenLink: widget.onOpenLink,
            onOpenImage: widget.onOpenImage,
          ),
        ],
        if (r.notes.isNotEmpty) ...[
          const SectionHeader('Notes'),
          for (final (i, n) in r.notes.indexed) ...[
            if (i > 0) const SizedBox(height: 6),
            KitDiscItem(n,
                indent: _listIndent,
                style: AppTheme.sans(
                    fontSize: 15, height: 26 / 15, color: t.fgLede)),
          ],
        ],
        if (rest.isNotEmpty) ...[
          const SectionHeader('Photos'),
          _Gallery(rest, onOpen: widget.onOpenImage),
        ],
        // What a list has under it, over the 8 the passage's foot stands off.
        if (rest.isEmpty) SizedBox(height: r.notes.isEmpty ? 12 : 6),
      ],
    );
  }
}

/// `.ms-body ul, .ms-body ol { padding-left: 26px }`.
const double _listIndent = 26;

/// `.rc-gallery` — as many columns of at least 180 as fit, 14 apart, never
/// more than there are pictures.
class _Gallery extends StatelessWidget {
  final List<RecipeImage> images;
  final void Function(RecipeImage image)? onOpen;
  const _Gallery(this.images, {this.onOpen});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final fit = ((box.maxWidth + 14) / 194).floor();
          final columns = fit.clamp(1, images.length);
          final width = (box.maxWidth - 14 * (columns - 1)) / columns;
          return Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              for (final im in images)
                SizedBox(
                  width: width,
                  child: KitFigure(
                    url: im.url,
                    caption: im.caption,
                    onOpen: onOpen == null ? null : () => onOpen!(im),
                  ),
                ),
            ],
          );
        },
      );
}

/// A figure, at the measure (`.rc-fig`): the picture in a 1px `--border` at
/// `--r-md`, and 6 under it its caption, sans 12 at `--fg-muted`. Captioned
/// where the extractor captioned it — the caption is the machine's, and it is
/// the `<img alt>` too.
///
/// Shared rather than private to §5.4: the Original panel draws the captured
/// screenshot with this anatomy too.
class KitFigure extends StatelessWidget {
  final String url;
  final String caption;
  final VoidCallback? onOpen;
  final BorderRadius radius;

  const KitFigure({
    super.key,
    required this.url,
    this.caption = '',
    this.onOpen,
    this.radius = AppRadius.mdR,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final picture = Image.network(
      url,
      width: double.infinity,
      fit: BoxFit.fitWidth,
      // The edge comes with the picture: a picture that will not load leaves
      // its caption, which still says what it was, and no empty frame.
      frameBuilder: (_, child, __, ___) => Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: t.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        onOpen == null
            ? picture
            : GestureDetector(onTap: onOpen, child: picture),
        if (caption.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(caption,
              style: AppTheme.sans(
                  fontSize: 12, height: 1.68, color: t.fgMuted)),
        ],
      ],
    );
  }
}

class _Group extends StatelessWidget {
  final RecipeGroup group;

  /// The first group: no `.rc-group + .rc-group` space above it.
  final bool first;
  final bool showLabel;
  final bool Function(int) isChecked;
  final ValueChanged<int> onToggle;

  const _Group({
    required this.group,
    required this.first,
    required this.showLabel,
    required this.isChecked,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // The group's key (`.rc-group-k`) stands flush with the section's head, 8
    // above its list; a second group is 18 under the first.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!first) const SizedBox(height: 18),
        if (showLabel) ...[
          Text(group.group!, style: KitText.label(context, color: t.fgSubtle)),
          const SizedBox(height: 8),
        ],
        Padding(
          padding: const EdgeInsets.only(left: _listIndent),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < group.items.length; i++)
                _Ingredient(
                  text: group.items[i],
                  on: isChecked(i),
                  first: i == 0,
                  last: i == group.items.length - 1,
                  onTap: () => onToggle(i),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One ingredient line: a tick, then the item. The `--rule` runs BETWEEN
/// items (`.rc-ings li + li { border-top }`), never under the last one.
class _Ingredient extends StatelessWidget {
  final String text;
  final bool on;
  final bool first;
  final bool last;
  final VoidCallback onTap;

  const _Ingredient(
      {required this.text,
      required this.on,
      required this.first,
      required this.last,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // `.rc-ings li { padding: 5px 0 }` with `.ms-body li`'s 6 between items,
    // the rule on the NEXT item's top — 5 above the text and 11 below.
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.only(top: 5, bottom: last ? 5 : 11),
        decoration: first
            ? null
            : BoxDecoration(border: Border(top: BorderSide(color: t.rule))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 18,
              height: 18,
              // `.rc-tick { margin-top: 4px }`, `li { gap: 11px }`.
              margin: const EdgeInsets.only(top: 4, right: 11),
              // `.rc-tick`: a square at `--r-xs` on `--surface`, filled
              // `--positive` when ticked — a checkbox, not a radio.
              decoration: BoxDecoration(
                color: on ? t.positive : t.surface,
                border: Border.all(color: on ? t.positive : t.borderStrong),
                borderRadius: AppRadius.xsR,
              ),
              child: on
                  ? KitIcon(Icons.check, size: 12, color: t.surface)
                  : null,
            ),
            Expanded(
              child: Text(
                text,
                // `.rc-ings li`: sans 15/26.
                style: KitText.body(context).copyWith(
                  fontSize: 15,
                  height: 26 / 15,
                  // Checked is struck AND dimmed: a cooking list read at arm's
                  // length across a kitchen needs more than one channel, the
                  // same reason the passage mark changes width as well as hue.
                  color: on ? t.fgSubtle : t.fg,
                  decoration: on ? TextDecoration.lineThrough : null,
                  decorationColor: t.fgSubtle,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int index;
  final RecipeStep step;
  final RecipeImage? image;
  final ValueChanged<double>? onSeek;
  final String? Function(double start)? deepLink;
  final ValueChanged<String>? onOpenLink;
  final void Function(RecipeImage image)? onOpenImage;

  const _Step({
    required this.index,
    required this.step,
    this.image,
    this.onSeek,
    this.deepLink,
    this.onOpenLink,
    this.onOpenImage,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The number hangs before its step as a list's marker does: its stop
        // a word space from the text, a longer number reaching further out.
        SizedBox(
          width: _listIndent,
          child: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Text(
              '${index + 1}.',
              softWrap: false,
              overflow: TextOverflow.visible,
              textAlign: TextAlign.end,
              style: AppTheme.serif(SerifRole.title, t,
                  fontSize: 18, height: 30 / 18, color: t.fgMuted),
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KitPretty(child: Text.rich(
                TextSpan(children: [
                  if (step.start != null)
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      // `.rc-time { vertical-align: 2px; margin-right: 9px }`
                      child: Transform.translate(
                        offset: const Offset(0, -2),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 9),
                          child: _StepTime(
                            start: step.start!,
                            onSeek: onSeek,
                            deepLink: deepLink,
                            onOpenLink: onOpenLink,
                          ),
                        ),
                      ),
                    ),
                  TextSpan(text: step.text),
                ]),
                style: KitText.bodyReading(context),
              )),
              if (image != null) ...[
                const SizedBox(height: 12),
                KitFigure(
                  url: image!.url,
                  caption: image!.caption,
                  onOpen: onOpenImage == null
                      ? null
                      : () => onOpenImage!(image!),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The optional time chip (`.rc-time`) — `label small`, leading the step.
///
/// Its target is decided by what the document actually HAS, in the order
/// `screens/reader.md` §Step jump sets out: real audio → seek the Listen
/// panel · a time-parameter platform → open the source there · otherwise
/// **plain text, not a control**. That third branch is the whole point: a
/// control that looks live and does nothing is the dead-endpoint defect in
/// miniature.
class _StepTime extends StatelessWidget {
  final double start;
  final ValueChanged<double>? onSeek;
  final String? Function(double start)? deepLink;
  final ValueChanged<String>? onOpenLink;

  const _StepTime({
    required this.start,
    this.onSeek,
    this.deepLink,
    this.onOpenLink,
  });

  static String fmt(double seconds) {
    final s = seconds < 0 ? 0 : seconds.round();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final label = fmt(start);
    // A live chip takes `--accent-text` (`.rc-time.is-live`), never `--seal`:
    // that one is floored as a graphic, and this is small text.
    final live = KitText.labelSmall(context, color: t.accentText);
    final inert = KitText.labelSmall(context, color: t.fgSubtle);

    if (onSeek != null) {
      return _chip(Icons.headset_outlined, label, live, () => onSeek!(start));
    }
    final deep = deepLink?.call(start);
    if (deep != null && onOpenLink != null) {
      return _chip(
          Icons.open_in_new, label, live, () => onOpenLink!(deep));
    }
    return Text(label, style: inert);
  }

  Widget _chip(IconData icon, String label, TextStyle style, VoidCallback tap) =>
      GestureDetector(
        onTap: tap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            KitIcon(icon, size: 11, color: style.color),
            const SizedBox(width: 4),
            Text(label, style: style),
          ],
        ),
      );
}
