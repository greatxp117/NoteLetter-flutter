/// The one host for a stored daily letter body — the Letters reader and the
/// letter-settings preview both render through it (4.98.0, ADR-131: "the same
/// host, not a second renderer"; a preview drawn any other way is a third look
/// for one object, ADR-087). Web `pages/letters/LetterHost.jsx`.
///
/// A body carrying `data-nl-letterhead` is the complete letter and is hosted
/// BARE on its own paper; framing it would draw the app's masthead above the
/// letter's own. A frame-less body written before 4.50.0 sits in the §11
/// sheet. The body is the backend's own deterministic render and is NOT
/// re-sanitised, rewritten, re-quoted, truncated or re-themed here.
library;

import 'package:flutter/widgets.dart';

import '../../models/newsletter.dart';
import '../../widgets/kit/kit.dart';

class LetterHost extends StatelessWidget {
  final Newsletter letter;

  /// A key for each passage heading of a letterheaded letter, where the
  /// drawn letter says it sits — what a reader's *Passages* Contents follows
  /// (direction D, screens/letters.md §Composition *A letter*).
  final Key Function(int i)? headKey;

  /// False in a D column: the frame-less sheet takes the column's width.
  final bool inset;

  const LetterHost(this.letter, {super.key, this.headKey, this.inset = true});

  @override
  Widget build(BuildContext context) {
    final n = letter;
    if (n.hasLetterhead) return KitLetterPaper(n.htmlBody, headKey: headKey);
    // Its lede, its passages and what became of it are said beside it, by the
    // page or the preview that hosts it.
    return KitLetterSheet(
      title: 'A Letter.',
      marker: n.subject,
      inset: inset,
      children: [KitLetterBody(n.htmlBody)],
    );
  }
}
