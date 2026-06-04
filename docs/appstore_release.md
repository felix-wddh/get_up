# App Store Release Pack - GetUp v1

## Reviewer Instructions
1. Launch the app for the first time.
2. Follow the 4-step onboarding flow.
3. On the **Connection** step, tap "Link your GetUp" and scan an NFC tag (requires physical device) or observe the system dialog.
4. Set an alarm time in **Configuration**.
5. Read **Placement** instructions.
6. Complete **Verification** to enter the main app.
7. To test alarm dismissal: Create an alarm, wait for it to fire, and use the registered tag to stop it.

## Permissions & Entitlements
- **NFC (Near Field Communication)**: Used to verify that the user has physically moved to their GetUp tag location to stop the alarm. Essential for the app's core value proposition.
- **Associated Domains**: Used so `https://getupapp.de/nfc/<tag_id>` opens GetUp when the app is installed and falls back to the web when it is not.
- **Notifications**: Used to fire the alarm even when the app is in the background.

## Privacy Statement
- **Data Stored**: 
    - A cryptographic hash (SHA-256) of the NFC tag identifier.
    - A public NFC tag identifier when a tag contains a GetUp NDEF URL.
    - Alarm times and settings.
- **Location**: All data is stored locally on the device via SwiftData and UserDefaults.
- **Privacy**: NFC tags contain only a public identifier. Private user data, alarm configuration, and mutable business logic are not stored on the tag.

## Known Limitations
- NFC scanning requires a physical device; it cannot be fully tested on Simulator.
- Production Universal Links require the hosted `apple-app-site-association` file and fallback page on `getupapp.de`.
- Production tag validation requires a backend endpoint configured through `GETUP_NFC_API_BASE_URL`; the local `getup-demo-*` fallback is for MVP hardware testing only.
- Emergency bypass is available via a 20-second continuous hold, as per safety guidelines.
