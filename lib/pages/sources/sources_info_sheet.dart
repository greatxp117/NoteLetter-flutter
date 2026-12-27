import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../guide/guide.dart';
import '../../widgets/kit/kit.dart';

/// **What can I add?** — the reference sheet the Sources add panel's section
/// header opens (`screens/sources.md` §Composition body 1: "The section header
/// carries a trailing 'What can I add?' link"; web `SourcesInfoSheet.jsx`).
///
/// Purely informational — no endpoint, no write. Its words are the Guide's
/// (`guide.json`, a byte copy of `NoteLetter-contracts/spec/guide.json`, each
/// entry citing the rule it restates — `screens/guide.md` §The info sheet), so
/// this sheet and the Guide cannot disagree. Until 5.118.1 it kept its own
/// copy, which had drifted: no Books row at all, Instagram read from its
/// caption, a video keeping no pictures.
///
/// Composed from the kit: the §15 Overlay sheet, a [KitSiSection] for each way
/// in — a kind of source led by its §33 Cover lead in its Guide group's cloth,
/// the services by their marks — and *Smart handling* on the soft accent. Its
/// foot is *Back to adding* and *Read the guide*.
class SourcesInfoSheet {
  SourcesInfoSheet._();

  /// [beforeGuide]: what *Read the guide* closes besides this sheet before it
  /// goes to `/guide` — quick add, which this sheet opens over. Add a source
  /// is a page, so it passes nothing.
  static Future<void> show(BuildContext context, {VoidCallback? beforeGuide}) {
    final router = GoRouter.maybeOf(context);
    return KitOverlaySheet.show(
      context,
      icon: Icons.auto_awesome_outlined,
      title: 'What can I add?',
      subtitle: 'Every kind of source NoteLetter reads, and the clever bits.',
      width: 560,
      heightFactor: 0.86,
      foot: Builder(
        builder: (ctx) => KitSiFoot(
          onBack: () => Navigator.of(ctx).pop(),
          onGuide: router == null
              ? null
              : () {
                  Navigator.of(ctx).pop();
                  beforeGuide?.call();
                  router.go('/guide');
                },
        ),
      ),
      builder: (_) => GuideBuilder(builder: (context, g) => _Body(g)),
    );
  }
}

class _Body extends StatelessWidget {
  final Guide g;
  const _Body(this.g);

  @override
  Widget build(BuildContext context) {
    // A type stands for itself here, not for a source: its cloth is its
    // Guide group's, as on the Guide's specimens (never a home shelf).
    List<Widget> kinds(String via) => [
          for (final r in g.types.where((r) => r.via == via))
            KitSettingRow(
              face: KitSettingFace.kind,
              icon: Icons.description_outlined,
              leading: KitCoverLead(
                id: r.type,
                type: r.type,
                shelf: g.clothOf(r.type),
              ),
              title: r.name,
              description: r.reads,
            ),
        ];

    return KitSiBody(
      children: [
        KitSiSection(
          icon: Icons.link,
          title: 'Paste a link',
          note: 'Type is detected automatically — one field for all of these.',
          rows: kinds('link'),
        ),
        KitSiSection(
          icon: KitUploadGlyph.icon,
          title: 'Upload a file',
          note: 'Drop it in, or pick from your device. Up to 100 MB — 2 GB for '
              'video.',
          rows: kinds('file'),
        ),
        const KitSiSection(
          icon: Icons.layers_outlined,
          title: 'Connect a service',
          note: 'Import and keep in sync from your cloud.',
          child: KitSiConnectors([
            ('google_drive', 'Google Drive'),
            ('onedrive', 'OneDrive'),
            ('notion', 'Notion'),
            ('dropbox', 'Dropbox'),
          ]),
        ),
        KitSiSpecial(
          'Smart handling',
          rows: [
            for (final c in g.cases.where((c) => c.brief))
              KitSettingRow(
                face: KitSettingFace.special,
                icon: Icons.auto_awesome_outlined,
                title: c.name,
                description: c.text,
              ),
          ],
        ),
      ],
    );
  }
}
