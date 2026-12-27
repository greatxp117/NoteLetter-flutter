/// "See all" — the live day view behind a readings letter (ADR-029 §5).
///
/// Deliberately **not** a frozen snapshot of what was sent. The answer to
/// "what does my library say about today's readings" changes as the library
/// grows, and freezing it would show a reader fewer passages than they now
/// have — the wrong error. The letter's stored `passages_found` is what makes
/// "5 of 23" honest *as sent*; this page runs the search again and says so
/// when the two differ.
///
/// **A reading that could not be searched answered nothing; it did not answer
/// zero.** The row draws §14.1 where the offer would be, because *Nothing on
/// your shelves answers this reading yet* is a claim about the library that a
/// request which never completed cannot make. The tally counts only the
/// readings that answered, or one refused search would read as a library that
/// had shrunk.
///
/// **§14.1, not §14.2**: the server's own 500 sentence asks for the request id,
/// which §14.2 does not draw. §14 picks the form by who acts next, and nothing
/// here was refused beside a control: the page searches on open, and one
/// reading's results could not load.
library;

import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/widgets.dart';

import '../../models/newsletter.dart';
import '../../models/search_result.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../shared/dates.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';

/// One reading's live answer. Injected so a widget test can refuse one reading
/// without a network — the screen's whole subject is the difference between a
/// row that answered zero and a row that did not answer.
typedef ReadingSearch = Future<List<SearchResult>> Function(String ref);

Future<List<SearchResult>> _search(String ref) async {
  final data = await Api.instance.searchNotes(ref, limit: 50);
  return (data['results'] as List? ?? [])
      .whereType<Map<String, dynamic>>()
      .map(SearchResult.fromJson)
      .toList();
}

/// What one reading came back with. `error` and `busy` are the two shapes of
/// "has not answered" — neither is a zero.
class _Row {
  final List<SearchResult> results;
  final ApiException? error;
  final bool busy;
  const _Row({this.results = const [], this.error, this.busy = false});

  bool get answered => error == null && !busy;
}

class ScriptureDayView extends StatefulWidget {
  final Newsletter letter;
  final VoidCallback onBack;
  final VoidCallback onLibrary;

  /// Test seam; the default is the real endpoint.
  final ReadingSearch search;

  const ScriptureDayView({
    super.key,
    required this.letter,
    required this.onBack,
    required this.onLibrary,
    this.search = _search,
  });

  @override
  State<ScriptureDayView> createState() => _ScriptureDayViewState();
}

class _ScriptureDayViewState extends State<ScriptureDayView> {
  /// Null while the first pass is in flight; one entry per reading, keyed by
  /// index so a repeated citation still gets its own row.
  List<_Row>? _live;

  List<LetterReading> get _readings => widget.letter.readings;

  @override
  void initState() {
    super.initState();
    _runAll();
  }

  Future<void> _runAll() async {
    setState(() => _live = null);
    final rows = await Future.wait(_readings.map(_one));
    if (!mounted) return;
    setState(() => _live = rows);
  }

  Future<_Row> _one(LetterReading r) async {
    if (r.ref.isEmpty) return const _Row();
    try {
      return _Row(results: await widget.search(r.ref));
    } on ApiException catch (e) {
      // The exception itself, not a string: §14.1 renders the server's own
      // sentence AND its `request_id`, and a catch that flattens the rejection
      // to 'Search failed' throws both away.
      return _Row(error: e);
    }
  }

  /// §14.1's one action. The region that could not load is ONE reading's
  /// results, and the only other remedy is leaving the screen and re-running
  /// the searches that worked.
  Future<void> _retry(int i) async {
    setState(() => _live = [
          for (var j = 0; j < _live!.length; j++)
            if (j == i) const _Row(busy: true) else _live![j],
        ]);
    final row = await _one(_readings[i]);
    if (!mounted) return;
    setState(() => _live = [
          for (var j = 0; j < _live!.length; j++)
            if (j == i) row else _live![j],
        ]);
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.letter;
    final live = _live;
    final errCount = live?.where((x) => x.error != null).length ?? 0;
    final busyCount = live?.where((x) => x.busy).length ?? 0;
    // A retry in flight is the same absence as a rejection: the row has not
    // answered, so it is not a zero either.
    final unanswered = errCount + busyCount;
    final failed = live != null && live.isNotEmpty && errCount == live.length;
    final partial = live != null && unanswered > 0 && !failed;
    final liveTotal =
        live?.fold<int>(0, (s, x) => s + (x.answered ? x.results.length : 0));
    final sentTotal = n.passagesFound ?? 0;
    // Only a COMPLETE search is comparable to the count the letter stored.
    final drift =
        liveTotal != null && unanswered == 0 && liveTotal != sentTotal;

    final sentIds = <String>{
      for (final r in n.readings)
        for (final p in r.passages) p.chunkId,
    }..remove('');

    // screens/letters.md §Composition, *The readings day*: the page's frame
    // with one column — back to the letter, the folio, the day as the title,
    // the standfirst and the day's cycle line under it. No sheet (no sections
    // to list) and no action; the Library is on the rail.
    final cycle = n.liturgicalDay?.cycleLine ?? '';
    return KitDPage(
      key: ValueKey('d-scday-${n.id}'),
      back: KitDBackControl('Back to the letter', onTap: widget.onBack),
      // On a phone the back control stands over the folio (web's phone frame).
      crumbStacks: true,
      folio: 'Readings · ${longDate(n.generatedAt)}',
      title: n.liturgicalDay?.title ?? 'Today',
      stand: 'Everything on your shelves that answers this day, searched now.',
      byline: cycle.isEmpty ? null : KitDayCycle(cycle),
      child: Align(
        alignment: Alignment.topLeft,
        // `.sc-day-inner { max-width: 860px }`.
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _LiveBanner(
                loading: live == null,
                failed: failed,
                partial: partial,
                busy: busyCount > 0,
                unanswered: unanswered,
                liveTotal: liveTotal,
                sentTotal: sentTotal,
                drift: drift,
              ),
              // The letter matched against the verse TEXT and this page
              // matches on the CITATION, so saying so is what keeps the count
              // above from reading as a straight before and after. Only `none`
              // makes the two comparable.
              if (n.verseSource != null &&
                  n.verseSource != 'none' &&
                  live != null &&
                  !failed)
                // `.rl-fnote`: 10 under the box, the wider of the two margins
                // that meet there, and one of its own size under it.
                Padding(
                  padding: const EdgeInsets.only(
                      top: 10 - _LiveBanner.under, bottom: 11.5),
                  child: Text(
                    'Your letter matched against the verse text '
                    '${n.verseSource == 'user' ? 'from the bible on your shelves' : 'of ${n.verseEdition ?? 'a public-domain edition'}'}'
                    '; this page searches by the citation, so the two '
                    'counts are not measured the same way.',
                    style: KitText.count(context,
                        fontSize: 11.5, height: 17 / 11.5),
                  ),
                ),
              for (var i = 0; i < _readings.length; i++)
                _ReadingSection(
                  reading: _readings[i],
                  row: live == null ? null : live[i],
                  last: i == _readings.length - 1,
                  sentIds: sentIds,
                  onRetry: () => _retry(i),
                  onLibrary: widget.onLibrary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `.sc-live` — what the search found against what the letter counted, in a
/// sunken box behind its *Live* mark. [partial] makes no claim of a change: a
/// count over some of the readings is not comparable to the one the letter
/// stored.
class _LiveBanner extends StatelessWidget {
  /// The room under the box.
  static const double under = 8;

  final bool loading;
  final bool failed;
  final bool partial;
  final bool busy;
  final int unanswered;
  final int? liveTotal;
  final int sentTotal;
  final bool drift;

  const _LiveBanner({
    required this.loading,
    required this.failed,
    required this.partial,
    required this.busy,
    required this.unanswered,
    required this.liveTotal,
    required this.sentTotal,
    required this.drift,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 26, bottom: under),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: t.surfaceSunken,
        borderRadius: AppRadius.mdR,
        border: Border.all(color: t.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 1, right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              borderRadius: AppRadius.xsR,
              border: Border.all(color: t.borderStrong),
            ),
            child: Text('Live',
                style: KitText.labelSmall(context, color: t.fgSubtle)),
          ),
          // The sentence in sans 13/20, its figures 600 in ink: the numbers
          // are what it is about.
          Expanded(
            child: Text.rich(
              TextSpan(children: _sentence(context)),
              style: KitText.ui(context, color: t.fgMuted, height: 20),
            ),
          ),
        ],
      ),
    );
  }

  /// The sentence, its measured figures bold.
  List<InlineSpan> _sentence(BuildContext context) {
    final b = KitText.ui(context, weight: FontWeight.w600, height: 20)
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    InlineSpan n(Object? v) => TextSpan(text: '$v', style: b);
    String noun(int v) => v == 1 ? 'passage' : 'passages';
    if (loading) {
      return const [TextSpan(text: 'Searching your library for this day’s readings…')];
    }
    if (failed) {
      return [
        const TextSpan(
            text: 'Your library could not be searched just now. The letter '
                'counted '),
        n(sentTotal),
        TextSpan(text: ' ${noun(sentTotal)} for this day when it was sent.'),
      ];
    }
    if (partial) {
      final subject = unanswered == 1 ? 'One reading' : '$unanswered readings';
      final verb = busy
          ? (unanswered == 1 ? 'has not answered yet' : 'have not answered yet')
          : 'could not be searched just now';
      return [
        TextSpan(
            text: '$subject $verb, so this count is incomplete: the readings '
                'that did answer give '),
        n(liveTotal),
        const TextSpan(text: '. Your letter counted '),
        n(sentTotal),
        const TextSpan(text: ' for the whole day when it was sent.'),
      ];
    }
    if (drift) {
      return [
        const TextSpan(text: 'Your letter counted '),
        n(sentTotal),
        TextSpan(
            text: ' ${noun(sentTotal)} for this day when it was sent. Your '
                'library now answers with '),
        n(liveTotal),
        const TextSpan(text: '.'),
      ];
    }
    return [
      n(liveTotal),
      TextSpan(
          text: ' ${noun(liveTotal ?? 0)} — the same number your letter '
              'counted when it was sent.'),
    ];
  }
}

/// `.sc-day-reading` — one reading: its head, then what answers it. A hairline
/// under each but the [last].
class _ReadingSection extends StatelessWidget {
  final LetterReading reading;

  /// Null while the first pass is in flight.
  final _Row? row;
  final bool last;
  final Set<String> sentIds;
  final VoidCallback onRetry;
  final VoidCallback onLibrary;

  const _ReadingSection({
    required this.reading,
    required this.row,
    required this.last,
    required this.sentIds,
    required this.onRetry,
    required this.onLibrary,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final r = reading;
    final err = row?.error;
    final results = row?.answered == true ? row!.results : const <SearchResult>[];

    return Container(
      padding: const EdgeInsets.only(top: 26, bottom: 4),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: t.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DayHead(
            label: r.label,
            reference: r.ref,
            // A row that has not answered has no count. `0 passages` would
            // be a measurement of a request that never completed.
            count: _count(),
          ),
          if (!r.parsed)
            const _DayLine('This citation could not be read, so nothing was '
                'matched against it.'),
          if (err != null)
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 8),
              child: KitFailureBlock(
                sentence: 'This reading could not be searched.',
                detail: err.message,
                requestId: err.requestId,
                onRetry: onRetry,
              ),
            )
          else if (row?.busy == true)
            const _DayLine('Searching again…')
          else if (results.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < results.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _DayPassage(
                      result: results[i],
                      inLetter: sentIds.contains(results[i].chunk.chunkId),
                    ),
                  ],
                ],
              ),
            )
          else if (row != null && r.parsed)
            _DayLine(
              'Nothing on your shelves answers this reading yet.',
              link: 'Add a source',
              onLink: onLibrary,
            ),
        ],
      ),
    );
  }

  String _count() {
    if (row == null || row!.busy) return '…';
    if (row!.error != null) return '—';
    final n = row!.results.length;
    return '$n ${n == 1 ? 'passage' : 'passages'}';
  }
}

/// `.sc-day-empty` — a line about one reading: 14 under its head, with the way
/// on, when there is one, underlined at its end.
class _DayLine extends StatefulWidget {
  final String text;
  final String? link;
  final VoidCallback? onLink;

  const _DayLine(this.text, {this.link, this.onLink});

  @override
  State<_DayLine> createState() => _DayLineState();
}

class _DayLineState extends State<_DayLine> {
  final _tap = TapGestureRecognizer();

  @override
  void dispose() {
    _tap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    _tap.onTap = widget.onLink;
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      child: Text.rich(
        style: KitText.ui(context, color: t.fgSubtle, height: 20),
        TextSpan(
          text: widget.text,
          children: [
            if (widget.link != null) ...[
              const TextSpan(text: ' '),
              TextSpan(
                text: widget.link,
                recognizer: _tap,
                style: KitText.inlineLink(context),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// `.sc-p` — one answer, quoted whole: a card on `--surface` with no border.
/// Its head says which source it came from, how well it matched, and whether
/// it is one the letter sent; then the passage in the reading face.
class _DayPassage extends StatelessWidget {
  final SearchResult result;
  final bool inLetter;

  const _DayPassage({required this.result, required this.inLetter});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final r = result;
    final reading =
        KitText.bodyReading(context, fontSize: 15, height: 25, color: t.fgLede);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: AppRadius.mdR,
        boxShadow: AppShadows.s1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // The source as its object (§33 Cover lead at 22, ADR-306).
              // A result's document carries no id; the chunk's is the one.
              KitCoverLead(
                id: r.chunk.documentId,
                type: r.document.type,
                size: KitCoverLeadSize.small,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  r.document.title.isEmpty ? 'Untitled' : r.document.title,
                  style:
                      KitText.ui(context, weight: FontWeight.w600, height: 24),
                ),
              ),
              const SizedBox(width: 10),
              // Measured: the backend's own blended rank.
              Text(r.score.toStringAsFixed(2),
                  style: KitText.small(context, color: t.fgSubtle)),
              if (inLetter) ...[
                const SizedBox(width: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: t.hoverStrong,
                    borderRadius: AppRadius.xsR,
                  ),
                  child:
                      Text('In the letter', style: KitText.labelSmall(context)),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints:
                BoxConstraints(maxWidth: 62 * KitText.ch(context, reading)),
            child: KitMarkedText(r.chunk.text, style: reading),
          ),
        ],
      ),
    );
  }
}


/// `.sc-day-h` — the reading's label, its reference in the heading's serif, and
/// how many passages answer it, on one baseline. The count stands at the far
/// edge; up to 900 wide it follows the reference, and a line that is too long
/// wraps between the three.
class _DayHead extends StatelessWidget {
  final String label;
  final String reference;
  final String count;

  const _DayHead(
      {required this.label, required this.reference, required this.count});

  @override
  Widget build(BuildContext context) {
    final small = KitText.label(context, color: Tokens.of(context).fgSubtle);
    final heading = KitText.title(context,
        role: SerifRole.heading, fontSize: 21, height: 24 / 21);
    final lbl = Text(label, style: small);
    final ref = Text(reference, style: heading);
    final ct = Text(count, style: small);
    if (MediaQuery.sizeOf(context).width <= 900) {
      final line = TextPainter(
        text: TextSpan(text: reference, style: heading),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final base = line.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      line.dispose();
      Widget on(Widget child) => Baseline(
          baseline: base, baselineType: TextBaseline.alphabetic, child: child);
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [on(lbl), on(ref), on(ct)],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        lbl,
        const SizedBox(width: 12),
        Expanded(child: ref),
        const SizedBox(width: 12),
        ct,
      ],
    );
  }
}
