# App Store listing for 1.2.1

Decided by Kerem on 25.12.2026. Written into `Brand/app-store/en-US/` and `en-GB/`. Not uploaded:
Apple only accepts a new name, subtitle or keywords with a new version, and 1.2 is live.

| Field (en-US, en-GB) | 1.2 (live) | 1.2.1 |
|---|---|---|
| Name | Yorgan: Alarm vs Your Bed | Yorgan: Heavy Sleeper Alarm (27/30) |
| Subtitle | Heavy sleeper mission alarm | Mission alarm vs your bed (25/30) |
| Keywords | ends with `duvet` | `clock` instead of `duvet` |

**Why:** on 25.12.2026 Yorgan was not in the first App Store web results (US) for "heavy sleeper alarm".
Apps without ratings that carry the phrase in their name were (Wakey, Unsleep, Thrise, Albori).

**Unchanged:** the other languages (their names already carry the local word for alarm clock, and no
search check was done there), promotional text, descriptions, screenshots and everything in the app.

**What 1.2.1 is:** a store-text release. The app code is the same as 1.2 (28); only the version (1.2.1)
and the build (29) change, and `whats_new.txt` says so in every language.

**Steps, each with Kerem's approval:**

1. `testflight.yml` by hand on `main` uploads build 29.
2. `asc-register` → `metadata` creates version 1.2.1 and fills the text. It also uploads the screenshots
   again from `assets/screenshots` (the 17.12.2026 set, no new images).
3. `asc-register` → `submit` with build `29`. The release stays manual: Kerem presses Release.

**After release:** do not change name, subtitle, keywords or screenshots for 14 days, then check
"heavy sleeper alarm" in the US store again.
