import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../guide/guide.dart';
import '../../theme/app_colors.dart';
import '../../theme/tokens.dart';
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
/// Composed from the kit: the §15 Overlay sheet, a Section header (§3) per
/// group with its note, and setting rows — a type's led by its §33 Cover lead
/// in its Guide group's cloth, a special case by the sparkle plate. Its foot
/// is *Back to adding* and *Read the guide*.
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
      width: 640,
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
    final t = Tokens.of(context);
    // A type stands for itself here, not for a source: its cloth is its
    // Guide group's, as on the Guide's specimens (never a home shelf).
    Widget typeRow(GuideType r) => KitSettingRow(
          icon: Icons.description_outlined,
          leading: KitCoverLead(
            id: r.type,
            type: r.type,
            shelf: AppColors.shelfColor(g.clothOf(r.type), dark: t.isDark),
          ),
          title: r.name,
          description: r.reads,
        );
    Widget group(
      String title,
      String? note,
      List<Widget> rows, {
      bool first = false,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title, first: first),
        if (note != null) KitProcNote(note, padding: EdgeInsets.zero),
        if (rows.isNotEmpty) ...[
          const SizedBox(height: 10),
          KitRowList(rows: rows),
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          group(
            'Paste a link',
            'Type is detected automatically — one field for all of these.',
            [for (final r in g.types.where((r) => r.via == 'link')) typeRow(r)],
            first: true,
          ),
          group(
            'Upload a file',
            'Drop it in, or pick from your device. Up to 100 MB — 2 GB for '
                'video.',
            [for (final r in g.types.where((r) => r.via == 'file')) typeRow(r)],
          ),
          group(
            'Connect a service',
            'Import and keep in sync from your cloud: Google Drive, '
                'OneDrive, Notion and Dropbox.',
            const [],
          ),
          group('Smart handling', null, [
            for (final c in g.cases.where((c) => c.brief))
              KitSettingRow(
                icon: Icons.auto_awesome_outlined,
                title: c.name,
                description: c.text,
              ),
          ]),
        ],
      ),
    );
  }
}
