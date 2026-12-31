/// Shelves to start with (contracts screens/onboarding.md §Your shelves): the
/// ones most people's notes fall on. Before there is an account there is no
/// model to ask, and picking from a wall is quicker than writing a paragraph.
///
/// The sentence is the shelf's description, which NoteLetter reads to decide
/// what is filed there (api/tags.md), so it says what belongs and is not a
/// slogan. Web's `pages/onboarding/readyShelves.js`, word for word
/// (`test/contract/setup_test.dart` reads it).
library;

typedef SetupShelf = ({String title, String description, String color});

const readyShelves = <SetupShelf>[
  (title: 'Recipes', description: 'Things to cook: recipes, ingredients, techniques and ideas for meals.', color: 'brick-400'),
  (title: 'Work', description: 'Meetings, projects, plans and decisions from a job.', color: 'indigo-700'),
  (title: 'Faith', description: 'Scripture, prayer, theology and how to live by them.', color: 'plum-600'),
  (title: 'Money', description: 'Saving, investing, budgets, taxes and how to think about money.', color: 'sage-700'),
  (title: 'Health', description: 'Sleep, food, exercise, medicine and looking after the body.', color: 'teal-500'),
  (title: 'Writing', description: 'The craft of writing: style, structure, editing and how writers work.', color: 'rose-700'),
  (title: 'Philosophy', description: 'Ethics, meaning and the big questions, and the people who asked them.', color: 'indigo-500'),
  (title: 'History', description: 'People, places and events of the past, and what came of them.', color: 'ochre-700'),
  (title: 'Psychology', description: 'How people think, feel and behave, and how habits are made.', color: 'plum-500'),
  (title: 'Science', description: 'How the world works: physics, biology, space, climate and mathematics.', color: 'teal-700'),
  (title: 'Technology', description: 'Software, computers, artificial intelligence and the internet.', color: 'ink-400'),
  (title: 'Design', description: 'Typography, layout, products, architecture and why things look as they do.', color: 'ochre-500'),
  (title: 'Business', description: 'Starting, running and leading a company, and how markets behave.', color: 'brick-700'),
  (title: 'Relationships', description: 'Marriage, friendship, family and how to talk to each other.', color: 'rose-500'),
  (title: 'Parenting', description: 'Raising children: how they grow, learn and sleep.', color: 'sage-500'),
  (title: 'Travel', description: 'Places to go, how to get there and what to do there.', color: 'olive-500'),
  (title: 'Home', description: 'Repairs, gardening, cleaning and making a place to live.', color: 'sand-500'),
  (title: 'Art & music', description: 'Paintings, films, albums and performances, and the people who made them.', color: 'brick-500'),
];
