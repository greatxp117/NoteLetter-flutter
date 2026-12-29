// A page's line (component-kit §54) and the menu's (§55) as web's own modules lay them, on the pages web's own tests lay
// them on: the numbers test/contract/pen_reference_test.dart holds lib/widgets/kit/{kit_page_line,menu_line}.dart to.
// Regenerate when web's kit/d/pageLine.js, shared/pen.js or shell/menuLine.js changes:
//   node tool/pen_reference.mjs
import { readFileSync, writeFileSync } from 'node:fs';
const at = (f) => new URL(`../../NoteLetter-web/${f}`, import.meta.url), web = (f) => import(at(f).href);
const { inkPath, layPageLine, pieces, upright } = await web('src/kit/d/pageLine.js');
const { pose, reach } = await web('src/shared/pen.js');
const { FRESH, crossings, journey, lights, rest, slideMs } = await web('src/shell/menuLine.js');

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

// The menu's line, from a name to each of web's pages at its own window height: scrolled down the page and back up as a hand
// would, with what is folded handed on from step to step, and drawn there by the quill.
const EDGE = 260, TOP = 8, nums = (d) => (d ? (d.match(/-?[\d.]+/g) || []).map(Number) : null);
/* What is left of the page's own line, as a shape: web cuts with an inset where a rectangle does. */
const shape = (cut) => {
  if (!cut) return null;
  const n = nums(cut);
  return cut.startsWith('inset') ? [-99, n[0], 9999, n[0], 9999, 99999, -99, 99999] : n;
};
const laid = CASES.map(([name, W, H, height, [x, y, R], mx, beside, foot, part, sections, open]) => layPageLine({
  W, H, height, end: Math.max(0, height - H), rule: { x, y, r: R, h: 12 }, main: { x: mx }, beside: beside && { r: beside }, foot, part,
  sections: sections.map(([sy, sp, head]) => ({ y: sy, part: sp, head: !!head })), open,
}));
const wide = CASES.map((c, i) => [c, laid[i], i * 3]).filter(([, L]) => !L.small);
const rests = wide.flatMap(([c, L, line], k) => [[103, 204, 366, 422, 744][k % 5], [744, 422, 103, 204, 366][k % 5]].map((name) => {
  const end = Math.max(0, c[3] - c[2]), down = Array.from({ length: 36 }, (_, i) => end * i / 35), walk = [...down, ...[...down].reverse()];
  let mem = FRESH;
  return {
    line, name, crossings: crossings(L).map((q) => all([q.y, q.from, q.to, q.begun, q.done, q.gap])),
    steps: walk.map((scroll, i) => {
      const at = reach(L, scroll), ease = i % 3 ? 0.25 : 1, a = rest(name, 140, { L, at, left: EDGE, page: TOP - scroll, edge: EDGE, top: TOP }, mem, ease);
      mem = a.mem;
      return [r(scroll), r(at), ease, nums(a.menu), nums(a.pane), nums(a.join), shape(a.cut), a.front ? 1 : 0, a.settled ? 1 : 0, r(a.mem.over), r(a.mem.lift)];
    }),
  };
}));
const name = nums(rest(422, 131, null).menu);
const journeys = [
  { from: 103, y: 422, line: wide[0][2] }, { from: 744, y: 204, line: wide[1][2] }, { from: 422, y: 422, same: true, line: wide[2][2] }, { from: null, y: 366, line: wide[3][2] },
  { from: 103, y: 422, line: null }, { from: null, y: 744, line: null },
].map(({ from, y, same = false, line }) => {
  const L = line === null ? null : laid[line / 3], p = () => L && { L, at: L.start, left: EDGE, page: TOP, edge: EDGE, top: TOP }, j = journey({ from, y, r: 131, p, same });
  return { from, y, same, line, ms: r(j.ms), steps: Array.from({ length: 41 }, (_, i) => j.ms * i / 40).map((t) => {
    const a = j.at(t); return [r(t), nums(a.d), ...all([a.a, a.b, a.pen.x, a.pen.y, a.pen.q, a.pen.up, a.put, a.y, a.lit]), a.done ? 1 : 0];
  }) };
});
const out = new URL('../test/contract/pen_reference.json', import.meta.url);
writeFileSync(out, JSON.stringify({
  lines, rests, name, journeys, lights: [[200, 200], [200, 217], [200, 260], [null, 200]].map(([h, y]) => [h, y, r(lights(h, y))]), slides: [0, 40, 96.4, 200, 900].map((d) => [d, slideMs(d)]),
}));
console.log(`${lines.length} lines (${PAGES.length} pages), ${rests.length} walks, ${journeys.length} journeys`);
