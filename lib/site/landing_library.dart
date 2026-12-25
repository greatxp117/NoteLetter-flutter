// The landing's sample library (ADR-317): web's `pages/landing/library.js`, word
// for word (`test/contract/landing_test.dart`). The sources that stand on its
// shelf, what it says about reading each kind, three questions with what comes
// back, and a letter. All of it is illustrative, and no work, person or product
// in it is a real one. What it says NoteLetter does restates the Guide
// (contracts spec/guide.json), which cites the rule behind each sentence.
//
// A source is written once, so it is the same object wherever it stands. The
// kit's covers (component-kit §33) pick the depth of a cloth from the source's
// id, and a note or a photo is dated, not signed.
import 'dart:ui' show Color;

import '../models/document.dart';
import '../theme/app_colors.dart';

class LandingSource {
  final String id, type, title;
  final String? author;

  /// The month and the day, for a thing that is dated.
  final (int, int)? on;
  final String cloth;
  const LandingSource(this.id, this.type, this.title, this.cloth, {this.author, this.on});

  /// As the kit draws a source: a [read] one has no ribbon.
  Document doc({required bool read}) => Document(
        id: id, userId: '', title: title, type: type, status: DocumentStatus.complete, author: author, viewCount: read ? 1 : 0,
        createdAt: on == null ? null : DateTime(2026, on!.$1, on!.$2).millisecondsSinceEpoch,
      );
  Color shelf({required bool dark}) => AppColors.shelfColor(cloth, dark: dark)!;
}

typedef LandingAnswer = ({String key, String more, String from, LandingSource of});

abstract final class LandingLibrary {
  static const garden = LandingSource('garden-4', 'epub', 'The Patient Garden', author: 'Eleven chapters', 'sage-700');
  static const way = LandingSource('way-home-2', 'podcast', 'The Long Way Home', author: 'Episode 31', 'teal-500');
  static const chickpeas = LandingSource('chickpeas-4', 'instagram', 'Lemon Chickpeas', author: 'Saved', 'brick-400');
  static const sleep = LandingSource('sleep-4', 'pdf', 'Sleep and Memory', author: 'Chapter 7', 'indigo-500');
  static const grandma = LandingSource('grandma', 'plain', 'Things to ask Grandma', on: (10, 9), 'rose-700');
  static const streets = LandingSource('old-streets', 'article', 'Why Old Streets Feel Good', author: '6 min read', 'brick-500');
  static const forget = LandingSource('week-6-2', 'pptx', 'Week 6: How We Forget', author: '28 slides', 'plum-500');
  static const kitchen = LandingSource('kitchen', 'image', 'Kitchen notebook', on: (3, 12), 'ochre-700');
  static const bread = LandingSource('site-bread', 'youtube', 'Bread in an Afternoon', author: '24:10', 'olive-500');
  static const room = LandingSource('cool-room-4', 'tiktok', 'Cool room, dark room, same time', author: '0:41', 'indigo-700');
  static const nights = LandingSource('site-sleeping-well', 'epub', 'Sleeping Well', author: 'Nine chapters', 'plum-500');
  static const worked = LandingSource('worked', 'plain', 'What worked this week', on: (5, 4), 'rose-500');
  static const pasta = LandingSource('pasta-4', 'youtube', 'Pasta With Nothing', author: '11:40', 'ochre-700');
  static const miles = LandingSource('easy-miles-4', 'podcast', 'Easy Miles', author: 'Episode 12', 'teal-700');
  static const running = LandingSource('running-2', 'pdf', 'Return to Running', author: '14 pages', 'brick-500');
  static const walk = LandingSource('walk-home-4', 'audio', 'Walk home', author: '0:48', 'olive-500');

  static const shelf = [garden, way, chickpeas, sleep, grandma];

  /// The source, its kind, how a thing of that kind is read.
  static const reads = <(LandingSource, String, String)>[
    (garden, 'Books', 'Chapters, headings and pictures stay where they were.'),
    (sleep, 'PDFs', 'Tables stay tables. Scanned pages are read too.'),
    (streets, 'Articles', 'The full text, with its pictures. A screenshot of the headline is usually enough to find it.'),
    (forget, 'Slides', 'Every slide, with its speaker notes.'),
    (kitchen, 'Handwriting', 'Bullets stay nested, and a word it isn’t sure of is marked for you to check.'),
    (way, 'Podcasts and voice memos', 'Every word written down and timed, line by line.'),
    (bread, 'YouTube', 'The transcript, timed. Paste a playlist and each video is its own source.'),
    (room, 'TikTok', 'What was said, what was on the screen, and the caption.'),
    (chickpeas, 'Recipes', 'Ingredients, times and steps come first. The long story stays with the original.'),
    (grandma, 'Your own notes', 'Type a thought. It’s filed, with its date, on every shelf it’s about.'),
  ];

  /// `word`: the one the question turns on. The page says no answer has it.
  static const asks = <({String q, String word, List<LandingAnswer> found})>[
    (q: 'How do I stop lying awake?', word: 'awake', found: [
      (key: 'Keep the room cooler than feels polite.', more: 'Your body has to drop about a degree to fall asleep.', from: 'A TikTok, 3 seconds in', of: room),
      (key: 'Get up at the same hour every day.', more: 'Even after a bad night. The evening takes care of itself.', from: 'A book, chapter 4', of: nights),
      (key: 'No coffee after 1. Slept 8 hrs!', more: 'Three nights in a row now.', from: 'Your own note, May 4', of: worked),
    ]),
    (q: 'What’s for dinner? The fridge is empty.', word: 'dinner', found: [
      (key: 'Chickpeas, lemon, garlic. That’s it.', more: 'Crisp them in the pan for eight minutes and tip them over yogurt.', from: 'A recipe from Instagram', of: chickpeas),
      (key: 'Save a cup of the pasta water.', more: 'It turns butter and cheese into a sauce.', from: 'A YouTube video, at 4:48', of: pasta),
      (key: 'Thursdays: eggs on anything.', more: 'Toast, rice, last night’s potatoes.', from: 'Your handwriting, a photo from March', of: kitchen),
    ]),
    (q: 'How do I get back in shape?', word: 'shape', found: [
      (key: 'Run slowly enough to talk.', more: 'If you can’t finish a sentence, ease off.', from: 'A podcast, 22 minutes in', of: miles),
      (key: 'Add a little each week, never a lot.', more: 'Tendons take longer to catch up than lungs do.', from: 'A PDF, page 6', of: running),
      (key: 'Whole lake today! Didn’t stop once.', more: 'Go before breakfast. Nobody’s out.', from: 'A voice memo, 9 seconds in', of: walk),
    ]),
  ];

  /// The sample letter: its title, its note, and what it quotes.
  static const letterTitle = 'Draw badly, every day';
  static const letterNote = 'You’re getting back to drawing. Three things you saved agree that it starts small.';
  static const letterQuotes = <(String, String)>[
    ('Fill the page before you judge it. The tenth drawing is the first honest one.', 'From a book, chapter 3'),
    ('Ten minutes with a pen beats an hour of choosing one.', 'From a podcast, 14 minutes in'),
    ('Drew the kettle again. Better handle.', 'From your own note, May 4'),
  ];
}
