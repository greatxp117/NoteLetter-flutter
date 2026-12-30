import 'package:flutter/material.dart';
import '../../models/document.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../shared/cooldown.dart';
import '../../shared/reader_origin.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';
import 'reader_ui.dart';

/// Regenerate summary (spec/screens/reader.md §Regenerate summary, 4.3.0,
/// ADR-040).
///
/// **Non-optimistic**: the panel updates from the RESPONSE BODY via
/// [onRegenerated] — the reader document is a one-shot fetch, so there is no
/// subscription that would ever deliver the new fields, and re-fetching to
/// learn what we were just told is explicitly not the path.
///
/// A 429 is the 60s per-document cooldown and renders as **calm copy, never an
/// error state**: the summary on screen is still correct. Any failure leaves
/// the existing summary visible and untouched — the backend guarantees it
/// wrote nothing (ADR-040 §6), so there is nothing to roll back.
///
/// The two outcomes are drawn apart deliberately, as on the reference. A
/// cooldown is a condition the backend measured and the panel is still
/// correct, so it stays the calm note in the caption slot; anything else is a
/// request that did not complete, which is §14.2 beside the button that
/// refused it — carrying the server's own sentence, never a constant of ours
/// standing in for one (component-kit §14, ADR-070, C11).
class _RegenerateControl extends StatefulWidget {
  final String docId;
  final ValueChanged<Map<String, dynamic>> onRegenerated;

  /// In the empty state, whose lines are all centered.
  final bool centered;

  /// The room above it: 18, and 24 under the topics, which keep that much.
  final double top;
  const _RegenerateControl(
      {required this.docId,
      required this.onRegenerated,
      this.centered = false,
      this.top = 18});

  @override
  State<_RegenerateControl> createState() => _RegenerateControlState();
}

class _RegenerateControlState extends State<_RegenerateControl> {
  bool _busy = false;
  String? _note;

  /// §14.2's line, composed once. Null on the cooldown branch — a wait is not
  /// a failure.
  String? _failure;

  /// The document's regenerate cooldown (4.107.0, ADR-140): the button is
  /// held for the wait a refusal carried and counts it down, and the server's
  /// sentence is the caption while it runs — then both leave together.
  String get _waitKey => WaitKey.summaryRegen(widget.docId);

  Future<void> _regenerate() async {
    if (_busy || Cooldowns.instance.waiting(_waitKey)) return;
    setState(() {
      _busy = true;
      _note = null;
      _failure = null;
    });
    try {
      final res = await Api.instance.regenerateSummary(widget.docId);
      if (!mounted) return;
      widget.onRegenerated(res);
    } on ApiException catch (e) {
      // C6. The 429 branch was the sharper half: the cooldown sentence is the
      // SERVER's, because the endpoint knows how long is left and a constant
      // here ("give it a minute") is a guess that goes stale invisibly the
      // day the window changes. ADR-070 — quote what was sent, never
      // pattern-match a status into copy of ours. The constant survives for
      // exactly one case: a 429 that carried no sentence at all, which
      // `e.message` then fills with a phrase of `_handle`'s own that says
      // nothing about the wait (C11).
      if (!mounted) return;
      setState(() {
        if (e.statusCode == 429) {
          // With a number the WAIT owns the caption and clears it at zero;
          // without one the sentence stays as it always has (ADR-140).
          if (e.retryAfterS == null) {
            _note = cooldownSentence(
                e, 'This was just regenerated. Give it a minute before '
                    'trying again.');
          }
        } else {
          _failure = 'Couldn’t regenerate the summary: ${e.message}';
          // The reassurance goes in the caption, not after the sentence: the
          // server's half is often a fragment with no full stop and §14.2
          // renders it verbatim, so nothing may follow it on the line.
          _note = 'The existing one is unchanged.';
        }
      });
    } catch (_) {
      // A request that never reached a server has no sentence to quote, so
      // this arm keeps its constant and is right to.
      if (!mounted) return;
      setState(() => _note =
          'Couldn’t regenerate the summary right now. The current one hasn’t '
          'changed.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => KitWait(
        waitKey: _waitKey,
        builder: (context, wait) => _control(context, wait),
      );

  Widget _control(BuildContext context, CooldownWait wait) {
    return Padding(
      padding: EdgeInsets.only(top: widget.top),
      child: Column(
        crossAxisAlignment: widget.centered
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 14,
            runSpacing: 14,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              KitButton.secondary(
                _busy ? 'Regenerating' : 'Regenerate summary',
                wait: _busy ? 0 : wait.left,
                busy: _busy,
                onPressed: _busy ? null : _regenerate,
              ),
              // 4.3.1: regenerate applies the CURRENT prompt, so a reader
              // looking at a summary they want different is one step from the
              // field that changes it. Permissive (SHOULD).
              // The style's one home is Settings (kit §28); its back control
              // names this source.
              SizedBox(
                height: 24,
                child: Center(
                  widthFactor: 1,
                  child: KitHxLink('Edit your summary style →', onTap: () {
                    KitNav.open(context, settingsFrom(
                      '/settings/summaries',
                      '/reader/${widget.docId}',
                    ));
                  }),
                ),
              ),
              if (_failure != null) KitFailureInline(_failure!),
            ],
          ),
          const SizedBox(height: 6),
          // The 429 is the 60s cooldown and reads as CALM COPY — never a §14
          // failure, because the summary on screen is still correct and
          // nothing was blanked. It is the kit's one calm caption (§6.1,
          // 4.108.0, ADR-145), in the slot the description holds while the
          // wait runs; it drew in the description's serif lede until then.
          if (wait.sentence != null)
            KitWaitNote(wait.sentence!)
          else
            // `.sources-sub`: 15.5/1.55, at most 56ch.
            Builder(builder: (context) {
              final style =
                  KitText.said(context, fontSize: 15.5, height: 1.55);
              return ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth: 56 * KitText.ch(context, style)),
                child: Text(
                  _note ??
                      'Rewrites the summary, key points, and themes in your '
                      'summary style. The title and passages don’t change.',
                  textAlign:
                      widget.centered ? TextAlign.center : TextAlign.start,
                  style: style,
                ),
              );
            }),
        ],
      ),
    );
  }
}

/// Reader → Summary panel: `summary`, `key_points`, `themes` off the document.
/// `questions` is deprecated and NEVER rendered (ADR-008), even when present on
/// pre-1.5.0 docs. Per reader.md.
class SummaryPanel extends StatelessWidget {
  final Document doc;

  /// Applied to the reader's in-memory document (4.3.0). Null hides the
  /// control — it is the reader page that owns the document.
  final ValueChanged<Map<String, dynamic>>? onRegenerated;

  const SummaryPanel({super.key, required this.doc, this.onRegenerated});

  bool get _canRegenerate =>
      onRegenerated != null && doc.status == DocumentStatus.complete;

  @override
  Widget build(BuildContext context) {
    final ui = ReaderUi(context);
    final hasSummary = (doc.summary?.isNotEmpty ?? false) ||
        doc.keyPoints.isNotEmpty ||
        doc.themes.isNotEmpty;

    if (!hasSummary) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ui.intro('Summary'),
          // The empty state is where regenerate matters MOST: it is what a
          // failed analysis parse leaves behind — so it IS the §7 offer here,
          // not a control stranded under an apology.
          ReaderEmpty(
            'No summary yet.',
            "This source hasn't been summarized.",
            action: _canRegenerate
                ? _RegenerateControl(
                    docId: doc.id,
                    onRegenerated: onRegenerated!,
                    centered: true,
                  )
                : null,
          ),
        ],
      );
    }

    final lede = doc.summary?.isNotEmpty ?? false;
    final topics = doc.themes.isNotEmpty;
    final points = doc.keyPoints;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Every section opens on its OWN eyebrow — §19's rail jumps to it, and
        // it is the label that does the work the tab label used to (ADR-100).
        // The page draws none: it tried to at 4.64.0 and every section got two,
        // which is what the fidelity pair caught.
        ui.intro('Summary'),
        // In D the Summary's lede is the first section's: 22/34 at most
        // 60ch (19/30 on a phone) — `screens/reader.md` §Composition.
        if (lede)
          ui.inSection ? KitSummaryLede(doc.summary!) : ui.note(doc.summary!),
        if (topics) ...[
          if (lede) const SizedBox(height: 15),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [for (final t in doc.themes) _Topic(t)],
          ),
        ],
        if (points.isNotEmpty) ...[
          if (topics || lede) SizedBox(height: topics ? 24 : 18),
          // A label: the section's head opens the PANEL, and a second head
          // inside it would read as a second panel. It stands in a line of 24.
          Text('Key points',
              style: KitText.label(context).copyWith(height: 24 / 13.5)),
          const SizedBox(height: 10),
          // Key points are prose the model wrote about the document, so they
          // take the reading serif and the reading measure — not the UI sans.
          KitText.readingMeasure(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, point) in points.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                    child: KitDiscItem(point,
                        indent: 22, style: KitText.bodyReading(context)),
                  ),
              ],
            ),
          ),
        ],
        if (_canRegenerate)
          _RegenerateControl(
            docId: doc.id,
            onRegenerated: onRegenerated!,
            top: topics && points.isEmpty ? 24 : 18,
          ),
      ],
    );
  }
}

/// `.ms-tag` — one of the summary's topics: a word in a pill on the sunken
/// ground, `--fg-muted` on `--border`.
class _Topic extends StatelessWidget {
  final String word;
  const _Topic(this.word);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: t.surfaceSunken,
        borderRadius: AppRadius.pillR(22),
        border: Border.all(color: t.border),
      ),
      child: Text(word,
          style: AppTheme.sans(fontSize: 12, height: 1, color: t.fgMuted)),
    );
  }
}
