// Calendar dates saved as "2024-01-01" have no time zone. new Date("2024-01-01") reads them as midnight in London,
// which is still 31 December in America, so always go through these.
const DATE_ONLY = /^(\d{4})-(\d\d)-(\d\d)$/;

/** A Date for a saved day (midnight where the phone is), a timestamp or a Date. */
export function toDate(v) {
  const m = typeof v === 'string' && DATE_ONLY.exec(v);
  return m ? new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3])) : new Date(v);
}
/** "2024-01-01" for the day it is on this phone at that moment (default: today). */
export function isoDay(t = Date.now()) {
  const x = new Date(t), p = (n) => String(n).padStart(2, '0');
  return `${x.getFullYear()}-${p(x.getMonth() + 1)}-${p(x.getDate())}`;
}
