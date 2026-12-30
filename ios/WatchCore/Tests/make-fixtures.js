// Runs the web app's own code in a browser and saves its answers, for the Swift tests to match.
// From the repository root:  python3 -m http.server 8123 &  then  node ios/WatchCore/Tests/make-fixtures.js
const { chromium } = require('playwright'), fs = require('fs'), path = require('path');
(async () => {
  const b = await chromium.launch(), p = await (await b.newContext({ serviceWorkers: 'block' })).newPage();
  await p.goto('http://localhost:8123/');
  const out = await p.evaluate(async () => {
    const store = await import('/js/store.js'), acc = await import('/js/accuracy.js'), tg = await import('/js/timegrapher.js'), ph = await import('/js/photos.js'), wr = await import('/js/wrist.js'), md = await import('/js/model.js');
    const T0 = Date.UTC(2026, 0, 5, 9), D = 86400000;
    const c = document.createElement('canvas'); c.width = c.height = 8;
    const face = await ph.addPhoto(await new Promise((r) => c.toBlob(r, 'image/jpeg')));
    const doc = await ph.addFile(new File(['%PDF-1.4 test'], 'receipt.pdf', { type: 'application/pdf' }));
    store.importData({ watches: [
      { id: 'a', name: 'Sample Diver', brand: 'Sample', model: 'Diver', status: 'owned', movement: 'automatic', powerReserve: '70', bph: 28800, purchaseDate: '2024-01-01', purchasePrice: 3500, value: 3400, valueDate: '2025-06-01', serial: 'S1', box: true,
        face, faceShape: 'square', lastService: '2024-02-29', serviceInterval: 1.5, insurance: { insurer: 'Example', sumInsured: 4000 }, insDocs: [{ id: 'd1', photoId: doc, name: 'receipt.pdf', type: 'application/pdf', added: T0 }],
        runs: [{ id: 'r1', readings: [0, 1.5, 3, 4, 6.5].map((o, i) => ({ id: 'm' + i, t: T0 + i * 2.25 * D, offset: o, synced: true, pos: i === 2 ? 'dialup' : undefined })) }, { id: 'r2', readings: [[20, -2], [23, -9.5]].map(([d, o]) => ({ id: 'n' + d, t: T0 + d * D, offset: o })) }],
        timegrapher: [{ t: T0 + 21 * D, rate: 3.4, beatError: 0.4, bph: 28800, confidence: 'High', seconds: 120 }], places: [{ id: 'p1', lat: 51.5, lon: -0.1, name: 'London', sub: 'England', when: T0 }] },
      { id: 'b', name: 'Sample Quartz', movement: 'quartz', status: 'sold', soldDate: '2025-03-30', photos: ['gone'] }],
      wear: [{ id: 'w1', watchId: 'a', on: T0, off: T0 + 10 * 3600000 }, { id: 'w2', watchId: 'a', on: T0 + D, off: T0 + 2.5 * D }], money: 'GBP' });
    const data = store.exportData(); data.photos = await ph.exportPhotos([face, doc]);
    const [a] = store.get().watches, st = acc.watchStats(a);
    let seed = 7; const rnd = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
    const trains = [[28800, 4.2, 0.4, 0.05, 0], [21600, -63, 1.8, 0.15, 25], [18000, 21, 0.1, 0.3, 12], [36000, 0, 0, 0.02, 40]].map(([bph, rate, be, miss, noise]) => {
      const beat = 3600 / bph / (1 + rate / 86400), ts = [];
      for (let n = 0; n * beat < 120; n++) if (rnd() > miss) ts.push(1000 + n * beat + (n & 1 ? be / 1000 : 0) + (rnd() - 0.5) * 0.0006);
      for (let i = 0; i < noise; i++) ts.push(1000 + rnd() * 120);
      ts.sort((x, y) => x - y);
      return { bph, trueRate: rate, trueBeatError: be, ticks: ts, web: tg.analyse(ts, bph) };
    });
    return { backup: data, answers: { overall: st.overall, days: st.overallDays, current: st.runAvg, rates: st.runs.flatMap((r) => r.readings.map((x) => x.rate ?? null)), stopsAt: wr.stopsAt(a), nextService: md.serviceInfo(a).next, trains } };
  });
  const dir = path.join(__dirname, 'WatchCoreTests/Fixtures');
  fs.writeFileSync(path.join(dir, 'web-backup.json'), JSON.stringify(out.backup, null, 1));
  fs.writeFileSync(path.join(dir, 'web-answers.json'), JSON.stringify(out.answers));
  await b.close();
})();
