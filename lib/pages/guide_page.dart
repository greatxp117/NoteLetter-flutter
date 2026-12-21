/// The Guide (`spec/screens/guide.md`, UI-only at 5.118.1; web
/// `pages/GuideView.jsx`): what can be added, what NoteLetter does with it,
/// and how it decides what comes back. A rail destination (the rail's foot,
/// the drawer's) and *What can I add?*'s *Read the guide*.
///
/// The D frame with a Contents sheet (§29), each section under §29's
/// numbered head. Every word is `guide.json`'s ([Guide]); nothing is read
/// from the backend, so the page has one state. A type is drawn as §33's
/// specimen in its group's cloth; a special case leads with its Cover lead.
library;

import 'package:flutter/widgets.dart';

import '../guide/guide.dart';
import '../widgets/kit/kit.dart';

class GuidePage extends StatefulWidget {
  /// The section to open at (`/guide?at={id}`): Search's *Go to* names a
  /// section or one of its entries (screens/search.md §Go to).
  final String? at;

  const GuidePage({super.key, this.at});

  /// The sections, in `guide.json`'s order (`test/contract/guide_test.dart`
  /// holds the two equal); their labels are the file's.
  static const sectionIds = [
    'brief',
    'types',
    'ways',
    'cases',
    'algorithm',
    'trouble',
    'ai',
  ];

  static const contentsKey = Key('guide-contents');

  @override
  State<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends State<GuidePage> {
  final KitSections _sec = KitSections(GuidePage.sectionIds);
  bool _arrived = false;

  /// Jumps to [GuidePage.at] once the guide is drawn: it loads from an asset,
  /// so its heads exist a frame or two after the page does.
  void _arrive() {
    final at = widget.at;
    if (_arrived || at == null || !GuidePage.sectionIds.contains(at)) return;
    _arrived = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sec.jump(at);
    });
  }

  @override
  void dispose() {
    _sec.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      GuideBuilder(builder: (context, g) => _page(context, g));

  Widget _page(BuildContext context, Guide g) {
    _arrive();
    final items = [for (final s in g.sections) KitContentsItem(s.id, s.label)];
    final label = {for (final s in g.sections) s.id: s.label};
    Widget head(String id) => KitSecHead(
      key: _sec.keyOf(id),
      n: GuidePage.sectionIds.indexOf(id),
      title: label[id] ?? id,
    );
    List<KitGuideRow> ruled(List<GuideEntry> rows) => [
      for (final r in rows)
        KitGuideRow(
          name: r.name,
          text: r.text,
          formula: r.formula,
          link: r.link == 'study-how'
              ? (
                  'How Deep Study Works',
                  () => KitNav.open(context, '/study/how-it-works'),
                )
              : null,
        ),
    ];

    return KitDPage(
      folio: g.folio,
      title: g.title,
      stand: g.stand,
      sections: _sec,
      sheet: KitDSheet(
        label: 'The guide',
        foldOnPick: true,
        peek: KitSecPeek(items: items, sections: _sec),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const KitDLabel('Contents', first: true),
            KitContents(
              key: GuidePage.contentsKey,
              items: items,
              sections: _sec,
            ),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          head('brief'),
          KitGuideProse(g.lede),
          KitGuideSteps([for (final s in g.steps) (s.title, s.text)]),
          head('types'),
          for (final (i, grp) in g.groups.indexed)
            if (g.types.any((t) => t.group == grp.id)) ...[
              KitGuideGroup(grp.label, first: i == 0),
              KitGuideSpecimens(
                children: [
                  for (final t in g.types.where((t) => t.group == grp.id))
                    KitGuideSpecimen(
                      type: t.type,
                      name: t.name,
                      adds: t.adds,
                      reads: t.reads,
                      cloth: kGuideGroupCloth[grp.id] ?? 'brick-500',
                    ),
                ],
              ),
            ],
          head('ways'),
          KitGuideList(rows: ruled(g.ways)),
          head('cases'),
          KitGuideList(
            rows: [
              for (final c in g.cases)
                KitGuideRow(
                  name: c.name,
                  text: c.text,
                  leadType: c.type,
                  leadCloth: c.type == null ? null : g.clothOf(c.type!),
                ),
            ],
          ),
          head('algorithm'),
          KitGuideList(rows: ruled(g.algorithm)),
          head('trouble'),
          KitGuideList(rows: ruled(g.trouble)),
          head('ai'),
          KitGuideProse(g.ai),
        ],
      ),
    );
  }
}
