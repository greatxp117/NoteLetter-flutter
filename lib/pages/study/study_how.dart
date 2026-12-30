/// How Deep Study Works (5.45.0, `spec/screens/study.md` §How Deep Study
/// Works; web `pages/study/StudyHow.jsx`), built on Xavier's ruling of
/// 2026-11-01 and reached from Study only: the programs masthead's link and the
/// empty state's button, never onboarding.
///
/// The D frame with **no sheet**: one reading column at most 820 wide
/// (`.dp-how .d-main`). Every sentence is a claim about the backend
/// (`functions/area_study.py`) and is the spec's, verbatim — the prototype's
/// copy was corrected wherever it was false (ten documents, not fifty; a
/// session, not a letter; sessions on the days the reader chose; counts, not a
/// duration; email is a switch; a missed day makes nothing wait). The
/// references are citations, kept as written, and open in the system browser.
library;

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher_string.dart';

import '../../widgets/kit/kit.dart';

/// The four steps of a program — the spec's strings, each checked against the
/// build.
const studyHowSteps = <(String, String)>[
  (
    'You choose the documents',
    'Up to ten finished documents on one subject, in the order you want to '
    'learn them. Sessions work through the first before moving on, and only '
    'cover a reading as far as you’ve read.',
  ),
  (
    'A session comes on the days you choose',
    'Daily, on weekdays, or once a week. Each one has a few new passages plus '
    'the ones that are due. If there’s nothing new and nothing due, you don’t '
    'get one. You set the limit, and anything left over comes first next '
    'time.',
  ),
  (
    'It arrives as its own session',
    'It’s separate from your daily letter and has its own delivery time. '
    'You’ll find it here, and in your inbox unless you turn that off. The '
    'email has only the questions, because you grade your answers here.',
  ),
  (
    'Your grade sets the next date',
    'Again, Hard, Good, or Easy. You’ll see the next date as soon as you '
    'answer.',
  ),
];

/// The further reading, verbatim from the prototype (`ST_REFS`).
const studyHowRefs = <KitStudyRef>[
  KitStudyRef(
    authors: 'Cepeda, Pashler, Vul, Wixted & Rohrer',
    year: '2006',
    title: 'Distributed practice in verbal recall tasks: a review and '
        'quantitative synthesis',
    where: 'Psychological Bulletin',
    href: 'https://doi.org/10.1037/0033-2909.132.3.354',
    note: 'A review of spacing studies. The same study time works better spread '
        'out than in one sitting.',
  ),
  KitStudyRef(
    authors: 'Roediger & Karpicke',
    year: '2006',
    title: 'Test-enhanced learning: taking memory tests improves long-term '
        'retention',
    where: 'Psychological Science',
    href: 'https://doi.org/10.1111/j.1467-9280.2006.01693.x',
    note: 'Being asked a question does more for later recall than reading '
        'the same material again.',
  ),
  KitStudyRef(
    authors: 'Dunlosky, Rawson, Marsh, Nathan & Willingham',
    year: '2013',
    title: 'Improving students’ learning with effective learning techniques',
    where: 'Psychological Science in the Public Interest',
    href: 'https://doi.org/10.1177/1529100612453266',
    note: 'A survey of ten study techniques. Practice testing and spacing were '
        'rated the two most useful. Rereading and highlighting were not.',
  ),
];

const studyHowOverviews = <(String, String)>[
  ('spaced repetition', 'https://en.wikipedia.org/wiki/Spaced_repetition'),
  ('the testing effect', 'https://en.wikipedia.org/wiki/Testing_effect'),
];

class StudyHowPage extends StatelessWidget {
  /// Where a citation goes: the system browser (injectable for tests).
  final void Function(String href)? openLink;

  const StudyHowPage({super.key, this.openLink});

  static void _external(String href) =>
      launchUrlString(href, mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    void back() => KitNav.back(context, '/study');
    return KitDPage(
      back: KitDBackControl('Study programs', onTap: back),
      folio: 'Deep study · How it works',
      title: 'How Deep Study Works',
      stand:
          'Your letter covers your whole library. A study program does the '
          'opposite: it sticks to one subject and keeps asking until you know '
          'it.',
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const KitStudyProse([
                'Reading something once doesn’t mean you’ll remember it. Two '
                    'habits help, and there’s decades of evidence for both: '
                    'being *asked* instead of rereading, and being asked '
                    '*again later* instead of twice in one sitting.',
                'A study program does both for you, using documents from your '
                'library.',
              ]),
              const KitFormSection(
                eyebrow: 'The two techniques',
                children: [
                  KitStudyMoves([
                    KitStudyMove(
                      'I',
                      'Retrieval practice',
                      'You answer before you see the answer. The effort of '
                      'remembering is what makes it easier next time, so the '
                      'answer stays hidden until you ask for it. On reviews, '
                      'so does the excerpt.',
                      icon: Icons.chat_bubble_outline,
                    ),
                    KitStudyMove(
                      'II',
                      'Spaced repetition',
                      'If you answered well, you’ll see a passage again '
                      'later. If you missed it, you’ll see it sooner. The gap '
                      'grows each time you get it right, so a long list stays '
                      'manageable.',
                      icon: Icons.calendar_today_outlined,
                    ),
                  ]),
                  KitFineNote(
                    'These ideas aren’t ours. Here’s the research behind '
                    'them.',
                    top: 0,
                  ),
                ],
              ),
              KitFormSection(
                eyebrow: 'What a program does with them',
                children: [
                  const SizedBox(height: 6),
                  KitRowList(rows: [
                    for (final (i, s) in studyHowSteps.indexed)
                      KitFormRow(
                        number: '${i + 1}',
                        title: s.$1,
                        plain: true,
                        subtitle: s.$2,
                      ),
                  ]),
                ],
              ),
              const KitFormSection(
                eyebrow: 'What it doesn’t do',
                lede:
                    'There’s no score, retention percentage, streak, or '
                    'timer. The only numbers are real counts: how many '
                    'passages you’ve started, when each is due, and how many '
                    'were left over from a session. Missing a day doesn’t '
                    'count against you. Anything you didn’t grade stays due.',
              ),
              KitFormSection(
                eyebrow: 'Further reading',
                children: [
                  KitStudyRefs(
                    refs: studyHowRefs,
                    overviews: studyHowOverviews,
                    onOpen: openLink ?? _external,
                  ),
                ],
              ),
              KitFormFoot(
                leading: [
                  KitButton.primary(
                    'New program',
                    icon: Icons.add,
                    onPressed: () => KitNav.open(context, '/study/new'),
                  ),
                  KitButton.ghost('Back to programs', onPressed: back),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
