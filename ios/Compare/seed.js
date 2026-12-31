// The same made-up collection for both versions. Printed as JSON.
const D = 86400000, now = Math.floor(Date.now() / 60000) * 60000;
const W = (id, brand, model, o = {}) => ({ id, name: `${brand} ${model}`, brand, model, status: 'owned', movement: 'automatic', powerReserve: 70, bph: 28800, runs: [], photos: [], added: now - 300 * D, ...o });
const soon = new Date(now + 3 * 3600000);
console.log(JSON.stringify({
  version: 2, createdAt: now - 300 * D, lastBackupAt: now, money: 'GBP', selectedWatchId: 'a', lastRunVersion: '73',
  watches: [
    W('a', 'Tudor', 'Pelagos FXD GMT', { reference: 'M2542G247NU', caseSize: 42, purchaseDate: '2024-01-05', purchasePrice: 3500, value: 3400, serial: 'X123', warrantyUntil: '2027-01-20', lastService: '2024-02-01', serviceInterval: 5, box: true, papers: true, willStatus: 'yes', willTo: 'James',
      readings: [0, 1.5, 3, 4, 6.5].map((s, i) => ({ id: 'r' + i, timestamp: now - (20 - i * 4) * D, offsetSeconds: s, source: 'manual', setToZero: i === 0, synced: true })) }),
    W('b', 'Omega', 'Speedmaster', { movement: 'manual', powerReserve: 50, purchasePrice: 6400, value: 5600 }),
    W('c', 'Casio', 'G-Shock', { movement: 'quartz', powerReserve: null, purchasePrice: 110 }),
    W('w', 'Rolex', 'Explorer', { status: 'wishlist', targetPrice: 6000 }), W('s', 'Seiko', 'SKX007', { status: 'sold', soldPrice: 250, soldDate: '2025-06-01' })],
  wear: Array.from({ length: 120 }, (_, i) => ({ id: 'w' + i, watchId: 'aabac'[i % 5], on: now - (i + 1) * D, off: now - (i + 1) * D + 10 * 3600000 })),
  worldSlots: [{ name: 'Tokyo', country: 'Japan', timezone: 'Asia/Tokyo', lat: 35.7, lon: 139.7 }, { name: 'New York', country: 'United States', timezone: 'America/New_York', lat: 40.7, lon: -74 }, null, null, null],
  weather: { mode: 'place', place: { name: 'London', lat: 51.5, lon: -0.12, country: 'United Kingdom', timezone: 'Europe/London' }, cache: null },
  sunPlace: { name: 'London', lat: 51.5, lon: -0.12 },
  alarms: [{ id: 'al', bank: 0, label: 'Work', time: `${String(soon.getHours()).padStart(2, '0')}:00`, days: [0, 1, 2, 3, 4, 5, 6], sound: 'medium', enabled: false }],
  sleep: { current: null, history: [] },
}));
