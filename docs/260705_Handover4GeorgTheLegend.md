# 260705 — Handover 4 Georg The Legend 🫡

**From:** Felix (with Claude)  ·  **Date:** 2026-07-05  ·  **Re:** GetUp release readiness + next moves

Georg — your backup-chain work is 🔥. This session got the repo into a clean, TestFlight-ready state and did a full end-to-end review of the alarm/NFC logic. Below: what changed, then the next low-hanging fruit split into **Product / Legal / Feature**.

---

## 1. What changed this session

- **Synced main** — fast-forwarded local to your merged backup-chain PR #1 (`fe0c525`). Nothing was behind after that.
- **Release prep (in `GetUp/GetUp/`):**
  - `Info.plist`: `ITSAppUsesNonExemptEncryption = NO` → no export-compliance prompt on every upload.
  - New `PrivacyInfo.xcprivacy` (required-reason: UserDefaults `CA92.1`; no tracking, no data collected) — wired into the project & confirmed bundled. Preempts Apple's "missing privacy manifest" email.
  - **Bundle ID renamed** `de.felixschmidt.getup.dev` → **`de.felixschmidt.getup`** (both configs). This is the ID we register in the portal — must match the future AASA `appIDs`.
- **Code review + simplify:** traced the whole loop (schedule → fire → NFC verify → stop-swipe re-arm → backup chain → 20 s emergency bypass). Logic is sound end-to-end. Deduped a copy-pasted tag-hash fetch in `NFCScanView` (`loadExpectedTagHash` now reuses `pendingAlarmEntity()`).
- **Build:** green on iOS 26.2 simulator after every change.
- **Beta notes** drafted → `docs/testflight_beta_notes.md` (paste-ready ASC copy).

## 2. Where we are

Code is **TestFlight-ready**. We intentionally did **not** do the App Store Connect / signing / archive steps yet ("Section B"). When we do:
1. Register App ID `de.felixschmidt.getup` with **NFC Tag Reading** capability.
2. Create the ASC app record → archive (generic device, automatic distribution signing) → upload → **internal testers** first (no beta review).

---

## 3. Next low-hanging fruit

### 🟦 Product
1. **Analytics tab shows fake numbers.** `MetricsHardening.marker = 67` renders hardcoded "67s" wake times and "Top 67%" in `AnalyticsTab`. It's a deliberate placeholder, but it's misleading to users and a mild App Review risk (Guideline 2.3/4.2). *Quick win:* hide those specific cards until real data exists, keep only the metrics backed by real state (active alarms, tag-bound count, scheduled streak already work).
2. **Double tag scan in onboarding.** Onboarding stores the tag hash in `UserDefaults["onboardingTagHash"]` separately from the alarm entity's `tagIdentifierHash`. Auto-bind the first alarm to the onboarding tag so users don't scan twice.
3. **Alarm copy.** Keep "Get the fuck up!" as an optional user label, but ship a clean default (e.g. "Time to get up!") before the *public* App Store submission — near-certain 1.1 rejection otherwise. Fine for TestFlight.
4. **App Store storefront assets:** screenshots, subtitle, description, keywords, category. Also revisit the icon "double corners" note in `docs/manual_qa.md`.
5. **Wrong-tag / no-tag UX polish** — make the "wrong tag, keep ringing" and unbound-alarm states feel intentional.

### ⚖️ Legal
1. **Hosted Privacy Policy URL is mandatory** for App Store Connect. Settings currently only opens a `mailto:` — we need a real page at `getupapp.de/privacy`. (Data story is easy: everything is local, nothing collected — matches our new privacy manifest.)
2. **German-law basics:** an **Impressum** (TMG) on getupapp.de, plus GDPR note (even though we collect nothing, say so). Entity is `de.` → EU rules apply.
3. **Safety / liability disclaimer.** The core mechanic is "you can't easily turn the alarm off." The emergency-bypass copy already nods to "regulations" — back it with a real disclaimer: not a medical device, don't rely on it for critical wake-ups, tag-failure fallback = 20 s hold.
4. **Name/trademark clearance** for "GetUp" before spending on marketing.

### 🚀 Feature potential
1. **Real event logging** (alarm fired / scan success+fail / bypass). Unlocks *honest* analytics + streaks and kills the placeholder in one move. Highest leverage.
2. **Backend + Universal Links** (`GETUP_NFC_API_BASE_URL` + hosted AASA + `/nfc/<id>` fallback page). Enables tap-to-open, not-installed web fallback, and **server-side tag revocation** without rewriting tags — the foundation for pre-provisioned tags as a product.
3. **Snooze is modeled but idle** (`SnoozePolicy`) — could ship as an NFC-gated snooze.
4. **Multiple tags per user / re-bind UI** (backup tag if one breaks — also softens the safety story).
5. **Live Activity / widget** countdown to next alarm; **Apple Watch** companion for the scan.
6. **B2B / provider provisioning mode** (hostels, hotels, parents) — the docs already sketch centrally pre-written tags.
7. **Android** later — App Links + NFC intent filters dispatch scans more flexibly than iOS.

---

## 4. Known constraints to keep in mind
- **iOS 26.2 minimum** (AlarmKit is the only API that overrides Silent/Focus) → small install base today. Inherent trade-off.
- **Release builds have no mock scan** (`#if DEBUG` only) → real NTAG215 tag required to fully test dismissal; 20 s bypass is the safety valve for testers.
- `GetUpApp.swift:32` `fatalError` on ModelContainer init failure — fine for now, soften later.

Let's gooo 🚀
