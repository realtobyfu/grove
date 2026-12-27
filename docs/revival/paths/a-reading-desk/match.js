/* The matcher that fills the margin. It really runs, over the sample texts.
   It is the word-overlap half of the design (idf-weighted cosine). The app would
   add on-device sentence vectors; a browser has none, so they are not faked here. */
window.Matcher = (() => {
  const STOP = new Set(('the a an is are was were be been being have has had do does did will would could should may might can need to of in for on with at by from as into through before after above below between out off over under again further then once here there when where why how all each every both few more most other some such no not only own same so than too very just because but and or if while that this these those it its they them their we our you your he she about what which who whom also like get make new one two three say way see now any back come know many much must take let me my i am does doesn says thing something anything nothing another goes keep give say said tell tells work works working good well put time inside first ask asked instead start started starting mean means need needs end suite try left ').trim().split(/\s+/));
  const stem = w => { for (const s of ['ings','ing','ed','es','s','e']) if (w.endsWith(s) && w.length - s.length >= 3) { w = w.slice(0, -s.length); break; } return w.replace(/(.)\1$/, '$1'); };
  const words = t => (t.toLowerCase().replace(/[’']s\b/g, '').match(/[a-z]{3,}/g) || []).filter(w => !STOP.has(w));
  let docs = [], idf = {};
  const vec = t => { const v = {}, show = {}; for (const w of words(t)) { const s = stem(w); v[s] = (v[s] || 0) + 1; show[s] ??= w; } return { v, show }; };
  function build(list) {
    docs = list.map(d => ({ ...d, ...vec(d.text) })); const df = {};
    docs.forEach(d => Object.keys(d.v).forEach(k => df[k] = (df[k] || 0) + 1));
    idf = {}; for (const k in df) idf[k] = Math.log(1 + docs.length / df[k]);
  }
  const w = (v, k) => (1 + Math.log(v[k])) * (idf[k] ?? Math.log(1 + docs.length));
  const norm = v => Math.sqrt(Object.keys(v).reduce((a, k) => a + w(v, k) ** 2, 0)) || 1;
  /* One result per source item, your own words first among near-equals. */
  function find(text, { exclude = [], min = 0.13, shared = 2, limit = 6, filter = () => true } = {}) {
    const q = vec(text), nq = norm(q.v), best = {};
    for (const d of docs) {
      if (exclude.includes(d.item) || !filter(d)) continue;
      const common = Object.keys(q.v).filter(k => d.v[k]); if (common.length < shared) continue;
      let s = common.reduce((a, k) => a + w(q.v, k) * w(d.v, k), 0) / (nq * norm(d.v));
      if (s < min) continue; if (d.note) s *= 1.25;
      const why = common.sort((a, b) => w(q.v, b) * w(d.v, b) - w(q.v, a) * w(d.v, a)).slice(0, 3).map(k => d.show[k]);
      if (!best[d.item] || best[d.item].score < s) best[d.item] = { ...d, score: s, why };
    }
    return Object.values(best).sort((a, b) => b.score - a.score).slice(0, limit);
  }
  return { build, find };
})();
