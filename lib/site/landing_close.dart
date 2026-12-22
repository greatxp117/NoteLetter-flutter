// The end of the page (ADR-313; web `pages/landing/Close.jsx` and the footer):
// the film's whole line, out of the fog, standing on the footer as on a shelf.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state/theme_notifier.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/tokens.dart';
import '../widgets/kit/kit_d_covers.dart' show KitCover;
import '../widgets/kit/kit_lift.dart';
import '../widgets/kit/kit_shell.dart' show KitQuill, KitWordmark;
import 'depth_score.dart';
import 'landing_copy.dart';
import 'landing_parts.dart';

/// The covers on the shelf: pictures, not links, so none of them is a control.
final _row = [
  for (final o in [...depthSources, ...depthPile])
    if (!const {'fwd', 'link', 'cal', 'mail2'}.contains(o.id)) o,
];

class LandingShelf extends StatelessWidget {
  final Lt lt;
  const LandingShelf({super.key, required this.lt});

  /// Books of different heights (`.cl-cv:nth-child`).
  double _w(int i) {
    final n = i + 1;
    if (n % 5 == 0) return lt.vw(88, 8.6, 152);
    if (n % 4 == 2) return lt.vw(112, 11.3, 200);
    if (n % 3 == 1) return lt.vw(94, 9.3, 164);
    return lt.vw(104, 10.4, 184);
  }

  @override
  Widget build(BuildContext context) {
    final dark = lt.t.isDark, ws = [for (var i = 0; i < _row.length; i++) _w(i)];
    final total = ws.fold(0.0, (a, w) => a + w - 6), high = ws.reduce((a, b) => a > b ? a : b) * 10 / 7;
    var x = (lt.w - total) / 2;
    return ExcludeSemantics(
      child: SizedBox(
        // a cover's rounded foot is under the shelf's edge, so it stands square on it
        height: high + 20 - 5,
        child: ClipRect(
          child: Stack(clipBehavior: Clip.none, children: [
            for (final (i, o) in _row.indexed)
              () {
                final w = ws[i], left = x;
                x += w - 6;
                return Positioned(
                  left: left,
                  bottom: -5,
                  width: w,
                  height: w * 10 / 7,
                  child: DecoratedBox(
                    decoration: BoxDecoration(boxShadow: [BoxShadow(color: AppColors.coverInk800.withValues(alpha: .5), offset: const Offset(-10, 0), blurRadius: 18, spreadRadius: -12)]),
                    child: KitCover(doc: landingDocOf(o), shelf: landingShelf(o.s, dark: dark)),
                  ),
                );
              }(),
          ]),
        ),
      ),
    );
  }
}

/// The plum band, the same in both themes.
class LandingFooter extends StatelessWidget {
  final Lt lt;
  final ValueChanged<LandingPart> onLink;
  final VoidCallback onSignUp;
  const LandingFooter({super.key, required this.lt, required this.onLink, required this.onSignUp});

  @override
  Widget build(BuildContext context) {
    final t = lt.t, paper = t.chromeFg, narrow = lt.w <= 720;
    Widget link(String s, VoidCallback onTap) => LandingTap(
          link: true,
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(s, style: lt.sans(14, paper, height: 1.4))),
        );
    final brand = Row(mainAxisSize: MainAxisSize.min, children: [
      KitQuill(size: 24, color: paper),
      const SizedBox(width: 10),
      KitWordmark(fontSize: narrow ? 15 : 17, color: paper, tracking: .11, opsz: 24),
    ]);
    final links = Wrap(spacing: 26, runSpacing: 8, children: [
      for (final (s, p) in LandingCopy.nav) link(s, () => onLink(p)),
      link(LandingCopy.start, onSignUp),
      // The one link to /signin — the addressable page; a page nothing links
      // to is a page nobody reaches.
      link(LandingCopy.signIn, () => context.go('/signin')),
    ]);
    final meta = lt.mono(11.5, .06, t.chromeControl, height: 1.6, w: FontWeight.w400);
    return KitLiftChrome(
      child: Container(
        color: t.chrome,
        padding: EdgeInsets.fromLTRB(lt.gut, 56, lt.gut, 28 + MediaQuery.paddingOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (narrow) ...[
            Align(alignment: Alignment.centerLeft, child: brand),
            const SizedBox(height: 20),
            links,
          ] else
            Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 40, runSpacing: 20, children: [brand, links]),
          const SizedBox(height: 44),
          Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 40, runSpacing: 20, children: [
            Text('© ${DateTime.now().year} NoteLetter', style: meta),
            LandingTap(
              link: true,
              onTap: () => launchUrl(Uri.parse('https://noteletter.com/privacy'), mode: LaunchMode.externalApplication),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(LandingCopy.privacy, style: meta.copyWith(decoration: TextDecoration.underline, decorationColor: t.chromeControl)),
              ),
            ),
            const _ThemeToggle(),
          ]),
        ]),
      ),
    );
  }
}

/// `.mk-theme` — the visitor's choice is the app's own, carried into the
/// library after they sign in.
class _ThemeToggle extends StatelessWidget {
  const _ThemeToggle();

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final theme = context.watch<ThemeNotifier>();
    Widget b(IconData icon, String label, bool on, ThemeMode mode) => Semantics(
          button: true,
          selected: on,
          label: label,
          child: GestureDetector(
            onTap: () => theme.setMode(mode),
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 34,
              height: 30,
              decoration: BoxDecoration(color: on ? t.surfaceSunken : null, borderRadius: AppRadius.pillR(30)),
              child: Icon(icon, size: 16, color: on ? t.fg : t.fgMuted),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: t.surface, border: Border.all(color: t.border), borderRadius: AppRadius.pillR(38)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        b(Icons.light_mode_outlined, 'Light', !t.isDark, ThemeMode.light),
        const SizedBox(width: 2),
        b(Icons.dark_mode_outlined, 'Dark', t.isDark, ThemeMode.dark),
      ]),
    );
  }
}
