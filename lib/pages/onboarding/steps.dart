// Setup's five pages (contracts screens/onboarding.md; web's
// `pages/onboarding/steps.jsx`). Each has its question, and what answers it; all
// of it is held in `wizard.dart`.
import 'package:file_picker/file_picker.dart' show PlatformFile;
import 'package:flutter/cupertino.dart' show CupertinoDatePicker, CupertinoDatePickerMode, CupertinoTextThemeData, CupertinoTheme, CupertinoThemeData;
import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/services.dart' show TextCapitalization, TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/document.dart';
import '../../services/api.dart' show missionMax;
import '../../shared/cloud_providers.dart';
import '../../shared/trim_text.dart';
import '../../shared/upload_types.dart';
import '../../site/account_form.dart';
import '../../site/landing_parts.dart';
import '../../site/site_controls.dart';
import '../../site/site_frame.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';
import '../letters/readings_letter.dart' show calendarLabel, calendarNote;
import '../tags/shelf_sheet.dart' show shelfTitleMax;
import '../tags/suggest_shelves.dart';
import 'ready_shelves.dart';
import 'setup.dart';

String serviceName(String p) => cloudProviders[p]?.name ?? p;

/// *3 things to add*, *Notion to connect*: what is held, in words.
List<String> _held(Setup s) => [
      if (s.picks.isNotEmpty) '${kitCounted(s.picks.length, 'thing', 'things')} to add',
      if (s.services.isNotEmpty) '${s.services.map(serviceName).join(', ')} to connect',
    ];

// ─── 1. your notes ───────────────────────────────────────────────────────────

class NotesStep extends StatefulWidget {
  final Lp lp;
  final double least;

  /// Setup is before the account: nothing is added yet.
  final bool account;
  final Setup s;
  final String error;

  /// Pictures waiting to be told whether they are one source.
  final List<PlatformFile>? images;
  final VoidCallback onFiles, onPhotos, onOne, onSeparate;
  final ValueChanged<String> onLink, onService;
  final ValueChanged<SetupPick> onRemove;
  const NotesStep({
    super.key,
    required this.lp,
    required this.least,
    required this.account,
    required this.s,
    this.error = '',
    this.images,
    required this.onFiles,
    required this.onPhotos,
    required this.onOne,
    required this.onSeparate,
    required this.onLink,
    required this.onService,
    required this.onRemove,
  });

  @override
  State<NotesStep> createState() => _NotesStepState();
}

class _NotesStepState extends State<NotesStep> {
  final _link = TextEditingController();

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _add() {
    final v = trimText(_link.text);
    if (v.isEmpty) return;
    widget.onLink(v);
    setState(_link.clear);
  }

  @override
  Widget build(BuildContext context) {
    final lp = widget.lp, s = widget.s, t = Tokens.of(context), small = lp.small, gap = small ? 8.0 : 12.0;
    final name = lp.sans(t, small ? (lp.w <= 359 ? 15 : 16) : 17.5, height: 1.2, weight: FontWeight.w600);
    Widget two(Widget a, Widget b) => IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: a), SizedBox(width: gap), Expanded(child: b)]));

    Widget service(String p) {
      final on = s.services.contains(p);
      return SitePlate(
        key: ValueKey(p),
        lp: lp,
        tall: small ? 54 : lp.svh(58, 9, 76),
        pad: EdgeInsets.fromLTRB(small ? 6 : 10, 2, small ? 8 : 14, 2),
        edge: on ? t.fg : null,
        raised: on,
        on: on,
        onTap: () => widget.onService(p),
        child: Row(children: [
          SizedBox.square(dimension: small ? 34 : 40, child: Center(child: ExcludeSemantics(child: KitProviderLogo(provider: p, size: 24)))),
          SizedBox(width: small ? 8 : 12),
          Expanded(child: Text(serviceName(p), style: name)),
          if (on && lp.w > 359) KitIcon(Icons.check, size: 18, color: t.accent),
        ]),
      );
    }

    Widget files(String text, IconData icon, VoidCallback onTap) => SitePlate(
          lp: lp,
          tall: small ? 54 : lp.svh(58, 9, 76),
          pad: EdgeInsets.fromLTRB(small ? 8 : 12, 4, 8, 4),
          edge: lp.siteEdge(t),
          dashed: true,
          onTap: onTap,
          child: Row(children: [
            SizedBox(width: small ? 30 : 36, child: Center(child: KitIcon(icon, size: 22, color: t.fg))),
            SizedBox(width: small ? 8 : 12),
            Expanded(child: Text(text, style: name)),
          ]),
        );

    final width = small ? 54.0 : lp.vw(64, 6.4, 96);
    Widget pick(SetupPick p) => SizedBox(
          key: ValueKey(p.id),
          width: width + 10,
          child: Stack(children: [
            Padding(
              padding: const EdgeInsets.only(top: 10, right: 10),
              child: Container(
                width: width,
                padding: const EdgeInsets.only(bottom: 5),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.accent, width: 5))),
                child: KitCover(doc: Document(id: p.id, userId: '', title: p.name, type: p.type, status: DocumentStatus.complete, viewCount: 1)),
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: LandingTap(
                label: 'Remove ${p.name}',
                onTap: () => widget.onRemove(p),
                child: SizedBox.square(
                  dimension: 44,
                  child: Align(
                    alignment: Alignment.topRight,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: t.fg, border: Border.all(color: t.bg, width: 2)),
                      child: Center(child: KitIcon(Icons.close, size: 12, color: t.bg)),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        );

    return SiteStep(
      lp: lp,
      least: widget.least,
      title: 'Bring in your notes.',
      lede: 'Pick as many as you like.${widget.account ? ' They’re added once you have an account.' : ''}',
      held: s.empty
          ? null
          : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Semantics(liveRegion: true, child: Text('${_held(s).join('. ')}.', style: lp.siteSmall(t))),
              if (s.picks.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Wrap(spacing: small ? 2 : 6, runSpacing: small ? 2 : 8, children: [for (final p in s.picks) pick(p)])),
            ]),
      children: [
        Semantics(
          container: true,
          label: 'Services to connect',
          child: Column(children: [two(service(setupServices[0]), service(setupServices[1])), SizedBox(height: gap), two(service(setupServices[2]), service(setupServices[3]))]),
        ),
        // a phone keeps its pictures somewhere of their own
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          two(files('Choose files', Icons.upload_outlined, widget.onFiles), files('Choose photos', Icons.photo_library_outlined, widget.onPhotos)),
          const SizedBox(height: 7),
          Text(uploadAcceptHelp, style: lp.siteSmall(t).copyWith(fontSize: small ? 13.5 : 15)),
        ]),
        if (widget.images case final set?) KitImageSetChoice(count: set.length, onOne: widget.onOne, onSeparate: widget.onSeparate),
        SiteLine(
          lp: lp,
          field: SiteField(lp: lp, controller: _link, hint: 'Or paste a link', keys: TextInputType.url, action: TextInputAction.done, onChanged: (_) => setState(() {}), onDone: _add),
          onAdd: trimText(_link.text).isEmpty ? null : _add,
        ),
        if (widget.error.isNotEmpty) SiteFailure(widget.error, lp: lp),
        if (s.lost.isNotEmpty) Text('NoteLetter was closed. Pick ${s.lost.length == 1 ? 'this file' : 'these files'} again: ${s.lost.join(', ')}.', style: lp.siteSmall(t)),
      ],
    );
  }
}

/// A field, and *Add* beside it.
class SiteLine extends StatelessWidget {
  final Lp lp;
  final Widget field;
  final VoidCallback? onAdd;
  const SiteLine({super.key, required this.lp, required this.field, required this.onAdd});

  @override
  Widget build(BuildContext context) => Row(children: [Expanded(child: field), const SizedBox(width: 10), SiteButton('Add', lp: lp, small: true, onTap: onAdd)]);
}

// ─── 2. what you read for ────────────────────────────────────────────────────

/// An example of what a reader may be reading for. The prompt goes to the letter
/// engine as it is, so it is written as a request and not as a label.
typedef SetupPreset = ({String label, String prompt});

const presets = <SetupPreset>[
  (label: 'Focus & attention', prompt: 'I want to get my attention back and do deeper, slower work. Favor what I’ve read about focus and distraction, and pick passages that make me question how I spend my time.'),
  (label: 'Become a better writer', prompt: 'Help me become a better writer. Favor notes and books on style, structure, and how writers work, and pick passages I can learn something practical from.'),
  (label: 'Think in systems', prompt: 'I want to understand how complex systems behave so I can make better decisions. Favor systems thinking, feedback, incentives, and judgment under uncertainty.'),
  (label: 'Read more philosophy', prompt: 'I want to spend more time with the big questions. Favor philosophy, ethics, and essays on how to live, and pick passages that don’t rush to an answer.'),
];

/// The box starts empty and an example is one press away; pressed again it gives
/// back the words it stood over (Xavier, 2026-12-24).
class FocusStep extends StatefulWidget {
  final Lp lp;
  final double least;
  final TextEditingController purpose;
  final VoidCallback onPurpose;
  final bool scripture, ai;
  final ValueChanged<bool> setScripture, setAi;
  const FocusStep({super.key, required this.lp, required this.least, required this.purpose, required this.onPurpose, required this.scripture, required this.setScripture, required this.ai, required this.setAi});

  @override
  State<FocusStep> createState() => _FocusStepState();
}

class _FocusStepState extends State<FocusStep> {
  late String _own = widget.purpose.text;

  void _preset(SetupPreset p) {
    final box = widget.purpose;
    if (box.text == p.prompt) {
      box.text = _own;
    } else {
      if (!presets.any((x) => x.prompt == box.text)) _own = box.text;
      box.text = p.prompt;
    }
    widget.onPurpose();
  }

  @override
  Widget build(BuildContext context) {
    final lp = widget.lp, small = lp.small;
    final pills = [
      for (final p in presets) LandingPill(p.label, lp: lp, on: widget.purpose.text == p.prompt, onTap: () => _preset(p), size: small ? 15.5 : lp.fit(16, 1.3, 2.4, 20), tall: small ? 44 : lp.svh(44, 7, 60), pad: small ? 13 : 20),
    ];
    final checks = [
      SiteCheck(lp: lp, on: widget.scripture, set: widget.setScripture, title: 'I read scripture', text: 'Type a citation, like Mt 16:24–28, and read it beside passages of your own.'),
      SiteCheck(lp: lp, on: widget.ai, set: widget.setAi, title: 'Use generative AI', text: 'For summaries, Ask, cohesive reading and the notes in your letter. Without it you see only what you added.'),
    ];
    return SiteStep(
      lp: lp,
      least: widget.least,
      title: 'What are you reading for?',
      lede: 'A sentence or two is enough. It decides which passages go in your letter.',
      children: [
        SiteField(lp: lp, controller: widget.purpose, hint: 'I’m reading to…', lines: small ? 4 : (lp.high > 700 ? 6 : 4), caps: TextCapitalization.sentences, most: missionMax, onChanged: (_) => widget.onPurpose()),
        SiteBleed(
          child: Semantics(
            container: true,
            label: 'Start from an example',
            child: small
                // scroll-secondary: the examples, sideways on a phone
                ? SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(horizontal: lp.gut),
                    child: Row(children: [for (final (i, p) in pills.indexed) ...[if (i > 0) const SizedBox(width: 8), p]]),
                  )
                : Padding(padding: EdgeInsets.symmetric(horizontal: lp.narrow ? lp.gut : 0), child: Wrap(spacing: 10, runSpacing: 10, children: pills)),
          ),
        ),
        small
            ? Column(children: [checks[0], const SizedBox(height: 12), checks[1]])
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: checks[0]), const SizedBox(width: 28), Expanded(child: checks[1])]),
      ],
    );
  }
}

// ─── 3. your shelves ─────────────────────────────────────────────────────────

/// `fn_approve_tags` takes this many at once.
const setupShelvesMax = 20;

/// Each shelf is a piece of the cloth its books are bound in.
class ShelvesStep extends StatefulWidget {
  final Lp lp;
  final double least;
  final List<SetupShelf> chosen;

  /// What they already have is not offered.
  final List<String> have;
  final ValueChanged<List<SetupShelf>> setChosen;

  /// Shelves from what they write, for a reader who has an account to ask with.
  final ShelfSuggestions? suggest;
  const ShelvesStep({super.key, required this.lp, required this.least, required this.chosen, this.have = const [], required this.setChosen, this.suggest});

  @override
  State<ShelvesStep> createState() => _ShelvesStepState();
}

class _ShelvesStepState extends State<ShelvesStep> {
  final _name = TextEditingController();
  bool _asking = false;

  static String _k(String title) => trimText(title).toLowerCase();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _flip(SetupShelf t) => widget.setChosen(
        widget.chosen.any((x) => x.title == t.title) ? [for (final x in widget.chosen) if (x.title != t.title) x] : [...widget.chosen, t],
      );

  void _add(List<SetupShelf> wall) {
    final title = trimText(_name.text), k = _k(title);
    if (title.isEmpty) return;
    if (!widget.chosen.any((x) => _k(x.title) == k) && !widget.have.any((x) => _k(x) == k)) {
      final names = AppColors.shelfColorLabels.keys.toList(), known = wall.where((x) => _k(x.title) == k).firstOrNull;
      widget.setChosen([...widget.chosen, known ?? (title: title, description: '', color: names[(widget.chosen.length * 7 + 3) % names.length])]);
    }
    setState(_name.clear);
  }

  @override
  Widget build(BuildContext context) {
    final lp = widget.lp, t = Tokens.of(context), small = lp.small, s = widget.suggest;
    final taken = widget.have.map(_k).toSet(), wall = [for (final x in readyShelves) if (!taken.contains(_k(x.title))) x], ready = {for (final x in wall) _k(x.title)};
    final own = [for (final x in widget.chosen) if (!ready.contains(_k(x.title))) x], on = {for (final x in widget.chosen) _k(x.title)};
    final full = widget.chosen.length + (s?.chosen.length ?? 0) >= setupShelvesMax;
    final style = lp.heading(t, small ? 17 : lp.fit(18, 1.75, 3.2, 30));

    Widget cloth(SetupShelf x) {
      final is_ = on.contains(_k(x.title)), c = KitCloth.of(x.color), held = !is_ && full;
      return Opacity(
        opacity: held ? AppSpacing.heldOpacity : 1,
        child: Semantics(
          selected: is_,
          child: LandingTap(
            onTap: held ? null : () => _flip(x),
            face: KitLiftFace.ground,
            radius: AppRadius.xsR,
            child: Container(
              constraints: BoxConstraints(minHeight: small ? 40 : lp.svh(44, 7.6, 68)),
              padding: EdgeInsets.symmetric(horizontal: small ? 11 : lp.vw(14, 1.5, 24), vertical: 4),
              decoration: BoxDecoration(color: is_ ? c.cloth : null, borderRadius: AppRadius.xsR, border: Border.all(color: is_ ? c.cloth : lp.siteEdge(t), width: 2)),
              child: Align(widthFactor: 1, heightFactor: 1, child: Text(x.title, style: style.copyWith(color: is_ ? c.print : t.fg))),
            ),
          ),
        ),
      );
    }

    return SiteStep(
      lp: lp,
      least: widget.least,
      title: 'Choose your shelves.',
      lede: 'Everything you save goes on one. Pick a few to start with, and change them at any time.',
      children: [
        Semantics(container: true, label: 'Shelves', child: Wrap(spacing: small ? 7 : 10, runSpacing: small ? 7 : 10, children: [for (final x in [...wall, ...own]) cloth(x)])),
        SiteLine(
          lp: lp,
          field: SiteField(lp: lp, controller: _name, hint: 'Or name one of your own', caps: TextCapitalization.sentences, action: TextInputAction.done, most: shelfTitleMax, onChanged: (_) => setState(() {}), onDone: () => full ? null : _add(wall)),
          onAdd: trimText(_name.text).isEmpty || full ? null : () => _add(wall),
        ),
        if (full) Text('That’s $setupShelvesMax, as many as can be made at once.', style: lp.siteSmall(t)),
        if (s != null)
          if (!_asking)
            Align(alignment: Alignment.centerLeft, child: SiteWord('Suggest shelves from what I read', lp: lp, onTap: () => setState(() => _asking = true)))
          else
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: t.surface, borderRadius: AppRadius.mdR),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (s.phase == SuggestPhase.review) ...[
                  SuggestReview(s: s),
                  Align(alignment: Alignment.centerLeft, child: SiteWord('Change what I wrote', lp: lp, onTap: s.back)),
                ] else ...[
                  SuggestAsk(s: s, autofocus: false),
                  SuggestFailure(s: s),
                ],
              ]),
            ),
      ],
    );
  }
}

// ─── 4. your letter ──────────────────────────────────────────────────────────

class LetterStep extends StatelessWidget {
  final Lp lp;
  final double least;
  final Setup s;
  final bool scripture;

  /// Something about [s] was changed.
  final VoidCallback onChange;
  const LetterStep({super.key, required this.lp, required this.least, required this.s, required this.scripture, required this.onChange});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), small = lp.small, label = lp.sans(t, small ? 16 : lp.fit(16, 1.35, 2.4, 21), height: 1.3, weight: FontWeight.w600);
    Widget named(String name, Widget child) => Semantics(
          container: true,
          label: name,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [ExcludeSemantics(child: Text(name, style: label)), SizedBox(height: small ? 8 : 10), child]),
        );
    final pills = [
      for (final (id, name) in frequencies)
        LandingPill(name, lp: lp, on: s.frequency == id, size: small ? (lp.w < 380 ? 14.5 : 15) : lp.fit(16, 1.3, 2.4, 20), tall: small ? 44 : lp.svh(44, 7, 60), pad: small ? 2 : 20, middle: small, onTap: () {
          s.frequency = id;
          onChange();
        }),
    ];
    return SiteStep(
      lp: lp,
      least: least,
      title: 'When should your letter come?',
      lede: 'It’s a few passages from what you’ve saved, sent to your email.',
      apart: small ? (lp.sv(7) - 26).clamp(20.0, 38.0) : lp.svh(18, 4.4, 52),
      children: [
        named(
          'How often',
          small
              // as tall as each other where one of them takes two lines
              ? IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, p) in pills.indexed) ...[if (i > 0) SizedBox(width: lp.w < 380 ? 6 : 8), Expanded(child: p)]]))
              : Wrap(spacing: 10, runSpacing: 10, children: pills),
        ),
        named('At', _Time(lp: lp, value: s.time, onChange: (v) {
          s.time = v;
          onChange();
        })),
        named('How long', KitLetterLength(value: s.count, size: small ? 24 : lp.fit(24, 2.7, 5, 44), width: 560, onSlide: (n) {
          s.count = n;
          onChange();
        })),
        if (scripture)
          SiteCheck(
            lp: lp,
            on: s.readings,
            title: 'Send me the day’s readings too',
            text: 'A second letter, at 6:30 a.m., with the day’s Mass readings and passages of your own that go with them. $calendarLabel calendar. $calendarNote',
            set: (v) {
              s.readings = v;
              onChange();
            },
          ),
      ],
    );
  }
}

/// When it comes: the hour as it is, and the phone's own wheels to change it.
class _Time extends StatelessWidget {
  final Lp lp;
  final String value;
  final ValueChanged<String> onChange;
  const _Time({required this.lp, required this.value, required this.onChange});

  Future<void> _change(BuildContext context) {
    final t = Tokens.of(context), at = value.split(':').map(int.parse).toList();
    FocusManager.instance.primaryFocus?.unfocus();
    return showKitSheet<void>(
      context: context,
      barrierColor: t.scrim,
      builder: (context) => TokenScope.over(
        t,
        child: Container(
          padding: EdgeInsets.fromLTRB(lp.gut, 20, lp.gut, 14 + lp.safe.bottom),
          decoration: BoxDecoration(color: t.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)), border: Border(top: BorderSide(color: t.accent, width: 4))),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Semantics(namesRoute: true, header: true, child: Text('Send it at', style: lp.heading(t, 22))),
            SizedBox(
              height: 200,
              child: CupertinoTheme(
                data: CupertinoThemeData(
                  brightness: t.bg.computeLuminance() < .25 ? Brightness.dark : Brightness.light,
                  textTheme: CupertinoTextThemeData(dateTimePickerTextStyle: lp.heading(t, 24)),
                ),
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.time,
                  minuteInterval: 5,
                  initialDateTime: DateTime(2026, 1, 1, at[0], at[1] - at[1] % 5),
                  use24hFormat: MediaQuery.alwaysUse24HourFormatOf(context),
                  onDateTimeChanged: (d) => onChange('${'${d.hour}'.padLeft(2, '0')}:${'${d.minute}'.padLeft(2, '0')}'),
                ),
              ),
            ),
            SiteButton('Done', lp: lp, wide: true, onTap: () => Navigator.of(context).pop()),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), size = lp.small ? 24.0 : lp.fit(24, 2.7, 5, 44), says = MediaQuery.alwaysUse24HourFormatOf(context) ? value : clock(value);
    return SitePlate(
      lp: lp,
      tall: lp.small ? 54 : lp.svh(56, 10, 92),
      pad: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      radius: BorderRadius.circular(AppRadius.control(52)),
      edge: lp.siteEdge(t),
      label: '$says. Change it',
      onTap: () => _change(context),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(says, style: lp.heading(t, size)),
        SizedBox(width: size * .6),
        KitIcon(Icons.schedule, size: size * .9, color: t.fg),
      ]),
    );
  }
}

// ─── 5. the account that keeps it ────────────────────────────────────────────

/// What has been told so far, in a line each. A step that was skipped has none.
List<(String, String)> toldSoFar(Setup s) {
  final purpose = trimText(s.purpose);
  return [
    if (!s.empty) ('Your notes', _held(s).join(', ')),
    if (s.reached > 1 && purpose.isNotEmpty) ('Your focus', presets.where((p) => p.prompt == purpose).firstOrNull?.label ?? purpose),
    if (s.reached > 2 && s.shelves.isNotEmpty) ('Your shelves', s.shelves.map((x) => x.title).join(', ')),
    if (s.reached > 3) ('Your letter', '${often(s.frequency)} at ${clock(s.time)}, about ${kitCounted(s.count, 'minute', 'minutes')}'),
  ];
}

class AccountStep extends StatelessWidget {
  final Lp lp;
  final double least;
  final Setup s;
  final ValueChanged<bool> setSignin, onIn;
  const AccountStep({super.key, required this.lp, required this.least, required this.s, required this.setSignin, required this.onIn});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), told = toldSoFar(s), signin = s.signin;
    final key = lp.heading(t, 17, height: 1.35), said = lp.sans(t, 16.5, height: 1.4);
    return SiteStep(
      lp: lp,
      least: least,
      title: signin ? 'Welcome back.' : 'Create your account.',
      lede: signin
          ? 'Sign in, and what you picked is added to your library.'
          : told.isEmpty ? 'Your library is private to you.' : 'It keeps what you’ve just set up, and it’s private to you.',
      // on a phone it was told a moment ago, and the form is what this page is for
      more: told.isEmpty || lp.small
          ? null
          : Container(
              margin: EdgeInsets.only(top: lp.svh(18, 4, 40)),
              padding: EdgeInsets.only(top: lp.svh(14, 3, 26)),
              constraints: BoxConstraints(maxWidth: 34 * 17),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: t.accent, width: 5))),
              child: Column(children: [
                for (final (i, (k, v)) in told.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(width: 136, child: Text(k, style: key)),
                      Expanded(child: Text(v, maxLines: 2, overflow: TextOverflow.ellipsis, style: said)),
                    ]),
                  ),
              ]),
            ),
      children: [
        AccountForm(
          key: ValueKey(signin),
          lp: lp,
          makes: !signin,
          submit: signin ? 'Sign in' : 'Create my library',
          onIn: onIn,
          children: [
            SiteAsk(signin ? 'New here?' : 'Already have an account?', SiteWord(signin ? 'Create one' : 'Sign in', lp: lp, onTap: () => setSignin(!signin)), lp: lp),
            if (!signin) SiteTerms(lp: lp),
          ],
        ),
      ],
    );
  }
}

/// *By creating an account you agree…*, with its two pages, which the reference
/// serves on its own host.
class SiteTerms extends StatefulWidget {
  final Lp lp;
  const SiteTerms({super.key, required this.lp});

  @override
  State<SiteTerms> createState() => _SiteTermsState();
}

class _SiteTermsState extends State<SiteTerms> {
  static TapGestureRecognizer _to(String part) =>
      TapGestureRecognizer()..onTap = () => launchUrl(Uri.parse('https://noteletter.com/privacy#$part'), mode: LaunchMode.externalApplication);
  final _terms = _to('terms'), _privacy = _to('privacy');

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.lp.siteSmall(Tokens.of(context)), link = style.copyWith(decoration: TextDecoration.underline, decorationColor: style.color);
    return Text.rich(TextSpan(style: style, children: [
      const TextSpan(text: 'By creating an account you agree to our '),
      TextSpan(text: 'Terms', style: link, recognizer: _terms),
      const TextSpan(text: ' and '),
      TextSpan(text: 'Privacy Policy', style: link, recognizer: _privacy),
      const TextSpan(text: '.'),
    ]));
  }
}
