// A page's line (component-kit §54) and the menu's quill (§55) as web's own modules lay them, on the pages web's own
// tests lay them on: the numbers test/contract/pen_reference_test.dart holds lib/widgets/kit/{kit_page_line,kit_nav_pen}.dart
// to. Regenerate when web's kit/d/pageLine.js, shared/pen.js or shell/navFlight.js changes:
//   node tool/pen_reference.mjs
import { readFileSync, writeFileSync } from 'node:fs';
const at = (f) => new URL(`../../NoteLetter-web/${f}`, import.meta.url), web = (f) => import(at(f).href);
const { inkPath, layPageLine, pieces, upright } = await web('src/kit/d/pageLine.js');
const { pose, reach } = await web('src/shared/pen.js');
const { crossing, flight } = await web('src/shell/navFlight.js');

// The pages are web's test's own table, read out of it: there is no second list to fall behind.
const test = readFileSync(at('tests/contract/page-line.test.js'), 'utf8');
const PAGES = new Function(`${/const PAGES = \[[\s\S]*?\n\];/.exec(test)[0]} return PAGES;`)();
if (PAGES.length < 13) throw new Error(`only ${PAGES.length} pages read from web's page-line.test.js`);

const r = (v) => (v == null ? null : Math.round(v * 1e4) / 1e4), all = (vs) => [...vs].map(r);
/* How long a path is, read off its own words: straight runs, and the half circle that ends a growing one. */
const long = (d) => {
  let x = 0, y = 0, x0 = 0, y0 = 0, len = 0;
  for (const [, c, rest] of d.matchAll(/([MLAZ])([^MLAZ]*)/g)) {
    const n = rest.trim().split(/[\s,]+/).filter(Boolean).map(Number);
    if (c === 'M') { [x, y] = n; x0 = x; y0 = y; }
    if (c === 'L') { len += Math.hypot(n[0] - x, n[1] - y); [x, y] = n; }
    if (c === 'A') { const half = Math.hypot(n[5] - x, n[6] - y) / 2; len += 2 * n[0] * Math.asin(Math.min(1, half / n[0])); x = n[5]; y = n[6]; }
    if (c === 'Z') { len += Math.hypot(x0 - x, y0 - y); }
  }
  return r(len);
};

// The pages with a composer docked at their foot (kit §38), as web's test picks them.
const CASES = [...PAGES.map((p) => [...p, false]), ...PAGES.filter((p) => /open letter|shelf/.test(p[0])).map((p) => [...p, true])];
const lines = CASES.flatMap(([name, W, H0, height, [x, y, R], mx, beside, foot, part, sections, open]) => [H0, Math.round(H0 * 0.72), Math.round(H0 * 1.35)].map((H) => {
  const m = {
    W, H, height, end: Math.max(0, height - H), rule: { x, y, r: R, h: 12 }, main: { x: mx }, beside: beside && { r: beside }, foot, part,
    sections: sections.map(([sy, sp, head]) => ({ y: sy, part: sp, head: !!head })), open,
  };
  const L = layPageLine(m), n = L.x.length, every = Array.from({ length: 80 }, (_, i) => Math.round(i * (n - 1) / 79));
  const along = Array.from({ length: 40 }, (_, i) => L.total * i / 39), scrolls = Array.from({ length: 40 }, (_, i) => m.end * i / 39);
  return {
    page: { name, W, H, open, end: r(m.end), rule: [x, y, R, 12], main: mx, beside, foot, part, sections: m.sections.map((s) => [s.y, s.part, s.head ? 1 : 0]) },
    n, every, x: all(every.map((i) => L.x[i])), y: all(every.map((i) => L.y[i])), w: all(every.map((i) => L.w[i])), q: all(every.map((i) => L.q[i])), at: all(every.map((i) => L.at[i])),
    turns: all([L.bend, L.start, L.total, L.lane, L.gutter]), knots: L.knots.map(all), marks: L.marks.map(([s, p]) => [r(s), p]),
    along: all(along), pose: along.map((s) => { const p = pose(L, s); return [...all([p.x, p.y, p.q]), upright(L, s) ? 1 : 0]; }),
    scrolls: all(scrolls), reach: all(scrolls.map((v) => reach(L, v))),
    pieces: pieces(L).map((p) => [p.a, p.b, p.part, p.grows ? 1 : 0, long(inkPath(L, p)), long(inkPath(L, p, (L.at[p.a] + L.at[p.b]) / 2))]),
  };
}));

const spot = (left, top) => ({ left, top }), num = (re, k, d) => { const m = re.exec(k.transform); return m ? +m[1] : d; };
const moves = [
  { from: spot(90, 100), to: spot(110, 210), width: 48 }, { from: spot(110, 210), to: spot(90, 100), width: 40 }, { from: spot(40, 800), to: spot(300, 800), width: 30 },
  { from: spot(20, 40), to: spot(1900, 900), width: 60 }, { from: null, to: spot(110, 210), width: 48 },
].map((m) => {
  const { ms, pen, line } = flight(m), last = pen.length - 1;
  return {
    from: m.from && [m.from.left, m.from.top], to: [m.to.left, m.to.top], width: m.width, ms, draws: r(line[1].offset),
    pen: pen.map((k, i) => [r(k.offset ?? (i === last ? 1 : 0)), num(/translate\((-?[\d.]+)px/, k), num(/, (-?[\d.]+)px\)/, k), num(/rotate\((-?[\d.]+)deg/, k, 0), k.opacity ?? 1]),
  };
});
const out = new URL('../test/contract/pen_reference.json', import.meta.url);
writeFileSync(out, JSON.stringify({ lines, moves, crossings: [[0, 30], [0, 200], [260, 0], [2000, 900]].map(([x, y]) => [x, y, crossing(x, y)]) }));
console.log(`${lines.length} lines (${PAGES.length} pages), ${moves.length} moves`);
