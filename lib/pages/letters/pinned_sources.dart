/// Pinned for the next letter (contract 2.33.0).
///
/// ADR-032 shipped the pin with a surface in the browser extension only, so a
/// pin could be MADE and then neither seen nor undone anywhere else — the one
/// place the product was incoherent between clients rather than merely
/// incomplete. This block states the four things a reader cannot otherwise
/// know (the fourth, a pin that could not be read, 2026-12-14), and is the only place a pin can be undone outside the extension.
library;

import 'package:flutter/widgets.dart';

import '../../models/document.dart';
import '../../models/newsletter_settings.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../services/error_text.dart';
import '../../services/firestore_service.dart';
import '../../shared/stalled.dart';
import '../../widgets/kit/kit.dart';

/// A pinned source's state for the next letter (screens/letters.md §Pinned
/// sources; web `pinState`): failed — a literal `error` or `skipped`, the
/// Library's *Couldn’t be read*: no passages, so the build skips it in every
/// letter; ready — `complete`; stalled — its run stopped, so nothing is
/// reading it and the letter goes without it, but a Retry can still bring it
/// in; waiting — anything else, an unknown status included (an open vocabulary
/// claims no failure).
enum PinState { failed, stalled, ready, waiting }

PinState pinState(Document d, [DateTime? now]) => switch (docPhase(d, now)) {
  DocPhase.failed || DocPhase.skipped => PinState.failed,
  DocPhase.stalled => PinState.stalled,
  DocPhase.ready => PinState.ready,
  DocPhase.moving || DocPhase.uploading => PinState.waiting,
};

const pinFailedNote = 'couldn’t be read — it won’t be carried';
const pinWaitingNote = 'still being read — it keeps its place';
const pinStalledNote = 'stalled — it keeps its place';
const pinLaterNote = 'in the letter after';

/// The sentence over the rows (web `pinnedSentence`, verbatim): how many the
/// next letter carries, where the rest go, how many could not be read or have
/// stalled — counted over the pins that CAN arrive, as the build counts them:
/// neither of those takes a slot. Null while the cap is unread (a guess there
/// is a wrong promise), unless no pin can arrive at all, which needs no cap to
/// say.
String? pinnedSentence(List<Document> pinned, int? cap) {
  if (pinned.isEmpty) return null;
  final states = [for (final d in pinned) pinState(d)];
  final failed = states.where((s) => s == PinState.failed).length;
  final stalled = states.where((s) => s == PinState.stalled).length;
  final n = pinned.length - failed - stalled;
  final rest = [
    if (failed > 0) ' ${failed == 1 ? 'One' : failed} couldn’t be read.',
    if (stalled > 0) ' ${stalled == 1 ? 'One has' : '$stalled have'} stalled.',
  ].join();
  if (n == 0 && failed > 0 && stalled > 0) {
    return 'None of them will be carried.$rest';
  }
  if (n == 0 && stalled > 0) {
    return stalled == 1
        ? 'It has stalled, so the next letter goes without it.'
        : 'They have all stalled, so the next letter goes without them.';
  }
  if (n == 0) {
    return failed == 1
        ? 'It couldn’t be read, so it won’t be carried.'
        : 'None of them could be read, so none will be carried.';
  }
  if (cap == null) return null;
  final arriving = n < cap ? n : cap;
  final carried = n - arriving;
  final s = arriving == n
      ? '${n == 1 ? 'One source' : failed + stalled > 0 ? '$n sources' : 'All $n sources'} '
            'will be carried, ahead of everything else.'
      : '$arriving of $n will be carried — a letter is never more than half '
            'pins. The other '
            '${carried == 1 ? 'one arrives' : '$carried arrive'} in the letter '
            'after.';
  return '$s$rest';
}

/// Each row's state, overflow and note (web `planPinnedRows`). A row's place
/// is counted among the pins that can arrive, oldest first: a failed or a
/// stalled pin pushes nothing into the overflow.
List<({Document doc, PinState state, bool overflow, String? note})>
planPinnedRows(List<Document> pinned, int? cap) {
  var rank = 0;
  return [
    for (final d in pinned)
      () {
        final state = pinState(d);
        final counts = state != PinState.failed && state != PinState.stalled;
        final overflow = counts && cap != null && rank >= cap;
        if (counts) rank += 1;
        return (
          doc: d,
          state: state,
          overflow: overflow,
          note: switch (state) {
            PinState.failed => pinFailedNote,
            PinState.stalled => pinStalledNote,
            PinState.waiting => pinWaitingNote,
            PinState.ready => overflow ? pinLaterNote : null,
          },
        );
      }(),
  ];
}

/// The block (screens/letters.md §Composition *Letters*, sheet 3): rows under a
/// label — the source's title (opening it, where the page passes [onOpen]),
/// what is keeping it, and the labeled *Unpin* (web `PinnedSources.jsx`).
class PinnedSources extends StatefulWidget {
  const PinnedSources({super.key, required this.settings, this.onOpen});

  /// Read from settings, never defaulted. A letter carries at most HALF its
  /// items as pins, so the count is half of `itemsPerNewsletter` — guessing it
  /// would state a promise the letter does not make.
  final NewsletterSettings? settings;

  /// Opens a pinned source in the reader.
  final void Function(Document doc)? onOpen;

  @override
  State<PinnedSources> createState() => _PinnedSourcesState();
}

class _PinnedSourcesState extends State<PinnedSources> {
  String? _busy;
  String? _error;

  /// One subscription for the block's life (INV-02). Opened in a build it
  /// was a NEW query on every rebuild of the page around it.
  late final Stream<List<Document>> _pins = FirestoreService.instance
      .subscribePinnedDocuments();

  Future<void> _unpin(Document doc) async {
    setState(() {
      _busy = doc.id;
      _error = null;
    });
    try {
      await Api.instance.setNextLetter(doc.id, false);
      // The subscription removes the row. Deliberately NOT optimistic: a row
      // that vanishes and comes back is worse than one that takes a moment.
    } on ApiException catch (e) {
      // C6: the server's sentence, not four words of ours. A pin that is
      // already gone, one that belongs to a letter already sent, and an
      // expired session are three different answers, and this rendered one.
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'That could not be unpinned. Please check your connection and '
              'try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Document>>(
      stream: _pins,
      builder: (context, snap) {
        // §14.2 before the empty check (C3). `snap.data ?? const []` made a
        // failed stream and an empty one one value, and the panel's answer to
        // empty is to REMOVE ITSELF — so a reader who had pinned sources for
        // the next letter saw no panel at all, which reads as having pinned
        // nothing. A StreamBuilder that never asks `hasError` cannot tell the
        // two apart (INV-24, ADR-071).
        if (snap.hasError) {
          return KitPinnedBlock(
            rows: const [],
            error: describeSdkError(snap.error!),
          );
        }

        final pinned = snap.data ?? const <Document>[];
        if (pinned.isEmpty) return const SizedBox.shrink();

        // At most half a letter's items are pins. Absent settings means we do
        // not KNOW the cap, so the sentence about how many arrive is omitted
        // rather than guessed — and no row is called overflow.
        final perLetter = widget.settings?.itemsPerNewsletter;
        final cap = perLetter == null ? null : (perLetter / 2).floor();

        return KitPinnedBlock(
          sentence: pinnedSentence(pinned, cap),
          error: _error,
          rows: [
            for (final r in planPinnedRows(pinned, cap))
              KitPinnedRow(
                key: ValueKey('d-pin-${r.doc.id}'),
                title: r.doc.title.isEmpty ? 'Untitled' : r.doc.title,
                // Overflow is carried, never dropped: dimmed, not struck.
                overflow: r.overflow,
                // A wait (no passages YET: the build keeps the pin), a
                // failure (no passages EVER: it will not arrive, so it takes
                // no place), or the letter after.
                failed: r.state == PinState.failed,
                note: r.note,
                onOpen: widget.onOpen == null
                    ? null
                    : () => widget.onOpen!(r.doc),
                // HELD while its write is in flight (kit §6.1, ruled by
                // Xavier 2026-10-14): steady at the held opacity, no taps;
                // the row leaves only when the subscription says so.
                busy: _busy == r.doc.id,
                onUnpin: () => _unpin(r.doc),
              ),
          ],
        );
      },
    );
  }
}
