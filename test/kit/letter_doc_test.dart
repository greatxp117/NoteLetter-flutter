// screens/letters.md §The full letter (UI-only, 2026-12-21): the stored body
// read into the parts the backend wrote, so the letter can be drawn in the
// app's own type. The body below has the shapes a real letter carries (read
// from stored letters, 2026-12-21): the note with its lede, a lead card and a
// card with a source label, an *On screen* aside, a list, a picture, the
// *Why this, today* line, the link back with its passage id, an echo,
// *Added since your last letter*, and the closing beside the colophon.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/newsletter.dart';
import 'package:flutter_app/pages/letters/letter_reader.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import 'package:flutter_app/widgets/kit/kit_letter_doc.dart';

const _body = '''
<div data-nl-letterhead="1"><table><tr><td>
<div><div><span>N</span>OTE<span>L</span>ETTER</div>
<div>Vol. I &middot; No. 7 &middot; Monday, 21 Dec. &middot; 2 passages</div></div>
<div><h1>On Starting Slowly</h1></div>
<div><div>A note from NoteLetter</div>
<p data-nl-lede="1">Two passages about beginnings.</p>
<p>Both ask for patience.</p>
<div>&mdash; NoteLetter</div></div>
<div><div>In this letter</div><table><tr><td>&sect;01</td><td>The First Mile</td></tr></table></div>
<div><div><span>&sect; 01 &middot; Lead</span> <span>A Runner's Notes</span></div>
<h2>The First Mile</h2>
<div><p>The first mile <strong>always</strong> lies.</p>
<div><div>On screen</div><div>Easy to hard / then 3 x 10</div></div>
<ol><li>Warm up.</li><li>Then <em>decide</em>.</li></ol>
<hr></div>
<div><b>Why this, today:</b> A rough start predicts little.</div>
<div><a href="https://noteletter.com/reader/doc-run?p=chunk-run-3">Read &ldquo;A Runner's Notes&rdquo; in context &rarr;</a></div>
<div><div>Elsewhere in your library</div><a href="https://noteletter.com/reader/doc-mob?p=c9"><div>&ldquo;Keep your core tight here&hellip;&rdquo;</div><div>Mobility Basics &rarr;</div></a></div>
</div>
<div><div><span>&sect; 02</span> <span>The Bread Notebook</span></div>
<h2>Patience in Dough</h2>
<div><h3>Method</h3><p>A wet dough rests longer.</p>
<figure><img alt="A loaf, cut open" src="https://example.com/loaf.webp"/><figcaption>The morning after</figcaption></figure></div>
<div><b>Why this, today:</b> Another kind of waiting.</div>
<div><a href="https://noteletter.com/reader/doc-bread?p=c0">Read &ldquo;The Bread Notebook&rdquo; in context &rarr;</a></div>
</div>
<div><div>Added since your last letter</div><p>Two sources reached your library.</p>
<table><tr><td><a href="https://noteletter.com/reader/doc-new">A New Essay</a></td><td>4 passages</td></tr></table>
<div><a href="https://noteletter.com/library">And 3 more sources in your library &rarr;</a></div></div>
<div><p>Until tomorrow.</p><div>NoteLetter Press &middot; Vol. I &middot; No. 7</div></div>
</td></tr></table></div>
''';

void main() {
  group('the letter read into its parts', () {
    final doc = kitLetterDocOf(_body)!;

    test('masthead and the letter\'s note', () {
      expect(doc.title, 'On Starting Slowly');
      expect(doc.folio, startsWith('Vol. I · No. 7'));
      expect(doc.noteLabel, 'A note from NoteLetter');
      expect(doc.note, ['Two passages about beginnings.', 'Both ask for patience.']);
      expect(doc.noteSign, '— NoteLetter');
    });

    test('an older letter\'s note keeps the words it was sent with', () {
      final old = kitLetterDocOf(_body
          .replaceFirst('A note from NoteLetter', 'A note from your librarian')
          .replaceFirst('&mdash; NoteLetter', '&mdash; Your librarian'))!;
      expect(old.noteLabel, 'A note from your librarian');
      expect(old.note, doc.note);
      expect(old.noteSign, '— Your librarian');
    });

    test('each card: its source, lead, why, link and echo', () {
      expect(doc.cards.length, 2);
      final a = doc.cards[0];
      expect(a.n, 1);
      expect(a.title, 'The First Mile');
      expect(a.lead, isTrue);
      expect(a.source, "A Runner's Notes");
      expect(a.why, 'A rough start predicts little.');
      expect(a.docId, 'doc-run');
      expect(a.chunkId, 'chunk-run-3');
      expect(a.echo?.quote, startsWith('“Keep your core'));
      expect(a.echo?.source, 'Mobility Basics');
      expect(a.echo?.docId, 'doc-mob');
      expect(a.echo?.chunkId, 'c9', reason: 'an echo opens at its passage');
      final b = doc.cards[1];
      expect(b.lead, isFalse);
      expect(b.source, 'The Bread Notebook');
      expect(b.echo, isNull);
    });

    test('a passage keeps its blocks: paragraph, aside, list, rule, '
        'heading, picture', () {
      final a = doc.cards[0].blocks;
      expect(a.map((b) => b.runtimeType).toList(), [
        KitLetterPara,
        KitLetterAside,
        KitLetterList,
        KitLetterRule,
      ]);
      final p = a[0] as KitLetterPara;
      expect(p.spans.map((s) => s.text).join(), 'The first mile always lies.');
      expect(p.spans.firstWhere((s) => s.text == 'always').bold, isTrue);
      final aside = a[1] as KitLetterAside;
      expect(aside.label, 'On screen');
      expect(aside.text, 'Easy to hard / then 3 x 10');
      final list = a[2] as KitLetterList;
      expect(list.ordered, isTrue);
      expect(list.items.length, 2);
      expect(list.items[1].firstWhere((s) => s.text == 'decide').italic, isTrue);

      final b = doc.cards[1].blocks;
      expect(b.map((b) => b.runtimeType).toList(), [
        KitLetterHeading,
        KitLetterPara,
        KitLetterImage,
      ]);
      expect((b[2] as KitLetterImage).alt, 'A loaf, cut open');
      expect((b[2] as KitLetterImage).caption, 'The morning after');
    });

    test('what was added, and the closing', () {
      expect(doc.addedSentence, 'Two sources reached your library.');
      expect(doc.added.single.title, 'A New Essay');
      expect(doc.added.single.count, '4 passages');
      expect(doc.added.single.docId, 'doc-new');
      expect(doc.addedMore, 'And 3 more sources in your library');
      expect(doc.closing, ['Until tomorrow.']);
    });

    test('a body with no letterhead is not a document', () {
      expect(kitLetterDocOf('<p>An older letter.</p>'), isNull);
    });
  });

  testWidgets('drawn: a numbered head per passage, its source, why and echo',
      (tester) async {
    final doc = kitLetterDocOf(_body)!;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(child: KitLetterNative(doc)),
      ),
    ));
    expect(find.text('The First Mile'), findsOneWidget);
    expect(find.text('Patience in Dough'), findsOneWidget);
    expect(find.text("Lead · A Runner's Notes"), findsOneWidget);
    expect(find.byKey(const ValueKey('letter-echo')), findsOneWidget);
    expect(find.byKey(const ValueKey('letter-added')), findsOneWidget);
    expect(find.textContaining('A rough start predicts little.', findRichText: true),
        findsOneWidget);
    // Each passage stands beside the cover of the source it is from.
    expect([
      for (final c
          in tester.widgetList<KitSourceCover>(find.byType(KitSourceCover)))
        c.id,
    ], ['doc-run', 'doc-bread']);
  });

  for (final dark in [false, true]) {
    testWidgets('the librarian\'s note is the page\'s one sheet of color '
        '(${dark ? 'dark' : 'light'})', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
              child: KitLetterNative(kitLetterDocOf(_body)!)),
        ),
      ));
      final on = Tokens.forGround(AppGround.letter, dark: dark);
      final note = find.byKey(const ValueKey('letter-note'));
      expect(
          (tester.widget<Container>(note).decoration! as BoxDecoration).color,
          on.ground);
      Color? ink(String words) =>
          tester.widget<Text>(find.text(words)).style!.color;
      expect(ink('Two passages about beginnings.'), on.fgLede);
      // The passages under it stand on the page.
      expect(ink('The First Mile'), (dark ? Tokens.dark : Tokens.light).fg);
      expect(
          find.descendant(of: note, matching: find.text('The First Mile')),
          findsNothing);
    });
  }

  testWidgets('a mark is as tall as the letters, not as their line, so one '
      'over two lines is two strips', (tester) async {
    final doc = kitLetterDocOf(_body.replaceFirst(
        '<strong>always</strong>', '<mark>always</mark>'))!;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(child: KitLetterNative(doc)),
      ),
    ));
    final line = find.textContaining('The first mile');
    TextSpan? mark;
    tester.widget<Text>(line).textSpan!.visitChildren((s) {
      if (s is TextSpan && s.text == 'always') mark = s;
      return mark == null;
    });
    final t = Tokens.of(tester.element(line));
    expect(mark!.style!.background!.color.toARGB32(), t.accent.toARGB32());
    expect(mark!.style!.color, t.accentFg);
    expect(mark!.style!.height, kTextHeightNone);
    // …and the lines are 30 apart all the same.
    expect(tester.getSize(line).height % 30, 0);
  });

  testWidgets(
      'an opened letterheaded letter is drawn in the app\'s type, its '
      'passages the Contents, and offers the letter as it was emailed',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final n = Newsletter.fromJson('n7', {
      'user_id': 'u1',
      'status': 'sent',
      'subject': 'Your NoteLetter — On Starting Slowly',
      'html_body': _body,
      'chunk_ids': ['a', 'b'],
      'generated_at': DateTime(2026, 12, 21, 7).millisecondsSinceEpoch,
    });
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: LetterReaderView(letter: n, onBack: () {}),
      ),
    ));
    await tester.pump();
    expect(find.byType(KitLetterNative), findsOneWidget);
    expect(find.byType(KitLetterCardHead), findsNWidgets(2));
    expect(find.byKey(const ValueKey('d-letter-emailed'), skipOffstage: false),
        findsOneWidget);
    // The note carries the lede, under its label and sign: the masthead
    // does not say it a second time.
    expect(tester.widget<KitDPage>(find.byType(KitDPage)).stand, isNull);
  });
}
