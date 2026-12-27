// node shoot.js <html> <out.png> <width> <height>
const { chromium } = require('playwright');
(async () => {
  const [, , html, out, w, h] = process.argv;
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: +w, height: +h }, deviceScaleFactor: 2 });
  await p.goto('file://' + require('path').resolve(html));
  await p.evaluate(() => document.fonts.ready);
  const lines = await p.evaluate(() => {
    const out = [];
    for (const el of document.querySelectorAll('.grove-content > p')) {
      const r = document.createRange(), n = el.firstChild; if (!n || n.nodeType !== 3) continue;
      let top = null, count = 0; const rows = [];
      for (let i = 0; i < n.length; i++) { r.setStart(n, i); r.setEnd(n, i + 1); const b = r.getClientRects()[0]; if (!b) continue;
        if (top !== null && Math.abs(b.top - top) > 4) { rows.push(count); count = 0; } top = b.top; count++; }
      out.push(...rows);
    }
    return Math.round(out.reduce((a, b) => a + b, 0) / out.length);
  });
  console.log(out, 'average characters per full line:', lines);
  await p.screenshot({ path: out }); await b.close();
})();
