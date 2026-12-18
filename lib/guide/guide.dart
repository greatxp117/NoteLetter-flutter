/// The Guide's words (`spec/screens/guide.md`; web `src/guide.json`): every
/// one of them is in `assets/contract/guide.json`, a byte copy of
/// `NoteLetter-contracts/spec/guide.json` that every client embeds, and each
/// entry there cites the rule it restates (`test/contract/guide_test.dart`
/// holds the copy equal to the contract's). Read by the Guide page and by
/// *What can I add?*, so the two can never disagree.
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';

/// The cloth each Guide group draws its types in (web `GROUP_CLOTH`): a §6.2
/// shelf token, so it keeps its hue in both themes, as every cover does.
const kGuideGroupCloth = <String, String>{
  'reading': 'brick-500',
  'pictures': 'teal-500',
  'media': 'plum-500',
  'own': 'sage-500',
};

typedef GuideSection = ({String id, String label});
typedef GuideStep = ({String title, String text});
typedef GuideGroup = ({String id, String label});
typedef GuideType = ({
  String type,
  String group,
  String via,
  String name,
  String adds,
  String reads,
});
typedef GuideEntry = ({
  String name,
  String text,
  String? type,
  bool brief,
  String? formula,
  String? link,
});

class Guide {
  final String title;
  final String folio;
  final String stand;
  final List<GuideSection> sections;
  final List<String> lede;
  final List<GuideStep> steps;
  final List<GuideGroup> groups;
  final List<GuideType> types;
  final List<GuideEntry> ways;
  final List<GuideEntry> cases;
  final List<GuideEntry> algorithm;
  final List<GuideEntry> trouble;
  final List<String> ai;

  const Guide._({
    required this.title,
    required this.folio,
    required this.stand,
    required this.sections,
    required this.lede,
    required this.steps,
    required this.groups,
    required this.types,
    required this.ways,
    required this.cases,
    required this.algorithm,
    required this.trouble,
    required this.ai,
  });

  static const asset = 'assets/contract/guide.json';

  static Guide? _instance;

  /// The Guide once it has been read (null before the first [load]).
  static Guide? get instanceOrNull => _instance;

  /// Read once per run; the bundle answers within a frame.
  static Future<Guide> load() async {
    if (_instance != null) return _instance!;
    return _instance = fromJson(
      jsonDecode(await rootBundle.loadString(asset)) as Map<String, dynamic>,
    );
  }

  /// A test's Guide, built from the contract's file on disk ([fromJson]).
  @visibleForTesting
  static void prime(Guide g) => _instance = g;

  /// The type's cloth token (its group's).
  String clothOf(String type) {
    for (final t in types) {
      if (t.type == type) return kGuideGroupCloth[t.group] ?? 'brick-500';
    }
    return 'brick-500';
  }

  /// Exposed so the contract suite can build the Guide from the artifact on
  /// disk without a Flutter asset bundle.
  static Guide fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> list(Object? v) =>
        (v as List).cast<Map<String, dynamic>>();
    GuideEntry entry(Map<String, dynamic> e) => (
      name: e['name'] as String,
      text: e['text'] as String,
      type: e['type'] as String?,
      brief: e['brief'] as bool? ?? false,
      formula: e['formula'] as String?,
      link: e['link'] as String?,
    );
    final brief = j['brief'] as Map<String, dynamic>;
    return Guide._(
      title: j['title'] as String,
      folio: j['folio'] as String,
      stand: j['stand'] as String,
      sections: [
        for (final s in list(j['sections']))
          (id: s['id'] as String, label: s['label'] as String),
      ],
      lede: (brief['lede'] as List).cast<String>(),
      steps: [
        for (final s in list(brief['steps']))
          (title: s['title'] as String, text: s['text'] as String),
      ],
      groups: [
        for (final g in list(j['groups']))
          (id: g['id'] as String, label: g['label'] as String),
      ],
      types: [
        for (final t in list(j['types']))
          (
            type: t['type'] as String,
            group: t['group'] as String,
            via: t['via'] as String,
            name: t['name'] as String,
            adds: t['adds'] as String,
            reads: t['reads'] as String,
          ),
      ],
      ways: [for (final e in list(j['ways'])) entry(e)],
      cases: [for (final e in list(j['cases'])) entry(e)],
      algorithm: [for (final e in list(j['algorithm'])) entry(e)],
      trouble: [for (final e in list(j['trouble'])) entry(e)],
      ai: ((j['ai'] as Map<String, dynamic>)['paragraphs'] as List)
          .cast<String>(),
    );
  }
}

/// Draws [builder] with the Guide: at once when it has been read (main reads
/// it at launch), otherwise once the bundle answers — a frame, with nothing
/// drawn in it. The Guide has no data to wait for, refuse or find empty.
class GuideBuilder extends StatelessWidget {
  final Widget Function(BuildContext context, Guide guide) builder;
  const GuideBuilder({super.key, required this.builder});

  @override
  Widget build(BuildContext context) {
    final g = Guide.instanceOrNull;
    if (g != null) return builder(context, g);
    return FutureBuilder<Guide>(
      future: Guide.load(),
      builder: (context, s) =>
          s.hasData ? builder(context, s.data!) : const SizedBox.shrink(),
    );
  }
}
