const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage();
  for (const l of ['en', 'uk']) {
    await p.goto('file://' + __dirname + '/guide_' + l + '.html');
    await p.waitForTimeout(500);
    await p.pdf({ path: __dirname + '/guide_' + l + '.pdf', format: 'A4', printBackground: true, preferCSSPageSize: true });
  }
  await b.close();
})();
