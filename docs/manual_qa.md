# Manual QA Checklist - GetUp v1

## 1. App Icon Verification
- [ ] **Home Screen**: Icon (Blue Arrow) is clearly visible.
- [ ] **No Double Corners**: The icon does not have a rounded border inside the iOS rounded mask.
- [ ] **Sizing**: Icon fills the mask appropriately (not too small, not cropped).
- [ ] **Consistency**: Check Spotlight, Settings, and App Switcher for consistent rendering.

## 2. Onboarding Flow (E2E)
- [ ] **Connection (Step 1)**:
    - [ ] Tapping "Link your GetUp" triggers NFC scan.
    - [ ] Successful scan shows "Tag successfully linked!" and auto-advances.
    - [ ] Cancelled scan allows retry via the Blue CTA.
- [ ] **Configuration (Step 2)**:
    - [ ] Time picker works correctly.
    - [ ] Tapping "Set Alarm Time" advances to Placement.
- [ ] **Placement (Step 3)**:
    - [ ] Instructions readable.
    - [ ] "Next" button advances to Verification.
- [ ] **Verification (Step 4)**:
    - [ ] Final "Test and Start" screen shown.
    - [ ] Tapping "Start Getting Up" dismisses onboarding.

## 3. UI & Typography
- [ ] **Onboarding Logo**: Image B is shown on a white card background with professional rounding.
- [ ] **Scan View**: Narrower, centered layout (max width 300 for text).
- [ ] **Dynamic Type**: Increase system font size; ensure layouts don't break.
- [ ] **CTA Button**: Premium Blue (#007AFF) box with Image A is centered and avoids "white square" edges via masking.

## 4. NFC Functionality
- [ ] **Physical Device**: Verify NFC session starts and stops correctly.
- [ ] **Simulated**: Verify fallback or debug mock scan works in `NFCScanView`.
- [ ] **NDEF URL Payload**: Write `https://getupapp.de/nfc/getup-demo-001` to an NTAG215 tag with NFC Tools for internal MVP testing only.
- [ ] **Fresh Install**: Install GetUp, scan the NTAG215 tag, and verify GetUp opens the resolver sheet.
- [ ] **App Already Open**: With GetUp in the foreground, scan the tag and verify the resolver sheet appears without breaking navigation.
- [ ] **Background**: Put GetUp in the background, scan the tag, tap the system NFC notification, and verify GetUp opens.
- [ ] **Locked Phone**: Lock the phone, scan the tag, and document whether iOS surfaces the NFC notification for the tested device/iOS version.
- [ ] **App Not Installed**: Delete GetUp, scan the tag, and verify Safari opens `https://getupapp.de/nfc/getup-demo-001` once the fallback page is hosted.
- [ ] **Invalid Tag**: Write or open `https://getupapp.de/nfc/unknown-demo-001` and verify the app shows an unregistered-tag error.
- [ ] **Revoked Tag**: Write or open `https://getupapp.de/nfc/revoked-demo-001` and verify the app shows a deactivated-tag error.
- [ ] **Duplicate Scan**: Scan `getup-demo-001` twice quickly and verify the repeated-scan state is handled cleanly.
- [ ] **Poor Connectivity**: Configure `GETUP_NFC_API_BASE_URL`, disable network, scan a tag, and verify the network error state.
