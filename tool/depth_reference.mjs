// The film in depth's wide stage, as web's own score says it is (ADR-178
// addendum 22): the numbers test/contract/depth_score_test.dart holds
// lib/site/depth_score.dart's DepthGeo.wide to. Regenerate when web's
// depthScore.js changes:
//   node tool/depth_reference.mjs test/contract/depth_wide_reference.json
const { parseBezier } = await import(new URL('../../NoteLetter-web/src/pages/landing/reelMotion.js', import.meta.url).href);
const { createScore } = await import(new URL('../../NoteLetter-web/src/pages/landing/depthScore.js', import.meta.url).href);
import { writeFileSync } from 'node:fs';
const E = { lin: (p) => p, out: parseBezier('cubic-bezier(0.22, 0.61, 0.36, 1)'), quill: parseBezier('cubic-bezier(0.16, 1, 0.3, 1)'),
  inOut: parseBezier('cubic-bezier(0.65, 0, 0.35, 1)'), glide: parseBezier('cubic-bezier(0.37, 0, 0.63, 1)'), toss: parseBezier('cubic-bezier(0.3, 0, 0.2, 1)') };
const s = createScore(E);
const times = [-13, -12.5, -10, -8, -6, -4, -2, -1, -0.2, 0.5, 2, 3.6, 4.5, 5.2, 6, 7.3, 8.8, 10.4, 11.9, 38.9, 40, 42.7, 44.4, 46, 48];
const covers = {};
for (const t of times) covers[t] = s.items.map((o) => { const c = s.coverAt(o, t); return c ? [c.x, c.y, c.z, c.ry, c.sc, c.vis, c.rest, c.face, c.fogLen, c.sweep, c.rib ?? -1, c.dim ?? 0] : null; });
const fld = {};
for (const t of [5, 9, 11, 12.5, 13.5]) fld[t] = s.PTS.map((p) => s.fieldAt(p, t).slice(0, 3));
const out = { RL: s.RL, RDEND: s.RDEND, CUT: s.CUT, SH: s.SH, TOTAL: s.TOTAL, c: s.items.map((o) => [o.c0, o.c1]), chapters: s.chapters.map((c) => [c.at, c.key]), covers, fld, nPts: s.PTS.length, nEdges: s.EDGES.length, edges: s.EDGES.map((e) => [e[0].id, e[1].id]), rd: s.readLine() };
writeFileSync(process.argv[2], JSON.stringify(out));
console.log(s.RL, s.RDEND, s.CUT, s.TOTAL, s.PTS.length);
