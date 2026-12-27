(() => {
const D = window.GROVE_DATA, $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
const esc = t => String(t).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const S = { dev: 'mac', screen: 'desk', id: 'loop', dark: false, active: {}, comp: null, cmp: null, fin: {}, trim: true, query: '', board: 'all', links: [], sheet: null };
const item = id => D.items.find(i => i.id === id), deskItems = () => D.items.filter(i => i.where === 'desk'), DESK_MAX = 5;
const KIND = { mark: 'Mark', key: 'My words', build: 'Builds on this', disagree: 'Pushes back' };
const left = i => Math.max(1, Math.round(i.mins * (1 - i.progress)));
let seq = 0;

/* ---- index: every paragraph, plus every note you wrote ---- */
function index() {
  const out = [];
  D.items.forEach(i => i.body.forEach((b, p) => { if (typeof b !== 'string') return;
    const m = D.marks.find(m => m.item === i.id && m.para === p);
    out.push({ item: i.id, para: p, text: b + (m && m.note ? ' ' + m.note : ''), raw: b, mark: m, note: m && m.note }); }));
  Matcher.build(out);
}
const echoes = (id, p, limit = 4) => { const b = item(id).body[p]; return typeof b === 'string' ? Matcher.find(b, { exclude: [id], limit }) : []; };
function label(e) {
  const m = e.mark, i = item(e.item);
  if (m && m.note) return m.kind === 'disagree' ? ['You pushed back', m.date] : ['You wrote', m.date];
  if (m) return ['You marked', m.date];
  return i.where === 'library' ? ['In something you finished', i.finished || ''] : i.progress > 0 ? ['Also on your desk', ''] : ['Not read yet', i.via === 'Following' ? 'from a source you follow' : 'saved by you'];
}
const quote = e => e.mark ? (e.mark.note || e.mark.text) : e.raw;
function echoHTML(e, from, acts = true) {
  const [a, b] = label(e), l = S.links.find(l => l.a === from.id && l.b === e.item);
  return `<div class="echo ${e.note ? 'you' : ''}"><div class="k">${a} <span>${b}</span></div><button class="q" data-do="beside" data-to="${e.item}" data-p="${from.p}">${esc(quote(e))}</button>
  <div class="from">${esc(item(e.item).title)}${l ? ' · linked: ' + l.type : ''}</div><div class="why">shared words: ${e.why.join(', ')}</div>
  ${acts ? `<div class="acts"><button class="link" data-do="beside" data-to="${e.item}" data-p="${from.p}">Lay beside</button></div>` : ''}</div>`;
}

/* ---- shell ---- */
function render() {
  document.documentElement.dataset.theme = S.dark ? 'dark' : 'light'; index();
  $('#label').innerHTML = `<b>Design prototype, not the built app</b>${S.dev === 'mac' || innerWidth > 700 ? '<span>All sample content is invented</span>' : ''}<span class="sp"></span>${innerWidth > 700 ? `<button data-do="dev">${S.dev === 'mac' ? 'iPhone' : 'Mac'}</button><button data-do="dark">${S.dark ? 'Light' : 'Dark'}</button>` : ''}`;
  const V = S.dev === 'mac' ? macShell : phoneShell; $('#root').innerHTML = V(); after();
}
const nav = () => [['desk', 'Desk'], ['tray', 'Tray'], ['library', 'Library']];
function macShell() {
  const i = item(S.id), top = ['desk', 'tray', 'library'].includes(S.screen);
  let bar = `<div class="lights"><i></i><i></i><i></i></div>`;
  if (top) bar += `<nav>${nav().map(([k, t]) => `<button data-go="${k}" class="${S.screen === k ? 'on' : ''}">${t}</button>`).join('')}</nav>`;
  else if (S.screen === 'compare') bar += `<button class="quiet" data-do="closecmp">Back to reading</button>`;
  else if (S.screen === 'page') bar += `<button class="quiet" data-go="desk">Desk</button><span class="mid">Draft, kept as you type</span>`;
  else if (S.screen === 'finish') bar += `<button class="quiet" data-go="${S.fin.done ? 'desk' : 'read'}">${S.fin.done ? 'Desk' : 'Back to reading'}</button>`;
  else bar += `<button class="quiet" data-go="desk">Desk</button><span class="mid">${i.pdf ? 'Page 1 of 9' : esc(i.title)}, ${left(i)} min left</span><span class="sp"></span>${i.pdf ? `<div class="seg"><button data-do="trim" class="${S.trim ? 'on' : ''}">Trimmed</button><button data-do="full" class="${S.trim ? '' : 'on'}">Whole page</button></div>` : ''}<button class="btn" data-go="finish">Finish</button>`;
  return `<div class="mac"><div class="bar ${S.screen === 'desk' ? 'ondesk' : ''}">${bar}</div><div class="body">${screens[S.screen]()}</div></div>`;
}
function phoneShell() {
  const top = ['desk', 'tray', 'library'].includes(S.screen), i = item(S.id);
  let head = '';
  if (S.screen === 'read') head = `<div class="pbar"><button data-go="desk">Desk</button><span class="sp"></span><span class="quiet" style="font-size:13px">${left(i)} min left</span><span class="sp"></span><button class="strong" data-go="finish">Finish</button></div><div class="prog"><i style="width:${i.progress * 100}%"></i></div>`;
  else if (S.screen === 'finish') head = `<div class="pbar"><button data-go="${S.fin.done ? 'desk' : 'read'}">${S.fin.done ? 'Desk' : 'Back'}</button></div>`;
  else if (!top) { S.screen = 'desk'; }
  return `<div class="phonewrap"><div class="phone ${S.screen === 'desk' ? 'ondesk' : ''}"><div class="status"><span>9:41</span><i></i></div>${head}<div class="body">${screens[S.screen]()}</div>${phoneSheet()}${['desk', 'tray', 'library'].includes(S.screen) ? `<div class="tabs">${nav().map(([k, t]) => `<button data-go="${k}" class="${S.screen === k ? 'on' : ''}"><span>${t}</span></button>`).join('')}</div>` : ''}</div></div>`;
}
function phoneSheet() {
  if (S.screen !== 'read') return '';
  if (S.comp) return `<div class="sheetup">${compInner()}</div>`;
  if (S.sheet != null) { const es = echoes(S.id, S.sheet); return `<div class="sheetup"><h3>Near this paragraph</h3>${es.map(e => echoHTML(e, { id: S.id, p: S.sheet }, false)).join('')}<button class="btn" data-do="closesheet">Close</button></div>`; }
  return '';
}

/* ---- screens ---- */
const screens = {
  desk() {
    const ds = deskItems(), f = ds.find(i => i.id === S.front) || ds[0], rest = ds.filter(i => i !== f), tray = D.items.filter(i => i.where === 'tray');
    if (!f) return `<div class="list"><h1>The desk is clear</h1><p class="sub">Take something from the tray when you want to read. Nothing is waiting on you.</p><button class="btn fill" data-go="tray">Open the tray</button></div>`;
    const b = f.body, at = f.stop || 0; let pre = '', post = '';
    for (let k = at - 1; k >= 0; k--) if (typeof b[k] === 'string') { const s = b[k].match(/[^.]+\.$/); pre = s ? s[0].trim() : ''; break; }
    b.slice(at - (b[at - 1]?.h ? 1 : 0)).forEach(x => { if (typeof x === 'string') post += `<p>${esc(x)}</p>`; else if (x.h) post += `<h2>${esc(x.h)}</h2>`; });
    const front = `<button class="front" data-open="${f.id}"><h1>${esc(f.title)}</h1><div class="meta">${esc(f.source)}, ${left(f)} minutes left</div>${f.progress ? `<p class="before">${esc(pre)}</p><div class="resume">You stopped here. ${esc(f.last)}</div>` : ''}${post}<span class="fade"></span><span class="btn fill go">${f.progress ? 'Carry on' : 'Start'}</span></button>`;
    if (S.dev === 'phone') return `${front}<div style="background:var(--desk);position:relative;padding-top:6px">${rest.map(i => `<button class="prow" data-open="${i.id}"><b>${esc(i.title)}</b><span class="mn">${left(i)} min</span></button>`).join('')}<button class="prow" data-go="page-m" style="border:0"><small>${tray.length} in the tray. None of it needs sorting.</small></button></div>`;
    return `<div class="deskwrap">${front}<div class="side">${rest.map(i => { const m = D.marks.filter(m => m.item === i.id && m.note).at(-1), n = Math.min(4, Math.ceil(left(i) / 8));
      return `<div class="piece" style="margin-bottom:${20 + n * 4}px"><button class="sheet" data-open="${i.id}"><h3>${esc(i.title)}</h3><div class="sub">${esc(i.source)}, ${left(i)} min left</div>${m ? `<div class="said">${esc(m.note)}</div>` : ''}</button>${[...Array(n)].map((_, k) => `<span class="edge" style="bottom:${-(k + 1) * 4}px;z-index:${2 - k}"></span>`).join('')}<button class="back" data-do="putback" data-id="${i.id}">Put back</button></div>`; }).join('')}
      <div class="piece"><button class="sheet" data-go="page"><h3>${esc(D.draft.title)}</h3><div class="sub">Your draft, ${D.draft.paras.length} paragraphs</div></button></div>
      ${ds.length < DESK_MAX - 1 ? `<button class="slot" data-go="tray">Room for ${['', 'one', 'two', 'three', 'four'][DESK_MAX - 1 - ds.length]} more</button>` : ''}
      <button class="trayline" data-go="tray"><b>${tray.length} in the tray</b>None of it needs sorting. Unread pieces move to the library after two weeks.</button></div></div>`;
  },
  read() { const i = item(S.id); return i.pdf && S.dev === 'mac' ? pdf(i) : reader(i); },
  compare() {
    const c = S.cmp || { from: 'loop', p: 5, to: 'actors' }; S.cmp = c; const a = item(c.from), es = echoes(c.from, c.p, 5), e = es.find(e => e.item === c.to) || es[0]; if (!e) return '';
    c.to = e.item; const b = item(e.item), l = S.links.find(l => l.a === a.id && l.b === b.id);
    const ctx = (it, p, hot) => it.body.map((x, k) => typeof x !== 'string' || Math.abs(k - p) > 2 ? '' : `<p class="${k === p ? 'hot' : ''}">${k === p ? marked(it, k) : esc(x)}</p>${k === p ? hot : ''}`).join('');
    const opts = ['Same idea', 'Builds on', 'Pushes back', 'Not related'], my = D.marks.find(m => m.item === a.id && m.para === c.p && m.note);
    const note = e.note ? `<div class="mynote"><small>${label(e).join(', ')}</small>${esc(e.mark.note)}</div>` : '';
    return `<div class="cmp"><div class="pane"><div><h2>${esc(a.title)}</h2><div class="meta">${esc(a.source)}, you are reading this</div>${ctx(a, c.p, my ? `<div class="mynote"><small>You wrote, ${my.date}</small>${esc(my.note)}</div>` : '')}</div></div>
    <div class="pane r"><div>${es.length > 1 ? `<div class="others">${es.map(x => `<button data-do="beside" data-to="${x.item}" data-p="${c.p}" class="${x.item === e.item ? 'on' : ''}">${esc(item(x.item).title)}</button>`).join('')}</div>` : ''}<h2>${esc(b.title)}</h2><div class="meta">${esc(b.source)}. Shared words: ${e.why.join(', ')}.</div>${ctx(b, e.para, note)}</div></div>
    <div class="verdict"><span class="q">${l ? 'Linked.' : 'How do they relate?'}</span><div class="opts">${opts.map(o => `<button class="btn ${(l ? l.type : c.type) === o.toLowerCase() ? 'on' : ''}" data-do="rel" data-t="${o.toLowerCase()}">${o}</button>`).join('')}</div><span class="grow">${c.type || l ? `<input id="relnote" placeholder="Why? One line, if you want." value="${esc(l?.note || '')}">` : `<span class="quiet">The app only knows they use the same words. You say what it means.</span>`}</span>${c.type ? `<button class="btn fill" data-do="link">Save link</button>` : ''}</div></div>`;
  },
  page() {
    const d = D.draft;
    return `<div class="pg"><div class="sheet2"><h1>${esc(d.title)}</h1><div contenteditable="true" id="draft" spellcheck="false">${d.paras.map(p => typeof p === 'string' ? `<p>${esc(p)}</p>` : `<p class="cite">${esc(p.text)}<small>${esc(p.from)}</small></p>`).join('')}</div></div><div class="r"><h4>Yours, near the paragraph you are in</h4><div id="pgside"></div></div></div>`;
  },
  finish() {
    const i = item(S.id), f = S.fin, ms = D.marks.filter(m => m.item === i.id);
    if (f.done) {
      const seen = {}, unread = d => !d.mark && item(d.item).where !== 'library' && item(d.item).progress === 0 && item(d.item).source !== i.source;
      /* every paragraph you just read, and what you wrote, against unread text; best passage per source */
      [f.text, ...i.body.filter(b => typeof b === 'string'), ...ms.map(m => m.note)].filter(Boolean).forEach(q => Matcher.find(q, { exclude: [i.id], min: .115, limit: 4, filter: unread }).forEach(e => { const k = item(e.item).source; if (!seen[k] || seen[k].score < e.score) seen[k] = e; }));
      const v = Object.values(seen).sort((a, b) => b.score - a.score).slice(0, 3);
      return `<div class="fin"><div class="of">${esc(i.title)} has left the desk.</div><p class="kept">${esc(f.text || 'Finished without a note.')}</p><div class="sub">${f.text ? `Your words now stand for this piece in the library${f.use && f.use !== 'none' ? ', and are in ' + useName(f.use) : ''}. They will come back in the margin when you read something close to them.` : 'It is in the library, with its marks.'}</div>
      <div class="voices"><h2>Close to this, from others</h2><div class="sub" style="margin-bottom:16px">Unread, one passage per source. None is from ${esc(i.source)}.</div>${v.map(e => `<div class="voice"><div><p>${esc(e.raw)}</p><div class="from">${esc(item(e.item).title)}, ${esc(item(e.item).source)}</div></div>${item(e.item).where === 'desk' ? '<span class="quiet">On the desk</span>' : `<button class="btn" data-do="take" data-id="${e.item}">Put on desk</button>`}</div>`).join('') || '<div class="hint">Nothing unread comes close.</div>'}</div></div>`;
    }
    return `<div class="fin"><div class="of">Finishing ${esc(i.title)}</div><h1>What did it say?</h1><div class="sub">From memory, in your own words. One or two sentences is plenty.</div><textarea class="big" id="fintext" placeholder="Start with the part you would tell someone.">${esc(f.text || '')}</textarea>
    <div class="cov"><div class="lab">Your ${ms.length} mark${ms.length === 1 ? '' : 's'}<small>${f.show ? 'Compare, then correct yourself.' : 'Covered while you write.'}</small></div><div>${f.show ? ms.map(m => `<div class="mk">${m.note ? `<em>${esc(m.note)}</em>` : ''}<span class="quiet">${esc(m.text)}</span></div>`).join('') : `<div class="bars">${ms.map((m, k) => `<i style="width:${88 - k * 17}%"></i>`).join('')}</div>`}<button class="link" style="margin-top:12px;font-size:13.5px" data-do="showmarks">${f.show ? 'Cover them' : 'Show them'}</button></div></div>
    <div class="cov"><div class="lab">Where will you use it?<small>Optional.</small></div><div class="uses">${[['draft', D.draft.title], ['agents', 'Agent workflows'], ['swift', 'Swift, properly']].map(([k, t]) => `<button class="btn ${f.use === k ? 'on' : ''}" data-do="use" data-k="${k}">${esc(t)}</button>`).join('')}</div></div>
    <div class="acts"><button class="btn fill" data-do="finish">Finish</button><button class="link" data-do="finishblank">Finish without a note</button><button class="link" data-do="putback" data-id="${i.id}">Not worth finishing, put it back</button></div></div>`;
  },
  tray() {
    const t = D.items.filter(i => i.where === 'tray').map(i => { let best = null; i.body.forEach(b => typeof b === 'string' && Matcher.find(b, { exclude: [i.id], limit: 1, min: .1, filter: d => !!d.mark }).forEach(e => { if (!best || e.score > best.score) best = e; })); return { i, best }; });
    const row = ({ i, best }) => `<div class="tr"><div><h3>${esc(i.title)}</h3><div class="s">${esc(i.source)}, ${i.mins} min. ${i.via === 'Following' ? 'From a source you follow' : i.via}. Moves to the library in ${i.leaves} days.</div>${best ? `<div class="touch"><b>${best.note ? (best.mark.kind === 'disagree' ? 'Near your objection' : 'Near your note') : 'Near your mark'}</b>${esc(quote(best))}</div>` : ''}</div><button class="btn" data-do="take" data-id="${i.id}">Put on desk</button></div>`;
    const near = t.filter(x => x.best).sort((a, b) => b.best.score - a.best.score), far = t.filter(x => !x.best);
    return `<div class="list"><h1>Tray</h1><div class="sub">Take what you want to read. Leave the rest: after two weeks it moves to the library by itself, where search and the margin can still find it.</div>${near.length ? `<h4 style="margin-top:0">Close to what you have been thinking</h4>${near.map(row).join('')}` : ''}${far.length ? `<h4>New ground<span>nothing you have written touches these</span></h4>${far.map(row).join('')}` : ''}</div>`;
  },
  library() {
    return `<div class="lib"><aside>${[['all', 'Everything'], ...D.boards.map(b => [b.id, b.title])].map(([k, t]) => `<button data-do="board" data-k="${k}" class="${S.board === k ? 'on' : ''}">${esc(t)}</button>`).join('')}</aside><div><textarea class="ask" id="ask" rows="1" placeholder="${S.dev === 'mac' ? 'Type a thought, or paste a paragraph' : 'Type a thought'}">${esc(S.query)}</textarea><div id="libres">${libResults()}</div></div></div>`;
  },
};
function libResults() {
  const inB = id => S.board === 'all' || item(id).board === S.board;
  if (S.query.trim()) { const r = Matcher.find(S.query, { min: .08, shared: Math.min(2, S.query.trim().split(/\s+/).length), limit: 8, filter: d => inB(d.item) });
    return r.map(e => `<button class="lr" data-open="${e.item}" data-p="${e.para}"><div class="own ${e.note ? '' : 'pas'}">${esc(quote(e))}</div><div class="s">${label(e).filter(Boolean).join(', ')}. ${esc(item(e.item).title)}, ${esc(item(e.item).source)}</div><div class="why">shared words: ${e.why.join(', ')}</div></button>`).join('') || `<p class="hint" style="padding:22px 0">Nothing shares enough words with that. Try the words the author would have used.</p>`; }
  return D.items.filter(i => i.where === 'library' && inB(i.id)).map(i => `<button class="lr" data-open="${i.id}"><div class="own ${i.sentence ? '' : 'pas'}">${esc(i.sentence || i.title)}</div><div class="s">${i.sentence ? esc(i.title) + ', ' : ''}${esc(i.source)}. ${i.finished ? 'Finished ' + i.finished : 'Not read'}</div></button>`).join('');
}
const useName = k => k === 'draft' ? 'your draft' : D.boards.find(b => b.id === k).title;

/* ---- reading surfaces ---- */
function marked(i, p) {
  let t = esc(i.body[p]); D.marks.filter(m => m.item === i.id && m.para === p).forEach(m => { t = t.replace(esc(m.text), x => `<mark class="${m.kind}">${x}</mark>`); });
  if (S.comp && S.comp.item === i.id && S.comp.para === p && !t.includes(`>${esc(S.comp.text)}<`)) t = t.replace(esc(S.comp.text), x => `<mark class="live">${x}</mark>`); return t;
}
const act = i => S.active[i.id] ?? i.stop ?? 0;
function para(i, x, k, e = true) {
  if (x.h) return `<h2 id="s${k}">${esc(x.h)}</h2>`; if (x.code) return `<pre>${esc(x.code)}</pre>`;
  const n = e ? echoes(i.id, k).length : 0, cov = S.comp && S.comp.cover && S.comp.para === k;
  return `<p data-para="${k}" ${n ? `data-e="${n}"` : ''} class="${act(i) === k ? 'on' : ''} ${cov ? 'covered' : ''}">${marked(i, k)}</p>`;
}
function reader(i) {
  const text = `<article class="text"><h1>${esc(i.title)}</h1><div class="meta">${esc(i.source)}, ${i.mins} minutes</div>${i.body.map((x, k) => para(i, x, k)).join('')}</article>`;
  if (S.dev === 'phone') return text;
  let cur = -1; i.body.forEach((x, k) => { if (x.h && k <= act(i)) cur = k; });
  const heads = i.body.map((x, k) => x.h ? k : -1).filter(k => k >= 0);
  const out = heads.map((k, n) => { const end = heads[n + 1] ?? 1e9, c = D.marks.filter(m => m.item === i.id && m.para > k && m.para < end).length; return `<button data-do="jump" data-k="${k}" class="${k === cur ? 'on' : ''}">${esc(i.body[k].h)}${c ? `<span class="n">${c}</span>` : ''}</button>`; }).join('');
  return `<div class="reader"><div class="outline">${out}</div>${text}<div class="margin" id="margin">${marginHTML(i)}</div></div>`;
}
function marginHTML(i) {
  const a = act(i); let o = '';
  D.marks.filter(m => m.item === i.id && m.note && !(S.comp && S.comp.id === m.id)).forEach(m => o += `<div class="m" data-at="${m.para}"><div class="mine"><div class="w">${esc(m.note)}</div><div class="k"><span>${m.kind === 'key' ? 'You' : KIND[m.kind]}, ${m.date}</span><button class="link" data-do="edit" data-id="${m.id}">Edit</button></div></div></div>`);
  if (S.comp) o += `<div class="m" data-at="${S.comp.para}"><div class="composer">${compInner()}</div></div>`;
  else { const es = echoes(i.id, a, 3); o += `<div class="m" data-at="${a}">${es.slice(0, S.more ? 3 : 2).map(e => echoHTML(e, { id: i.id, p: a })).join('')}${es.length > 2 && !S.more ? `<button class="link" style="font-size:12.5px" data-do="more">1 more</button>` : ''}</div>`; }
  return o;
}
function compInner() { const c = S.comp;
  return `<div class="q">${c.cover ? 'The passage is covered. Say it without looking.' : esc(c.text)}</div><textarea id="comp" placeholder="${c.kind === 'disagree' ? 'What is wrong with it?' : 'Say it in your own words'}">${esc(c.note)}</textarea><div class="kinds">${['key', 'build', 'disagree'].map(k => `<button data-do="kind" data-k="${k}" class="${c.kind === k ? 'on' : ''}">${KIND[k]}</button>`).join('')}</div><div class="row"><button class="link" data-do="cover">${c.cover ? 'Uncover' : 'Cover passage'}</button><span class="sp"></span><button class="quiet" data-do="cancel">Cancel</button><button class="btn fill" data-do="save">Save</button></div>`; }
function pdf(i) {
  const a = act(i), body = i.body.map((x, k) => para(i, x, k, false) + (k === 7 ? `<table><tr><th>Rule</th><th>Question it answers</th></tr><tr><td>Budget</td><td>How much can this cost?</td></tr><tr><td>Check</td><td>Is the work done?</td></tr><tr><td>Hand-off</td><td>Who decides next?</td></tr></table><div class="cap">Table 1. Three rules, three questions.</div>` : '')).join('');
  const mine = D.marks.filter(m => m.item === i.id && m.para === a && m.note), es = echoes(i.id, a, 3);
  return `<div class="pdf"><div class="pdfscroll"><div class="pdfpage ${S.trim ? 'trim' : 'full'}"><h1>${esc(i.title)}</h1><div class="by">Sample preprint, authors omitted</div><div class="cols" lang="en">${body}</div>${S.trim ? '' : '<div class="folio">1</div>'}</div></div><div class="pdfside"><div class="here">${esc(i.body[a]).split('. ')[0].replace(/\.$/, '')}.</div>${S.comp ? `<div class="m"><div class="composer">${compInner()}</div></div>` : ''}${mine.map(m => `<div class="m"><div class="mine"><div class="w">${esc(m.note)}</div><div class="k"><span>${m.kind === 'key' ? 'You' : KIND[m.kind]}, ${m.date}</span><button class="link" data-do="edit" data-id="${m.id}">Edit</button></div></div></div>`).join('')}${S.comp ? '' : es.map(e => echoHTML(e, { id: i.id, p: a })).join('') || '<div class="hint">Nothing you have is close to this paragraph.</div>'}</div></div>`;
}

/* ---- after render: place margin, keep scroll ---- */
function place() {
  const m = $('#margin'); if (!m) return; const base = m.getBoundingClientRect().top; let y = 0;
  $$('.m', m).sort((a, b) => a.dataset.at - b.dataset.at || $$('.mine', b).length - $$('.mine', a).length).forEach(el => { const p = $(`[data-para="${el.dataset.at}"]`); if (!p) return; y = Math.max(y, p.getBoundingClientRect().top - base + 3); el.style.top = y + 'px'; if (el.offsetHeight) y += el.offsetHeight + 22; });
}
let lastKey = '', scrollY = 0;
function after() {
  const key = S.dev + S.screen + (S.screen === 'read' || S.screen === 'finish' ? S.id + !!S.fin.done : ''), b = $('.body'); place();
  if (key !== lastKey) { scrollY = 0; if (S.screen === 'read') { const p = $(`[data-para="${act(item(S.id))}"]`); if (p && act(item(S.id)) > 1 && !item(S.id).pdf) scrollY = p.offsetTop - (S.dev === 'mac' ? 358 : 130); } }
  b.scrollTop = scrollY; lastKey = key; b.onscroll = () => { scrollY = b.scrollTop; hideBar(); };
  const t = $('#comp'); if (t) { t.oninput = () => S.comp.note = t.value; t.focus({ preventScroll: true }); t.setSelectionRange(t.value.length, t.value.length); }
  const f = $('#fintext'); if (f) { f.oninput = () => S.fin.text = f.value; if (S.dev === 'mac') f.focus({ preventScroll: true }); }
  const q = $('#ask'); if (q) { q.oninput = () => { S.query = q.value; $('#libres').innerHTML = libResults(); }; }
  if ($('#draft')) { const up = () => { const n = getSelection().anchorNode, el = n && (n.nodeType === 3 ? n.parentElement : n), p = el?.closest?.('#draft p') || $$('#draft p').at(-1); if (!p) return;
      D.draft.paras = $$('#draft p').map(p => p.classList.contains('cite') ? { text: p.firstChild.textContent, from: $('small', p)?.textContent || '' } : p.textContent);
      const r = Matcher.find(p.textContent, { limit: 4, min: .1, filter: d => !!d.mark }); $('#pgside').innerHTML = r.map(e => `<div class="echo ${e.note ? 'you' : ''}"><div class="k">${label(e)[0]} <span>${label(e)[1]}</span></div><div class="q">${esc(quote(e))}</div><div class="from">${esc(item(e.item).title)}</div><div class="acts"><button class="link" data-do="cite" data-id="${e.mark.id}">Add to draft</button></div></div>`).join('') || '<div class="hint">Nothing of yours is close to this paragraph yet.</div>'; };
    $('#draft').onkeyup = $('#draft').onclick = up; up(); }
}
const go = (s, id) => { hideBar(); S.comp = null; S.sheet = null; S.more = false; S.screen = s; if (id) S.id = id; if (s === 'finish' && S.fin.id !== S.id) S.fin = { id: S.id }; history.replaceState(0, '', hash()); render(); };
const hash = () => '#' + [S.dev, S.screen, ...(['read', 'finish'].includes(S.screen) ? [S.id] : []), ...(S.dark ? ['dark'] : [])].join('/');
const flash = t => { $('.flash')?.remove(); const d = document.createElement('div'); d.className = 'flash'; d.setAttribute('role', 'status'); d.textContent = t; document.body.append(d); setTimeout(() => d.remove(), 2600); };

/* ---- selection ---- */
let sel = null; const hideBar = () => { $('.selbar')?.remove(); $('.dock')?.remove(); sel = null; };
function onSelect() {
  if (S.screen !== 'read' || S.comp) return; const s = getSelection(), t = s.toString().replace(/\s+/g, ' ').trim(); if (t.length < 3) { hideBar(); return; }
  const p = (s.anchorNode.nodeType === 3 ? s.anchorNode.parentElement : s.anchorNode).closest('[data-para]'); if (!p) return;
  const k = +p.dataset.para, full = item(S.id).body[k], text = full.includes(t) ? t : full.slice(Math.max(0, full.indexOf(t.slice(0, 12)))); hideBar(); sel = { para: k, text };
  const acts = [['mark', 'Mark', 'M'], ['key', 'Say it', 'N'], ['disagree', 'Push back', 'D'], ['near', 'What’s near', 'E']], el = document.createElement('div');
  el.className = S.dev === 'mac' ? 'selbar' : 'dock'; el.innerHTML = acts.map(([a, t, kb]) => `<button data-sel="${a}">${S.dev === 'phone' && a === 'near' ? 'Near' : t}${S.dev === 'mac' ? `<kbd>${kb}</kbd>` : ''}</button>`).join('');
  if (S.dev === 'phone') $('.phone').append(el); else { document.body.append(el); const r = s.getRangeAt(0).getBoundingClientRect(); el.style.left = Math.max(12, Math.min(innerWidth - el.offsetWidth - 12, r.left + r.width / 2 - el.offsetWidth / 2)) + 'px'; el.style.top = Math.max(60, r.top - el.offsetHeight - 8) + 'px'; }
}
function doSel(a) {
  if (!sel) return; const { para, text } = sel; S.active[S.id] = para; getSelection().removeAllRanges(); hideBar();
  if (a === 'near') { if (S.dev === 'phone') S.sheet = para; else if (echoes(S.id, para).length) { S.cmp = { from: S.id, p: para, to: echoes(S.id, para)[0].item }; return go('compare'); } else flash('Nothing you have is close to this'); }
  else if (a === 'mark') D.marks.push({ id: 'u' + ++seq, item: S.id, para, text, kind: 'mark', note: '', date: 'Just now' });
  else S.comp = { item: S.id, para, text, kind: a, note: '', cover: false };
  render();
}

/* ---- actions ---- */
const acts = {
  dev() { S.dev = S.dev === 'mac' ? 'phone' : 'mac'; go(['compare', 'page'].includes(S.screen) ? 'desk' : S.screen); }, dark() { S.dark = !S.dark; history.replaceState(0, '', hash()); render(); },
  beside(d) { const from = S.screen === 'compare' ? S.cmp.from : S.id; if (S.dev === 'phone') { S.active[d.to] = undefined; return go('read', d.to); } S.cmp = { from, p: +d.p, to: d.to }; go('compare'); },
  closecmp() { go('read', S.cmp.from); }, rel(d) { S.cmp.type = d.t; render(); $('#relnote')?.focus(); },
  link() { const c = S.cmp, note = $('#relnote').value; S.links = S.links.filter(l => !(l.a === c.from && l.b === c.to)); S.links.push({ a: c.from, b: c.to, type: c.type, note }); c.type = null; render(); flash('Link saved'); },
  trim() { S.trim = true; render(); }, full() { S.trim = false; render(); }, more() { S.more = true; render(); },
  jump(d) { const b = $('.body'), n = +d.k + 1; S.active[S.id] = n; scrollY = $('#s' + d.k).offsetTop - 60; render(); },
  kind(d) { S.comp.kind = d.k; render(); }, cover() { S.comp.cover = !S.comp.cover; render(); }, cancel() { S.comp = null; render(); }, closesheet() { S.sheet = null; render(); },
  save() { const c = S.comp; if (c.id) Object.assign(D.marks.find(m => m.id === c.id), { note: c.note, kind: c.note ? c.kind : 'mark' }); else D.marks.push({ id: 'u' + ++seq, item: c.item, para: c.para, text: c.text, kind: c.note.trim() ? c.kind : 'mark', note: c.note.trim(), date: 'Just now' }); S.comp = null; render(); },
  edit(d) { const m = D.marks.find(m => m.id === d.id); S.comp = { ...m, cover: false }; S.active[S.id] = m.para; render(); },
  putback(d) { item(d.id).where = 'library'; go('desk'); flash('Put back in the library, with its marks'); },
  take(d) { if (deskItems().length + 1 >= DESK_MAX) return flash('The desk holds five. Finish or put one back first.'); item(d.id).where = 'desk'; render(); flash('On the desk'); },
  showmarks() { S.fin.show = !S.fin.show; render(); }, use(d) { S.fin.use = S.fin.use === d.k ? null : d.k; render(); },
  finish() { const f = S.fin, i = item(S.id); f.text = (f.text || '').trim(); if (!f.text) return flash('Write a line, or finish without a note'); i.where = 'library'; i.progress = 1; i.finished = 'today'; i.sentence = f.text; if (D.boards.some(b => b.id === f.use)) i.board = f.use; if (f.use === 'draft') D.draft.paras.push({ text: f.text, from: i.title }); f.done = true; render(); },
  finishblank() { const i = item(S.id); i.where = 'library'; i.progress = 1; i.finished = 'today'; S.fin.text = ''; S.fin.done = true; render(); },
  board(d) { S.board = d.k; render(); }, cite(d) { const m = D.marks.find(m => m.id === d.id); D.draft.paras.push({ text: m.note || m.text, from: item(m.item).title }); render(); },
};
addEventListener('mousedown', e => { if (e.target.closest('[data-sel]')) e.preventDefault(); });
addEventListener('click', e => {
  const t = e.target.closest('[data-sel],[data-do],[data-go],[data-open],[data-para]'); if (!t) return; const d = t.dataset;
  if (d.sel) return doSel(d.sel); if (d.do) return acts[d.do](d); if (d.go) return go(d.go === 'page-m' ? 'tray' : d.go);
  if (d.open) { if (d.p) S.active[d.open] = +d.p; return go('read', d.open); }
  if (d.para && S.screen === 'read' && !S.comp && !getSelection().toString()) { S.active[S.id] = +d.para; S.more = false; if (S.dev === 'phone') S.sheet = echoes(S.id, +d.para).length ? +d.para : null; render(); }
});
addEventListener('mouseup', () => setTimeout(onSelect, 0)); addEventListener('touchend', () => setTimeout(onSelect, 60));
addEventListener('keydown', e => { if (/TEXTAREA|INPUT/.test(e.target.tagName)) { if (e.key === 'Enter' && e.metaKey && S.comp) acts.save(); if (e.key === 'Escape' && S.comp) acts.cancel(); return; }
  const m = { m: 'mark', n: 'key', d: 'disagree', e: 'near' }[e.key.toLowerCase()]; if (sel && m && !e.metaKey && !e.ctrlKey) { e.preventDefault(); doSel(m); } });
addEventListener('resize', () => { place(); });
function route() { const a = location.hash.slice(1).split('/').filter(Boolean); S.dark = a.includes('dark'); const r = a.filter(x => x !== 'dark'); S.dev = r[0] === 'iphone' || r[0] === 'phone' ? 'phone' : 'mac'; S.screen = screens[r[1]] ? r[1] : 'desk'; if (item(r[2])) S.id = r[2]; S.comp = null; S.sheet = null; if (S.fin.id !== S.id) S.fin = { id: S.id }; render(); }
addEventListener('hashchange', route); window.GROVE = { S, D, render, echoes, go }; document.fonts.ready.then(place); route(); document.fonts.load('20px Newsreader').then(place);
})();
