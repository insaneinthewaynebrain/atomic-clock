# iPhone app

`WatchCore` is the part of the iPhone app that isn't a screen: the watch records, accuracy and wear sums, power reserve,
service dates, timegrapher analysis, and the importer for the web app's "Export everything" file. The screens come next,
in SwiftUI, and need a Mac with Xcode to build.

- Test it: `cd ios/WatchCore && swift test` (Mac or Linux).
- `Tests/make-fixtures.js` runs the web app's own code and saves its answers; the Swift tests must match them.
  Run it again if the sums in `js/accuracy.js`, `js/timegrapher.js` or `js/model.js` change.

Where it differs from the web app on purpose: calendar dates don't shift with the time zone, quartz watches are judged by
quartz limits, a wear left running for 36 hours is flagged, and the timegrapher can correct for the phone's audio clock.

Not imported yet: alarms, timers, medication, sleep, world clock places, visiting watches and settings.
