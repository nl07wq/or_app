const { mkdir, writeFile } = require('node:fs/promises');
const { join } = require('node:path');
const { chromium } = require(process.env.ORAPP_PLAYWRIGHT_MODULE || 'playwright');

const url = process.argv[2] || 'http://127.0.0.1:8775/or_app/';
const output = process.argv[3] || 'build/classic-evidence';
const browserPath = process.argv[4] || 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';

async function measure(browser, mode, run) {
  const context = await browser.newContext({viewport: {width:390, height:844}, deviceScaleFactor:1});
  try {
    await context.addInitScript(mode => {
      if (location.protocol !== 'http:') return;
      const key = 'flutter.or_app_device_settings_v1';
      if (!localStorage.getItem(key)) {
        localStorage.setItem(key, JSON.stringify(JSON.stringify({presentationTheme:mode})));
      }
    }, mode);
    const page = await context.newPage();
    // These are separate documents. Warm runs retain the isolated context's
    // HTTP cache and settings; the normal per-session BOOT claim may be reused.
    const traces = [];
    for (const cache of ['cold', 'warm']) {
      const cdp = await context.newCDPSession(page);
      await cdp.send('Network.enable');
      const assets = new Map();
      cdp.on('Network.requestWillBeSent', ({requestId, request}) => {
        assets.set(requestId, {url: request.url, bytes: 0});
      });
      cdp.on('Network.loadingFinished', ({requestId, encodedDataLength}) => {
        if (assets.has(requestId)) assets.get(requestId).bytes = encodedDataLength;
      });
      await page.goto(url, {waitUntil:'domcontentloaded', timeout:25000});
      await page.waitForFunction(() => {
        const session = sessionStorage.getItem('or_app.startup_diagnostic.document_run_id');
        const trace = JSON.parse(localStorage.getItem('or_app.startup_diagnostic.v1') || '{}').events || [];
        const system = JSON.parse(localStorage.getItem('or_app.system_diagnostics.v2') || '{}');
        const start = performance.timeOrigin;
        return trace.some(e => e.documentRunId === session && e.event === 'FIRST_FLUTTER_FRAME') &&
          JSON.stringify(system).includes('DASHBOARD_FIRST_FRAME') &&
          (system.sessions || []).some(s => (s.events || []).some(e =>
            e.event === 'DASHBOARD_FIRST_FRAME' && Date.parse(e.timestamp) >= start));
      }, null, {timeout:25000});
      await page.waitForTimeout(1000);
      const state = await page.evaluate(() => {
        const start = performance.timeOrigin;
        const get = key => JSON.parse(localStorage.getItem(key) || '{}');
        const trace = (get('or_app.startup_diagnostic.v1').events || []).filter(e => Date.parse(e.timestamp) >= start);
        const diagnostics = get('or_app.system_diagnostics.v2');
        const events = (diagnostics.sessions || []).flatMap(s => s.events || []).filter(e => Date.parse(e.timestamp) >= start);
        return {start, timing:window.__orAppStartupTiming, trace, events};
      });
      if (mode === 'classic' && state.trace.some(e => e.event === 'BOOT_PRESENTATION_DECISION' && e.presentation === 'BOOT')) {
        throw new Error('CLASSIC settings were not applied');
      }
      if (run === 1) await page.screenshot({path:join(output,`${mode}-${cache}-dashboard.png`)});
      await cdp.send('LayerTree.enable');
      let idleLayerPaints = 0;
      cdp.on('LayerTree.layerPainted', () => idleLayerPaints++);
      const idle = await cdp.send('Performance.enable').then(async () => {
        const first = await cdp.send('Performance.getMetrics');
        await page.waitForTimeout(2000);
        const last = await cdp.send('Performance.getMetrics');
        return Object.fromEntries(last.metrics.filter(m => ['TaskDuration','ScriptDuration','LayoutCount'].includes(m.name))
          .map(m => [m.name,m.value-(first.metrics.find(x=>x.name===m.name)?.value||0)]));
      });
      traces.push({mode, run, cache, ...state, assets:[...assets.values()], idle, idleLayerPaints});
      await cdp.detach();
    }
    if (mode === 'classic' && run === 1) {
      for (const route of [
        'morning', 'activity', 'food', 'training', 'command-center',
        'data-center/history', 'data-center/history/body', 'system/device-settings',
      ]) {
        // A fresh document passes through the actual app startup and route
        // factory, also when the next route differs only by its hash.
        await page.goto('about:blank');
        await page.goto(new URL('#/' + route, url).href);
        await page.locator('flt-glass-pane').waitFor({state:'attached', timeout:25000});
        await page.waitForFunction(() => {
          const run = sessionStorage.getItem('or_app.startup_diagnostic.document_run_id');
          const data = JSON.parse(localStorage.getItem('or_app.startup_diagnostic.v1') || '{}');
          return data.events?.some(e => e.documentRunId === run &&
            e.event === 'FIRST_FLUTTER_FRAME');
        });
        await page.waitForTimeout(500);
        await page.screenshot({path:join(output, 'classic-' + route.replaceAll('/', '-') + '.png')});
      }
    }
    return traces;
  } finally { await context.close(); }
}

(async () => {
  await mkdir(output, {recursive:true});
  const browser = await chromium.launch({executablePath:browserPath});
  try {
    const runs = [];
    for (let i = 1; i <= 5; i++) {
      for (const mode of i % 2 ? ['standard','classic'] : ['classic','standard']) {
        const result = await measure(browser, mode, i);
        runs.push(...result);
        await writeFile(join(output,'startup-runs.json'), JSON.stringify(runs,null,2));
        console.log(mode,i,result.map(r => [r.cache,r.assets.length]));
      }
    }
  } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exitCode = 1; });
