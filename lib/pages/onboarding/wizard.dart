import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../services/analytics.dart';
import '../../services/resumable_upload.dart' show fileModifiedMs;
import '../../shared/local_flags.dart';
import '../../shared/playlist.dart';
import '../../shared/trim_text.dart';
import '../../shared/upload_types.dart';
import '../../site/bands.dart';
import '../../site/landing_parts.dart';
import '../../site/signin_page.dart' show leaveToSite;
import '../../site/site_controls.dart';
import '../../site/site_frame.dart';
import '../../state/ai_settings_notifier.dart';
import '../../state/documents_notifier.dart';
import '../../state/scripture_letter_notifier.dart';
import '../../state/settings_notifier.dart';
import '../../state/tags_notifier.dart';
import '../../state/upload_notifier.dart' show UploadNotifier, detectUrlType, normalizeUrl, unreadableLink;
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';
import '../../widgets/quick_add.dart';
import '../tags/suggest_shelves.dart';
import 'finishing.dart';
import 'ready_shelves.dart' show SetupShelf;
import 'setup.dart';
import 'steps.dart';

/// Setup for a reader who has an account and nothing in it (contracts
/// screens/onboarding.md): someone who came in by Google's button. Shown once,
/// left at any time, and run again from Settings.
///
/// **A gate, not a route.** First run has to be a place you arrive at, and a
/// route is one back gesture away from being skipped by accident; that is also
/// why it is composed around the shell in `router.dart` rather than inside
/// `AppLayout`: it has its own frame.
class OnboardingGate extends StatefulWidget {
  final Widget child;

  const OnboardingGate({super.key, required this.child});

  @override
  State<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends State<OnboardingGate> {
  /// Setup the reader has BEGUN stays until they finish or skip it: what it adds
  /// at its end is a source, and a library with one source is no longer empty.
  /// Not latched as it is drawn: a first answer can be empty before the
  /// connection is up, and a reader with a library must fall straight through.
  bool _begun = false;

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
          //    never before one has. Gating on the empty list alone flashes
          //    setup at every returning reader for a frame, because the list
          //    is empty until Firestore answers.
          //  · `docs.error == null` (INV-24, ADR-071) — a failed subscription
          //    yields the same empty list a new account does, and putting a
          //    reader with a library through first-run setup is the loudest
          //    possible version of that mistake.
          //
          // And a reader who already HAS documents has plainly onboarded
          // themselves whatever the flag says.
          final firstRun =
              !onboarded && (_begun || !docs.loading && docs.error == null && docs.documents.isEmpty);
          if (!replay && !firstRun) return widget.child;
          return OnboardingWizard(onBegin: () => _begun = true, onDone: _leave, onSkip: _leave);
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
    _begun = false;
  }
}

/// `/start`: setup with nobody signed in, and the account at its end (ADR-323).
/// Xavier, 2026-12-30: "the account creation should come after onboarding."
class StartPage extends StatefulWidget {
  const StartPage({super.key});

  @override
  State<StartPage> createState() => _StartPageState();
}

class _StartPageState extends State<StartPage> {
  Setup? _kept = Setup.live;

  @override
  void initState() {
    super.initState();
    // the router leaves this page be when the session comes, until its end
    Setup.open = true;
    LocalFlags.ensureLoaded();
    if (_kept == null) {
      Setup.kept().then((s) {
        if (mounted) setState(() => _kept = s);
      });
    }
  }

  @override
  void dispose() {
    Setup.open = false;
    super.dispose();
  }

  Future<void> _done() async {
    // kept before the way in is: the library would meet a first run otherwise
    await LocalFlags.setOnboarded(true);
    await Setup.forget();
    Setup.open = false;
    if (mounted) context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final s = _kept;
    if (s == null) return ColoredBox(color: BandTokens.page(Band.mint, dark: Tokens.of(context).isDark).bg);
    return OnboardingWizard(kept: s, onDone: _done, onSkip: _done, onLeave: () => leaveToSite(context));
  }
}

const _colors = {'notes': Band.mint, 'focus': Band.ice, 'shelves': Band.pink, 'letter': Band.coral, 'account': Band.marigold};

/// Setup (contracts screens/onboarding.md, ADR-323; web's
/// `pages/onboarding/OnboardingWizard.jsx`): what your notes are in, what you
/// read for, your shelves, your letter, and then the account that keeps it.
///
/// **Nothing is sent while it is being told** (`setup.dart`). A reader who
/// leaves half way leaves nothing on an account.
///
/// A step is one window in one of the landing's colors, and the next one comes
/// up over it as the landing's next part does.
class OnboardingWizard extends StatefulWidget {
  /// What was told before, where there is no account yet: the account is then
  /// the last step. Null for a reader who has one.
  final Setup? kept;

  /// The reader has begun: the gate keeps setup up from here.
  final VoidCallback? onBegin;

  /// Back to the site.
  final VoidCallback? onLeave;
  final Future<void> Function() onDone, onSkip;

  const OnboardingWizard({super.key, this.kept, this.onBegin, this.onLeave, required this.onDone, required this.onSkip});

  @override
  State<OnboardingWizard> createState() => _OnboardingWizardState();
}

class _OnboardingWizardState extends State<OnboardingWizard> with WidgetsBindingObserver {
  late final bool _account = widget.kept != null;
  late final List<(String, String)> _steps = [...setupSteps, if (_account) setupAccount];
  late final Setup s = widget.kept ?? Setup();
  late final TextEditingController _purpose = TextEditingController(text: s.purpose);
  late final ShelfSuggestions _suggest = ShelfSuggestions(seed: s.purpose)..addListener(_changed);
  late int _step = s.step.clamp(0, _steps.length - 1);
  late int _from = _step;

  /// The purpose on the account. A replay starts from it until the box is
  /// touched, and only a change is sent. Unread or refused, the box stays as it
  /// is: an empty one is never sent over a purpose nobody has seen.
  String _stored = '';
  bool _wrote = false, _ticked = false;

  String _error = '';
  List<PlatformFile>? _images;
  SetupSending? _sending;

  String get _key => _steps[_step].$1;
  bool get _last => _step == _steps.length - 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _report();
    if (_account) return;
    context.read<AiSettingsNotifier?>()?.start();
    context.read<TagsNotifier?>()?.start();
    // After the frame: the notifier tells its listeners at once.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final letters = context.read<SettingsNotifier>();
      if (letters.newsletter == null && !letters.isLoading) letters.loadAll();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_account) return;
    final ai = context.watch<AiSettingsNotifier?>()?.genAI, read = context.watch<SettingsNotifier>().newsletter?.purposeText;
    // only a stored `false` is off; unread and unreadable are the default
    if (!_ticked && ai != null && ai != GenAI.loading) s.ai = ai != GenAI.off;
    if (read == null) return;
    _stored = trimText(read);
    if (!_wrote && _purpose.text != _stored) s.purpose = _purpose.text = _stored;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) _keep();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _keep();
    _suggest
      ..removeListener(_changed)
      ..dispose();
    _purpose.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _keep() {
    if (_account && _sending == null) unawaited(s.keep());
  }

  void _report() => Analytics.track('onboarding_step', {'step': _key});

  // ── from step to step ──

  void _go(int to) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _from = _step;
      _step = s.step = to;
      _error = '';
    });
    if (_key == 'shelves' && !_account) _suggest.seed(_purpose.text);
    widget.onBegin?.call();
    _keep();
    _report();
  }

  void _next() {
    if (s.reached < _step + 1) s.reached = _step + 1;
    _last ? _send(settings: true) : _go(_step + 1);
  }

  /// What was picked is added all the same; the steps not gone on from are left
  /// as they are.
  void _skip() => s.empty ? unawaited(widget.onSkip()) : _send(settings: false);

  void _send({required bool settings}) {
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onBegin?.call();
    s.shelves = _chosen;
    setState(() => _sending = SetupSending(
          setup: s,
          settings: settings,
          stored: _stored,
          scripture: LocalFlags.scripture.value,
          letters: context.read<SettingsNotifier>(),
          readings: context.read<ScriptureLetterNotifier>(),
          uploads: context.read<UploadNotifier>(),
        ));
    if (_account) unawaited(Setup.forget());
  }

  /// What was picked from the wall, and what was kept of what was suggested.
  List<SetupShelf> get _chosen {
    final have = {for (final x in s.shelves) x.title.toLowerCase()};
    return [
      ...s.shelves,
      for (final x in _suggest.chosen)
        if (!have.contains('${x['title']}'.toLowerCase())) (title: '${x['title']}', description: '${x['description'] ?? ''}', color: '${x['color']}'),
    ];
  }

  // ── what they pick, which is only held ──

  void _hold(PlatformFile f) {
    final no = uploadRejection(name: f.name, size: f.size, mimeType: SetupPick.mimeOf(f));
    if (no != null || (f.bytes == null && (kIsWeb || f.path == null))) {
      _error = no ?? '“${f.name}” couldn’t be opened.';
    } else {
      s.picks = [...s.picks, SetupPick.file(f)];
    }
  }

  /// Two pictures or more together wait for the question: are they one source?
  void _take(List<PlatformFile>? files) {
    if (files == null || files.isEmpty || !mounted) return;
    final images = [for (final f in files) if (isSetImage(name: f.name, size: f.size, mimeType: SetupPick.mimeOf(f))) f], many = images.length > 1;
    setState(() {
      _error = '';
      s.lost = [for (final n in s.lost) if (!files.any((f) => f.name == n)) n];
      for (final f in files) {
        if (!many || !images.contains(f)) _hold(f);
      }
      if (many) _images = [...?_images, ...images];
    });
    _begun();
  }

  void _begun() {
    widget.onBegin?.call();
    _keep();
  }

  Future<void> _photos() async {
    final r = await FilePicker.platform.pickFiles(allowMultiple: true, withData: kIsWeb, type: FileType.image);
    _take(r?.files);
  }

  void _link(String url) {
    final at = normalizeUrl(url), type = at == null ? null : detectUrlType(at);
    setState(() {
      _error = type == null ? unreadableLink : '';
      if (type != null) s.picks = [...s.picks, SetupPick.link(at!, pendingCoverType(type))];
    });
    _begun();
  }

  // ── the page ──

  Widget _view(BuildContext context, Lp lp, double least) => switch (_key) {
        'notes' => NotesStep(
            lp: lp, least: least, account: _account, s: s, error: _error, images: _images,
            onFiles: () async => _take(await QuickAdd.pickFiles()),
            onPhotos: _photos,
            onOne: () => setState(() {
              s.picks = [...s.picks, SetupPick.images(orderFrames(_images!, name: (f) => f.name, lastModified: (f) => fileModifiedMs(kIsWeb ? null : f.path)))];
              _images = null;
            }),
            onSeparate: () => setState(() {
              _images!.forEach(_hold);
              _images = null;
            }),
            onLink: _link,
            onService: (p) {
              setState(() => s.services = s.services.contains(p) ? [for (final x in s.services) if (x != p) x] : [...s.services, p]);
              _begun();
            },
            onRemove: (p) {
              setState(() => s.picks = [for (final x in s.picks) if (x != p) x]);
              _keep();
            },
          ),
        'focus' => ValueListenableBuilder(
            valueListenable: LocalFlags.scripture,
            builder: (context, scripture, _) => FocusStep(
              lp: lp, least: least, purpose: _purpose,
              onPurpose: () => setState(() {
                _wrote = true;
                s.purpose = _purpose.text;
              }),
              scripture: scripture,
              setScripture: LocalFlags.setScripture,
              ai: s.ai,
              setAi: (v) => setState(() {
                _ticked = true;
                s.ai = v;
              }),
            ),
          ),
        'shelves' => ShelvesStep(
            lp: lp, least: least, chosen: s.shelves,
            have: [if (!_account) for (final x in context.watch<TagsNotifier?>()?.tags ?? const []) x.title],
            setChosen: (v) => setState(() => s.shelves = v),
            suggest: _account ? null : _suggest,
          ),
        'letter' => LetterStep(lp: lp, least: least, s: s, scripture: LocalFlags.scripture.value, onChange: () => setState(() {})),
        _ => AccountStep(
            lp: lp, least: least, s: s,
            setSignin: (v) => setState(() => s.signin = v),
            onIn: (isNew) => _send(settings: isNew),
          ),
      };

  @override
  Widget build(BuildContext context) {
    final sending = _sending;
    if (sending != null) return SiteTurn(back: false, child: Finishing(key: const ValueKey('end'), sending: sending, account: _account, onDone: widget.onDone));
    final lp = Lp.of(context), t = BandTokens.page(_colors[_key]!, dark: Tokens.of(context).isDark);
    final leave = widget.onLeave, back = _step > 0 ? () => _go(_step - 1) : leave;
    Widget act(String text, VoidCallback onTap) => LandingTap(
          onTap: onTap,
          child: SizedBox(height: 44, child: Center(widthFactor: 1, child: Text(text, softWrap: false, style: lp.sans(t, 16, height: 1.2, weight: FontWeight.w600)))),
        );
    return SiteTurn(
      back: _step < _from,
      child: SiteFrame(
        key: ValueKey(_key),
        color: _colors[_key]!,
        onLeave: leave,
        // the first step is left as any page is, by the way it was come to
        onBack: _step > 0 ? back : (leave == null || context.canPop() ? null : leave),
        act: _account
            ? (_last
                ? null
                : act('Sign in', () {
                    s.signin = true;
                    _go(_steps.length - 1);
                  }))
            : act('Skip setup', _skip),
        steps: [for (final (_, name) in _steps) name],
        at: _step,
        from: _from,
        onStep: _go,
        foot: _foot(lp, t, back),
        page: _view,
      ),
    );
  }

  Widget _foot(Lp lp, Tokens t, VoidCallback? back) {
    final small = lp.small;
    return Padding(
      padding: EdgeInsets.fromLTRB(lp.gut, small ? 8 : 12, lp.gut, small ? 10 : 14),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: small ? 48 : 54),
        child: Row(children: [
          if (back != null) ...[
            LandingTap(
              onTap: back,
              child: SizedBox(
                height: 44,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Transform.translate(offset: const Offset(-6, 0), child: KitIcon(Icons.chevron_left, size: 18, color: t.fg)),
                  Transform.translate(offset: const Offset(-2, 0), child: Text('Back', style: lp.sans(t, 17, height: 1.2, weight: FontWeight.w600))),
                ]),
              ),
            ),
            SizedBox(width: small ? 12 : 18),
          ],
          Expanded(
            child: Text('Step ${_step + 1} of ${_steps.length}', style: lp.sans(t, small ? 14 : 15, height: 1.3, weight: FontWeight.w600, color: t.fgMuted).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
          ),
          if (_account && !_last && !small) ...[SiteWord('Skip to your account', lp: lp, onTap: () => _go(_steps.length - 1)), const SizedBox(width: 20)],
          if (!(_account && _last)) SiteButton(_last ? 'Finish' : 'Continue', lp: lp, icon: Icons.arrow_forward, onTap: _next),
        ]),
      ),
    );
  }
}
