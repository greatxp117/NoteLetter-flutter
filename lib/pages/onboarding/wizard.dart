import 'package:flutter/material.dart' show Icons, Material;
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:provider/provider.dart';

import '../../models/document.dart';
import '../../shared/trim_text.dart';
import '../../shared/local_flags.dart';
import '../../state/ai_settings_notifier.dart';
import '../../state/documents_notifier.dart';
import '../../state/schedule.dart';
import '../../state/scripture_letter_notifier.dart';
import '../../state/settings_notifier.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';
import '../../services/analytics.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../tags/suggest_shelves.dart';
import 'steps.dart';

/// First-run onboarding (`spec/screens/onboarding.md`) — five steps, shown
/// once, escapable, and replayable from Settings.
///
/// **A gate, not a route.** First run has to be a place you arrive at, and a
/// route is one back gesture away from being skipped by accident; that is also
/// why it is composed around the shell in `router.dart` rather than inside
/// `AppLayout` — it has its own frame, and the app's rail is exactly what a
/// reader with nothing in their library has no use for yet.
///
/// **Nothing is written until the last step.** A reader who leaves half way
/// leaves no trace on their account. Sources are the one exception and
/// deliberately so: they went through the real ingest path the moment they were
/// dropped, and are theirs already whether or not the wizard is finished.
class OnboardingGate extends StatefulWidget {
  final Widget child;

  const OnboardingGate({super.key, required this.child});

  @override
  State<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends State<OnboardingGate> {
  @override
  void initState() {
    super.initState();
    LocalFlags.ensureLoaded();
    // The gate's own subject. `start()` is idempotent, and without it the gate
    // would wait for whichever screen subscribes first — which on a first run
    // is a screen behind the gate.
    context.read<DocumentsNotifier>().start();
  }

  @override
  Widget build(BuildContext context) {
    final docs = context.watch<DocumentsNotifier>();
    return ValueListenableBuilder<bool>(
      valueListenable: LocalFlags.onboarded,
      builder: (context, onboarded, _) => ValueListenableBuilder<bool>(
        valueListenable: LocalFlags.onboardingReplay,
        builder: (context, replay, _) {
          // Both halves, and each is load-bearing:
          //
          //  · `!docs.loading` — shown on the first snapshot to ARRIVE empty,
          //    never before one has. Gating on the empty list alone flashes the
          //    wizard at every returning reader for a frame, because the list
          //    is empty until Firestore answers.
          //  · `docs.error == null` (INV-24, ADR-071) — a failed subscription
          //    yields the same empty list a new account does, and putting a
          //    reader with a library through first-run setup is the loudest
          //    possible version of that mistake.
          //
          // And a reader who already HAS documents has plainly onboarded
          // themselves whatever the flag says.
          final firstRun =
              !onboarded &&
              !docs.loading &&
              docs.error == null &&
              docs.documents.isEmpty;
          if (!replay && !firstRun) return widget.child;
          return OnboardingWizard(
            documents: docs.documents,
            onDone: _leave,
            onSkip: _leave,
          );
        },
      ),
    );
  }

  /// Finishing and skipping set the SAME flag: skipping is a decision, not a
  /// deferral (`onboarding.md` §States), and the flow stays reachable from
  /// Settings either way.
  Future<void> _leave() async {
    LocalFlags.onboardingReplay.value = false;
    await LocalFlags.setOnboarded(true);
  }
}

/// One step of the rail's list.
class _Step {
  /// The step's id in the `step` vocabulary — the reference's own `STEPS` keys,
  /// which is a closed set `analytics-events.md` names. Carried on the step
  /// rather than derived from an index so that reordering the wizard cannot
  /// quietly re-label what an operator is reading.
  final String key;
  final String label;
  final String sub;

  /// The mono numeral, where the step has one. Welcome and the finish are
  /// bookends, not numbered work.
  final String? number;

  const _Step(this.key, this.label, this.sub, {this.number});
}

const List<_Step> _steps = [
  _Step('welcome', 'Welcome', 'What this is'),
  _Step('sources', 'Bring in your reading', 'Upload & connect', number: '01'),
  _Step('librarian', 'Teach your librarian', 'Set its mission', number: '02'),
  // Suggest shelves as a step (ruled 2026-10-08, onboarding.md; F-89).
  _Step('shelves', 'Choose your shelves', 'Where it is filed', number: '03'),
  _Step('letter', 'Tune your letter', 'When & how much', number: '04'),
  _Step('done', 'You’re set', 'Open your library'),
];

/// The rail's footer quote, one per step, cycled.
const List<(String, String)> _quotes = [
  (
    'Try to love the questions themselves, like locked rooms and like books '
        'written in a very foreign tongue.',
    'Rilke · Letters to a Young Poet',
  ),
  (
    'Knowledge is of two kinds. We know a subject ourselves, or we know where '
        'we can find information upon it.',
    'Samuel Johnson · Boswell’s Life',
  ),
  (
    'The universe (which others call the Library) is composed of an indefinite '
        'number of hexagonal galleries.',
    'Borges · The Library of Babel',
  ),
];

class OnboardingWizard extends StatefulWidget {
  final List<Document> documents;
  final Future<void> Function() onDone;
  final Future<void> Function() onSkip;

  const OnboardingWizard({
    super.key,
    required this.documents,
    required this.onDone,
    required this.onSkip,
  });

  @override
  State<OnboardingWizard> createState() => _OnboardingWizardState();
}

class _OnboardingWizardState extends State<OnboardingWizard> {
  int _step = 0;
  final ScrollController _scroll = ScrollController();

  /// The letter's purpose starts EMPTY (Xavier, 2026-12-24): the first
  /// suggestion used to be chosen and written in, so a reader who clicked
  /// through stored a purpose that was not theirs. A replay starts from what
  /// is stored, until the reader touches the box.
  final TextEditingController _prompt = TextEditingController();
  String _stored = '';

  /// The words a suggestion stands over; pressing it again gives them back.
  String _ownWords = '';

  void _pickPreset(OnboardingPreset p) => setState(() {
    if (_prompt.text == p.prompt) {
      _prompt.text = _ownWords;
      return;
    }
    if (!presets.any((x) => x.prompt == _prompt.text)) _ownWords = _prompt.text;
    _prompt.text = p.prompt;
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Unread or refused settings answer null and leave the box as it is: an
    // empty one is never sent over a stored purpose.
    final read = context.watch<SettingsNotifier>().newsletter?.purposeText;
    if (read == null) return;
    final stored = trimText(read);
    final untouched = _prompt.text == _stored;
    _stored = stored;
    if (untouched && _prompt.text != stored) {
      _prompt.text = stored;
      _ownWords = stored;
    }
  }

  bool _readings = false;
  String _frequency = 'weekdays';
  late final TextEditingController _time = TextEditingController(text: '07:00');
  int _count = 3;

  /// Suggest shelves (ruled 2026-10-08, `onboarding.md`): the mission seeds
  /// the field, asking is stateless, and the kept shelves are created on
  /// Finish like everything else here — never on the step itself.
  late final ShelfSuggestions _suggest = ShelfSuggestions(seed: _prompt.text)
    ..addListener(_suggestChanged);

  /// Made once: a retry after the letter's save failed must not create them a
  /// second time.
  bool _shelvesMade = false;

  /// *Use generative AI* (5.29.0, ADR-186): ticked by default, and a replay
  /// starts from the stored value. The stored value can land after the wizard
  /// mounts, so it seeds the box only until the reader touches it: null is
  /// "untouched — follow what is stored".
  bool? _useAIChoice;

  /// Made once: a retry after another write failed does not send it again.
  bool _aiSaved = false;

  bool _saving = false;
  String? _saveError;

  /// Which write the error is about — the standfirst says which.
  bool _shelvesFailed = false;
  bool _aiFailed = false;

  /// The box as drawn: the reader's answer, else the stored value (only a
  /// stored `false` is off; unread and unreadable are the default, ticked).
  bool _useAI(BuildContext context) =>
      _useAIChoice ?? (context.read<AiSettingsNotifier?>()?.genAI != GenAI.off);

  void _suggestChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    // The first step counts. The reference's effect runs on mount as well as on
    // every change, and without this the welcome screen — the one step every
    // reader who opens the wizard sees — would be the only one never counted.
    _reportStep(_step);
    // A replay starts the AI box from what is stored: the app-wide
    // subscription, idempotent.
    context.read<AiSettingsNotifier?>()?.start();
    // And the purpose box, when no screen has read the letter's settings yet.
    // After the frame: the notifier tells its listeners at once.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final letters = context.read<SettingsNotifier>();
      if (letters.newsletter == null && !letters.isLoading) letters.loadAll();
    });
  }

  void _reportStep(int step) => Analytics.track('onboarding_step', {
    'step': step >= 0 && step < _steps.length ? _steps[step].key : 'unknown',
  });

  @override
  void dispose() {
    _scroll.dispose();
    _suggest
      ..removeListener(_suggestChanged)
      ..dispose();
    _prompt.dispose();
    _time.dispose();
    super.dispose();
  }

  void _goTo(int step) {
    setState(() => _step = step);
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _reportStep(step);
  }

  /// The only write, and it happens on the last step (`onboarding.md` §Rules).
  ///
  /// Canonical key names only — `fn_newsletter_settings` rejects the whole
  /// request on an unknown key (2.0.0, ADR-009). The readings letter is a
  /// separate document with its own closed key set (ADR-029), so it is a
  /// second call, and **its failure does not cost the first one**.
  Future<void> _finish() async {
    setState(() {
      _saving = true;
      _saveError = null;
    });

    // Both notifiers are read BEFORE the first await: a `context.read` after
    // one is a use across an async gap, and on a widget the save itself can
    // unmount it is a read of a dead tree.
    final letters = context.read<SettingsNotifier>();
    final readingsLetter = context.read<ScriptureLetterNotifier>();
    final useAI = _useAI(context);

    String? failed = await letters.saveOnboardingLetter(
      frequency: _frequency,
      deliveryTime: _time.text.trim(),
      itemsPerNewsletter: _count,
      timezone: deviceTimezone(),
      // Only what changed: an untouched box sends nothing, and a stored
      // purpose the reader emptied here is cleared.
      purposeText: trimText(_prompt.text) == _stored
          ? null
          : trimText(_prompt.text),
    );

    // A SECOND call, to a document with its own closed key set (ADR-029) —
    // and its failure does not cost the first call's write.
    if (LocalFlags.scripture.value && _readings) {
      await readingsLetter.turnOn();
      failed ??= readingsLetter.saveError;
    }

    // The shelves are a THIRD, separate write (`fn_approve_tags`), and like
    // the readings letter their failure costs neither call above.
    String? shelvesFailed;
    final chosen = _suggest.chosen;
    if (chosen.isNotEmpty && !_shelvesMade) {
      try {
        final res = await Api.instance.approveTags(chosen);
        for (var i = 0; i < ((res['tagIds'] as List?)?.length ?? 0); i++) {
          Analytics.track('shelf_created', {'origin': 'suggested'});
        }
        _shelvesMade = true;
      } catch (e) {
        shelvesFailed =
            'Your shelves could not be created: '
            '${e is ApiException ? e.message : 'that request could not be completed.'}';
      }
    }

    // The AI choice is a FOURTH, separate write (`fn_ai_settings`, 5.29.0,
    // ADR-186): its failure costs none of the three above, and once it has
    // landed a retry does not send it again.
    String? aiFailed;
    if (!_aiSaved) {
      try {
        await Api.instance.updateAiSettings(generativeAI: useAI);
        _aiSaved = true;
      } catch (e) {
        aiFailed =
            'Your AI choice could not be saved: '
            '${e is ApiException ? e.message : 'that request could not be completed.'}';
      }
    }

    if (!mounted) return;
    setState(() {
      _saving = false;
      _saveError = failed ?? shelvesFailed ?? aiFailed;
      _shelvesFailed = failed == null && shelvesFailed != null;
      _aiFailed = failed == null && shelvesFailed == null && aiFailed != null;
    });
    failed ??= shelvesFailed ?? aiFailed;
    // A save failure keeps the wizard open with every choice intact and says
    // so (§14.2, `onboarding.md` §States/Save failed). It must not claim
    // success, and it must not throw the run away.
    if (failed == null) await widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final compact = MediaQuery.sizeOf(context).width < AppSpacing.compactWidth;
    final last = _steps.length - 1;
    // Rebuilt when the stored AI choice lands: it seeds the Librarian step's
    // box until the reader touches it.
    context.watch<AiSettingsNotifier?>();

    final rail = _Rail(step: _step, compact: compact, onStep: _goTo);

    final main = Expanded(
      child: Container(
        color: t.bg,
        // `.ob-main`: the lattice, and `::before` the grain at .5.
        child: KitGround(
          grainOpacity: 0.5,
          child: Column(
            children: [
              Expanded(
                // scroll-secondary: the first-run wizard replaces the shell (INV-22's exemption)
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: EdgeInsets.fromLTRB(
                    compact ? AppSpacing.frameGutterCompact : 48,
                    compact ? 28 : 56,
                    compact ? AppSpacing.frameGutterCompact : 48,
                    AppSpacing.s10,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: _body(),
                    ),
                  ),
                ),
              ),
              _Footer(
                step: _step,
                last: last,
                saving: _saving,
                failed: _saveError != null,
                compact: compact,
                onBack: () => _goTo(_step - 1),
                onSkip: () => widget.onSkip(),
                onNext: () => _goTo(_step + 1),
                onFinish: _finish,
              ),
            ],
          ),
        ),
      ),
    );

    // **A `Material`, and it is not decoration.** The wizard replaces the
    // routed child, so unlike every screen it does NOT sit inside the shell's
    // Scaffold — and text with no Material ancestor falls back to Flutter's
    // debug style, which draws a double yellow underline under every line on
    // the screen. It is not an error and nothing fails; the first capture of
    // this pair simply had it under all of it.
    // The status bar sits on the chrome head, so its glyphs are LIGHT in both
    // themes (§30, the shell's own style). Outside the shell's Scaffold
    // nothing set it, and the light theme's default drew black glyphs on plum.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: KitD.statusBarOnChrome,
      child: Material(
        color: t.chrome,
        // On a phone the footer is the bottom of the screen, so the home
        // indicator's inset is ITS ground (--bg), not a strip of chrome under
        // it: SafeArea leaves the bottom to [_Footer], which pads by it.
        child: SafeArea(
          bottom: !compact,
          child: compact
              ? Column(children: [rail, main])
              : Row(children: [rail, main]),
        ),
      ),
    );
  }

  Widget _body() {
    switch (_step) {
      case 0:
        return const WelcomeStep();
      case 1:
        return SourcesStep(documents: widget.documents);
      case 2:
        return LibrarianStep(
          prompt: _prompt,
          onPreset: _pickPreset,
          useAI: _useAI(context),
          onUseAI: (v) => setState(() => _useAIChoice = v),
        );
      case 3:
        // The field follows the mission until the reader types in it.
        _suggest.seed(_prompt.text);
        return ShelvesStep(s: _suggest);
      case 4:
        return LetterStep(
          frequency: _frequency,
          onFrequency: (f) => setState(() => _frequency = f),
          time: _time,
          count: _count,
          onCount: (c) => setState(() => _count = c),
          readings: _readings,
          onReadings: (on) => setState(() => _readings = on),
        );
      default:
        return DoneStep(
          documents: widget.documents,
          purpose: _prompt.text,
          frequency: _frequency,
          time: _time.text,
          count: _count,
          readings: _readings,
          shelves: [for (final c in _suggest.chosen) c['title'] as String],
          shelvesMade: _shelvesMade,
          saving: _saving,
          error: _saveError,
          shelvesFailed: _shelvesFailed,
          aiFailed: _aiFailed,
          useAI: _useAI(context),
          goTo: _goTo,
        );
    }
  }
}

/// The rail (`onboarding.md` §Composition) — brand lockup · mono caps eyebrow ·
/// the promise line with its italic clause · the step list · the quote.
///
/// Below the compact width it is a **header**, as the reference's own rail is:
/// the promise, the step list and the quote go, and the brand sits beside a
/// progress line that says which step of how many. That is a measured figure —
/// the step index — not a simulated one.
class _Rail extends StatelessWidget {
  final int step;
  final bool compact;
  final ValueChanged<int> onStep;

  const _Rail({
    required this.step,
    required this.compact,
    required this.onStep,
  });

  static const double _width = 320;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final quote = _quotes[step % _quotes.length];

    return Container(
      width: compact ? double.infinity : _width,
      color: t.chrome,
      // The grain alone: a lattice of dots belongs to the paper ground, and on
      // the plum field it would be a different surface rather than a softer one.
      // `.ob-rail::after`: opacity .5, overlaid on the plum.
      child: KitGround(
        lattice: false,
        grainOpacity: 0.5,
        grainBlend: BlendMode.overlay,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? AppSpacing.frameGutterCompact : 28,
            compact ? 14 : 30,
            compact ? AppSpacing.frameGutterCompact : 28,
            compact ? 14 : 26,
          ),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const KitBrand.onboarding(),
                    const SizedBox(height: AppSpacing.s3),
                    _Progress(step: step),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const KitBrand.onboarding(),
                    const SizedBox(height: 30),
                    Eyebrow('Setting up your library', color: t.chromeMuted),
                    const SizedBox(height: 9),
                    AccentTitle(
                      'Your library, *distilled* — a daily letter from what '
                      'you’ve read.',
                      style: KitText.title(
                        context,
                        fontSize: 25,
                        height: 1.18,
                        weight: FontWeight.w500,
                        tracking: -0.01,
                        color: t.chromeFg,
                      ),
                      // The accent ON CHROME is brick-400, never the page's
                      // brick-500: the page accent on the plum field is a
                      // muddy near-match rather than a clause
                      // (`onboarding.md` §Composition).
                      accent: t.chromeAccentBar,
                    ),
                    const SizedBox(height: 30),
                    for (var i = 0; i < _steps.length; i++)
                      _StepRow(
                        index: i,
                        current: step,
                        onTap: i <= step ? () => onStep(i) : null,
                      ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.only(top: 18),
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: t.chromeBorder)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            quote.$1,
                            style: KitText.lede(
                              context,
                              fontSize: 14.5,
                              height: 22,
                            ).copyWith(color: t.chromeMuted),
                          ),
                          const SizedBox(height: AppSpacing.s2),
                          Text(
                            '— ${quote.$2}',
                            style: KitText.monoMeta(
                              context,
                              fontSize: 10.5,
                              letterSpacing: 0.06,
                              color: t.chromeSubtle,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The compact rail's progress line: `Step n of 5` and a bar. Both read the
/// step index — the only thing here that is actually known.
class _Progress extends StatelessWidget {
  final int step;

  const _Progress({required this.step});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Row(
      children: [
        Text(
          'Step ${step + 1} of ${_steps.length}',
          style: KitText.monoMeta(
            context,
            letterSpacing: 0.08,
            color: t.chromeMuted,
          ),
        ),
        const SizedBox(width: AppSpacing.s3),
        Expanded(
          child: ClipRRect(
            borderRadius: AppRadius.pillR(3),
            child: Container(
              height: 3,
              // `.pbar`'s track is paper at .20 — at the rail's .08 the track
              // vanished on the plum and step 1 read as no bar at all.
              color: t.chromeTrack,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: step / (_steps.length - 1),
                child: Container(color: t.chromeAccentBar),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One row of the rail's step list: a numbered disc on its own rail, the step's
/// label, and — on the active step only — its sub-line.
class _StepRow extends StatelessWidget {
  final int index;
  final int current;
  final VoidCallback? onTap;

  const _StepRow({required this.index, required this.current, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final s = _steps[index];
    final done = index < current;
    final active = index == current;
    final isLast = index == _steps.length - 1;

    final disc = Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active
            ? t.chromeFg
            : done
            ? t.accent
            : null,
        border: Border.all(
          color: active
              ? t.chromeFg
              : done
              ? t.accent
              : t.chromeBorder,
        ),
      ),
      child: done
          ? KitIcon(Icons.check, size: 14, color: t.chromeFg)
          : active && s.number == null
          ? KitQuill(size: 12, color: t.chrome)
          : s.number == null
          ? KitIcon(Icons.check, size: 14, color: t.chromeSubtle)
          : Text(
              s.number!,
              style: KitText.monoFigure(
                context,
                fontSize: 12,
                weight: FontWeight.w500,
                color: active ? t.chrome : t.chromeMuted,
              ),
            ),
    );

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  disc,
                  if (!isLast)
                    Expanded(
                      child: Container(
                        width: 1.5,
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        constraints: const BoxConstraints(minHeight: 14),
                        color: done ? t.accent : t.chromeBorder,
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 3, bottom: 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.label,
                        // `.ob-step-label`
                        style: KitText.label(
                          context,
                          height: 1.3,
                          weight: active ? FontWeight.w600 : FontWeight.w500,
                          color: active ? t.chromeFg : t.chromeMuted,
                        ),
                      ),
                      // The sub-line belongs to the ACTIVE step only, as the
                      // reference draws it: five of them at once is a second
                      // paragraph in the rail, not a stepper.
                      if (active) ...[
                        const SizedBox(height: 3),
                        Text(
                          s.sub,
                          // `.ob-step-sub`
                          style: KitText.monoMeta(
                            context,
                            fontSize: 10.5,
                            height: 1.3,
                            color: t.chromeSubtle,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The pinned footer bar: back or the meta line · the skip control · the
/// advance button. The only control that writes anything is the last step's.
class _Footer extends StatelessWidget {
  final int step;
  final int last;
  final bool saving;
  final bool failed;
  final bool compact;
  final VoidCallback onBack;
  final VoidCallback onSkip;
  final VoidCallback onNext;
  final VoidCallback onFinish;

  const _Footer({
    required this.step,
    required this.last,
    required this.saving,
    required this.failed,
    required this.compact,
    required this.onBack,
    required this.onSkip,
    required this.onNext,
    required this.onFinish,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final gutter = compact ? AppSpacing.frameGutterCompact : 48.0;
    return Container(
      padding: EdgeInsets.fromLTRB(
        gutter,
        AppSpacing.s4,
        gutter,
        AppSpacing.s4 + (compact ? MediaQuery.paddingOf(context).bottom : 0),
      ),
      decoration: BoxDecoration(
        color: t.bg,
        border: Border(top: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          if (step > 0)
            KitButton.ghost('Back', icon: Icons.chevron_left, onPressed: onBack)
          else if (!compact)
            Text(
              'A letter from your own library',
              style: KitText.monoMeta(context, letterSpacing: 0.06),
            ),
          const Spacer(),
          if (step != last) ...[
            // No chevron: skipping is an escape, not a way onward.
            KitSettingLink('Skip setup', icon: null, onTap: onSkip),
            const SizedBox(width: AppSpacing.s3),
          ],
          if (step == last)
            KitButton.primary(
              saving
                  ? 'Saving'
                  : failed
                  ? 'Try again'
                  : 'Open your library',
              icon: Icons.arrow_forward,
              iconTrailing: true,
              busy: saving,
              onPressed: saving ? null : onFinish,
            )
          else
            KitButton.primary(
              step == 0 ? 'Begin' : 'Continue',
              icon: Icons.arrow_forward,
              iconTrailing: true,
              onPressed: onNext,
            ),
        ],
      ),
    );
  }
}
