// Every sentence of the landing under the film (ADR-313), in one place, because
// its copy is to be reworked (Xavier 2026-12-22). The words are web's own:
// `test/contract/landing_test.dart` looks each string here up in web's landing
// sources, so a line changed on one client and not the other fails. What the
// pinned scene says of each source, and what can be asked of them, is the
// score's (`day_score.dart`, held to web's by `day_score_test.dart`).

/// Where a link lands.
enum LandingPart { reads, finds, letter, year }

/// A line said in two, the second in the accent's italic.
typedef Two = (String, String);

abstract final class LandingCopy {
  static const headline = 'Your notes deserve to be re-read.';
  static const start = 'Start your library';
  static const signIn = 'Sign in';
  static const nav = <(String, LandingPart)>[
    ('What it reads', LandingPart.reads),
    ('How it finds', LandingPart.finds),
    ('The letter', LandingPart.letter),
    ('Study', LandingPart.year),
  ];

  // ── the sentence, and the four parts of the page ──
  static const thesis = 'NoteLetter reads everything you save, and sends the best of it';
  static const thesisEnd = 'back to you.';
  static const parts = <(String, String, String, LandingPart)>[
    ('2:15 PM', 'An afternoon', 'You save things. Each is read the way it was made.', LandingPart.reads),
    ('11:40 PM', 'A night', 'You half remember one. You find it by what it meant.', LandingPart.finds),
    ('6:30 AM', 'A morning', 'Four passages come back to you in a letter.', LandingPart.letter),
    ('Day 155', 'A year', 'What you know by heart waits longer each time.', LandingPart.year),
  ];

  // ── an afternoon and a night ──
  static const afternoon = 'An afternoon';
  static const filing = ('Then it all', 'puts itself away.');
  static const filingText =
      'Every source lands on a shelf that fits it. When none of yours does, a new one is made, as Kitchen was. You can move anything.';
  static const fresh = 'new';
  static const reading = 'What is being read';
  static const night = 'A night';
  static const nightHead = ('You half remember', 'something.');
  static const nightText =
      'Ask in your own words. NoteLetter looks for what you mean, so the answer needn’t share a word with the question.';

  // the five pages: what was saved, and what was read
  static const podcast = [
    ('11:52', 'People wait until they feel ready to work.'),
    ('11:58', 'They think the feeling comes first.'),
    ('12:05', 'Motivation follows action. Start for two minutes and it usually shows up.'),
    ('12:14', 'If it doesn’t, you still did two minutes.'),
    ('12:19', 'That is two more than yesterday.'),
  ];
  static const podcastEnd = '38:20';
  static const note = ['Quiz yourself,', 'don’t reread', 'Space it out: 25', '[?min]', 'then a walk.'];
  static const noteFoot = 'One word marked for you to check';
  static const shotTime = '9:41';
  static const shotTitle = 'Plan the Week on Sunday';
  static const shotBy = '6 min read';
  static const shotCut = 'Most weeks are lost on Monday morning, in the hour spent';
  static const article = [
    'Most weeks are lost on Monday morning, in the hour spent deciding what the week is for.',
    'Decide it on Sunday, on paper, in ten minutes. Three things, each with a day beside it.',
    'Then do the same thing small. Plan tomorrow before you close today. The first hour is then a decision already made.',
  ];
  static const articleFoot = 'Original kept: Screenshot, Oct 3';
  static const storyTitle = 'The Ramen That Got Me Through Finals';
  static const story = [
    'It was the winter of my second year, and the radiator had opinions. My roommate owned one pot. I owned a spoon. Neither of us had slept since the Tuesday.',
    'People ask what I remember about that term, and I always say the same thing: the smell of scallions at two in the morning, and the sound of somebody else’s printer.',
    'My grandmother never made ramen. She made soup, which is where this story really begins, in a kitchen the size of a',
  ];
  static const recipeTitle = 'Finals Ramen';
  static const recipeFacts = 'Serves 1 · 12 minutes';
  static const recipeHas = ['1 packet noodles', '1 egg', '2 scallions', '1 tbsp miso'];
  static const recipeSteps = [
    'Boil the egg for seven minutes. Cool it, then peel.',
    'Cook the noodles. Keep a cup of the water.',
    'Stir the miso into that water, off the heat.',
    'Noodles, broth, egg, scallions.',
  ];
  static const clip = ('25 ON', '5 OFF');
  static const clipCap = 'study with me, day 12';
  static const reel = [
    ('0:03', 'Said', 'Put the phone in another room. Not face down. Another room.'),
    ('0:11', 'On screen', '25 on, 5 off'),
    ('0:14', 'Said', 'Four of those and you’re done for the night.'),
    ('', 'Caption', 'study with me, day 12'),
  ];

  // ── a morning ──
  static const morning = 'A morning';
  static const morningHead = ('Four of them', 'come back.');
  static const morningText =
      'At the hour you choose, a letter arrives. It is made of passages you kept, gathered around one idea, and short enough to finish.';
  static const folio = 'Vol. I · No. 31 · Monday · 4 passages';
  static const letterTitle = 'Little and Often';
  static const letterWhy = (
    'Chosen for a reason you gave.',
    '“Get through Psych 101 without cramming.” Every passage is scored against the sentence you write.',
  );
  static const librarian = 'A note from your librarian';
  static const librarianText =
      'Four things you kept this term agree on one point: a little, often, beats a lot, late. The slides say why. The podcast says how to begin.';
  static const letterEnd = 'That is the whole letter.';
  static const letter = <LetterPart>[
    LetterPart('The first day', 'pptx', 'psy', 'Week 6 · Memory', 'slide 9',
        'Most of a lecture is gone within a week, unless it is reviewed. The steepest part of the drop is the first day, which is also when a review costs the least.',
        ('Your own source, word for word.', 'A model writes the titles and the note at the top. It never touches a passage.')),
    LetterPart('The filing', 'pdf', 'stu', 'Intro to Psychology', 'p. 214',
        'Sleep is when the day’s learning is filed away. An all-nighter skips the filing.',
        ('It won’t nag.', 'Once a passage has been in a letter it rests for a week, or as long as you say, and then comes back slowly.'),
        left: true),
    LetterPart('Two minutes', 'podcast', 'mot', 'The Focus Hour', '12:05',
        'Motivation follows action. Start for two minutes and it usually shows up. If it doesn’t, you still did two minutes.',
        ('This one was spoken.', 'Minute twelve of a podcast can sit beside a page of a textbook, because both were read.')),
    LetterPart('Decide tonight', 'article', 'tim', 'Plan the Week on Sunday', '¶ 4',
        'Plan tomorrow before you close today. The first hour is then a decision already made.',
        ('It stops.', 'You set the letter’s length in minutes. It fills to that, and there is no backlog behind it.'),
        left: true),
  ];

  // ── a year ──
  static const day = 'Day';
  static const year = 'A year';
  static const yearHead = ('Know it,', 'and it waits longer.');
  static const yearText =
      'For what you need by heart, there is Study. It asks your own passages back. Know one, and it returns in a day, then six, then fifteen, then thirty-eight. Miss it, and it is back tomorrow.';
  static const cardFrom = 'Textbook · Intro to Psychology · p. 212';
  static const cardAsk = 'What strengthens memory more than rereading does?';
  static const cardAnswer = 'Testing yourself.';
  static const showAnswer = 'Show answer';
  static const howWell = 'How well did you know it?';
  static const road = [(0.36, 'A week'), (0.59, 'A month'), (0.77, 'Three months'), (0.88, 'Six months'), (1.0, 'A year')];
  static const marks = [(7, 'A week'), (91, 'Three months'), (182, 'Six months'), (365, 'A year')];
  static const yearNew = 'New today. Say how well you knew it, and see when it comes back.';
  static const startOver = 'Start over';

  /// What the ruler says once it has been asked: how often, on which days
  /// (the last five), and when knowing it now would bring it back.
  static String asked(List<int> seen, int next) {
    final n = seen.length - 1, last = seen.sublist(1);
    final days = (last.length > 5 ? last.sublist(last.length - 5) : last).join(', ');
    return 'Asked $n ${n == 1 ? 'time' : 'times'}, on ${n > 1 ? 'days' : 'day'} $days. '
        'Know it now and it comes back ${next == 1 ? 'tomorrow' : 'in $next days'}.';
  }

  // ── the plain answers ──
  static const facts = <(String, String)>[
    ('What can I add?', 'Books, PDFs, Word documents, slide decks, articles, YouTube, podcasts, Instagram, TikTok, recordings, video files, photos, handwriting, and notes you write yourself.'),
    ('How does it get there?', 'Paste a link, drop a file, or connect Google Drive, Dropbox, OneDrive or Notion. A file that changes in a synced folder is updated in place, not added twice.'),
    ('What does the AI write?', 'Titles, summaries, answers and the notes in your letter. Never a passage: those are your sources’ own words. You can switch all of it off, and the letter still comes.'),
    ('Can I leave?', 'The file you added stays downloadable from its own page, and you can remove any source.'),
    ('What does it cost?', 'It is free to start. Past the free plan’s limits, everything you filed stays readable and searchable, and nothing is deleted to make you pay. The paid plan lifts the limits and can read your letter aloud.'),
    ('What do I have to do?', 'Read the letter. There is no queue to keep up with. Leave it for a month and it is still there, still choosing.'),
  ];

  // ── the close, and the footer ──
  static const close = ('Tomorrow morning,', 'something you forgot.');
  static const closeText = 'Free to start. Add one thing, choose an hour.';
  static const privacy = 'Privacy & Terms';
}

/// One section of the specimen letter, and what the margin says of it.
class LetterPart {
  final String t, type, s, src, at, q;
  final Two note;
  final bool left;
  const LetterPart(this.t, this.type, this.s, this.src, this.at, this.q, this.note, {this.left = false});
}
