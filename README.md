# Footfall

The alarm ends when your feet hit the floor. You don't oversleep. You dismiss it.

The name on screen is Footfall. The wordmark is lowercase `footfall`. The Xcode target is still Upright. The bundle id is `com.keremsekerci.footfall`. StoreKit product ids are `com.keremsekerci.footfall.pro.yearly` ($29.99, 7-day free trial), `com.keremsekerci.footfall.pro.monthly` ($4.99) and `com.keremsekerci.footfall.pro.lifetime` ($59.99, one payment, non-consumable). Prices approved 09.12.2026 from the product spec (Faz 1); `.github/scripts/asc_subscriptions.py` sets them in App Store Connect (Actions → asc-register → subscriptions). Turkey has hand-set prices: 749.99, 99.99 and 1,499.99 TRY. The earlier `app.upright.*` ids and the App Store Connect record made for `app.upright.ios` are no longer used.

**Footfall is unverified.** `Brand/brand-sheet.html` says a web search found no consumer app with this exact name. That is not proof the name is available. Reserve it in App Store Connect and run a trademark search before shipping it.

**Simulator build, not a phone proof.** GitHub Actions run [46602054735](https://github.com/keremsek99-wq/footfall-ios/actions/runs/46602054735) on this pull request used Xcode 26.3 (build 17C529) and the iOS 26.2 simulator (`iphonesimulator26.2`). The log shows `** BUILD SUCCEEDED **` and `** TEST SUCCEEDED **`: 20 unit tests, 0 failures. That run does not prove the locked-phone AlarmKit backup chain. The overnight pass is in "First build on a Mac" below.

## What came from the newer prototype

The second prototype (`Upright/` sources, design board v0.1, onboarding board v0.3) is the product. Taken from it:

- Onboarding: see "Onboarding and paywall" below. The earlier nine- and twelve-step questionnaires were replaced by the five-step flow in the product spec.
- `UserProfile` and `reviewRequested` on `AppStore`.
- Hard paywall: no close, no free tier. Price, trial, and renewal text come from StoreKit. The trial timeline appears only when the selected product has a free trial. No countdown and no made-up discount. The headline follows the stated goal. Restore, Terms, and Privacy are on the screen. Terms and Privacy open the GitHub Pages copies of `docs/terms.html` and `docs/privacy.html`.
- Alarms are registered with AlarmKit only after `isPro`. Coming back to the foreground also rearms only when `isPro`. A pending wake check stays in the store when `isPro` drops, and the same alarm is scheduled again if the plan is back before that fire time. A ringing alarm is left alone. An empty entitlement read still clears Pro.
- The system review sheet is requested once, on the dawn screen, after a 3-day streak. Not during onboarding. iOS decides whether the sheet appears.
- A debug-only "DEBUG skip" button sets `isPro`. It is not a free plan.

`design-board.html` is board v0.1. `onboarding-paywall-board.html` is board v0.3. The SwiftUI follows v0.3 for onboarding, the plan, and the paywall.

## What was kept from the earlier fixes

- `openAppWhenRun` is not set. `OpenMissionIntent` uses `supportedModes = .foreground(.immediate)`.
- Backup alarms are registered for the next two mornings that have an alarm (a Friday covers Monday and Tuesday), with stable ids. Ten backups, 3 minutes apart: 30 minutes after the main alarm. It was every occurrence in 7 days, five backups 2 minutes apart; that was up to 35 fixed alarms per saved alarm, and dense AlarmKit schedules are reported to drop. A ringing alarm is not cancelled by a later sync. A failed `schedule` is not recorded as armed, and the previous chain stays until every replacement backup has been scheduled. Opening the app does not cancel that kept chain when the new schedules fail. Home says when alarm permission is off, when a save did not schedule, and when your backups are not covering the next morning.
- Editing an alarm schedules its main alarm again under the same id. If AlarmKit refuses that, the held alarm is cancelled and the edit scheduled; if that fails too, the saved version is put back and the editor says the edit did not schedule. A backup id names its morning, time and place in the chain, so a backup AlarmKit already holds under the same id is kept as it is (only a sound or snooze change misses it). Not yet checked on a phone which of the two AlarmKit does; both are handled.

## Alarm editor

Time and days on top, with "Rings in 8 h 20 min" under the wheel and Every day / Weekdays / Weekends shortcuts. Under them one list: Mission ›, Sound ›, Snooze, Wake check. Mission and Sound open their own page; the mission page lists the five missions in the onboarding's order and wording, with the anchor or spot setup under the chosen one.

- Save always answers. A mission that still needs setup shows "Needs setup" on its row; Save then says what is missing at the top and opens the mission page. A failed schedule is shown at the top, with an error haptic. Save turns a switched-off alarm back on, as in the Clock app, unless the free tier keeps it off.
- Delete asks first. The on/off switch is on the home screen only.
- Label: optional, up to 30 characters, shown above the time on Home. The alarm's own lock-screen title stays "Time to get up".
- Test the alarm (Sound page): a real AlarmKit alarm 10 seconds later with the chosen sound, through Silent and Focus, at the volume the morning will have. Stop only, no mission or backups, nothing recorded, works without Pro. It has its own fixed id (`AlarmScheduler.testRingID`); opening the app leaves it alone for two minutes, then tidies it away if it is still there.
- `BGAppRefreshTask` `com.keremsekerci.footfall.backup-horizon` may top the horizon up. `earliestBeginDate` is a lower bound of 6 hours. iOS can delay it, skip it, or drop it on an app update. It is not what makes tomorrow ring. A cold launch runs the same entitlement check and horizon top-up as a return to the foreground. Losing the plan while the app is open removes the alarms then. A pending wake check is kept and put back if the plan returns before it fires. A green simulator log is not the locked-phone overnight proof.
- Both alarm buttons, Stop and Start mission, silence what is ringing and open the mission. AlarmKit leaves an alarm alerting after a custom button's intent until something stops it, so `OpenMissionIntent` stops it. The backups keep ringing every 3 minutes until the mission is finished, and the mission screen shows when the next one is due. The screen stays on while a mission is open, because a locked screen suspends the app and stops the step count.
- After two alarm mornings with the app never opened, later mornings keep the repeating main alarm and lose the backup chain until the app is opened. Finishing a mission arms the next two. Opening the app tops up only when the plan reaches past the last armed backup, and not while a chain is ringing or due inside 30 minutes. It also reads AlarmKit's id and schedule: a missing or changed alarm is scheduled again, and a ringing alarm is not cancelled. A green simulator log does not prove that on a locked phone.
- The Upright scheme Run action is Debug and references `Upright.storekit`. Xcode uses that file when you press Run, so the paywall can load `com.keremsekerci.footfall.pro.yearly` and `com.keremsekerci.footfall.pro.monthly` without App Store Connect products. A TestFlight build does not use this file. The paywall does not hard-code a price or a trial length.
- `Info.plist` sets the display name to Footfall and includes `NSAlarmKitUsageDescription` and `NSCameraUsageDescription`. `PrivacyInfo.xcprivacy` declares on-device UserDefaults (`CA92.1`) and no tracking. A signing team is still required before a device run.
- The widget extension is described below.
- Accessibility: step progress, back, weekday names, streak and clock labels, the wake-check countdown, and a button that stays disabled until the last 2 minutes. The mission and the paywall say there is no close. The math screen labels the sum and the answer and announces a wrong one. The dawn screen labels the mark and "You're up." Reduce Motion applies to the dawn change. The alarm button uses dark text on the sun tint.
- `cd UprightCore && swift test` covers the backup horizon, wake-check window, mission rules, streak, reconcile, product ids, and the plan arithmetic (4 snoozes → 219). Swift 6.2 on Ubuntu (`x86_64-unknown-linux-gnu`), 1 Dec 2026 07:32 UTC: 20 tests, 0 failures. That run does not compile AlarmKit or SwiftUI.

## Night test (spec phase 0)

Gate G0 in the product spec: 7 nights on 2 physical iPhones, zero misses, before product work continues.

- Settings > Night test, and a card on Home, in TestFlight and Debug builds only (`AppTransaction` environment is not production).
- One condition per night, in order: locked and charging, Silent, Sleep Focus, app force-quit, Low Power Mode, backup chain (tap Stop, do not do the mission), after a restart.
- The app fills in the scheduled time, when the alarm's button opened the mission (`OpenMissionIntent` records it), and when the mission was done. The tester answers: rang on time, late or not at all; right sound; backups heard on the backup-chain night; notes.
- Late, not ringing, or no backups on the backup-chain night count as a miss.
- Export report shares a plain-text summary with device model, iOS version and build.

## Onboarding and paywall

Five steps, from the product spec (Faz 1). No questionnaire.

1. **Try it.** Ten steps raise the sun (`SunRise`, the app icon in motion) and the time is shown as the person's time to floor. Without motion sensors a held button raises it. It can be skipped.
2. Alarm time and days.
3. What gets you up: walk, light, anchor or sums. The anchor (barcode or NFC tag) is set up on the same page.
4. Permissions: alarms (required) and what the mission uses (Motion for steps, camera for light). A refusal of the mission permission is not fatal; the mission becomes sums.
5. One promise: the first alarm, "On my feet within 2 minutes of the first ring", the plan, and hold to commit. Holding arms the alarm; it is free.

The target starts at 2 minutes and is changed in Settings. Tone starts at Pulse for everyone.

### Free and Pro

One alarm is free and keeps the whole promise: it rings through Silent and Focus, has the 3-minute backups, the mission and the wake check (`FreeTier`). Pro adds more alarms, Insights (30 days, regularity, sleep) and the tones beyond Sunrise and the iPhone sound. Without Pro the free alarm is the first one that is on; one alarm can be on at a time, and "Add alarm" opens the plans. If a plan ends with several alarms on, the first one keeps ringing and the others show "Silent without Pro" and are taken out of AlarmKit. With Pro every check is the same as before (`isArmable` = `enabled`).

The paywall shows once after onboarding, with "Start with one free alarm" under the plans, and later as a sheet with a close button from "Add alarm · Pro", the Insights card, a locked tone or Settings. It lists what Pro adds, then a line on what stays free. It restates the plan when the profile has an answer for the time to get up ("From 5–15 minutes to 2 minutes"); new users see "Get out of bed faster. Starting tomorrow." Then three features, the plans (yearly, monthly, lifetime), and the trial timeline. Lifetime reads "$59.99 once, yours to keep" and says it does not renew; it counts as Pro through `Transaction.currentEntitlements` like a subscription. A trial is shown only when StoreKit says the account is eligible for it. "Remind me a day before it ends" is on by default; after a purchase with a trial it asks for notification permission and schedules one local notification (`TrialReminder`).

The target can be changed in Settings. Home draws it as a line across the bars, and the dawn screen says whether the morning was under it.

## Next-alarm widget (Lock Screen, Home Screen, StandBy)

- One widget, four sizes: Lock Screen rectangle, circle and inline line, and a small Home Screen widget that StandBy shows on the nightstand. It says when Footfall rings next and whether that morning is covered: "Ready, backups armed", "No backups. Open Footfall." or "Not scheduled. Open Footfall.", the same rule as the Home ready line.
- The app writes an `AlarmBoard` (UprightCore: enabled alarm times, backup horizon, schedule warning) whenever its alarms change and reloads the timeline. The widget computes the rest itself: one entry per ring and per midnight, so "Wednesday" turns into "Tomorrow" and the next alarm takes over after a ring without the app running.
- Storage is a shared keychain item (`Shared/SharedBoard.swift`), group `<team>.com.keremsekerci.footfall.shared` in both entitlements files. Not an App Group: a team-prefixed keychain group is covered by every provisioning profile, while App Groups need App ID setup that CI signing with an API key does not do reliably. Nothing in the board is secret.
- Review image: screenshot scene `widgets` draws the faces on a mock Lock Screen and StandBy.

## Release plan (decided 09.12.2026, brought forward on 10.12.2026; 1.0 live since 10.12)

On 10.12 Kerem approved moving the gate to the release binary: G0 restarts on the 1.0 build instead of finishing on build 24, and 1.0 goes to App Review in parallel, with a manual release. Release only after seven nights on 1.0 with zero misses; a single miss means fix, new build, new submission, seven more nights.

The app's version is 1.0 (TestFlight builds until 25 said 0.3.0, and App Store version 1.0 only takes a 1.0 build). `asc-register` → `metadata` sets the release to manual, so approval does not publish; `release-check` must end with READY except for the build until it is attached.

| When | Step |
|---|---|
| 10.12 ✓ | Store page uploaded (`metadata`: eight languages, six with own screenshots, manual release, age rating). The three products are READY_TO_SUBMIT (review screenshot fixed, #51). App Privacy published 09.12 |
| 10.12 ✓ | #38 free tier, #46 snooze, #47 editor, #48 store and version 1.0 merged in that order; build 1.0 (26) on TestFlight (internal group). Install on both G0 phones tonight |
| 10.12 ✓ | Build 26 attached; Content Rights (no third-party content) and Regulated Medical Device (no) declared; 1.0 submitted with the Footfall Pro group, yearly, monthly and lifetime (five items). Waiting for Review, release type manual |
| 10.12 ✓ | Approved 20:57 and released the same minute from Kerem's account: 1.0 is live on the App Store with the three products |
| 11–17.12 | G0 on 1.0 continues as live monitoring: seven nights, both phones. A miss means a 1.0.1 fix from `988a00a` straight away. Daytime: edit and save an armed alarm, snooze, test ring with the phone locked and on Silent |
| next | 1.1 (skip a morning, #58) to TestFlight, a few nights with a skipped morning on the phones, then App Review |
| 1.2.1 | Store-text release: English name "Yorgan: Heavy Sleeper Alarm", same app code as 1.2 (28), build 29. Steps in `Brand/app-store/LISTING-1.2.1.md` |
| after 1.1 | External TestFlight (`beta`, `beta-submit`) for the next builds |

Build 1.0 (26) was built from `988a00a`. Commits after it on `main` up to `2dfc44b` are tooling and docs only. A fix found in G0 branches from `988a00a` (`fix/1.0-…`), not from `main`, so it does not carry 1.1 work; the TestFlight workflow is dispatched on that branch with build 27 or later.

German, French, Spanish and Japanese store listings are machine-written, like the app's strings; a native read is still wanted before or soon after launch.

### Store listing

- Text: one folder per App Store locale under `Brand/app-store/`: en-US, en-GB, tr, de-DE, fr-FR, es-ES, es-MX, ja (name, subtitle, keywords, promotional text, description). Review notes are English only (`en-US/review_notes.txt`). Limits: name and subtitle 30, keywords 100, promotional text 170, description 4000 characters. A keyword never repeats a word of the same locale's name or subtitle.
- Keywords by storefront. Each storefront also indexes a second locale: the US indexes es-MX, Japan indexes en-US, and Germany, France, Spain, Turkey and most others index en-GB. So es-MX carries English words the US listing lacks, and en-GB carries the English words for Europe and Turkey.
- Images (Yorgan, 1.1): `screenshots.yml` captures five store scenes (mission, light, dawn, lost, widgets) in en, tr, de, fr, es and ja, and `Brand/app-store/compose.py` builds six images per language that read as one strip: hero ("Your bed is the enemy."), walk, light, win, lost and found, backups. Copy per language is in `COPY` (no ratings, ranks or awards); Yorgan's bubbles come from the app's string catalog. Art layers are PNGs in `Brand/app-store/art/`, rendered by `art.py` (rsvg-convert, run by hand when the art changes). Fonts: Bricolage Grotesque and DM Sans in `Brand/fonts` (OFL), Hiragino Sans for Japanese on the runner. They land in `framed/<lang>/` on `assets/screenshots`; en-GB uses the English images and es-MX the Spanish ones. `frame.py` made the 1.0 images and is no longer used.
- 1.1 release steps (asc-register tasks, in order): `names` renames the purchases' shown names to Yorgan Pro without touching prices (Apple's API refuses this once a purchase is approved, so for live purchases the names are changed in the App Store Connect website; the paywall shows its own plan names, Yearly, Monthly and Lifetime, so the app never depends on them); `metadata` creates version 1.1 if needed and fills the listing, "What's New" (`whats_new.txt`) and screenshots, release manual; `submit` (`asc_submit.py`, with `build` set to the CFBundleVersion, e.g. 27) attaches that processed 1.1 build, sends purchases that are ready to submit, and sends the version to App Review. Approval does not publish: Kerem presses Release.
- Upload: `asc_metadata.py` (`asc-register` → `metadata`) fills every language in `LOCALES`. To add a language: a copy folder, copy in `compose.py`, the language in the store loop of `screenshots.yml`, and one line in `LOCALES`.

## Languages

English (source), Turkish, German, French, Spanish and Japanese, in four String Catalogs: `Upright/Localizable.xcstrings`, `Widgets/Localizable.xcstrings`, `Upright/InfoPlist.xcstrings` (permission texts) and `Upright/AppShortcuts.xcstrings` (Siri phrases). Address: German "du", French "vous", Spanish "tú", Japanese polite. Health is "Health" / "Santé" / "Salud" / "ヘルスケア", as iOS names it. The German, French, Spanish and Japanese texts were translated without a native speaker; have each read by one before launch.

- `localization.yml` exports all five languages and lists any key without a translation (`assets/localization/missing.txt`).
- `screenshots.yml` captures every review scene in all six languages (`review/<lang>/` on `assets/screenshots`).
- Store product names for the five languages are in `asc_subscriptions.py` (`es-ES` and `es-MX` share the Spanish).

## Siri and the finishing sound

- **"Is Footfall ready?"** (`AlarmReadyIntent`, App Shortcut): says when the next alarm rings and whether its backups are armed, the same answer as the Home ready line. Also "When does Footfall ring" and "Check Footfall"; phrases in every app language in `AppShortcuts.xcstrings`.
- **Finishing sound**: `footfall-resolve.wav`, a 1.6-second suspended chord that settles into major, made by `Brand/sounds-src/make_tones.py` (`EFFECTS`). Played once when a mission is done, as the screen turns to dawn. Ambient audio session, so the silent switch mutes it.
- **Haptics** (`MorningHaptics`, scores in UprightCore `HapticScore`): the "footfall", a heavy heel tap, a lighter toe tap 90 ms later, and a soft swell that starts at 0.5 s, when the chord turns major, and fades with it. It plays at the end of every mission and of the onboarding try-out, and when a hold button completes. While a hold button fills, a hum grows with it and stops on release. Core Haptics; a heavy impact on phones without it. The haptic still plays with the silent switch on.

## Research basis

Decisions taken from published studies, not from guesswork. In-app copy says "linked to", never "proven".

- **Default tone is melodic (Sunrise).** Melodic alarm sounds were linked to less self-reported sleep inertia and fewer attention lapses after waking (McFarlane et al., PLOS ONE 2020; Clocks & Sleep 2020).
- **Light is the recommended mission.** Dawn simulation and light after waking improve subjective alertness; the effect on performance is not established (Giménez et al. 2010; Hilditch et al., Industrial Health 2016). Natural morning light moves the body clock earlier, more so in late chronotypes (Wright et al., Current Biology 2013).
- **Walking helps you feel awake, not think faster.** Thirty seconds of exercise after waking lowered sleepiness ratings but not cognitive scores (Kovac et al., Physiology & Behavior 2021).
- **Every day is the default schedule.** Sleep regularity predicted mortality better than sleep duration in 60,977 UK Biobank participants (Windred et al., SLEEP 2024). Most alarm users build sleep debt across the work week (Roenneberg).
- **A late weekend alarm is flagged when it is set.** A weekend wake-up far later than on workdays is "social jetlag" (Wittmann et al., Chronobiology International 2006). The alarm editor names a planned gap of an hour or more between a weekend-only and a workday-only alarm (`WeekendPlan`); Insights names the gap that actually happened.
- **Snooze is limited, not banned.** Snoozing ends more than half of logged nights (Robbins et al., Scientific Reports 2025, Sleep Cycle data). Thirty minutes of snoozing did not harm habitual snoozers (Sundelin et al., J Sleep Res 2023); a small study found it prolongs sleep inertia (Ogawa et al. 2022). Off by default; see Snooze below.
- **No smart-alarm or 90-minute-cycle claims.** Phone and accelerometer-only trackers detect sleep and wake, not stages; sleep cycles vary widely around a 96-minute median (Cajochen et al., Sleep Health 2024).
- **Sleep inertia is worst in the first 30 minutes and in the biological night** (Scheer et al. 2008), which is why the wake check comes 5 minutes after the mission.

## Snooze

Off by default. The alarm editor allows it once or twice per morning (`AlarmItem.snoozes`, `SnoozeRule` in UprightCore).

- On the first rings only. With "Twice", the main alarm and backup 1 show Snooze in place of Start mission; backup 2 onward show Start mission. That caps a morning at two snoozes without counting them. Stop still opens the mission on every ring.
- A snooze lasts until the next ring of the backup chain, about 3 minutes. Nothing new is scheduled: `SnoozeIntent` runs without opening the app and only stops what is ringing.
- It silences only when another Footfall alarm is already set within 4 minutes (`SnoozeRule.window`). When the backups were not armed (the app not opened for two alarm mornings), Snooze leaves the alarm ringing and Stop is the way out. A snooze cannot be the end of the morning.
- The time to floor keeps counting from the first ring. The dawn screen says "Snoozed once/twice. The clock kept counting." Snoozes per morning are kept on the phone, last 60 days.
- An alarm saved before snooze existed reads as Off, so its rings are unchanged. Changing the setting re-registers the alarm and its backups.

To test on the phone (not covered by G0): set Twice, let it ring, tap Snooze twice. Each snooze is silent until the next backup; the third ring shows Start mission. Then quit the app for two alarm mornings and check that Snooze on the main alarm keeps it ringing.

## Yorgan (1.1 redesign)

Name: the app is called Yorgan from 1.1 (store name "Yorgan: Alarm vs Your Bed", decided by Kerem 16.12.2026; English name from 1.2.1: "Yorgan: Heavy Sleeper Alarm", decided 25.12.2026, see `Brand/app-store/LISTING-1.2.1.md`). In the app every user-facing "Footfall" is now "Yorgan", in all five languages (Turkish suffixes follow Yorgan: Yorgan'ı, Yorgan'ın). Unchanged on purpose: bundle id `com.keremsekerci.footfall`, the widget kind `FootfallNextAlarm` (existing widgets keep working), stored keys (`footfall.*`), sound file names, type names, the repo and the support, privacy and terms URLs. Still to change with the 1.1 submission, each with approval: uploading the new App Store name, subtitle and description (already in `Brand/app-store/<locale>`, approved 16.12.2026; see `LISTING-1.1.md`), screenshots, the in-app purchase display names, and the name on the privacy and terms pages (`docs/`).

The bed is the opponent. Yorgan, a duvet with a pillow on his head, wants you back under him; Footfall is on your side. Decided 16.12.2026 (direction A of three on the design canvas "Footfall redesign — Yorgan"; direction C becomes a separate app later).

- `Upright/Yorgan.swift`: the mascot, drawn in a `Canvas` from the same SVG paths as the design canvas (a small path parser, `SVGPath`). Ten moods (`Yorgan.Mood`): sweet, plotting, pleading, panic, deflated, smug, sulk, hiss, nervous, asleep, and an arm that reaches out. He breathes on a 4-second loop and blinks every 4.3 seconds; Reduce Motion stops both. Tapping him squashes him. Decorative for VoiceOver: what he says is in the `SpeechBubble` next to him.
- Palette (`Theme`): night #17142E, surface #241F45, line #3A3463, ink #F4F1FF, dim #C9C4F2, sun #FF7A3D, dawn #FFF4E2. `ProgressTrack` and `LiveChip` are shared by the missions.
- Where he is so far: onboarding (meet him and the try-out; time page "When does round one start?" with a comment that changes with the up-time answer; permissions "Yorgan hates this part."; the promise, now "Hold to promise", with a nervous Yorgan), Home header (plotting, sulking after a won morning, smug with no alarm), walk mission (reaching, panics near the end, live "counting every step" chip), light mission (hissing, large camera window, meter with a target mark), sums, the win screen ("Yorgan lost. Again."), paywall.
- Lost and found: every won morning Yorgan drops one of 30 things, in a fixed order (`LostAndFound` in UprightCore; the 30 drawings are generated from `scripts/lost_items.py` into `Upright/LostItems.swift`). The win screen shows what he dropped; Home has a row with the latest find; the collection is a sheet. The 30th is the other sock. The count is `AppStore.wins`, all-time won mornings; people who used 1.0 start with one win per recorded morning.
- Widgets: `Yorgan.swift` lives in `Shared/` so the widget extension draws him too. The Home Screen widget shows him asleep when the next morning is covered and smug when it is not (`still: true`, one frame with the eyes open; widgets don't animate). Widget colours (`FaceColor`) now match the Yorgan palette.
- Missed morning: when today's ring of a repeating alarm went through its whole backup chain (plus a minute) and no mission was finished after it, Home says "Yorgan got you today." with a rematch time and "Pick a tougher mission" (opens the editor), and Yorgan gloats in the header. Rule in `MissedMorning` (UprightCore). Each alarm records `ringsSince` (set when it is created, moved to another time or day, or turned back on), so an alarm set after its own time this morning is not a miss; alarms from 1.0 have none and count as set long ago. A skipped morning is not a miss.
- App icon: "blocks the sun" (Kerem's pick, round 2 on the canvas), `Brand/app-icon.svg`.
- Also with Yorgan: the record screen ("Yorgan's record", his line follows the attitude) and the alarm editor ("A new round? Bring it." / "Changing the rules? Cute.").
- His attitude (Settings → Yorgan): Polite, Cheeky (default) or Unhinged. It changes only what he says during the walk, light and sums missions and in Lost and found (`YorganVoice.swift`); onboarding and the store images use the Cheeky lines. Missions stay just as hard. Stored as `attitude` in the app state.

## Skip a morning (1.1)

One morning of a repeating alarm can stay quiet: a holiday, a day off, an early flight. Home shows "Skip Fri 25 Dec" under each repeating alarm that is on; once skipped, the card says "Skipping Fri 25 Dec. Rings again Mon 28 Dec." with Undo. One skip per alarm at a time, always the next ring. A one-off alarm has no Skip; it is turned off instead. Free and Pro alike.

- AlarmKit cannot skip one occurrence of a repeating alarm. While a morning is skipped, the main alarm repeats without that weekday, and the same weekday a week later rings from a fixed alarm (ring 0 of that morning's chain, id `AlarmIdentity.backup(index: 0)`). That ring brings the weekday back even if the app is never opened: it opens the mission, and the app registers the full week again (`missionCompleted`, and `reconcileLive` on any later open). A once-a-week alarm holds no main alarm while skipped; its resume morning gets a backup chain even when it is past the eight-day horizon. Pure logic in UprightCore `SkipPlan` and `ArmingPlan.make(skipDayKey:)`, with tests.
- The skipped morning has no chain, and the next two mornings keep theirs. After its ring time the skip is over by itself: the plan holds the whole week again and the stored key is cleared when the app opens.
- Within 3 hours of the ring, Skip asks for the alarm's mission first (`SkipPlan.proofWindow`), so a half-asleep tap at 5 a.m. is not a way out of the morning. The 3 hours are a product choice, not a study. Skip is not offered while that alarm's morning is owed.
- A new time or new days in the editor drop the skip. Turning the alarm off drops it too.
- A skipped morning does not break the streak (`MorningStreak.next(skippedDayKeys:)`; the last 30 skipped days are kept). Home's next alarm, the "Rings in" line and the widgets pass over it (`NextRing`).

To test on the phone before 1.1 goes out: skip tomorrow's ring of a workday alarm; check that it stays quiet and the next workday rings with its chain. Skip a once-a-week alarm, leave the app closed, and check that it rings a week later and then keeps its normal week. Skip inside the last 3 hours and check that the mission comes first.

## After the mission

- **First minutes.** Three small steps on the dawn screen, ticked per day (`Routine`). Defaults: water, curtains or outside, one minute of movement. Renamed or turned off in Settings. Also shown on Home after the morning's mission. Kept on the phone, last 60 days.
- **Share.** The dawn screen shares a rendered image (`ShareCard`): the time, "Under my 2:00 target" when it was, and the day count.
- **Week line.** Home shows the last seven days: mornings, how many were under target, and the average.

## Sounds

Five tones in `Upright/Sounds`, plus the iPhone default. All five are synthesised by `Brand/sounds-src/make_tones.py`; there is no third-party audio. Each is 28 seconds (iOS alert sounds over 30 seconds fall back to the default) and gets louder over the first 10 to 20 seconds.

- Each alarm has its own tone (`AlarmItem.tone`, optional so older saves load). Backups and the wake check use the same tone.
- The editor plays five seconds of a tone when it is picked, starting 8 seconds in.
- New alarms start on Sunrise, a melodic tone. Alarms saved before build 15 without a tone keep Pulse, so the G0 night test does not change sound. Siren is one tap away in the alarm editor.
- Whether AlarmKit loops a named sound for longer than the file has not been checked on a phone.

## Time to floor

The number the app is about: seconds from the time the alarm was due to the finished mission.

- The mission screen shows a running clock. It starts at the alarm's scheduled time, not when Stop was tapped.
- The dawn screen shows the time, and how it compares with the mean of the mornings before it.
- Home shows today's time, the last seven mornings as bars, the usual time, the best time and the streak.
- One entry per calendar day. A wake check that rings later the same morning does not replace it. The last 60 are kept, on the phone only.
- Onboarding opens with a timed ten-step try-out. It is shorter than the real mission and is not saved.

Home says "Day N" less loudly than before. The streak is now a stat on the time-to-floor card.

### Sleep and getting up (Insights, Health)

- Opt in from the Insights card ("Connect Health"); not part of onboarding. HealthKit read access to sleep analysis only, nothing written.
- For each of the last 30 alarm mornings: asleep time (core, deep, REM, unspecified; "in bed" is not sleep) from 15 h before the alarm to 30 min after, overlapping sources merged (`SleepNight`). Nights under 2 h of tracked sleep are skipped.
- `SleepLink` splits mornings at 7 h of sleep and compares the mean time to floor after each. It names a difference only when it is at least 20 s and 15 %, and only with 2 mornings on each side.
- Read when Insights opens, kept in memory for that screen, never saved or sent. HealthKit hides whether read access was given, so a refusal shows as "no sleep data".
- Basis: prior sleep loss makes post-waking impairment worse (Hilditch & McHill, Nat Sci Sleep 2019; Tassi & Muzet, Sleep Med Rev 2000). Adults need 7 h or more (Watson et al., SLEEP 2015, AASM/SRS consensus).
- `docs/privacy.html` needs a Health line before an App Store release (separate change).

## Missions

Five missions, one per alarm. No chaining and no difficulty levels in this version.

- **Anchor scan.** The anchor is a barcode (DataScanner) or an NFC sticker (`NFCTagReaderSession`, ISO 14443 and 15693; only the tag identifier is read, stored as `NFC:<hex>` by `AnchorCode`). In the morning the NFC sheet opens by itself. After 45 seconds a button offers six sums. With no NFC reader, a tag anchor becomes sums.
- **Walk it off.** 40 steps, counted from when the mission opens. The wake check asks for 10. Two counters run side by side and the higher wins: `StepDetector` (UprightCore) on Core Motion device motion, which counts each footfall at once and needs no permission, and `CMPedometer` when Motion & Fitness is allowed, which is accurate but reports late. The detector's bar adapts to the walk (half of the recent peak, never under 0.045 g): the old fixed 0.10 g bar counted nothing on a sleepy walk with the phone held still, which peaks near 0.08 g (Kerem, 16.12.2026: walking detection did not meet expectations). Steps count only in rhythm: three footfalls within 1.5 s of each other start a walk and count at once, so sitting up or rolling over in bed adds nothing. Peaks closer than 0.3 s are a shake and pause counting for 0.6 s; a slow, walk-paced jiggle can still count. Checked against synthetic walks and bed movements in `StepDetectorTests`, not yet on a phone. After 25 seconds with no new step the mission offers sums. Motion access is requested when the mission is picked, not at alarm time.
- **Lights on.** The back camera's scene brightness (EXIF BrightnessValue) through `LightCheck` (UprightCore): at least 0.5 Bv and 2 stops above the darkest reading, capped at 5 Bv, held for 2 seconds. A room already lit passes when the camera points at the lamp or a window, and the screen now says so ("Already lit. Point it at the lamp or the window."). Frames without EXIF fall back to the exposure the camera chose (APEX: aperture, shutter, ISO). Nothing is recorded. After 45 seconds a button offers six sums. The thresholds come from typical Bv values and have not been tuned on a phone.
- **Spot photo.** A photo of a saved spot, compared with a Vision feature print. The saved photo is a file in Application Support, one per alarm, not in UserDefaults. The match limit (`PhotoMatch.maximumDistance`, 0.45) has not been tuned on a phone. After three photos that do not match, a button offers six sums.
- **Math.** Three sums. Also what any mission becomes when its sensor, camera or saved setup cannot be used.

Steps, light, NFC and the spot photo need a physical iPhone. The simulator exercises math, the picker, and the fallbacks.

## Brand

`Brand/` holds the v0.1 sheet, the night and dawn marks, and Nunito Black (OFL) for the wordmark. The 1024 night icon is the asset-catalog App Icon. iOS applies the mask. The dawn mark is only on the success screen. Dawn `#FFF3E5` is not used as a background anywhere else. Interface type is SF Pro Rounded.

## Widget extension

`UprightWidgets` (`com.keremsekerci.footfall.widgets`) holds one Live Activity, `ActivityConfiguration(for: AlarmAttributes<UprightMetadata>.self)`, and `NSSupportsLiveActivities` is true in the app.

The alarm still has only an alert state: no countdown, and the secondary button is `.custom`. Apple's page [Scheduling an alarm with AlarmKit](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit) only requires the extension for a countdown. It is here because developers report that without one, an alarm that fires while the phone is unlocked plays sound and shows nothing to tap. That is a report, not something this project has reproduced.

What the first iPhone test has to show: with the phone unlocked and another app open, the alarm appears as a banner or in the Dynamic Island, and tapping it reaches the mission. Swiping the banner away is reported to stop the alarm without running the intent. The backups still ring 3 minutes later.

Automatic signing registers the extension's App ID and profile on the first `testflight` run.

`OpenMissionIntent` lives in `AlarmScheduler.swift`. There is no separate `AlarmIntents.swift` or `MissionLaunch.swift`.

## GitHub Actions

The Upright and UprightTests targets set `DEVELOPMENT_TEAM` to `Y2QMC43SDB` and `CODE_SIGN_STYLE` to Automatic. The bundle id stays `com.keremsekerci.footfall`. StoreKit ids stay `com.keremsekerci.footfall.pro.yearly` and `com.keremsekerci.footfall.pro.monthly`.

`.github/workflows/build.yml` runs on GitHub's `xcode-27` image and selects the newest release Xcode 27 on it (the job fails if there is none). It generates the project and runs `xcodebuild build` and `xcodebuild test` for the Upright scheme against an iOS 26 iPhone simulator, with signing identity `-` and an empty `DEVELOPMENT_TEAM`. That override keeps the simulator job unsigned. It does not upload to TestFlight. The green run above is that job. A green simulator log is not the overnight pass.

`.github/workflows/testflight.yml` is manual (`workflow_dispatch`) and is not run by push or pull request. It uses the `xcode-27` image and the newest release Xcode 27, so uploads are built with the iOS 27 SDK that App Store Connect requires from April 2027. The deployment target stays iOS 26. If `ASC_KEY_ID`, `ASC_ISSUER_ID`, or `ASC_KEY_P8` is missing, it stops before archive or upload. It does not create an App Store Connect app record and does not register the bundle id. Footfall is still an unverified name, so that record and a name check are required before a real upload.

## First build on a Mac

Needs Xcode 27 (Xcode 26 still builds it, but uploads need the iOS 27 SDK from April 2027), a signing team, and a physical iPhone on iOS 26 or later. The simulator job above already succeeded. It does not ring AlarmKit on a locked phone, and it does not scan a barcode.

1. `brew install xcodegen`
2. In this folder: `xcodegen generate`
3. Open `Upright.xcodeproj`. The Upright target already uses team `Y2QMC43SDB`. The bundle id is `com.keremsekerci.footfall`.
4. Scheme Upright, Run, Options: StoreKit configuration is `Upright.storekit`. Confirm that before running. Without it, StoreKit has no products and the app will treat the plan as inactive.
5. Run on the iPhone, not the simulator. The simulator does not give a trustworthy AlarmKit alert or barcode scan.
6. Finish onboarding. On the paywall, buy the yearly plan from the local StoreKit sheet. The price and any trial text must match that sheet. "DEBUG skip" is cleared the next time the app reads StoreKit entitlements, so it will not survive the overnight test.
7. Allow the alarm permission. Confirm the next alarm on Home, then lock the phone and leave the app closed.

Overnight pass for the 30-minute chain:

- At the saved time the system alarm rings on the lock screen and breaks Silent or Focus.
- Both buttons open Footfall on the mission. There is no close button. The mission ends only by scanning the anchor or solving the three additions.
- If you tap Stop and do not finish the mission, another alarm rings about 3 minutes later, and that repeats for the ten backups.
- Force-quit Footfall with the mission open, then open it again: the mission is still there. It is dropped after 3 hours.
- Swipe the alarm banner away with the phone unlocked, then open Footfall from the Home Screen inside the 30 minutes: it opens on the mission, not on Home.
- Deny the camera in Settings, or wait 45 seconds on the scan: the mission offers sums instead of trapping you.
- After the mission, the screen goes to the dawn mark and "You're up." About 5 minutes later the wake check rings. "I'm still up" does nothing until the last 2 minutes, then it asks for the anchor scan again (one sum on a math alarm) and cancels that check.
- Quit the app the evening before. The next morning still has the backup chain, not only the main alarm. That covers the next two alarm mornings. It does not prove a third.

Fail: only a banner, no ring on a locked phone, a backup missing inside the 30-minute chain, a confirm accepted earlier than 2 minutes, a mission gone after a force-quit, or the next morning having only the main alarm. Dense AlarmKit schedules are reported to drop. A fail here is a real result, not a reason to invent a fix without the phone.

## Still open

- Locked-phone overnight test of the 30-minute chain: G0 on build 26, 11–17.12. The simulator does not ring AlarmKit on a locked phone, and dense AlarmKit alarms are reported to drop.
- Force-quit and deleting the app still end the alarms. That is an iOS limit.
- Terms and Privacy (`docs/`) were drafted from what the app does; they have not had a legal review.
- A native read of the German, French, Spanish and Japanese listings and strings.
- Skip a morning (1.1) has not rung on a phone yet; see its test list above.
- The mark compared with other alarm icons, and a trademark search for Footfall. A sun on a horizon is a common idea.
