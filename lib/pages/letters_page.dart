import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../models/newsletter.dart';
import '../models/newsletter_settings.dart';
import '../services/analytics.dart';
import '../services/auth_service.dart';
import '../services/now_playing.dart';
import '../shared/cooldown.dart';
import '../shared/dates.dart';
import '../state/newsletter_notifier.dart';
import '../state/scripture_letter_notifier.dart';
import '../state/settings_notifier.dart';
import '../widgets/kit/kit.dart';
import 'letters/delivery.dart';
import 'letters/letter_listen.dart';
import 'letters/letter_reader.dart';
import 'letters/pinned_sources.dart';
import 'letters/purpose_reminder.dart';
import 'letters/readings_letter.dart';
import 'letters/scripture_day_page.dart';

/// The archive is a WINDOW: the newest records of both letters (INV-09's
/// recency read, `limit 30`). A count taken from a full window is a floor,
/// and says so (`30+`), never a total.
const int lettersArchiveLimit = 30;

/// What a letter being built says about itself (4.76.0, ADR-110) — the
/// `generating` record's row.
const String lettersBuildingLede =
    'Gathering the best passages from your library…';

/// The folio's and the Delivery figures' word for a schedule (direction D).
const Map<String, String> _cadence = {
  'daily': 'Daily',
  'weekdays': 'Weekdays',
  'weekly': 'Weekly',
};

/// `Letters · {N} letters · {when}` (screens/letters.md §Composition
/// *Letters*): the count is a measurement — the dash until the archive read
/// answers or while it is refused, a floor once the 30-record window is full —
/// and `{when}` is the schedule, *Paused* while delivery is off, absent while
/// it is unread.
@visibleForTesting
String lettersFolio({
  required bool measured,
  required int daily,
  required int window,
  String? when,
}) {
  final full = measured && window >= lettersArchiveLimit;
  final count = !measured
      ? '— letters'
      : full
      ? '$daily+ letters'
      : kitCounted(daily, 'letter');
  return ['Letters', count, ?when].join(' · ');
}

/// *Letters sent* in the Delivery figures (5.60.1; web `sentFigure`): the
/// daily letters the mail provider accepted — `status == 'sent'` (INV-23,
/// never that they arrived) — not the folio's count of rows. A failed send, a
/// Send now that found nothing new (`empty`) and a build still in flight
/// (`generating`) are rows in the archive and were never sent, and an unknown
/// status claims nothing. The folio's window rules: the dash while the read is
/// out or refused, a floor once the window is full. [statuses] are the daily
/// rows' statuses, readings letter excluded.
@visibleForTesting
String lettersSentFigure({
  required bool measured,
  required Iterable<String> statuses,
  required int window,
}) {
  if (!measured) return '—';
  final sent = statuses.where((s) => s == 'sent').length;
  return window >= lettersArchiveLimit ? '$sent+' : '$sent';
}

/// `{Daily | Weekdays | Weekly} at {h:mm AM}` from the settings read; null
/// while delivery is off or unread. Settings' *Your letter* row says it too.
String? lettersWhen(NewsletterSettings? s) {
  if (s == null || !s.enabled) return null;
  final time = s.deliveryTime.isEmpty ? '07:00' : s.deliveryTime;
  return '${_cadence[s.frequency] ?? 'Daily'} at ${kitClock(time) ?? time}';
}

/// A send on its way as the row it will become (web's optimistic row): a
/// manual letter, `generating`, dated when it was queued, saying what a
/// letter being built says. It has no body, so it opens nothing.
@visibleForTesting
Newsletter pendingLetter(PendingSend p) => Newsletter(
      id: p.id,
      userId: '',
      generatedAt: p.startedAt.millisecondsSinceEpoch,
      trigger: 'manual',
      status: 'generating',
      textBody: lettersBuildingLede,
    );

/// One month of the archive.
class LettersMonth {
  final String label;
  final List<(Newsletter, String)> rows;
  LettersMonth(this.label) : rows = [];
}

/// The archive by month, newest first, each row with its number: the
/// letter's own (its folio's `No.`, blank for a letter without one) — or,
/// only where NO letter in the window carries a number, its place in the
/// window. A place set under a real number reads as a second count (W4
/// FOUND 6).
@visibleForTesting
List<LettersMonth> lettersByMonth(List<Newsletter> rows, {DateTime? now}) {
  final numbered = rows.any((a) => kitLetterHead(a).no != null);
  final out = <LettersMonth>[];
  final fallback = (now ?? DateTime.now()).millisecondsSinceEpoch;
  for (var i = 0; i < rows.length; i++) {
    final a = rows[i];
    final k = kitMonthYear(a.generatedAt ?? fallback);
    if (out.isEmpty || out.last.label != k) out.add(LettersMonth(k));
    out.last.rows.add((
      a,
      numbered ? (kitLetterHead(a).no ?? '') : '${rows.length - i}',
    ));
  }
  return out;
}

/// **Letters** (`/letters`; screens/letters.md §Composition *Letters*,
/// direction D). Web `pages/LettersView.jsx` — the prototype's `LettersD`.
///
/// The D frame: the masthead (folio `Letters · {N} letters · {when}`, *Letters*,
/// the standfirst); the page's one action *Send now* — or *Add a delivery
/// address* with no recipient. The latest letter's *Letter settings* and the
/// readings letter's *Settings* open that page. What Send now answered stands
/// under the masthead. One column: the latest letter, the readings letter,
/// *Sent* by month, *Readings sent*. The sheet is the running head's (1024 or
/// narrower): *Contents* (the latest letter, the readings letter, each month,
/// readings sent), the Delivery figures, what is pinned for the next letter,
/// and *Read the latest letter*. Wider, the folio says the schedule and what is
/// pinned follows the letter it is about.
///
/// Opening a letter replaces the list with it ([LetterReaderView]); a readings
/// letter's *See all* replaces that with its live day ([ScriptureDayView]).
class LettersPage extends StatefulWidget {
  /// The account's own address — the backend's fallback recipient (ADR-010).
  /// A seam: the default reads the signed-in user.
  final String? Function()? accountEmail;

  /// Arrived by the widget's link to the latest letter (5.100.0, ADR-293;
  /// screens/widget.md §Deep links): once the archive answers, its latest
  /// letter opens — the one it is NOW, never an id the link carried.
  final bool openLatest;

  /// …with its player started (`listen=1`), where Listen is offered.
  final bool listen;

  const LettersPage({
    super.key,
    this.accountEmail,
    this.openLatest = false,
    this.listen = false,
  });

  @override
  State<LettersPage> createState() => _LettersPageState();
}

String? _signedInEmail() {
  try {
    return AuthService.instance.currentUser?.email;
  } catch (_) {
    // No auth in this process (a test) — unknown, never "none".
    return null;
  }
}

class _LettersPageState extends State<LettersPage> {
  /// The letter being read, or null for the list. A state rather than a route
  /// because the archive row is what opens it — the reference does the same.
  Newsletter? _open;

  /// The open letter was opened to be listened to (the card's Listen, the
  /// widget's): its player asks for the narration on arrival and plays.
  bool _listenOnOpen = false;

  /// The widget's link is still waiting for the archive to answer.
  late bool _latestPending = widget.openLatest;

  /// The readings letter whose LIVE day is being shown (ADR-029 §5). It takes
  /// precedence over [_open] — the day view is entered FROM the letter and
  /// returns to it.
  Newsletter? _dayIssue;

  final KitSections _sec = KitSections(const ['latest']);

  String? _sendMessage;
  String? _sendError;

  // The letter's parts, parsed once per record (the body is read as text).
  Newsletter? _partsOf;
  KitLetterParts? _parts;

  /// One setter rather than three call sites, so the latest letter, the
  /// archive row and the sheet's *Read the latest letter* count the same way
  /// by construction. What is emitted is that A letter was opened, never which
  /// one: the archive key is a Firestore id (INV-25b).
  void _openLetter(Newsletter? n, {bool listen = false, int? at}) {
    if (n != null && n != _open) Analytics.track('letter_opened');
    // A daily letter opens as the full letter, a sheet over this page
    // (screens/letters.md §The full letter). The readings letter stays a
    // page: its *See all* leads on into the live day view, which returns to
    // it.
    if (n != null && !n.isScripture) {
      openLetterSheet(
        context,
        n,
        backLabel: 'All letters',
        listen: listen,
        at: at,
      );
      return;
    }
    setState(() {
      _open = n;
      _listenOnOpen = n != null && listen;
    });
  }

  /// The widget's link, spent once the archive has answered: its latest
  /// letter opens, or — no letter yet, or a refused read — the list stays,
  /// which says which (INV-24).
  void _spendLatestLink(NewsletterNotifier letters) {
    if (!_latestPending || !letters.loaded) return;
    _latestPending = false;
    final latest = letters.latest;
    if (latest == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openLetter(latest, listen: widget.listen);
    });
  }

  /// The Now playing bar's title opened a letter (component-kit §45,
  /// 5.102.0): open it, its card showing the app's player where it is — not
  /// pressed again, so it opens without [_listenOnOpen]. Asked once the
  /// archive has answered; taken once.
  bool _openIntentWaiting = true;

  void _onOpenIntent() {
    if (mounted) setState(() => _openIntentWaiting = true);
  }

  void _spendOpenIntent() {
    final letters = context.read<NewsletterNotifier>();
    // Not answered yet: the list watches the archive, and its answer calls
    // this again from there.
    if (!letters.loaded) return;
    _openIntentWaiting = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final id = NowPlaying.instance.takeOpenIntent('letter:');
      if (id == null) return;
      Newsletter? n;
      for (final l in letters.history) {
        if (l.id == id) n = l;
      }
      if (n == null) return;
      setState(() => _dayIssue = null);
      _openLetter(n);
    });
  }

  @override
  void initState() {
    super.initState();
    NowPlaying.instance.openIntents.addListener(_onOpenIntent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<NewsletterNotifier>().load(limit: lettersArchiveLimit);
      // The schedule this screen describes is READ, never assumed (2.29.0
      // rule 3), and the pinned block's "how many arrive" sentence is half of
      // `itemsPerNewsletter` — so the settings have to actually be loaded for
      // either line to be allowed to appear.
      final settings = context.read<SettingsNotifier>();
      if (settings.newsletter == null) settings.loadAll();
      context.read<ScriptureLetterNotifier>().load();
    });
  }

  /// Ticks [NewsletterNotifier.age] every 15s while a send is waiting (web
  /// LettersView's effect): a send that waited five minutes becomes §14.1.
  /// Owned by the page, so it stops with it.
  Timer? _ager;

  void _syncAger(NewsletterNotifier letters) {
    final waiting = letters.pendingSends.isNotEmpty;
    if (waiting && _ager == null) {
      _ager = Timer.periodic(const Duration(seconds: 15), (_) => letters.age());
    } else if (!waiting && _ager != null) {
      _ager!.cancel();
      _ager = null;
    }
  }

  @override
  void dispose() {
    NowPlaying.instance.openIntents.removeListener(_onOpenIntent);
    _ager?.cancel();
    _sec.dispose();
    super.dispose();
  }

  Future<void> _sendNow() async {
    final notifier = context.read<NewsletterNotifier>();
    setState(() {
      _sendMessage = null;
      _sendError = null;
    });
    final known = notifier.knownLetterIds;
    final error = await notifier.requestNewsletter();
    if (!mounted) return;
    if (error != null) {
      // A cooldown with its number is the action's wait and says itself
      // (4.107.0, ADR-140) — the same wait on Letter settings.
      setState(
        () => _sendError = Cooldowns.instance.waiting(WaitKey.letterSend())
            ? null
            : error,
      );
      return;
    }
    // What is known is that the build was accepted; when the EMAIL lands is
    // the receiver's decision (INV-23), and the row's badge says it.
    setState(
      () => _sendMessage =
          'On its way — it shows up here in a few minutes. The email leaves '
          'with it; the letter’s row shows what happened to it.',
    );
    // The build is asynchronous and always writes a record (2.2.0, ADR-011),
    // written BEFORE it is queued (4.76.0), and the live archive brings it
    // (round 3; INV-02 — nothing here polls a function). Until it lands the
    // archive leads with a *Sending…* row (web `pushPending`).
    notifier.pushPending(known);
  }

  /// Trying again is a fresh send, so the send that never started goes first.
  Future<void> _retrySend(String id) async {
    context.read<NewsletterNotifier>().dropPending(id);
    await _sendNow();
  }

  KitLetterParts? _partsFor(Newsletter? letter) {
    if (!identical(letter, _partsOf)) {
      _partsOf = letter;
      _parts = kitLetterParts(letter);
    }
    return _parts;
  }

  @override
  Widget build(BuildContext context) {
    if (_openIntentWaiting) _spendOpenIntent();
    final day = _dayIssue;
    if (day != null) {
      return ScriptureDayView(
        letter: day,
        onBack: () => setState(() => _dayIssue = null),
        onLibrary: () => context.go('/sources'),
      );
    }

    final open = _open;
    if (open != null) {
      final readAloud =
          context.watch<SettingsNotifier>().newsletter?.readAloud;
      return LetterReaderView(
        letter: open,
        onBack: () => _openLetter(null),
        onSeeAll: open.isScripture
            ? () => setState(() => _dayIssue = open)
            : null,
        // The letter read aloud (5.100.0, ADR-293): drawn only where it is
        // offered. Settings that answer after the letter opened still start
        // a player the card asked for.
        listen: offersListen(readAloud, open)
            ? LetterListen(letter: open, autoStart: _listenOnOpen)
            : null,
      );
    }

    // The page's action carries the cooldown's seconds, so it is rebuilt with
    // the wait (one clock with Letter settings, 4.107.0).
    return KitWait(waitKey: WaitKey.letterSend(), builder: _list);
  }

  Widget _list(BuildContext context, CooldownWait wait) {
    final letters = context.watch<NewsletterNotifier>();
    final settings = context.watch<SettingsNotifier>();
    final rl = context.watch<ScriptureLetterNotifier>();
    _syncAger(letters);
    _spendLatestLink(letters);
    if (_openIntentWaiting) _spendOpenIntent();
    final cfg = settings.newsletter;

    final daily = letters.history;
    final readingsRows = letters.readings;
    final latest = letters.latest;
    final measured = letters.loaded && letters.error == null;
    final window = daily.length + readingsRows.length;
    final when = lettersWhen(cfg);
    final rlShown = rl.settings != null && rl.error == null;
    // A send on its way leads the archive as its own row until its record
    // lands (web `displayArchive`); one that waited five minutes leaves the
    // list and is §14.1 above it. The folio and *Letters sent* count the
    // archive, never these.
    final shown = [
      for (final p in letters.pendingSends) pendingLetter(p),
      ...daily,
    ];
    final groups = measured ? lettersByMonth(shown) : const <LettersMonth>[];

    // The sheet's Contents: only the sections the page draws.
    final secs = [
      const KitContentsItem('latest', 'The latest letter'),
      if (rlShown) const KitContentsItem('readings', 'The readings letter'),
      for (var i = 0; i < groups.length; i++)
        KitContentsItem(
          'm$i',
          groups[i].label,
          count: '${groups[i].rows.length}',
        ),
      if (readingsRows.isNotEmpty)
        KitContentsItem(
          'rsent',
          'Readings sent',
          count: '${readingsRows.length}',
        ),
    ];
    final ids = [for (final s in secs) s.id];
    if (!listEquals(_sec.ids, ids)) _sec.ids = ids;

    // A recipient is a stored address or the account-email fallback the
    // backend applies (ADR-010) — Send now works with either. Assumed until
    // the settings read says otherwise: a failed read must not take Send away.
    final account = (widget.accountEmail ?? _signedInEmail)() ?? '';
    final hasRecipient =
        cfg == null || cfg.emailAddress.isNotEmpty || account.isNotEmpty;
    final sending = letters.isSending;
    final action = hasRecipient
        ? KitPageAction(
            // The tab bar's accessible name carries the wait's seconds, as
            // the rail's label does (§Endpoints: one clock).
            label: sending ? 'Sending' : 'Send now${waitSuffix(wait.left)}',
            short: sending ? 'Sending' : 'Send now',
            // web `IcoSend` is a right arrow, never a paper plane.
            icon: Icons.arrow_forward,
            onPressed: _sendNow,
          disabled: sending || wait.left > 0,
          busy: sending,
          )
        : KitPageAction(
            label: 'Add a delivery address',
            short: 'Address',
            icon: Icons.arrow_forward,
            onPressed: () => KitNav.open(context, '/letters/settings'),
          );

    // What Send now answered, under the masthead: while a cooldown runs its
    // sentence is the line (calm, never §14.2 — 4.108.0); otherwise the
    // refusal (§14.2) or the queued sentence.
    final waiting = wait.sentence;
    final Widget? line = waiting != null
        ? KitSendLine(key: const ValueKey('d-letters-send-line'), note: waiting)
        : _sendError != null
        ? KitSendLine(
            key: const ValueKey('d-letters-send-line'),
            failure: _sendError,
          )
        : _sendMessage != null
        ? KitSendLine(
            key: const ValueKey('d-letters-send-line'),
            note: _sendMessage,
          )
        : null;

    final parts = _partsFor(latest);
    final latestState = latest != null
        ? KitLatestState.built
        : letters.error != null
        ? KitLatestState.refused
        : !letters.loaded
        ? KitLatestState.loading
        : KitLatestState.none;

    // The schedule and what is pinned stand in a phone's sheet. On a computer
    // the folio says the first, and the second follows the letter it is about.
    final phone = KitD.chrome(context);
    // The dash alone reads the same as a schedule still being read (§14,
    // INV-24).
    final scheduleError = cfg == null && settings.readError != null
        ? KitDFailureNote(
            'The schedule could not be read — ${settings.readError}',
            top: phone ? 10 : 24,
          )
        : null;
    Widget? pins({required bool inSheet}) => inSheet == phone
        ? PinnedSources(
            settings: cfg,
            onOpen: (d) => context.push('/reader/${d.id}'),
          )
        : null;

    return KitDPage(
      key: const ValueKey('d-letters'),
      folio: lettersFolio(
        measured: measured,
        daily: daily.length,
        window: window,
        when: when ?? (cfg != null ? 'Paused' : null),
      ),
      title: 'Letters',
      stand:
          'Every letter your library has written you, and the one arriving '
          'next.',
      action: action,
      under: line,
      sections: _sec,
      sheet: KitDSheet(
        label: 'Contents',
        foldOnPick: true,
        phoneOnly: true,
        peek: KitSecPeek(items: secs, sections: _sec),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const KitDLabel('Contents', first: true),
            KitContents(items: secs, sections: _sec),
            KitFigures(
              label: 'Delivery',
              rows: [
                ('Schedule', when ?? (cfg != null ? 'Paused' : '—')),
                (
                  'Letters sent',
                  lettersSentFigure(
                    measured: measured,
                    statuses: [for (final n in daily) n.status],
                    window: window,
                  ),
                ),
              ],
            ),
            ?scheduleError,
            ?pins(inSheet: true),
            if (latest != null)
              KitSheetAlso(
                children: [
                  KitAlsoButton(
                    'Read the latest letter',
                    key: const ValueKey('d-letters-read-latest'),
                    icon: Icons.visibility_outlined,
                    onTap: () => _openLetter(latest),
                  ),
                ],
              ),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KeyedSubtree(
            key: _sec.keyOf('latest'),
            child: KitLatestLetter(
              state: latestState,
              parts: parts,
              figures: latest == null ? null : letterFigures(latest),
              onRead: latest == null ? null : () => _openLetter(latest),
              onListen: offersListen(cfg?.readAloud, latest)
                  ? () => _openLetter(latest, listen: true)
                  : null,
              onPassage: latest == null
                  ? null
                  : (i) => _openLetter(latest, at: i),
              onSettings: () =>
                  KitNav.open(context, '/letters/settings'),
            ),
          ),
          if (!phone) ?scheduleError,
          PurposeReminder(
            onWrite: () =>
                KitNav.open(context, '/letters/settings?at=librarian'),
          ),
          ?pins(inSheet: false),

          // The readings letter — a second letter beside the one above, never
          // a mode of it. Hidden until its settings document answers; a
          // refused read is §14.2 in its place (INV-24).
          if (rl.error != null)
            KitDFailureNote(
              'Your readings-letter settings could not be read — '
              '${rl.error}',
              top: 24,
            ),
          if (rlShown) ...[
            const SizedBox(height: 56),
            KeyedSubtree(
              key: _sec.keyOf('readings'),
              child: ReadingsLetterSection(
                issues: readingsRows,
                onOpen: _openLetter,
                onSettings: () => KitNav.open(
                  context,
                  '/letters/settings?at=readings',
                ),
              ),
            ),
          ],

          KitSectionHead(
            'Sent',
            meta: measured ? kitCounted(shown.length, 'letter') : null,
          ),
          ..._sent(context, letters, groups),

          if (readingsRows.isNotEmpty) ...[
            const SizedBox(height: 56),
            KeyedSubtree(
              key: _sec.keyOf('rsent'),
              child: ReadingsSentSection(
                issues: readingsRows,
                onOpen: _openLetter,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// *Sent*: the archive by month. INV-24 (ADR-071): "No letters sent yet" is
  /// a statement about the archive, and a read that failed is not evidence
  /// for it.
  List<Widget> _sent(
    BuildContext context,
    NewsletterNotifier letters,
    List<LettersMonth> groups,
  ) {
    if (letters.error != null) {
      return [
        KitFailureBlock(
          sentence: 'Your letters could not be read.',
          detail: letters.error!,
          onRetry: () => context.read<NewsletterNotifier>().load(
            limit: lettersArchiveLimit,
          ),
        ),
      ];
    }
    if (!letters.loaded) {
      return const [
        KitSkeletonLines(
          top: 0,
          lines: [KitSkelLine(0.7), KitSkelLine(0.6), KitSkelLine(0.7)],
        ),
      ];
    }
    final stale = [
      for (final p in letters.staleSends)
        KitFailureBlock(
          key: ValueKey('d-lstale-${p.id}'),
          // No server sentence to quote: the 202 was the last thing anyone
          // said, and the failure IS the silence after it (web, verbatim).
          sentence: 'The letter did not start.',
          detail: 'Nothing arrived in five minutes. The build was accepted, '
              'but no letter was ever recorded.',
          retryLabel: 'Try again',
          onRetry: () => _retrySend(p.id),
        ),
    ];
    if (groups.isEmpty) {
      return stale.isNotEmpty
          ? stale
          : const [KitDNone('No letters sent yet.')];
    }
    return [
      ...stale,
      for (var i = 0; i < groups.length; i++)
        KeyedSubtree(
          key: _sec.keyOf('m$i'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KitLetterMonthHead(
                groups[i].label,
                key: ValueKey('d-lmonth-$i'),
                count: kitCounted(groups[i].rows.length, 'letter'),
                // Web's `.hx-sh+.dp-lgroup`: only a month straight under the
                // section head loses its margin, never one under a failure.
                first: i == 0 && stale.isEmpty,
              ),
              for (final (a, no) in groups[i].rows) _row(a, no),
            ],
          ),
        ),
    ];
  }

  /// One sent letter. Only a letter that was BUILT has a body to open; a
  /// bounced one still opens — it exists, it only never reached the mailbox
  /// (INV-23). A delivery problem outranks the lede: it is the one thing about
  /// the row a reader cannot find out any other way.
  Widget _row(Newsletter n, String no) {
    final badge = letterBadge(
      status: n.status,
      deliveryState: n.delivery?.state,
      trigger: n.trigger,
    );
    final count = n.chunkIds.length;
    final lede = n.status == 'generating'
        ? lettersBuildingLede
        : n.errorMessage ??
              deliveryNote(
                state: n.delivery?.state,
                detail: n.delivery?.detail,
                attempts: n.delivery?.attempts ?? 0,
              ) ??
              n.lede;
    return KitLetterRow(
      key: ValueKey('d-lrow-${n.id}'),
      number: int.tryParse(no),
      title: letterTitle(n),
      lede: lede,
      docIds: kitLetterDocIds(n),
      figures: count > 0
          ? '${kitCounted(count, 'passage')} · ~${letterMinutes(n, count)} min'
          : null,
      date: shortDate(n.generatedAt),
      badge: badge.text,
      settled: badge.settled,
      onTap: n.isReadable ? () => _openLetter(n) : null,
    );
  }
}
