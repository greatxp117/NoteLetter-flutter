import '../models/document.dart';

/// Where a source is, as ONE answer for every screen that asks more than "is
/// it complete" (web `shared/stalled.js` `docPhase`, 2026-12-27). Each screen
/// kept its own set of statuses, and they had drifted: a stalled run was
/// "being read" on Home and in the Library while For your review asked about
/// it, and a failed source was "being read" on Add a source.
enum DocPhase {
  /// The bytes are not all there yet.
  uploading,

  /// Queued or processing, and believable.
  moving,

  /// Queued or processing past its own stall moment.
  stalled,

  // Settled.
  ready,
  failed,
  skipped,
}

/// A status this client does not know is work in progress: an open vocabulary
/// claims no failure. Pass [now] so one clock moves every row together.
DocPhase docPhase(Document d, [DateTime? now]) => switch (d.status) {
      DocumentStatus.complete => DocPhase.ready,
      DocumentStatus.error => DocPhase.failed,
      DocumentStatus.skipped => DocPhase.skipped,
      DocumentStatus.pendingUpload => DocPhase.uploading,
      DocumentStatus.queued ||
      DocumentStatus.processing ||
      DocumentStatus.unknown =>
        d.isStalled(now) ? DocPhase.stalled : DocPhase.moving,
    };

/// Settled badly, or not going to settle: waiting changes nothing, the reader
/// does (or decides it does not matter).
bool needsReader(Document d, [DateTime? now]) => switch (docPhase(d, now)) {
      DocPhase.failed || DocPhase.skipped || DocPhase.stalled => true,
      _ => false,
    };

/// The sentence a stalled run draws (web `shared/stalled.js`). There is no
/// `error_message` on a stalled document — nothing failed, a run stopped
/// existing — so the row needs copy of its own, saying the two things the
/// reader cannot see: that waiting will not help, and that Retry costs them
/// nothing already spent. The copy follows the status (sources.md §Stalled
/// rows, ruled 2026-10-13): a `queued` run never started, so it has nothing to
/// finish. Sources, For your review and Activity (activity.md §The row, ruled
/// 2026-10-14) all draw it — one spelling, here.
const stalledProcMsg =
    'Indexing stopped before it finished. Waiting will not help — Retry to start it again.';
const stalledQueuedMsg =
    'Indexing never started. Waiting will not help — Retry to start it.';

String stalledMessage(Document doc) =>
    doc.status == DocumentStatus.queued ? stalledQueuedMsg : stalledProcMsg;
