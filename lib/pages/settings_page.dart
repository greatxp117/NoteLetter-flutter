import 'dart:async';

import 'package:flutter/material.dart' show Icons, ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../build_info.dart';
import '../services/api.dart';
import '../services/api_service.dart';
import '../shared/local_flags.dart';
import '../shared/plan.dart';
import '../shared/plan_limit_signal.dart';
import '../shared/reader_origin.dart';
import '../state/ai_settings_notifier.dart';
import '../state/auth_notifier.dart';
import '../state/cloud_notifier.dart';
import '../state/documents_notifier.dart';
import '../state/settings_notifier.dart';
import '../state/theme_notifier.dart';
import '../theme/tokens.dart';
import '../widgets/kit/kit.dart';
import 'letters_page.dart' show lettersWhen;
import 'settings/sources_section.dart';
import 'settings/summaries_section.dart';

/// Settings, as a native app draws them (`spec/screens/settings.md` §Phone
/// (native); Xavier, 2026-12-21, chose the drill-down): your account in a card
/// at the top, then short groups of rows — a glyph on the chrome's plate, the
/// setting's name, what it is set to now, a chevron — each opening a page of
/// its own ([SettingsSubpage]); Sign out at the foot. Until then Settings was
/// one long page of nine numbered groups, every row a paragraph.
///
/// The letter's own form is NOT here: it is `/letters/settings`, as the
/// reference has it; the Letters row opens it, and it names Settings as its
/// way back.
///
/// Settings draws no camera-roll group in D (5.43.0, ADR-198): the camera
/// roll's settings live on the Library (F-146).
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  /// The generative-AI switch row's description (settings.md §Generative AI
  /// section), verbatim.
  static const aiDescription =
      'Summaries, Ask and cohesive reading in the app, and the librarian’s '
      'notes and study questions in what NoteLetter sends you.';

  /// The caption the switch row gains while generative AI is off — the
  /// honest half of the switch (ADR-186 §7); it may not be dropped.
  static const aiOffCaption =
      'NoteLetter still uses AI to read what you add — recognizing text, '
      'transcribing audio, indexing it for search — and to suggest shelves. '
      'Summaries are still prepared, so they return if you switch this back '
      'on.';

  /// Video reading's description (settings.md §Video reading), verbatim.
  static const videoDescription =
      'Which AI picks the pictures, decides what leads and indexes the '
      'Instagram, TikTok and other short videos you add. Transcription and '
      'search are the same either way. Applies to videos you add from now on.';

  /// Keys the holds and the device run find.
  static const aiSwitchKey = ValueKey('set-ai-switch');
  static const videoKey = ValueKey('set-video-ai');

  /// The root's rows, by the page each opens.
  static ValueKey<String> rowKey(String id) => ValueKey('set-row-$id');

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

/// The theme's word on its row and its page.
String themeWord(ThemeMode m) => switch (m) {
  ThemeMode.light => 'Light',
  ThemeMode.dark => 'Dark',
  ThemeMode.system => 'Match system',
};

class _SettingsPageState extends State<SettingsPage> {
  @override
  void initState() {
    super.initState();
    LocalFlags.ensureLoaded();
    // The one app-wide subscription; idempotent (the shell starts it too).
    context.read<AiSettingsNotifier?>()?.start();
    // Whether a service is connected decides the Sources row; without the
    // read every provider reads as not connected.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<CloudNotifier?>()?.loadIntegrations();
      context.read<SettingsNotifier?>()?.loadAll();
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeN = context.watch<ThemeNotifier>();
    final user = context.watch<AuthNotifier>().user;
    final named = user?.displayName?.trim().isNotEmpty ?? false;
    final who = named ? user!.displayName! : (user?.email ?? '');
    final ai = context.watch<AiSettingsNotifier?>();
    // Only a READ `on` draws Summaries (api/ai.md §What the switch hides):
    // loading and failed do not (INV-34). A tree
    // with no notifier is a bare harness, and reads on.
    final aiOn = ai == null || ai.aiOn;
    final genAI = ai?.genAI;
    final sourcesShown = SourcesSection.shownFor(
      context.watch<CloudNotifier?>(),
    );
    final letter = context.watch<SettingsNotifier?>();
    final cfg = letter?.newsletter;
    // What the letter is set to, measured: its schedule, *Paused* while
    // delivery is off, nothing while the read is out (ADR-109).
    final letterValue = cfg == null ? null : (lettersWhen(cfg) ?? 'Paused');

    void open(String route) => KitNav.open(context, route);
    void signOut() => context.read<AuthNotifier>().signOut();

    return KitDPage(
      folio: 'Settings',
      title: 'Settings',
      child: ValueListenableBuilder<bool>(
        valueListenable: LocalFlags.scripture,
        builder: (context, scripture, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KitSetAccountCard(
              initials: KitAvatarPlate.initialsOf(who),
              name: named ? user!.displayName! : 'Your account',
              email: user?.email,
              onTap: () => open('/settings/account'),
            ),
            KitSetListGroup(
              label: 'Reading',
              rows: [
                KitSetListRow(
                  key: SettingsPage.rowKey('appearance'),
                  icon: Icons.wb_sunny_outlined,
                  title: 'Appearance',
                  value: themeWord(themeN.themeMode),
                  onTap: () => open('/settings/appearance'),
                ),
                KitSetListRow(
                  key: SettingsPage.rowKey('letter'),
                  icon: Icons.mail_outline,
                  title: 'Your letter',
                  value: letterValue,
                  onTap: () => open('/letters/settings?from=settings'),
                ),
                KitSetListRow(
                  key: SettingsPage.rowKey('notifications'),
                  icon: Icons.notifications_none,
                  title: 'Notifications',
                  onTap: () => open('/settings/notifications'),
                ),
                KitSetListRow(
                  key: SettingsPage.rowKey('scripture'),
                  icon: Icons.format_quote,
                  title: 'Scripture',
                  value: scripture ? 'On' : 'Off',
                  onTap: () => open('/settings/scripture'),
                ),
              ],
            ),
            KitSetListGroup(
              label: 'Intelligence',
              rows: [
                KitSetListRow(
                  key: SettingsPage.rowKey('ai'),
                  icon: KitSparkle.icon,
                  title: 'Generative AI',
                  // The stored value only; unread or refused says nothing
                  // here, and its page says which (INV-24).
                  value: switch (genAI) {
                    GenAI.on => 'On',
                    GenAI.off => 'Off',
                    _ => null,
                  },
                  onTap: () => open('/settings/ai'),
                ),
                if (aiOn)
                  KitSetListRow(
                    key: SettingsPage.rowKey('summaries'),
                    icon: Icons.title,
                    title: 'Summaries',
                    onTap: () => open('/settings/summaries'),
                  ),
                // Its one setting, at its field in Letter settings (kit §28:
                // a setting has one home), so it is here whether generative
                // AI is on or off. It opened Ask until 2026-12-26.
                KitSetListRow(
                  key: SettingsPage.rowKey('librarian'),
                  icon: KitQuill.icon,
                  title: 'Your librarian',
                  subtitle: 'What you want to learn or achieve',
                  onTap: () =>
                      open('/letters/settings?from=settings&at=librarian'),
                ),
              ],
            ),
            if (sourcesShown)
              KitSetListGroup(
                label: 'Library',
                rows: [
                  KitSetListRow(
                    key: SettingsPage.rowKey('sources'),
                    icon: Icons.cloud_outlined,
                    title: 'Connected sources',
                    onTap: () => open('/settings/sources'),
                  ),
                ],
              ),
            KitSetListGroup(
              label: 'Help',
              footnote:
                  'Setup replays first-run: bring in sources, write your '
                  'librarian’s mission and tune your letter. Nothing you’ve '
                  'set changes until you finish.',
              rows: [
                KitSetListRow(
                  key: SettingsPage.rowKey('guide'),
                  icon: Icons.book_outlined,
                  title: 'The NoteLetter Guide',
                  onTap: () => open('/guide'),
                ),
                KitSetListRow(
                  key: SettingsPage.rowKey('support'),
                  icon: Icons.help_outline,
                  title: 'Write to support',
                  onTap: () => open('/support'),
                ),
                KitSetListRow(
                  key: SettingsPage.rowKey('setup'),
                  icon: KitQuill.icon,
                  title: 'Run setup again',
                  chevron: false,
                  // Non-destructive by construction: the wizard writes nothing
                  // until its last step (`screens/onboarding.md` §Replay).
                  onTap: () => LocalFlags.onboardingReplay.value = true,
                ),
              ],
            ),
            KitSetListGroup(
              rows: [
                KitSetListRow(
                  key: SettingsPage.rowKey('sign-out'),
                  title: 'Sign out',
                  danger: true,
                  onTap: signOut,
                ),
              ],
            ),
            const KitBuildStamp(
              contract: BuildInfo.contractPin,
              platform: BuildInfo.platform,
            ),
          ],
        ),
      ),
    );
  }
}

/// A page a Settings row opens: the bar's way back names Settings, the
/// masthead its name, and its controls in the D settings register
/// ([KitDSetScope]) — the rows, descriptions and refusals each setting has
/// always had, one setting at a time.
class SettingsSubpage extends StatefulWidget {
  final String title;
  final String? stand;
  final Widget child;

  /// Where a page that links here was (`?from=`); the way back is Settings
  /// without one.
  final String? from;

  const SettingsSubpage({
    super.key,
    required this.title,
    this.stand,
    this.from,
    required this.child,
  });

  @override
  State<SettingsSubpage> createState() => _SettingsSubpageState();
}

class _SettingsSubpageState extends State<SettingsSubpage> {
  @override
  void initState() {
    super.initState();
    // A page reached by its address alone still reads what it draws: the
    // local flags, and the one app-wide AI subscription (idempotent; the
    // shell starts it too).
    LocalFlags.ensureLoaded();
    context.read<AiSettingsNotifier?>()?.start();
  }

  @override
  Widget build(BuildContext context) {
    final origin = widget.from == null
        ? null
        : namedOrigin(
            widget.from,
            documents: context.watch<DocumentsNotifier?>()?.documents ?? const [],
          );
    return KitDPage(
      folio: 'Settings',
      back: KitDBackControl(
        origin?.label ?? 'Settings',
        onTap: () => KitNav.back(context, origin?.path ?? '/settings'),
      ),
      crumbStacks: true,
      title: widget.title,
      stand: widget.stand,
      child: KitDSetScope(child: widget.child),
    );
  }
}

/// Appearance: the theme, as three rows with a check on the one chosen.
class AppearanceSettingsPage extends StatelessWidget {
  const AppearanceSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final themeN = context.watch<ThemeNotifier>();
    final t = Tokens.of(context);
    Widget choice(ThemeMode m, IconData icon) => KitSetListRow(
      key: ValueKey('set-theme-${m.name}'),
      icon: icon,
      title: themeWord(m),
      trailing: themeN.themeMode == m
          ? KitIcon(Icons.check, size: 20, color: t.accentText)
          : const SizedBox(width: 20),
      onTap: () {
        if (themeN.themeMode == m) return;
        KitHaptics.select();
        themeN.setMode(m);
      },
    );
    return SettingsSubpage(
      title: 'Appearance',
      stand:
          'Light, dark, or follow your system. The plum chrome stays warm '
          'either way.',
      child: KitSetListGroup(
        label: 'Theme',
        rows: [
          choice(ThemeMode.light, Icons.wb_sunny_outlined),
          choice(ThemeMode.dark, Icons.dark_mode_outlined),
          choice(ThemeMode.system, Icons.brightness_auto_outlined),
        ],
      ),
    );
  }
}

/// Generative AI and Video reading (settings.md §Generative AI section).
class AiSettingsPage extends StatelessWidget {
  const AiSettingsPage({super.key});

  @override
  Widget build(BuildContext context) => SettingsSubpage(
    title: 'Generative AI',
    child: _GenerativeAISection(ai: context.watch<AiSettingsNotifier?>()),
  );
}

/// Summaries (settings.md §Summaries section) — reached only while generative
/// AI is on; an address reached while it is off says so.
class SummariesSettingsPage extends StatelessWidget {
  /// The source whose *Edit your summary style* opened it.
  final String? from;

  const SummariesSettingsPage({super.key, this.from});

  @override
  Widget build(BuildContext context) {
    final ai = context.watch<AiSettingsNotifier?>();
    final aiOn = ai == null || ai.aiOn;
    return SettingsSubpage(
      title: 'Summaries',
      from: from,
      child: aiOn
          ? const SummariesSection()
          : const KitDNone('Summaries are off while generative AI is off.'),
    );
  }
}

/// Scripture (2.28.0, ADR-027 §7): client-local and per-device BY CONTRACT.
/// The readings LETTER is the opposite — contract state on its own settings
/// document — which is why it is configured on Letters and only pointed at
/// from here.
class ScriptureSettingsPage extends StatelessWidget {
  const ScriptureSettingsPage({super.key});

  @override
  Widget build(BuildContext context) => SettingsSubpage(
    title: 'Scripture',
    child: ValueListenableBuilder<bool>(
      valueListenable: LocalFlags.scripture,
      builder: (context, on, _) => KitRowList(
        rows: [
          KitSettingRow(
            icon: Icons.menu_book_outlined,
            title: 'Verse search',
            description:
                'Turns a citation like Mt 16:24-28 into a verse-by-verse '
                'read of the passage, with the notes and books on your '
                'shelves that answer each verse.',
            trailing: [
              KitSwitch(
                value: on,
                tooltip: 'Verse search',
                // Write before you move: the preference is stored, then the
                // switch follows.
                onChanged: (next) => LocalFlags.setScripture(next),
              ),
            ],
          ),
          if (on)
            KitSettingRow(
              icon: Icons.mail_outline,
              title: 'The readings letter',
              description:
                  'A second letter carrying the day’s Mass readings. It has '
                  'its own schedule and recipient, so it is set up with your '
                  'letters rather than here.',
              trailing: [
                KitSettingLink(
                  'Open Letters',
                  onTap: () => context.go('/letters'),
                ),
              ],
            ),
        ],
      ),
    ),
  );
}

/// Connected sources (settings.md §Sources section): the auto-organization
/// settings' one home — what the Sources page's door opens.
class SourcesSettingsPage extends StatelessWidget {
  const SourcesSettingsPage({super.key});

  @override
  Widget build(BuildContext context) => SettingsSubpage(
    title: 'Connected sources',
    stand:
        'How NoteLetter files what arrives from the services you have '
        'connected.',
    // The section draws nothing until a service is connected; the page says
    // so rather than stand empty.
    child: SourcesSection.shownFor(context.watch<CloudNotifier?>())
        ? const SourcesSection()
        : const KitDNone(
            'No service is connected. Connect one from Add a source.',
          ),
  );
}

/// Your account: the plan, who you are signed in as, and Sign out.
class AccountSettingsPage extends StatelessWidget {
  const AccountSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthNotifier>().user;
    final named = user?.displayName?.trim().isNotEmpty ?? false;
    final who = named ? user!.displayName! : (user?.email ?? '');
    return SettingsSubpage(
      title: 'Account',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KitRowList(
            rows: [
              const _PlanRow(),
              KitSettingRow(
                icon: Icons.person_outline,
                leading: KitAvatarPlate(KitAvatarPlate.initialsOf(who)),
                title: named ? user!.displayName! : 'Your account',
                description: user?.email,
              ),
            ],
          ),
          const SizedBox(height: 28),
          KitSetListGroup(
            rows: [
              KitSetListRow(
                key: SettingsPage.rowKey('account-sign-out'),
                title: 'Sign out',
                danger: true,
                onTap: () => context.read<AuthNotifier>().signOut(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Settings → Generative AI (5.29.0, ADR-186, INV-34; settings.md §Generative
/// AI section) and its second row, Video reading (5.33.0, ADR-190, INV-36),
/// both read off the ONE app-wide [AiSettingsNotifier].
///
/// **Write before you move.** The switch draws what the subscription last
/// delivered, is held while `fn_ai_settings` PUT `{generativeAI}` is out, and
/// moves only when the stored value comes back; a refusal leaves it where it
/// was, with the server's sentence under the row (§14.2). Video reading is
/// the same over `{videoAI}` alone, and a press on the selected option sends
/// nothing.
///
/// **Unread / failed** (INV-24): no switch until the first snapshot, and a
/// failed subscription is a §14.1 block in the switch row's control cluster —
/// never a switch at a guessed position. Video reading draws no control then,
/// and no failure of its own: one subscription, one failure, said once.
class _GenerativeAISection extends StatelessWidget {
  final AiSettingsNotifier? ai;

  const _GenerativeAISection({required this.ai});

  @override
  Widget build(BuildContext context) {
    final ai = this.ai;
    final genAI = ai?.genAI ?? GenAI.loading;
    final video = ai?.videoAI ?? VideoAI.loading;
    return KitRowList(
      rows: [
        KitSettingRow(
          icon: KitSparkle.icon,
          title: 'Generative AI',
          description: SettingsPage.aiDescription,
          caption: genAI == GenAI.off ? SettingsPage.aiOffCaption : null,
          alignTop: false,
          wideControl: genAI == GenAI.failed,
          below: ai?.aiError == null ? null : KitFailureInline(ai!.aiError!),
          trailing: [
            if (genAI == GenAI.failed)
              KitFailureBlock(
                sentence: 'Your generative-AI setting could not be read.',
                detail: ai?.error ?? '',
                onRetry: ai?.start,
              )
            else if (ai != null && (genAI == GenAI.on || genAI == GenAI.off))
              KitSwitch(
                key: SettingsPage.aiSwitchKey,
                value: genAI == GenAI.on,
                tooltip: 'Generative AI',
                busy: ai.aiBusy,
                onChanged: ai.aiBusy ? null : (v) => ai.setGenerativeAI(v),
              ),
          ],
        ),
        KitSettingRow(
          icon: Icons.play_arrow_outlined,
          title: 'Video reading',
          description: SettingsPage.videoDescription,
          alignTop: false,
          // §6.8/§34 stacks under the copy below 768 (CLAUDE.md §Composition
          // deviations): beside it on a phone the description ran to a
          // two-word measure.
          wideControl: true,
          below: ai?.videoError == null
              ? null
              : KitFailureInline(ai!.videoError!),
          trailing: [
            if (ai != null &&
                (video == VideoAI.openai || video == VideoAI.claude))
              KitSlideSwitch<VideoAI>(
                key: SettingsPage.videoKey,
                label: 'Video reading',
                value: video,
                held: ai.videoBusy,
                options: const [
                  KitSlideOption(VideoAI.openai, 'OpenAI'),
                  KitSlideOption(VideoAI.claude, 'Claude'),
                ],
                onChanged: (v) => ai.setVideoAI(v),
              ),
          ],
        ),
      ],
    );
  }
}

/// The Plan row (4.79.0, ADR-113, INV-28 — `screens/settings.md` §Plan row).
///
/// Three rules, each of which is a way to get this wrong:
///
///  * **Every figure comes from `fn_plan_status`.** This client already
///    shipped one fabricated figure (F-00); a count of the documents
///    subscription is a number nothing checked, and §12 is explicit that a
///    notice is measured, not decorative.
///  * **Unread is not zero** (ADR-109). Until the endpoint answers, the title
///    is `Plan` and there are NO figures — never `0 of 100`.
///  * **A failed read is a §14.1 failure block in the control cluster**, never
///    zeros (INV-24). The sentence is ours, the detail is the server's.
///
/// It refetches on [PlanLimitSignal] — a refusal anywhere in the app means the
/// figures here are stale — and never learns a number from the refusal itself.
class _PlanRow extends StatefulWidget {
  const _PlanRow();

  @override
  State<_PlanRow> createState() => _PlanRowState();
}

class _PlanRowState extends State<_PlanRow> {
  Map<String, dynamic>? _status;
  ApiException? _err;
  StreamSubscription<void>? _sub;

  @override
  void initState() {
    super.initState();
    _load();
    _sub = PlanLimitSignal.stream.listen((_) => _load());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    // Write before move: the request is awaited, and only then does state
    // change. Clearing `_status` first would blank a row that is still correct
    // every time a refusal arrived.
    try {
      final s = await Api.instance.getPlanStatus();
      if (!mounted) return;
      setState(() {
        _status = s;
        _err = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _err = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = planSummary(_status);
    final err = _err;
    return KitSettingRow(
      icon: Icons.menu_book_outlined,
      title: summary.title,
      description: summary.description,
      trailing: [
        if (err != null)
          KitFailureBlock(
            sentence: 'Your plan could not be read.',
            detail: err.message,
            requestId: err.requestId,
            onRetry: _load,
          ),
      ],
      wideControl: err != null,
      // §12 under the row, across the row's full width (web
      // `.set-row-notice`): the condition the backend measured, with ONE
      // action. There is no checkout, so the honest action is the support
      // thread (§13). No dismiss — the notice leaves when the endpoint says
      // the condition ended.
      notice: summary.notice == null
          ? null
          : KitNotice(
              // The glyph is the pattern's own (kit_notice.dart).
              text: summary.notice!,
              actionLabel: 'Ask about upgrading',
              onAction: () => KitNav.open(context, '/support'),
            ),
    );
  }
}
