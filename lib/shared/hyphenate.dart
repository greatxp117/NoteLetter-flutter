import 'dart:math' as math;

import 'hyphenate_en_us.dart';

// §33: a cover's title breaks as web's `.cv-t` does — `hyphens: auto` under
// `lang="en"`. Flutter's engine has no hyphenation (it will break at a U+00AD
// but draws no hyphen there), so the kit breaks the lines itself: Liang's
// algorithm over the TeX en-US patterns finds where a word may break, and
// [hyphenatedLines] lays a title out greedily, as a browser does, asking the
// engine whether each line fits.

Map<String, List<int>>? _patterns;
Map<String, List<int>>? _exceptions;
int _longest = 0;

void _load() {
  if (_patterns != null) return;
  final patterns = <String, List<int>>{};
  for (final p in kEnUsPatterns.split(' ')) {
    if (p.isEmpty) continue;
    // `.ach4` → letters `.ach`, levels [0, 0, 0, 0, 4]: levels[i] is the gap
    // before letter i, and the last is the gap after the last letter.
    final letters = StringBuffer();
    final levels = <int>[0];
    for (final c in p.codeUnits) {
      if (c >= 0x30 && c <= 0x39) {
        levels[levels.length - 1] = c - 0x30;
      } else {
        letters.writeCharCode(c);
        levels.add(0);
      }
    }
    final key = letters.toString();
    patterns[key] = levels;
    _longest = math.max(_longest, key.length);
  }
  final exceptions = <String, List<int>>{};
  for (final e in kEnUsExceptions) {
    final at = <int>[];
    var n = 0;
    for (final c in e.split('')) {
      if (c == '-') {
        at.add(n);
      } else {
        n++;
      }
    }
    exceptions[e.replaceAll('-', '')] = at;
  }
  _patterns = patterns;
  _exceptions = exceptions;
}

final RegExp _lettersOnly = RegExp(r'^[a-z]+$');

/// Where [word] may break: each `i` (0 < i < length) means a hyphen may stand
/// between `word[i - 1]` and `word[i]`. At least [kEnUsLeftMin] letters come
/// before a break and [kEnUsRightMin] after it. A word that is not plain
/// letters (an apostrophe, an accent, a digit) has none.
List<int> hyphenPoints(String word) {
  final w = word.toLowerCase();
  if (w.length < kEnUsLeftMin + kEnUsRightMin || !_lettersOnly.hasMatch(w)) {
    return const [];
  }
  _load();
  final known = _exceptions![w];
  if (known != null) return known;
  final s = '.$w.';
  final levels = List<int>.filled(s.length + 1, 0);
  for (var i = 0; i < s.length; i++) {
    for (var j = i + 1; j <= math.min(s.length, i + _longest); j++) {
      final v = _patterns![s.substring(i, j)];
      if (v == null) continue;
      for (var k = 0; k < v.length; k++) {
        if (v[k] > levels[i + k]) levels[i + k] = v[k];
      }
    }
  }
  // The gap before w[p] is the gap before s[p + 1]; an odd level breaks.
  return [
    for (var p = kEnUsLeftMin; p <= w.length - kEnUsRightMin; p++)
      if (levels[p + 1].isOdd) p,
  ];
}

/// One line of [hyphenatedLines]: its text, and whether it ends in a hyphen
/// the layout added (so a clamp can join the word back together).
typedef HyphenLine = ({String text, bool broke});

// A token's letters, between whatever leads and trails them ("notebook,").
final RegExp _token = RegExp(r'^([^A-Za-z]*)([A-Za-z]+)([^A-Za-z]*)$');

/// [text] in greedy lines, as a browser lays out `hyphens: auto`: words fill
/// a line while it [fits]; a word that does not fit what is left breaks at
/// the LAST point where its head and a hyphen still do, and its tail starts
/// the next line; otherwise it moves to the next line whole. Like Blink, a
/// capitalized word never hyphenates (web's "Pasta Fundamental/s"), and a
/// word wider than a line by itself is left to the engine's own break
/// (`overflow-wrap: break-word`).
List<HyphenLine> hyphenatedLines(String text, bool Function(String line) fits) {
  final lines = <HyphenLine>[];
  var cur = '';
  for (final token in text.split(RegExp(r'\s+'))) {
    if (token.isEmpty) continue;
    final m = _token.firstMatch(token);
    final core = m?.group(2) ?? '';
    final lead = m?.group(1)?.length ?? 0;
    final breaks = m == null || core[0] != core[0].toLowerCase()
        ? const <int>[]
        : [for (final p in hyphenPoints(core)) lead + p];
    var start = 0;
    while (true) {
      final rest = token.substring(start);
      final whole = cur.isEmpty ? rest : '$cur $rest';
      if (fits(whole)) {
        cur = whole;
        break;
      }
      String? head;
      for (final q in breaks.reversed) {
        // Each piece keeps two letters, as the first did.
        if (q - start < kEnUsLeftMin) break;
        final piece = token.substring(start, q);
        final line = cur.isEmpty ? '$piece-' : '$cur $piece-';
        if (fits(line)) {
          head = line;
          start = q;
          break;
        }
      }
      if (head != null) {
        lines.add((text: head, broke: true));
        cur = '';
        continue;
      }
      if (cur.isEmpty) {
        cur = rest;
        break;
      }
      lines.add((text: cur, broke: false));
      cur = '';
    }
  }
  if (cur.isNotEmpty) lines.add((text: cur, broke: false));
  return lines;
}

/// [lines] as one string for a [maxLines] clamp: the first lines as they were
/// laid out, and everything past them as running text on the last, where the
/// engine's ellipsis can end it — a word split across the boundary is joined
/// back, its hyphen dropped.
String clampHyphenated(List<HyphenLine> lines, int maxLines) {
  if (lines.length <= maxLines) return lines.map((l) => l.text).join('\n');
  final kept = lines.take(maxLines - 1).map((l) => l.text);
  final tail = StringBuffer();
  for (final l in lines.skip(maxLines - 1)) {
    tail.write(l.broke ? l.text.substring(0, l.text.length - 1) : '${l.text} ');
  }
  return [...kept, tail.toString().trimRight()].join('\n');
}
