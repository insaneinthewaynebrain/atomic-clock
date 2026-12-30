// The iPhone app runs these same files inside itself and adds `window.NativeApp` (ios/WatchBox/bridge.js).
// In a web browser there is no NativeApp, so `native` is null and nothing changes.
export const native = window.NativeApp || null;

/** Where to turn a permission back on, in words that are true for this version. */
export const settingsPath = (what) => `Settings → Apps → ${native ? native.appName : 'Safari'} → ${what}`;
