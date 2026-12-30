# iPhone app

`WatchBox` runs the original app (`../js`, `../index.html`, `../styles.css`: the same files, not a copy) inside an iPhone
app, and joins it to the parts of the iPhone a web page can't reach. Open `ios/WatchBox.xcodeproj` in Xcode and press Run.
Needs iOS 26.1 or later, for Apple's alarm system. "Watch Box" is a working name, and the bundle identifier
`app.watchbox.working` must be changed before anything goes to the App Store.

- `bridge.js` is the page's half and `Bridge.swift` the iPhone's: Face ID, sharing, printing, location, keeping the screen
  on, time from Apple's servers, and a spare copy of the collection's data (not yet its photos).
- `PhoneAlarms.swift` hands every alarm and timer to AlarmKit, so they ring with the phone locked, on silent or the app closed.
  Sunrise alarms are handed over 15 days at a time and topped up whenever the app is opened.
- `Sounds` are the app's own tones, saved from `js/music.js` at 28 seconds. Make them again if the music changes.
- In the web files, anything only for the iPhone is behind `native` (`js/native.js`), which is null in a browser.
- Debug builds take `TEST_DATA` (the saved data as JSON; nothing is kept), `TEST_SCREEN` (such as `tools/alarm`) and
  `TEST_PROBE` (JavaScript whose answer is printed).

`WatchCore` isn't used by the app at the moment. It holds tested Swift versions of the watch records, accuracy and wear sums,
timegrapher analysis and backup importer, for when screens are rebuilt natively. `cd ios/WatchCore && swift test`.
