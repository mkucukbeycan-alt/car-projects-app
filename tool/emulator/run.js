// Test-only: opens the harness in headless Chromium and prints its results.
// Usage: node tool/emulator/run.js http://127.0.0.1:8090/ [only-prefix]
const { chromium } = require('playwright');
(async () => {
  const url = process.argv[2] + (process.argv[3] ? `?only=${process.argv[3]}` : '');
  const b = await chromium.launch();
  const p = await b.newPage();
  let done;
  const finished = new Promise((r) => (done = r));
  p.on('console', (m) => {
    const t = m.text();
    if (process.env.EMU_DEBUG) console.log('C', m.type(), t.slice(0, 200));
    if (t.startsWith('EMU ')) {
      console.log(t.slice(4));
      if (t.includes('"done":true')) done();
    } else if (m.type() === 'error') console.log(JSON.stringify({ consoleError: t.slice(0, 400) }));
  });
  p.on('pageerror', (e) => console.log(JSON.stringify({ pageError: String(e).slice(0, 400) })));
  await p.goto(url);
  await Promise.race([finished, new Promise((r) => setTimeout(r, 600000))]);
  await b.close();
  process.exit(0);
})();
