// The landing's line (ADR-317) as web's own modules lay it, on the page web's own tests lay it on: the numbers
// test/contract/ink_line_test.dart holds lib/site/{ink_line,ink_pace,spacing,home_line}.dart to. Regenerate when
// web's inkLine.js, pace.js, spacing.js or start/homeLine.js changes:
//   node tool/ink_reference.mjs
import { writeFileSync } from 'node:fs';
const web = (f) => import(new URL(`../../NoteLetter-web/${f}`, import.meta.url).href);
const { DAYS, find, hopPlaces, inLane, layLine, pose, reach } = await web('src/pages/landing/inkLine.js');
const { step, unseen } = await web('src/pages/landing/pace.js');
const { grade, START } = await web('src/pages/landing/spacing.js');
const { cut } = await web('src/pages/landing/inkPage.js');
const { homeLine } = await web('src/pages/start/homeLine.js');
const { SIZES, headOf, pageOf } = await web('tests/landing/pageOf.js');

const r = (v) => (v == null ? null : Math.round(v * 1e4) / 1e4), all = (vs) => [...vs].map(r);
/* a trackpad's flick (web's pace.test.js) */
const flick = (px) => (t) => px / 0.39 * (t < 0.13 ? t * t / 0.26 : 0.065 + 0.325 * (1 - Math.exp(-(t - 0.13) / 0.325)));

const pages = SIZES.map(([W, H]) => {
  const m = pageOf(W, H), L = layLine(m), wait = L.knots.at(-2)[1] - 40, n = L.x.length, every = Array.from({ length: 90 }, (_, i) => Math.round(i * (n - 1) / 89));
  const along = Array.from({ length: 60 }, (_, i) => L.total * i / 59), scrolls = Array.from({ length: 60 }, (_, i) => m.end * i / 59);
  const follows = (scroll, from, secs) => {
    const way = { s: from, v: 0 }, out = [];
    for (let i = 0; i <= secs * 60; i++) { const y = scroll(i / 60); step(L, way, reach(L, y), 1 / 60, [y + headOf(W, H), y + H]); if (i % 6 === 0) out.push(way.s, way.v); }
    return all(out);
  };
  return {
    page: {
      W, H, gut: m.gut, end: m.end, menu: m.menu, bands: m.bands.map((b) => [b.y, b.h]), say: [m.say.y, m.say.h], h1: m.h1.y, shelf: [m.shelf.b, m.shelf.clear], stands: m.stands,
      row: m.row.map((c) => [c.x, c.b]), keys: m.keys.map((k) => [k.y, k.h, k.words]), band: m.band.y, foot: m.page.b, words: m.words.map((b) => [b.x, b.y, b.r, b.h]),
      hops: [m.hops.x, m.hops.h, m.hops.b, m.hops.lab], faqHead: [m.faqHead.x, m.faqHead.b, m.faqHead.r], close: [m.close.y, m.close.h, m.close.b, m.close.lede],
    },
    n, every, x: all(every.map((i) => L.x[i])), y: all(every.map((i) => L.y[i])), w: all(every.map((i) => L.w[i])), q: all(every.map((i) => L.q[i])), at: all(every.map((i) => L.at[i])),
    marks: all([L.bend, L.start, L.turn, L.over, L.s0, ...L.gap, ...L.read, L.home, L.askFrom, L.askTo, L.total, L.left, L.right, L.askLeft, L.biggest]),
    knots: L.knots.map(all), passes: L.passes.map(([s, what, i]) => [r(s), what, i]), hops: hopPlaces(m).map((p) => r(p.left)),
    along: all(along), pose: along.map((s) => { const p = pose(L, s); return [...all([p.x, p.y, p.q]), find(L, s), inLane(L, s, p) ? 1 : 0]; }), scrolls: all(scrolls), reach: all(scrolls.map((y) => reach(L, y))),
    unseen: all(scrolls.slice(0, 30).map((y) => unseen(L, L.start, reach(L, y), [y + 64, y + H]))),
    comes: follows(() => 0, L.bend, 3), flick: follows(flick(1500), L.start, 4), thrown: follows(flick(9000), L.start, 4),
    last: follows((t) => Math.min(m.end, wait + flick(700)(t)), reach(L, wait), 4),
    cut: cut(L).map(([a, b, grows]) => [a, b, grows ? 1 : 0]), calm: cut(L, L.gap).length,
  };
});
// the line of a page that is one window (sign in, the end of setup)
const homes = SIZES.flatMap(([W, H]) => [.35, .62, .86].map((c) => {
  const small = W <= 760, of = { W, H, top: headOf(W, H), m: W <= 620 ? 22 : Math.round(W * .04), small, clear: H * c }, L = homeLine(of);
  return { of, line: L && all([L.x, L.y, L.q]), d: L && L.d.match(/[\d.-]+/g).map(Number) };
}));
const play = (gs) => gs.reduce((a, g) => { a.push(grade(a[a.length - 1], g)); return a; }, [START]).slice(1).map((s) => [s.interval, s.day, s.reps, s.ease]);
const out = new URL('../test/contract/ink_reference.json', import.meta.url);
writeFileSync(out, JSON.stringify({ days: DAYS, goods: play(Array(6).fill('good')), mixed: play(['good', 'good', 'again', 'hard', 'easy', 'good', 'easy']), homes, pages }));
console.log(`${pages.length} pages, ${pages.map((p) => p.n).join(' ')} samples`);
