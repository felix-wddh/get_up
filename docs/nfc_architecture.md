# GetUp NFC Architecture

## Current App Stack

- Platform: native iOS app.
- UI: SwiftUI.
- Persistence: SwiftData plus UserDefaults for small app preferences.
- Alarm runtime: AlarmKit with `ScanTagIntent` for the custom scan action and `StopRequiresNFCIntent` to convert system stop swipes into an NFC scan plus immediate re-arm.
- Backup chain: every NFC-guarded alarm is scheduled together with 5 fixed-date backup alarms (45 s apart) that are pre-registered with the system at schedule time. The chain fires even if the user stop-swipes the main alarm and force-kills the app, because no GetUp code has to run for it. Only a successful NFC verification (or the emergency bypass) dissolves the chain; repeating alarms immediately re-register a fresh chain for the next occurrence.
- NFC runtime: CoreNFC. The app uses `NFCTagReaderSession` for foreground reads.
- Routing: SwiftUI state in `AppState`; URL entry points are handled at `RootView` with `onOpenURL` and Universal Link `NSUserActivity`.
- Package manager: none. The app is an Xcode project with first-party Apple frameworks.
- Deployment: Xcode project currently targets iOS 26.2. Real NFC testing must use a physical iPhone.

## Decision

GetUp should support both NFC flows:

1. **Background NFC URL flow:** production NTAG215 tags should contain a short NDEF HTTPS URL:

   ```text
   https://getupapp.de/nfc/<tag_id>
   ```

   If the app is installed, Universal Links open GetUp and route the URL into the tag resolver. If the app is not installed, the same URL opens the hosted fallback page.

2. **Foreground CoreNFC flow:** when an alarm is actively ringing, GetUp still opens a foreground CoreNFC session. iOS does not allow arbitrary apps to silently read NFC tags on the lock screen or in the background. The user must open the app from the alarm notification or dynamic island, then hold the phone to the tag while the reader session is active.

The foreground reader now prefers a GetUp NDEF URL payload when present, and falls back to the physical chip UID hash for blank or legacy tags.

## NFC Tools Decision

NFC Tools is **not part of the normal user journey**.

For the current MVP, NFC Tools is acceptable only as an internal/debug/provisioning tool to write the NDEF URL to physical NTAG215 tags. End users should never install it. Providers should not need it unless GetUp deliberately chooses a very lean MVP provisioning process.

Recommended path:

- MVP: **Option A**, NFC Tools for internal provisioning only, because the current repo has no provider/admin provisioning UI and no backend project.
- Production: **Option C**, centrally generated and pre-written tags, unless provider self-service setup becomes a product requirement. Pre-written tags are the lowest-friction customer experience.
- Later provider-scale alternative: **Option B**, a GetUp-owned provisioning mode that creates, writes, verifies, assigns, and activates tags in-app.

## Tag Payload

Use a short HTTPS NDEF URL:

```text
https://getupapp.de/nfc/<tag_id>
```

`tag_id` requirements:

- Random UUID/non-sequential nonce, not a database sequence.
- Public identifier only.
- No private user data.
- No alarm settings, business logic, JSON, or mutable data.
- Keep the full URL comfortably below NTAG215 capacity. The example above is typically under 80 bytes.

For local debug builds without a backend, the app also accepts:

```text
getup://nfc/<tag_id>
```

Do not write the custom scheme to production tags.

## Server-Side Contract

The iOS app expects an optional `GETUP_NFC_API_BASE_URL` Info.plist value. If set, it calls:

```text
GET <GETUP_NFC_API_BASE_URL>/nfc/tags/<tag_id>/resolve
Accept: application/json
```

Expected success response:

```json
{
  "tagID": "getup-demo-001",
  "status": "active",
  "action": "open_home",
  "alarmID": null,
  "message": "This tag is active."
}
```

Supported statuses:

- `active`
- `inactive`
- `unknown`
- `already_used`
- `wrong_context`

Supported actions:

- `open_home`
- `dismiss_alarm`
- `setup_tag`

The backend must validate that the tag exists, is active, belongs to the expected account/provider/user context, and is allowed for the requested action. It must support revocation/deactivation without rewriting the physical tag.

## Local MVP Fallback

Because this repository currently contains only the iOS app, the resolver includes a local fallback when `GETUP_NFC_API_BASE_URL` is empty.

Accepted local test IDs:

- `getup-demo-*`
- `local-*`

Deterministic error IDs:

- `unknown-*` -> unknown tag
- `inactive-*` or `revoked-*` -> inactive tag
- `wrong-context-*` -> wrong context

This fallback exists to test a physical NTAG215 tag and app routing before the backend is available. It is not a production security model.

## iOS And Android Limitations

Current app target is iOS only.

iOS limitations:

- Background NFC reading opens NDEF URLs via the system only for compatible tags and devices.
- Apps cannot silently read arbitrary NFC tags while locked or backgrounded.
- Foreground CoreNFC sessions must be started by the app and show the system NFC sheet.
- Universal Links require an Apple Associated Domains entitlement and a hosted `apple-app-site-association` file on `https://getupapp.de/.well-known/apple-app-site-association`.

Android considerations for a future app:

- Android can use App Links and NFC intent filters.
- Android can dispatch NDEF URL scans directly to the app more flexibly than iOS.
- Production still should use the same HTTPS payload and server-side validation.

## Hosted Domain Requirements

To make the production HTTPS payload work end to end, deploy:

1. Universal Link file:

   ```text
   https://getupapp.de/.well-known/apple-app-site-association
   ```

   Example:

   ```json
   {
     "applinks": {
       "apps": [],
       "details": [
         {
           "appIDs": ["KWCAPM9793.de.felix.getup"],
           "components": [
             { "/": "/nfc/*", "comment": "GetUp NFC tag links" }
           ]
         }
       ]
     }
   }
   ```

2. Web fallback page at:

   ```text
   https://getupapp.de/nfc/<tag_id>
   ```

   The fallback page should explain that the tag is a GetUp tag, link to install/open the app, and avoid exposing private mapping details.

## Provisioning With NFC Tools For MVP

Use this only for internal testing/provisioning:

1. Create/register the tag ID.
   - With backend: create a random tag ID server-side and mark it inactive until written and verified.
   - Without backend local MVP: use `getup-demo-001` or another `getup-demo-*` ID.
2. Open NFC Tools.
3. Choose **Write**.
4. Add a record.
5. Choose **URL/URI**.
6. Enter:

   ```text
   https://getupapp.de/nfc/getup-demo-001
   ```

7. Tap **Write** and hold the NTAG215 to the phone.
8. Verify by scanning the tag:
   - App installed: GetUp should open and show the tag resolver.
   - App not installed: Safari should open the fallback page once hosted.

## Real-Device Test Matrix

Physical testing must be done with an iPhone and NTAG215 tag:

- Fresh app install, then NFC scan.
- App already open, then NFC scan.
- App in background, then NFC scan.
- Locked/unlocked behavior.
- App not installed, then NFC scan opens hosted fallback page.
- Invalid `tag_id`.
- Inactive/revoked `tag_id`.
- Duplicate/repeated scan.
- Poor connectivity during scan.
- Tag written through NFC Tools for MVP.
- Tag written through GetUp if/when GetUp-owned provisioning is built.

Simulator testing is not sufficient.
