'use strict';
/* Grove, direction B. Vanilla JS, no dependencies.
   Likeness here is word overlap, standing in for NLEmbedding. See spec.md. */
const KEY = 'grove-b-currents-1';
const clone = o => JSON.parse(JSON.stringify(o));
let S; try { S = JSON.parse(localStorage.getItem(KEY)) || clone(SEED); } catch { S = clone(SEED); }
const save = () => { try { localStorage.setItem(KEY, JSON.stringify(S)); } catch {} };
const ui = { sel:null, placed:null, editing:null, against:null, openPage:null, stand:null, history:false, column:false, trim:true, toast:null };
const $ = (s, r=document) => r.querySelector(s), $$ = (s, r=document) => [...r.querySelectorAll(s)];
const esc = s => String(s).replace(/[&<>"]/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const TODAY = '27 December';

/* ---------- route ---------- */
function route() {
  const [path, qs] = location.hash.replace(/^#\/?/, '').split('?');
  const q = new URLSearchParams(qs || '');
  return { parts:(path || 'home').split('/'), phone:q.get('device') ? q.get('device') === 'phone' : innerWidth < 700, dark:q.get('theme') === 'dark', q };
}
function href(path, over={}) {
  const q = new URLSearchParams(route().q);
  for (const k in over) over[k] == null ? q.delete(k) : q.set(k, over[k]);
  const s = q.toString(); return '#/' + path + (s ? '?' + s : '');
}
const go = p => { location.hash = href(p).slice(1); };

/* ---------- model ---------- */
const cur = id => S.currents.find(c => c.id === id);
const carried = () => S.currents.filter(c => !c.resting);
const pass = id => S.passages[id], work = id => S.works[id];
const flat = c => c.order.flatMap(id => S.forks[id] ? [S.forks[id].a, S.forks[id].b] : [id]);
const homes = pid => S.currents.filter(c => flat(c).includes(pid));
const worksIn = c => new Set(flat(c).map(p => pass(p).work));
const STOP = new Set('the a an and or of to in is it that this for on with as are be by not no you your i my have has had can than then them they what when which how does do at from but so if one more only any all its there was were who will would because after before about into out before still very same'.split(' '));
const toks = s => new Set((s.toLowerCase().match(/[a-z]{3,}/g) || []).filter(w => !STOP.has(w)).map(w => w.replace(/(ing|ed|es|s)$/, '')));
function like(a, b) { const x = toks(a), y = toks(b); let n = 0; x.forEach(w => y.has(w) && n++); return n / Math.sqrt((x.size || 1) * (y.size || 1)); }
/* Mean of the three closest passages, plus a little for the question itself. */
function rank(text, workId) {
  return S.currents.map(c => {
    const near = flat(c).map(p => ({ p, s:like(text, pass(p).text + ' ' + pass(p).words) })).sort((a, b) => b.s - a.s);
    const top = near.slice(0, 3).reduce((n, x) => n + x.s, 0) / 3;
    const s = top + .5 * like(text, c.q + ' ' + c.stand) + (work(workId)?.near === c.id ? .08 : 0) - (c.resting ? .05 : 0);
    return { c, s, why: near[0] && near[0].s > .08 ? near[0].p : null };
  }).sort((a, b) => b.s - a.s);
}
function neighbours(c) {
  return S.currents.filter(o => o !== c).map(o => {
    const wa = worksIn(c), both = [...worksIn(o)].filter(w => wa.has(w)).length;
    const shared = flat(o).filter(p => flat(c).includes(p)).length;
    return { o, both, shared };
  }).filter(n => n.both).sort((a, b) => b.shared - a.shared || b.both - a.both);
}
const plural = (n, w) => n + ' ' + w + (n === 1 ? '' : 's');
const NUM = ['No','One','Two','Three','Four','Five','Six','Seven','Eight','Nine'];
function addCurrent(q, extra={}) {
  const c = Object.assign({ id:'c' + Date.now().toString(36), q, stand:'', standDate:'', earlier:[], used:[], order:[], draft:'' }, extra);
  const held = carried(); if (held.length >= 5) held[held.length - 1].resting = true;
  S.currents.unshift(c); save(); return c;
}

/* ---------- icons ---------- */
const I = {
  currents:'<path d="M2 5c2.7-2 5.300-2 8 0s5.300 2 8 0M2 10c2.700-2 5.300-2 8 0s5.300 2 8 0M2 15c2.700-2 5.300-2 8 0s5.300 2 8 0"/>',
  reading:'<path d="M10 5.500C8 4 5.500 3.700 2.500 4v11.500c3-.3 5.500 0 7.500 1.500 2-1.500 4.500-1.800 7.500-1.500V4c-3-.3-5.500 0-7.500 1.500zM10 5.500V17"/>',
  following:'<path d="M4 4c6.600 0 12 5.400 12 12M4 9.500c3.600 0 6.500 2.900 6.500 6.500"/><circle cx="5" cy="15" r="1.100"/>',
  nearby:'<circle cx="7" cy="10" r="4.500"/><circle cx="13" cy="10" r="4.500"/>',
  back:'<path d="M12 4l-6 6 6 6"/>', plus:'<path d="M10 4v12M4 10h12"/>', search:'<circle cx="9" cy="9" r="5.500"/><path d="M13 13l4 4"/>',
  close:'<path d="M5 5l10 10M15 5L5 15"/>'
};
const icon = n => `<svg viewBox="0 0 20 20" aria-hidden="true">${I[n]}</svg>`;

/* ---------- shared pieces ---------- */
const srcLine = p => { const w = work(p.work); return `${esc(w.title)}${p.page ? ', p. ' + p.page : ''}`; };
function wordsHTML(pid) {
  const p = pass(pid);
  if (ui.editing === pid) return `<div class="wedit"><textarea data-words="${pid}" rows="3" placeholder="Say it in your own words" aria-label="Your words">${esc(p.words)}</textarea>
    <div class="row"><button class="mini ${p.against ? 'on' : ''}" data-act="toggle-against" data-p="${pid}" aria-pressed="${!!p.against}">Pulls against where I stand</button><button class="mini solid" data-act="save-words" data-p="${pid}">Keep</button></div></div>`;
  return p.words ? `<button class="mine" data-act="edit-words" data-p="${pid}" title="Edit your words">${esc(p.words)}</button>`
    : `<button class="ghost" data-act="edit-words" data-p="${pid}">Say it in your own words</button>`;
}
function passageHTML(pid, c, o={}) {
  const p = pass(pid), w = work(p.work), other = o.beside && cur(o.beside);
  const inBoth = other && flat(other).includes(pid), target = ui.against && ui.against !== pid;
  const others = homes(pid).filter(h => h.id !== c.id);
  return `<article class="passage ${ui.against === pid ? 'picked' : ''} ${target ? 'target' : ''}" ${target ? `data-act="against-pick" data-p="${pid}"` : ''} draggable="${!o.beside && !ui.against}" data-drag="${pid}">
    <div class="gutter">${w.route ? `<a href="${href(w.route)}">${srcLine(p)}</a>` : `<span>${srcLine(p)}</span>`}<small>${esc(w.src)}</small><small>${p.date}</small>
      ${inBoth ? `<em class="flag">In both</em>` : ''}</div>
    <div class="body"><blockquote>${esc(p.text)}</blockquote>${wordsHTML(pid)}
      <div class="acts">${p.against ? '<span class="flag">Pulls against</span>' : ''}${!o.beside && others.length ? others.map(h => `<a href="${href('current/' + c.id + '/beside/' + h.id)}">Also in: ${esc(h.q)}</a>`).join('') : ''}
        ${other && !inBoth ? `<button data-act="also" data-p="${pid}" data-c="${other.id}">Place in the other one too</button>` : ''}
</div>${!o.beside ? `<div class="hov"><button data-act="against-start" data-p="${pid}">Set against another</button><button data-act="lift" data-p="${pid}" data-c="${c.id}">Lift out</button></div>` : ''}
    </div></article>`;
}
function forkHTML(fid) {
  const f = S.forks[fid], side = pid => { const p = pass(pid); return `<div class="side"><div class="gutter"><span>${srcLine(p)}</span><small>${esc(work(p.work).src)}</small></div><blockquote>${esc(p.text)}</blockquote></div>`; };
  return `<section class="fork" data-drag="${fid}"><header>You set these against each other</header><div class="sides">${side(f.a)}${side(f.b)}</div>
    <div class="stake">${ui.editing === fid ? `<div class="wedit"><textarea data-stake="${fid}" rows="2" placeholder="What does it turn on?">${esc(f.stake)}</textarea><div class="row"><span></span><button class="mini solid" data-act="save-stake" data-p="${fid}">Keep</button></div></div>`
      : `<button class="${f.stake ? 'mine' : 'ghost'}" data-act="edit-words" data-p="${fid}">${esc(f.stake || 'What does it turn on?')}</button>`}</div></section>`;
}
function standHTML(c) {
  if (ui.stand === c.id) return `<div class="wedit big"><textarea data-stand="${c.id}" rows="3" placeholder="Where do you stand today? A guess is fine.">${esc(c.stand)}</textarea><div class="row"><span class="mono">The old line is kept.</span><button class="mini solid" data-act="save-stand" data-c="${c.id}">Keep</button></div></div>`;
  return `<p class="stand">${c.stand ? esc(c.stand) : '<span class="faint">No position yet.</span>'}</p>
    <div class="standmeta"><span>${c.standDate ? 'Where I stood on ' + c.standDate : ''}</span><button data-act="edit-stand" data-c="${c.id}">${c.stand ? 'Revise' : 'Write one'}</button>${c.earlier.length ? `<button data-act="history" aria-expanded="${ui.history}">${ui.history ? 'Hide' : plural(c.earlier.length, 'earlier position')}</button>` : ''}</div>
    ${ui.history ? `<ol class="history">${[...c.earlier].reverse().map(e => `<li><small>${e.date}</small><span>${esc(e.text)}</span></li>`).join('')}</ol>` : ''}`;
}
const readRow = (id, note) => { const w = work(id); const t = `<b>${esc(w.title)}</b><small>${esc(w.src)}, ${w.min} min${note ? '. ' + note : ''}</small>`; return w.route ? `<a class="rrow" href="${href(w.route)}">${t}</a>` : `<div class="rrow">${t}</div>`; };
const unreadFor = c => Object.keys(S.works).filter(w => S.works[w].near === c.id && S.works[w].unread && !S.works[w].feed);

/* ---------- screens ---------- */
const V = {};
V.home = () => {
  const cs = carried(), lead = cs[0], rest = cs.slice(1), un = Object.entries(S.unnamed);
    const nextId = c => Object.keys(S.works).find(w => S.works[w].near === c.id && S.works[w].progress) || unreadFor(c)[0];
  const lastP = c => { const ids = flat(c), n = nextId(c); const id = ids.find(p => pass(p).work !== n) || ids[0]; return id ? pass(id) : null; };
  const next = c => { const id = nextId(c); return id ? readRow(id, work(id).progress ? 'Part read' : '') : '<p class="faint">Nothing waiting.</p>'; };
  const lp = lead && lastP(lead);
  return { title:'Currents', html:`<div class="scroll home">
    <header class="top"><span>Sunday 27 December</span><span>Carrying ${NUM[cs.length].toLowerCase()}</span><a href="${href('new')}">Start a current</a></header>
    ${lead ? `<section class="lead"><h1><a href="${href('current/' + lead.id)}">${esc(lead.q)}</a></h1>
      <div class="cols"><div><h6>Where I stand</h6><p class="mine">${esc(lead.stand || 'No position yet.')}</p></div>
      <div>${lp ? `<h6>${srcLine(lp)}</h6><blockquote>${esc(lp.text)}</blockquote>` : '<h6>Passages</h6><p class="faint">Nothing placed yet.</p>'}</div>
      <div><h6>Read next for this</h6>${next(lead)}</div></div></section>` : ''}
    <section class="rest">${rest.map(c => { const p = lastP(c); return `<div class="qcell"><h2><a href="${href('current/' + c.id)}">${esc(c.q)}</a></h2><p class="mine">${esc(c.stand)}</p>${p ? `<blockquote>${esc(p.text)}</blockquote>` : ''}<div class="nx">${next(c)}</div></div>`; }).join('')}</section>
    <section class="foot">${un.length ? `<a class="un" href="${href('nearby/' + un[0][0])}"><h6>Running nearby, not yet named</h6><blockquote>${esc(un[0][1].line)}</blockquote><small>${plural(un[0][1].works.length, 'piece')} from feeds you follow</small></a>` : ''}
      ${S.loose.length ? `<div class="un"><h6>Loose passage</h6><blockquote>${esc(pass(S.loose[0]).text)}</blockquote><div class="chips">${rank(pass(S.loose[0]).text, pass(S.loose[0]).work).slice(0, 2).map(r => `<button class="mini" data-act="place-loose" data-p="${S.loose[0]}" data-c="${r.c.id}">${esc(short(r.c.q))}</button>`).join('')}</div></div>` : ''}</section>
  </div>` };
};
const short = q => { const w = q.split(' '); let s = ''; for (const x of w) { if ((s + x).length > 34) return s.trim().replace(/,$/, '') + '…'; s += x + ' '; } return s.trim(); };

V.current = (id, mode, otherId) => {
  const c = cur(id); if (!c) return V.home();
  if (mode === 'beside' && cur(otherId)) return beside(c, cur(otherId));
  const ns = neighbours(c), un = Object.entries(S.unnamed).filter(([, u]) => u.near === id), rd = unreadFor(c);
  return { title:'', back:['home', 'Currents'], right:`<a class="btn" href="${href('write/' + id)}">Write</a>`, html:`<div class="scroll current"><div class="page">
    <header class="chead"><h1>${esc(c.q)}</h1>${standHTML(c)}</header>
    ${ui.against ? `<div class="hint">Choose the passage it disagrees with. <button data-act="against-cancel">Cancel</button></div>` : ''}
    <div class="stream">${c.order.map(x => S.forks[x] ? forkHTML(x) : passageHTML(x, c)).join('') || `<p class="empty">Nothing placed yet. Read something from the list, select a line that bears on the question, and place it here.</p>`}</div>
    <section class="used"><h6>Put to use</h6>${c.used.map(u => `<p><small>${u.date}</small><span>${esc(u.text)}</span></p>`).join('')}<input data-used="${id}" placeholder="What did you do differently because of this?" aria-label="Put to use"></section>
  </div>
  <aside class="rail">
    <h6>Neighbouring currents</h6>
    ${ns.map(n => `<a class="nb" href="${href('current/' + id + '/beside/' + n.o.id)}"><b>${esc(n.o.q)}</b><small>${plural(n.both, 'work')} in common${n.shared ? ', ' + plural(n.shared, 'passage') + ' in both' : ''}</small></a>`).join('') || '<p class="faint">None yet. Two currents become neighbours when they draw on the same work.</p>'}
    ${un.map(([k, u]) => `<a class="nb unnamed" href="${href('nearby/' + k)}"><q>${esc(u.line)}</q><small>Not yet named. ${plural(u.works.length, 'piece')} from feeds you follow</small></a>`).join('')}
    ${rd.length ? `<h6>Read next for this</h6>${rd.map(r => readRow(r)).join('')}` : ''}
  </aside></div>` };
};
function beside(a, b) {
  const col = (c, o) => `<section class="scroll bcol"><header><a href="${href('current/' + c.id)}"><h2>${esc(c.q)}</h2></a><p class="stand">${esc(c.stand)}</p></header>${c.order.map(x => S.forks[x] ? forkHTML(x) : passageHTML(x, c, { beside:o.id })).join('') || '<p class="empty">Nothing placed yet.</p>'}</section>`;
  const n = neighbours(a).find(x => x.o === b);
  return { title:n ? `${plural(n.both, 'work')} in common` : 'No works in common yet', back:['current/' + a.id, 'Close neighbour'], html:`<div class="beside">${col(a, b)}${col(b, a)}</div>` };
}

function marked(text, workId) {
  let hits = Object.entries(S.passages).filter(([, p]) => p.work === workId && text.includes(p.text)).map(([id, p]) => ({ id, i:text.indexOf(p.text), n:p.text.length })).sort((a, b) => a.i - b.i);
  let out = '', at = 0;
  for (const h of hits) { if (h.i < at) continue; out += esc(text.slice(at, h.i)) + `<mark data-p="${h.id}">${esc(text.slice(h.i, h.i + h.n))}</mark>`; at = h.i + h.n; }
  return out + esc(text.slice(at));
}
function noteHTML(pid) {
  const hs = homes(pid);
  return `<div class="mnote" data-p="${pid}"><div class="to">${hs.map(h => `<a href="${href('current/' + h.id)}">${esc(h.q)}</a>`).join('') || '<span>Loose. Not in a current yet.</span>'}</div>${wordsHTML(pid)}</div>`;
}
V.read = () => {
  const w = work('reversible');
  return { title:'', back:['home', 'Currents'], wide:true, right:`<span class="mono">${esc(w.src)}</span>`, html:`<div class="scroll reader" data-work="reversible"><div class="rgrid">
    <nav class="toc"><h6>In this piece</h6>${ARTICLE.body.filter(b => b[0] === 'h').map((b, i) => `<button data-act="jump" data-i="${i}">${esc(b[1])}</button>`).join('')}</nav>
    <div class="sheet" data-doc><p class="kicker">${w.kind}, ${w.min} min</p><h1>${esc(w.title)}</h1><p class="dek">${esc(ARTICLE.dek)}</p>
    ${ARTICLE.body.map(([k, t]) => k === 'h' ? `<h2>${esc(t)}</h2>` : k === 'c' ? `<pre>${esc(t).replace(/\b(enum|case|let|func|async|throws|try|await|switch|throw)\b/g, '<b>$1</b>')}</pre>` : `<p>${marked(t, 'reversible')}</p>`).join('')}
    <footer class="end"><h6>Finished</h6><p>What does this change about where you stand?</p>${work('reversible').near && cur('autonomy') ? `<a class="btn" href="${href('write/autonomy')}">Write</a>` : ''}</footer></div>
    <aside class="margin" data-margin></aside></div></div>` };
};
V.pdf = () => {
  const w = work('narrow');
  const block = ([k, t]) => k === 'h' ? `<h3>${esc(t)}</h3>` : k === 'fig' ? `<figure><svg viewBox="0 0 300 128" role="img" aria-label="Sample figure: failures by interface width"><g fill="currentColor"><rect x="40" y="84" width="34" height="20" /><rect x="100" y="72" width="34" height="32"/><rect x="160" y="50" width="34" height="54"/><rect x="220" y="18" width="34" height="86"/></g><path d="M28 10v94h244" fill="none" stroke="currentColor"/><g font-size="9" fill="currentColor" text-anchor="middle"><text x="57" y="118">1</text><text x="117" y="118">2</text><text x="177" y="118">4</text><text x="237" y="118">6</text></g></svg><figcaption>Figure 2. Failed tasks by arguments per tool. Sample data.</figcaption></figure>` : `<p>${marked(t, 'narrow')}</p>`;
  return { title:'', back:['reading', 'Reading'], wide:true, right:`<div class="seg"><button data-act="col" data-v="0" class="${ui.column ? '' : 'on'}">Page</button><button data-act="col" data-v="1" class="${ui.column ? 'on' : ''}">Column</button></div><button class="mini ${ui.trim ? 'on' : ''}" data-act="trim" aria-pressed="${ui.trim}">Trim margins</button>`, html:`<div class="scroll reader pdf ${ui.column ? 'column' : ''} ${ui.trim ? 'trim' : ''}" data-work="narrow"><div class="rgrid">
    <nav class="toc"><h6>Contents</h6>${['1  Introduction','2  Method','3  Results','4  Discussion'].map(t => `<button class="${t[0] === '3' ? 'on' : ''}">${t}</button>`).join('')}<small>Page 4 of 9</small></nav>
    <div class="paper" data-doc><div class="runhead"><span>${esc(w.title)}</span><span>Sample paper</span></div><div class="pcols"><div>${PDFDOC.left.map(block).join('')}</div><div>${PDFDOC.right.map(block).join('')}</div></div><div class="folio">4</div>
      <div class="pagebreak"></div><div class="runhead"><span>${esc(w.title)}</span><span>Sample paper</span></div><div class="pcols"><div>${PDFDOC.left2.map(block).join('')}</div><div>${PDFDOC.right2.map(block).join('')}</div></div><div class="folio">5</div></div>
    <aside class="margin" data-margin></aside></div></div>` };
};

V.write = id => {
  const c = cur(id) || carried()[0], ps = flat(c);
  const html = c.draftHTML ?? c.draft.split('\n\n').filter(Boolean).map(p => `<p>${esc(p)}</p>`).join('');
  return { title:'', back:['current/' + c.id, 'Back to current'], right:`<button class="btn" data-act="export" data-c="${c.id}">Copy as Markdown</button>`, html:`<div class="write">
    <aside class="scroll shelf"><h6>Passages to draw on</h6>${ps.map(pid => { const p = pass(pid), used = html.includes(`data-q="${pid}"`); return `<button class="slip ${used ? 'used' : ''}" data-act="quote" data-p="${pid}" data-c="${c.id}"><blockquote>${esc(p.text)}</blockquote>${p.words ? `<span class="mine">${esc(p.words)}</span>` : ''}<small>${srcLine(p)}${used ? '. Quoted' : ''}</small></button>`; }).join('') || '<p class="faint">Nothing placed yet.</p>'}</aside>
    <div class="scroll desk"><div class="draftcol"><h1>${esc(c.q)}</h1>${standHTML(c)}
      <div class="draft" contenteditable="true" role="textbox" aria-multiline="true" aria-label="Draft" data-draft="${c.id}" data-ph="Start anywhere. Select a passage to quote it.">${html}</div></div></div></div>` };
};

V.nearby = key => {
  if (key === 'empty') return { title:'Nearby', html:`<div class="scroll nearby"><div class="nempty"><h1>Nothing to compare yet.</h1><p>This page looks for writing that runs close to what you carry. It needs eight passages and two feeds before its guesses are worth your time. You have three passages and one feed.</p><a class="btn" href="${href('reading')}">Go to Reading</a></div></div>` };
  if (key && S.unnamed[key]) return unnamed(key);
  const far = Object.keys(S.works).find(w => S.works[w].near === null);
  const a = cur('cheap'), b = cur('tools');
  return { title:'Nearby', html:`<div class="scroll nearby"><div class="ngrid">
    <section class="others"><h6>Running through your feeds, not yet named</h6>
    ${Object.entries(S.unnamed).map(([k, u]) => `<a class="ucur" href="${href('nearby/' + k)}"><blockquote>${esc(u.line)}</blockquote><div><small>${plural(u.works.length, 'piece')}, ${plural(u.sources, 'source')}</small><small>Words that recur: ${u.words.join(', ')}</small><small>Runs beside: ${esc(cur(u.near)?.q || '')}</small></div></a>`).join('') || '<p class="faint">Nothing new is gathering. This fills when three pieces from two sources keep circling the same words.</p>'}
    <p class="limit">Gathered by likeness of wording. It can tell that pieces share a subject. It cannot tell whether they agree.</p></section>
    <section class="own"><h6>Two things you wrote, three months apart</h6>
      <div class="echo"><p class="mine">${esc(a.stand)}</p><small>6 September, ${esc(short(a.q))}</small><p class="mine">${esc(pass('p9').words)}</p><small>6 December, ${esc(short(b.q))}</small><a class="btn" href="${href('current/cheap/beside/tools')}">Read them side by side</a></div>
      <h6>Furthest from everything you carry</h6><div class="far"><b>${esc(work(far).title)}</b><small>${esc(work(far).src)}, ${work(far).min} min</small></div></section></div></div>` };
};
function unnamed(k) {
  const u = S.unnamed[k];
  return { title:'', back:['nearby', 'Nearby'], html:`<div class="scroll nearby"><div class="upage"><p class="mono">Not yet named. Runs beside: ${esc(cur(u.near)?.q || '')}</p>
    <div class="pieces">${u.works.map(w => `<div><blockquote>${esc(u.ex[w])}</blockquote><div class="gutter"><span>${esc(work(w).title)}</span><small>${esc(work(w).src)}</small></div></div>`).join('')}</div>
    <form data-name="${k}"><label for="nq">What question are these circling?</label><input id="nq" autocomplete="off" placeholder="Name it and it is yours"><div class="row"><button type="button" class="mini" data-act="dismiss" data-k="${k}">Not for me</button><button class="mini solid">Carry it</button></div></form></div></div>` };
}
V.new = () => ({ title:'', back:['home', 'Currents'], html:`<div class="scroll newc"><form data-new><label for="nq">What are you trying to work out?</label><textarea id="nq" rows="2" data-newq autocomplete="off" placeholder="A question holds better than a topic"></textarea><div class="row"><span class="mono">${carried().length >= 5 ? 'You carry five at a time. Starting this one rests the last.' : NUM[carried().length] + ' of five carried.'}</span><button class="btn solid">Carry it</button></div></form><div data-near></div></div>` });
function nearNew(q) {
  if (toks(q).size < 2) return '';
  const cs = rank(q).filter(r => r.s > .1).slice(0, 2), ps = Object.keys(S.passages).map(p => ({ p, s:like(q, pass(p).text + ' ' + pass(p).words) })).filter(x => x.s > .07).sort((a, b) => b.s - a.s).slice(0, 4);
  return (cs.length ? `<h6>You already carry something near this</h6>${cs.map(r => `<a class="nb" href="${href('current/' + r.c.id)}"><b>${esc(r.c.q)}</b></a>`).join('')}` : '') + (ps.length ? `<h6>Passages that could start it</h6>${ps.map(x => `<label class="pick"><input type="checkbox" value="${x.p}"><span><q>${esc(pass(x.p).text)}</q><small>${srcLine(pass(x.p))}</small></span></label>`).join('')}` : '');
}
V.reading = () => { const groups = carried().map(c => [c, Object.keys(S.works).filter(w => S.works[w].near === c.id && (S.works[w].progress || (S.works[w].unread && !S.works[w].feed)))]).filter(g => g[1].length);
  return { title:'Reading', html:`<div class="scroll listp">${groups.map(([c, ws]) => `<section><h2><a href="${href('current/' + c.id)}">${esc(c.q)}</a></h2><div>${ws.map(w => readRow(w, work(w).progress ? 'Part read' : '')).join('')}</div></section>`).join('')}</div>` }; };
V.following = () => ({ title:'Following', html:`<div class="scroll listp feed">${[...new Set(Object.values(S.works).filter(w => w.feed).map(w => w.src))].map(s => `<section><h2>${esc(s)}</h2><div>${Object.keys(S.works).filter(w => S.works[w].feed && S.works[w].src === s).map(w => readRow(w, S.works[w].near && cur(S.works[w].near) ? 'Near: ' + esc(short(cur(S.works[w].near).q)) : 'Far from what you carry')).join('')}</div></section>`).join('')}</div>` });

/* ---------- place popover ---------- */
function popHTML(phone) {
  const s = ui.sel; if (!s) return '';
  if (ui.placed) { const pid = ui.placed; return `<div class="pop sheetnote" role="dialog" aria-label="Your words"><div class="mono">Placed in</div><b class="pq">${esc(homes(pid)[0]?.q || '')}</b>${wordsHTML(pid)}</div>`; }
  const rs = rank(s.text, s.work).slice(0, 3);
  return `<div class="pop" role="dialog" aria-label="Place this passage" ${phone ? '' : `style="left:${s.x}px;top:${s.y}px"`}>${phone ? `<blockquote>${esc(s.text)}</blockquote>` : ''}<div class="mono">Place this in</div>
    ${rs.map((r, i) => `<button class="opt" data-act="place" data-c="${r.c.id}"><kbd>${i + 1}</kbd><span><b>${esc(r.c.q)}</b>${r.why ? `<small>Near: “${esc(pass(r.why).text.split(' ').slice(0, 6).join(' '))}…”</small>` : ''}</span></button>`).join('')}
    <form data-popnew class="opt new"><kbd>N</kbd><input placeholder="Or ask a new question" aria-label="New current"></form><button class="opt" data-act="place-loose-new"><kbd>L</kbd><span>Leave it loose</span></button></div>`;
}
function place(cid) {
  const s = ui.sel; if (!s) return; let pid = Object.keys(S.passages).find(p => pass(p).text === s.text && pass(p).work === s.work);
  if (!pid) { pid = 'n' + Date.now().toString(36); S.passages[pid] = { work:s.work, page:s.work === 'narrow' ? 4 : undefined, date:TODAY, text:s.text, words:'' }; }
  if (cid) { const c = cur(cid); if (!flat(c).includes(pid)) c.order.unshift(pid); S.loose = S.loose.filter(x => x !== pid); } else if (!homes(pid).length && !S.loose.includes(pid)) S.loose.push(pid);
  save(); getSelection().removeAllRanges(); ui.editing = pid;
  if (route().phone && cid) ui.placed = pid; else ui.sel = null;
  if (!cid) ui.editing = null; render(); $('[data-words]')?.focus({ preventScroll:true });
}
function readSelection() {
  const doc = $('[data-doc]'), sel = getSelection(); if (!doc || !sel.rangeCount || sel.isCollapsed) return;
  const r = sel.getRangeAt(0); if (!doc.contains(r.startContainer)) return;
  const text = sel.toString().split('\n')[0].trim(); if (text.length < 12) return;
  const b = r.getBoundingClientRect(), a = $('.win').getBoundingClientRect(), W = 372, H = 330;
  let y = b.bottom - a.top + 10; if (y + H > a.height) y = Math.max(60, b.top - a.top - H - 4);
  const x = Math.max(12, Math.min(b.left - a.left, a.width - W - 12));
  ui.sel = { text, work:$('.reader').dataset.work, x, y }; ui.placed = null; paintPop();
  if (route().phone) { const s = $('.reader'), top = b.top - s.getBoundingClientRect().top; if (top > 150) s.scrollTop += top - 150; }
}
function paintPop() { const h = $('#pop'); h.innerHTML = popHTML(route().phone); }

/* ---------- frame ---------- */
const NAV = [['home','Currents','currents'],['reading','Reading','reading'],['following','Following','following'],['nearby','Nearby','nearby']];
let lastPath = '';
function render() {
  const r = route(), path = r.parts.join('/'), keep = path === lastPath ? $$('.scroll').map(e => e.scrollTop) : [];
  if (path !== lastPath) { ui.sel = ui.placed = null; ui.against = ui.stand = null; ui.history = false; if (lastPath) ui.editing = null; }
  lastPath = path;
  document.documentElement.className = (r.dark ? 'dark ' : '') + (r.phone ? 'phone' : 'mac');
  const v = (V[r.parts[0]] || V.home)(...r.parts.slice(1));
  $('#caption').innerHTML = `<span>Design prototype, not the built app. ${r.phone ? 'Sample text.' : 'All content is sample.'}</span><span class="tools"><a href="${href(path, { device:r.phone ? 'mac' : 'phone' })}">${r.phone ? 'Mac' : 'iPhone'}</a><a href="${href(path, { theme:r.dark ? null : 'dark' })}">${r.dark ? 'Light' : 'Dark'}</a>${r.phone ? '' : '<button data-act="reset">Reset sample</button>'}</span>`;
  const bar = `<header class="bar">${v.back ? `<a class="back" href="${href(v.back[0])}">${icon('back')}<span>${v.back[1]}</span></a>` : ''}<strong>${v.title}</strong><div class="right">${v.right || ''}</div></header>`;
  const nav = (tab) => NAV.map(([p, t, i]) => `<a class="nav ${r.parts[0] === p || (p === 'home' && ['current','write','new'].includes(r.parts[0])) ? 'on' : ''}" href="${href(p)}">${icon(i)}<span>${t}</span></a>`).join('');
  $('#app').innerHTML = r.phone
    ? `<div class="win ph v-${r.parts[0]}"><div class="status"><b>9:41</b><i></i></div>${bar}<main>${v.html}</main>${v.wide || r.parts[0] === 'write' ? '' : `<nav class="tabs">${nav(1)}</nav>`}<div id="pop"></div></div>`
    : `<div class="win ${v.wide ? 'wide' : ''} v-${r.parts[0]}">${v.wide ? '' : `<aside class="side-nav"><div class="lights"><i></i><i></i><i></i></div><div class="find">${icon('search')}<span>Search your passages</span></div>${nav()}<h6>Carrying</h6>${carried().map(c => `<a class="cq ${r.parts[1] === c.id ? 'on' : ''}" href="${href('current/' + c.id)}">${esc(c.q)}</a>`).join('')}${S.currents.some(c => c.resting) ? `<h6>Resting</h6>${S.currents.filter(c => c.resting).map(c => `<a class="cq resting ${r.parts[1] === c.id ? 'on' : ''}" href="${href('current/' + c.id)}">${esc(c.q)}</a>`).join('')}` : ''}</aside>`}
      <div class="main">${v.wide ? bar.replace('<header class="bar">', '<header class="bar"><div class="lights"><i></i><i></i><i></i></div>') : (r.parts[0] === 'home' ? '' : bar)}<main>${v.html}</main></div><div id="pop"></div></div>`;
  paintPop(); layoutNotes();
  $$('.scroll').forEach((e, i) => { if (keep[i]) e.scrollTop = keep[i]; });
}
function layoutNotes() {
  const m = $('[data-margin]'); if (!m || route().phone) return;
  m.innerHTML = $$('mark').map(k => noteHTML(k.dataset.p)).join('');
  const base = m.getBoundingClientRect().top; let floor = 0;
  $$('.mnote', m).forEach(n => { const k = $(`mark[data-p="${n.dataset.p}"]`); const y = Math.max(k.getBoundingClientRect().top - base, floor); n.style.top = y + 'px'; floor = y + n.offsetHeight + 18; });
}
function toast(t) { const d = document.createElement('div'); d.className = 'toast'; d.setAttribute('role', 'status'); d.textContent = t; $('.win').append(d); setTimeout(() => d.remove(), 2200); }

/* ---------- actions ---------- */
const A = {
  'edit-words': d => { ui.editing = d.p; render(); ($('[data-words]') || $('[data-stake]'))?.focus({ preventScroll:true }); },
  'save-words': d => { const t = $(`[data-words="${d.p}"]`); pass(d.p).words = t.value.trim(); ui.editing = ui.sel = ui.placed = null; save(); render(); },
  'toggle-against': d => { const p = pass(d.p); p.words = $(`[data-words="${d.p}"]`).value; p.against = !p.against; save(); render(); $('[data-words]')?.focus(); },
  'save-stake': d => { S.forks[d.p].stake = $(`[data-stake="${d.p}"]`).value.trim(); ui.editing = null; save(); render(); },
  'edit-stand': d => { ui.stand = d.c; render(); $('[data-stand]').focus(); },
  'save-stand': d => { const c = cur(d.c), t = $('[data-stand]').value.trim(); if (t && t !== c.stand) { if (c.stand) c.earlier.push({ date:c.standDate, text:c.stand }); c.stand = t; c.standDate = TODAY; } ui.stand = null; save(); render(); },
  history: () => { ui.history = !ui.history; render(); },
  'against-start': d => { ui.against = d.p; render(); }, 'against-cancel': () => { ui.against = null; render(); },
  'against-pick': d => { const c = cur(route().parts[1]), id = 'f' + Date.now().toString(36); S.forks[id] = { a:ui.against, b:d.p, stake:'' }; const at = Math.min(c.order.indexOf(ui.against), c.order.indexOf(d.p)); c.order = c.order.filter(x => x !== ui.against && x !== d.p); c.order.splice(at, 0, id); ui.against = null; ui.editing = id; save(); render(); $('[data-stake]')?.focus(); },
  lift: d => { const c = cur(d.c); c.order = c.order.filter(x => x !== d.p); if (!homes(d.p).length) S.loose.unshift(d.p); save(); render(); toast('Lifted out. The passage is still kept, loose.'); },
  also: d => { cur(d.c).order.push(d.p); save(); render(); toast('Placed in both'); },
  place: d => place(d.c), 'place-loose-new': () => place(null),
  'place-loose': d => { cur(d.c).order.unshift(d.p); S.loose = S.loose.filter(x => x !== d.p); save(); render(); toast('Placed'); },
  jump: d => $$('.sheet h2')[d.i].scrollIntoView({ block:'center', behavior:'smooth' }),
  col: d => { ui.column = d.v === '1'; render(); }, trim: () => { ui.trim = !ui.trim; render(); },
  quote: d => { const p = pass(d.p), el = $('[data-draft]'); el.insertAdjacentHTML('beforeend', `<blockquote data-q="${d.p}" contenteditable="false">${esc(p.text)}<cite>${srcLine(p)}</cite></blockquote><p><br></p>`); cur(d.c).draftHTML = el.innerHTML; save(); render(); const e = $('[data-draft]'); e.focus(); const r = document.createRange(); r.selectNodeContents(e.lastElementChild); r.collapse(true); getSelection().removeAllRanges(); getSelection().addRange(r); $('.desk').scrollTop = 1e5; },
  export: d => { const c = cur(d.c); const md = `# ${c.q}\n\n${c.stand}\n\n` + $$('[data-draft] > *').map(e => e.tagName === 'BLOCKQUOTE' ? `> ${pass(e.dataset.q).text}\n> (${work(pass(e.dataset.q).work).title})` : e.textContent).filter(Boolean).join('\n\n'); navigator.clipboard?.writeText(md).then(() => toast('Copied'), () => toast('Copy was blocked by the browser')); },
  dismiss: d => { delete S.unnamed[d.k]; save(); go('nearby'); },
  reset: () => { localStorage.removeItem(KEY); S = clone(SEED); ui.editing = null; render(); }
};
document.addEventListener('mousedown', e => { if (e.target.closest('.pop') && !e.target.closest('input,textarea')) e.preventDefault(); else if (ui.sel && !e.target.closest('.pop')) { ui.sel = ui.placed = null; if (route().phone) ui.editing = null; paintPop(); } });
document.addEventListener('mouseup', e => { if (!e.target.closest?.('.pop')) setTimeout(readSelection, 0); });
let st; document.addEventListener('selectionchange', () => { if (!route().phone) return; clearTimeout(st); st = setTimeout(() => { if (!ui.placed) readSelection(); }, 350); });
document.addEventListener('click', e => {
  const mk = e.target.closest('mark'); if (mk && getSelection().isCollapsed) { if (route().phone) { const p = pass(mk.dataset.p); ui.sel = { text:p.text, work:p.work }; ui.placed = mk.dataset.p; paintPop(); } else A['edit-words']({ p:mk.dataset.p }); return; }
  const t = e.target.closest('[data-act]'); if (t) { e.preventDefault(); A[t.dataset.act](t.dataset); }
});
document.addEventListener('submit', e => { e.preventDefault(); const f = e.target;
  if (f.dataset.name) { const q = $('input', f).value.trim(); if (!q) return; const u = S.unnamed[f.dataset.name], c = addCurrent(q); u.works.forEach(w => { S.works[w].near = c.id; S.works[w].feed = false; }); delete S.unnamed[f.dataset.name]; save(); go('current/' + c.id); }
  else if ('new' in f.dataset) { const q = $('textarea', f).value.trim(); if (!q) return; const c = addCurrent(q, { order:$$('.pick input:checked').map(i => i.value) }); go('current/' + c.id); }
  else if ('popnew' in f.dataset) { const q = $('input', f).value.trim(); if (!q) return; place(addCurrent(q).id); } });
document.addEventListener('input', e => { const t = e.target; if (t.dataset.draft) { cur(t.dataset.draft).draftHTML = t.innerHTML; save(); } if ('newq' in t.dataset) $('[data-near]').innerHTML = nearNew(t.value); });
document.addEventListener('keydown', e => {
  const t = e.target;
  if (e.key === 'Escape') { ui.sel = ui.placed = ui.editing = ui.against = ui.stand = null; render(); return; }
  if (t.dataset?.used && e.key === 'Enter' && t.value.trim()) { cur(t.dataset.used).used.push({ date:TODAY, text:t.value.trim() }); save(); render(); return; }
  if (e.key === 'Enter' && 'newq' in (t.dataset || {})) { e.preventDefault(); t.form.requestSubmit(); return; }
  if (e.key === 'Enter' && (e.metaKey || e.ctrlKey) && t.tagName === 'TEXTAREA') { $('.mini.solid', t.closest('.wedit'))?.click(); return; }
  if (ui.sel && !ui.placed && !/INPUT|TEXTAREA/.test(t.tagName) && !e.metaKey && !e.ctrlKey) { const o = $$('.pop [data-act=place]')[+e.key - 1]; if (o) { e.preventDefault(); place(o.dataset.c); } else if (e.key === 'n') { e.preventDefault(); $('.pop input').focus(); } else if (e.key === 'l') { e.preventDefault(); place(null); } }
});
let drag; document.addEventListener('dragstart', e => { drag = e.target.closest?.('[data-drag]')?.dataset.drag; });
document.addEventListener('dragover', e => { if (drag && e.target.closest('[data-drag]')) e.preventDefault(); });
document.addEventListener('drop', e => { const to = e.target.closest('[data-drag]')?.dataset.drag, c = cur(route().parts[1]); if (!drag || !to || !c || to === drag) return; e.preventDefault(); const o = c.order.filter(x => x !== drag); o.splice(c.order.indexOf(to), 0, drag); c.order = o; drag = null; save(); render(); });
addEventListener('hashchange', render); addEventListener('resize', () => layoutNotes()); document.fonts.ready.then(layoutNotes);
render();
