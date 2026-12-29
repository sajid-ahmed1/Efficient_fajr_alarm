# Rise for Fajr (iPhone + Apple Watch)

A SwiftUI app that wakes you for Fajr with a vibration, during light sleep, and stops by itself once you've got up.

## Apps

- **iPhone** (`RiseForFajrPhone/`): set up once with one simple question per screen (location, Fajr method, latest wake-up time, how early), then change anything later. Installing it installs the watch app automatically, as long as Automatic App Install is on in the Watch app (the default).
- **Apple Watch** (`FajrAlarm/`): runs the alarm. If you set up on the phone, the watch only asks for motion and heart-rate permission. It also works without the phone.
- **Shared** (`Shared/`): settings, Fajr maths, theme, and `SettingsSync`, which keeps settings the same on both through WatchConnectivity. The most recent change wins.

## How it works

1. **Fajr and sunrise** are calculated on the watch from your location (no network). You can pick from these calculation methods: MWL, ISNA, Egyptian, Umm al-Qura and Karachi.
2. **Wake-by time**: N minutes before sunrise (the later part of Fajr), or N minutes after Fajr starts.
3. **Smart window**: up to 25 minutes before that time, a watchOS *smart alarm* session (`WKExtendedRuntimeSession`) starts and watches wrist movement and heart rate. In deep sleep you barely move and your heart rate is at its lowest. The alarm goes off when either:
   - you move a fair amount (15 movement samples in a minute), or
   - your heart rate is clearly above your usual for the night (+8%, at least +4 bpm, compared with the median of the previous 4 hours) and you move a little (5 samples).

   If neither happens, it wakes you at the deadline.
4. **Vibration**: `notifyUser(hapticType:repeatHandler:)` taps every 1.5 s. Turn on Silent Mode so it's vibration only.
5. **Stopping it**: get up. After 5 seconds of being up, the alarm stops by itself, without you looking at the watch. Walking counts, and so does standing still: your arm hanging down with your wrist at least 15 cm higher than it was in bed, or your wrist at least 50 cm higher in any position. The height in bed is learned with the barometric altimeter before the alarm rings. If you do look, the app shows the countdown and a **Stop** button.
6. **Setting the next one**: watchOS only lets the app set an alarm while it's on screen, so open the app once after each alarm. A notification reminds you when the alarm stops, and again at 8 pm if you haven't.

## Tahajjud (optional)

Setup asks whether you want to wake for Tahajjud too, then which third of the night (last or middle), when in it, and on which nights. The night runs from sunset to Fajr.

- It uses the same light-sleep window, before the time you chose, and never rings later than 20 minutes before Fajr.
- It taps more slowly and gives up after 5 minutes.
- watchOS allows one scheduled smart alarm at a time, and only lets the app schedule one while it's on screen. So the Fajr alarm is scheduled when the Tahajjud one ends. If you sleep through Tahajjud, that can fail, so two backups are set in advance:
  - **iPhone** (`PhoneFajrBackup`): rings 5 minutes after your latest Fajr time. A real alarm on iOS 26 and later; ordinary notifications before that. Cancelled when the watch alarm stops.
  - **Watch** (`FajrBackup`): notifications each minute for 5 minutes after your latest Fajr time. Cancelled when the Fajr alarm rings.
- After changing settings on the iPhone, open the watch app once so it can set the new alarm.

## Build

Requires Xcode 15+ and watchOS 10+.

```sh
brew install xcodegen
xcodegen          # creates RiseForFajr.xcodeproj from project.yml
open RiseForFajr.xcodeproj
```

To build under another account, change the Team and bundle IDs in `project.yml` (the watch ID must start with the iPhone ID). Run the `RiseForFajr` scheme on your iPhone with a paired watch. Smart alarm sessions, motion and the pedometer don't work properly in the simulator.

Without XcodeGen: create a new **iOS App with Watch App** project, add `RiseForFajrPhone/` + `Shared/` to the iOS target and `FajrAlarm/` + `Shared/` to the watch target, add **Background Modes › Smart alarm** and **HealthKit** to the watch target, and copy the usage descriptions from `project.yml`.

## Limits to know

- Third-party apps can't read Apple's sleep stages live. Those are only written to HealthKit after you wake. Light sleep is estimated from movement, as other smart alarms do.
- watchOS gives a smart alarm session at most 30 minutes, so the window is capped at 25 to leave time to ring. If the session ends before you get up, the alarm keeps vibrating whenever the app is on screen.
- If the app isn't on screen when the alarm rings, watchOS shows its own alert with Open and Stop. Apps can't remove or change it. Open shows the countdown.
- watchOS also won't let the app close that alert from the background. When you get up without looking, the app drops the vibration to one light tap a minute until you tap Open or Stop, or the session ends (30 minutes after it started).
- The watch decides how often it reads heart rate overnight, often only every few minutes. Heart rate therefore backs up the motion signal and is never used alone. If Health access is denied, the app falls back to motion only.
- The barometer reads to about ±10 cm and can drift if the weather or the room's air pressure changes, such as a door slamming or the air conditioning. The standing thresholds in `UprightTracker.swift` need testing on a real wrist.
- The light-sleep thresholds in `AlarmEngine.swift` (`movementThreshold`, `movementSamplesToWake`) are first guesses and need tuning on a real wrist.
