# GetUp — TestFlight Beta Notes

Paste-ready copy for the App Store Connect → TestFlight fields. Bundle ID: `de.felixschmidt.getup` (Team `KWCAPM9793`).

---

## Beta App Description
(App Store Connect → TestFlight → Test Information → "Beta App Description")

> GetUp is an alarm you can't snooze your way out of. The only way to silence it is to physically get out of bed and scan an NFC tag you've placed across the room. Swiping the alarm away or force-quitting the app won't stop it — it re-arms itself until you scan the tag.
>
> This beta tests the core loop: linking a tag, setting an alarm, and dismissing it by scanning. Thanks for helping us make sure nobody oversleeps.

## Feedback Email
(Test Information → "Feedback Email")

> support@getupapp.de

## What to Test
(Per-build "What to Test" notes)

> **You need:** an iPhone on **iOS 26 or later** and any blank **NTAG215 NFC tag** (or an NFC sticker). No account, no internet required — everything runs on-device.
>
> **Setup (2 min):**
> 1. Open the app and follow onboarding. On the **Connection** step, tap "Link your GetUp" and hold your tag to the top of the phone until it links.
> 2. Set an alarm a couple of minutes out. Place the tag somewhere you'd have to stand up to reach.
>
> **Please test:**
> 1. **Dismiss by scanning** — when the alarm rings, tap the alarm's "Scan NFC" button, then scan your linked tag. The alarm should stop.
> 2. **Try to cheat** — when it rings, swipe the alarm away and/or force-quit GetUp. It should re-arm and ring again within ~45 seconds. Only scanning the correct tag ends it.
> 3. **Wrong tag** — scan a different NFC tag; it should reject it and keep ringing.
> 4. **Emergency exit** — if you're ever stuck (no tag handy), hold the emergency button for **20 seconds** to bypass. This is the guaranteed way out — you will never be trapped by an alarm.
> 5. **Repeating alarms, languages (EN/DE/ES/IT/FR), and the Home/Analytics screens.**
>
> Tell us: did dismissal feel reliable? Did any "cheat" actually silence it for good? Anything confusing in onboarding?

---

## Reviewer / distribution reminders
- **Release builds have no simulator mock scan** (`#if DEBUG` only) — a physical tag is genuinely required to fully dismiss. The 20 s emergency hold is the always-available fallback so no tester gets stuck.
- **Internal testers** (up to 100, your team) get the build with **no Beta App Review** — start here for fastest turnaround.
- **External testers** trigger a lighter **Beta App Review**; the description + "what to test" above should satisfy it. If a reviewer flags the "can't dismiss" behavior, point to test step 4 (the 20 s emergency bypass).
- Export compliance is pre-answered via `ITSAppUsesNonExemptEncryption=NO` — no per-upload prompt.
