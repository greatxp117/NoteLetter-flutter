// Every sentence of the landing (ADR-317), in one place, because its copy is to
// be reworked (Xavier 2026-12-22). The words are web's own, and web's are all
// here: `test/contract/landing_test.dart` looks each up in the other, both ways,
// so a line changed on one client and not the other fails. The sample library,
// the answers and the letter are `landing_library.dart`. What ends in `More` is
// said where a part's one window has room for it, which a phone's has not.
import 'bands.dart';

/// A part of the page with a name in the menu, and its band.
typedef LandingPart = ({String name, Band band});

abstract final class LandingCopy {
  static const start = 'Get started';
  static const signIn = 'Sign in';

  /// In the page's order.
  static const parts = <LandingPart>[
    (name: 'What it reads', band: Band.mint),
    (name: 'Asking', band: Band.cobalt),
    (name: 'The letter', band: Band.coral),
    (name: 'Study', band: Band.plum),
    (name: 'Questions', band: Band.ice),
  ];
  static const partsLabel = 'The parts of this page';
  static const partsMore = ', the parts of this page';
  static const toTop = 'NoteLetter, to the top';

  // ── the film ──
  static const film =
      'The film shows saved books, videos and notes piling up unread. NoteLetter reads them, sorts them by meaning, finds the answer to a question and sends them back in a letter.';
  static const pause = 'Pause the film', play = 'Play the film', again = 'Play the film again';
  static const position = 'Film position';

  // ── the headline ──
  static const headline = 'Bring your notes back to life.';
  static const headlineLede =
      'They deserve to be reread. NoteLetter reads the books, videos, podcasts and notes you keep, finds the right words when you ask, and sends you a letter of them at the hour you choose.';
  static const from = 'From Notion, Google Drive, Dropbox, OneDrive or your own files.';

  // ── what it reads ──
  static const reads = 'It reads everything you give it.';
  static const readsLede = 'Paste a link, drop in a file, or connect Google Drive, Dropbox, OneDrive or Notion.';
  static const readsMore = 'Each kind of thing gets its own kind of reading, and then a shelf.';

  // ── asking ──
  static const ask = 'Ask the way you’d ask a friend.';
  static const askMore = 'You don’t need the title, the author or the exact words.';
  static const askLede = 'NoteLetter goes by meaning. Try one on this sample library.';
  static const askSamples = 'Sample questions';
  static const askSaid = 'You said “';
  static const askWhy = '.” None of these do. NoteLetter went by what they mean.';
  static const askWhyMore = 'If you’d like a written answer, Ask gives you one, and checks every quotation in it word for word against your sources.';

  // ── the letter ──
  static const letter = 'Then it writes to you.';
  static const letterSample = 'A sample letter';
  static const letterFacts = <(String, String)>[
    ('At the hour you choose', 'A letter arrives with a few passages from your own library. This one is a sample.'),
    ('For a reason you give', 'Write one sentence, like “I want to draw again.” Every passage is weighed against it.'),
    ('In the original words', 'AI writes the title and the short notes. The passages are quoted exactly.'),
    ('Without repeating itself', 'Once a passage has been in a letter, it rests for a week, or as long as you like.'),
  ];

  // ── study ──
  static const study = 'Each time you know it, it waits longer.';
  static const studyLede =
      'For the things you want to know by heart, start a study program. NoteLetter asks a passage back to you. Get it right and the next wait is longer. Miss it and it comes back sooner.';
  static const day = 'Day';
  static const days = 'Days a passage comes back if you know it each time';

  // ── questions ──
  static const questions = 'Good questions';
  static const answers = <(String, String)>[
    ('Do I have to organize anything?', 'No. Every source goes on a shelf that fits, and if you don’t have one yet, NoteLetter makes it. You can move anything.'),
    ('What does the AI write?', 'Titles, summaries, answers and the notes in your letter. The passages are always your sources’ own words, and answers quote them exactly.'),
    ('Can I turn the AI off?', 'Yes. Search, shelves and the letter keep working. You won’t see anything a model wrote.'),
    ('What does it cost?', 'It’s free to start. If you reach the free plan’s limits, you can still read and search everything you’ve saved, and none of it is deleted.'),
    ('What if I fall behind?', 'There’s nothing to fall behind on. Skip a month and no backlog builds up. The next letter is just the next letter.'),
    ('Is my library mine?', 'Yes. You can download the original of any file you added, and remove any source whenever you want.'),
  ];

  // ── the close, and the foot ──
  static const close = ['Give it', 'something', 'to read.'];
  static const closeLede = 'Start with whatever you’ve been meaning to get back to.';
  static const backToTop = 'NoteLetter, back to the top';
  static const privacy = 'Privacy & Terms';
}
