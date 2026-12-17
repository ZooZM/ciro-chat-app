# Car tag and car QR code contract (027)

How a car is identified at the pump. The tag, the printed QR code and the backend's `car.nfcId` must agree on one id format. Decisions are in research R13 and R14.

## 1. The car tag id

| Item | Rule |
|---|---|
| What is read | The tag's **UID** (hardware identifier). No NDEF record is read or written. |
| Format | Uppercase hex, no separators, 8–32 characters. Examples: `04A23B1C5D6E80` (7-byte NTAG), `1A2B3C4D` (4-byte). |
| ⚠ API.md (2026-12-07) | Its `nfcId` example has colons (`04:A2:...`). Owners now pair tags from the app in the format above, so their tags match. The server upper-cases but does **not** remove colons, so a tag an admin pairs as `04:A2:...` still won't match a tap. Admins must pair without separators. |
| Android source | `NfcTagAndroid.from(tag).id` |
| iOS source | First non-null of `MiFareIos.identifier`, `Iso7816Ios.identifier`, `Iso15693Ios.identifier` |
| Tag families | ISO 14443 A/B (NTAG 21x, NTAG 424 DNA, MIFARE, DESFire) and ISO 15693. **Not** FeliCa. |
| Backend value | `car.nfcId`. The owner sets it by scanning the tag on the add-car or edit-car form (`POST /cars` or `PUT /cars/:id { nfcId }`, FR-069, B-26) and unpairs it with `DELETE /cars/:id/tag`. Ciro admins can also set it with `PUT /cars/admin/:id { nfcId }`. The server trims and upper-cases it on every write and lookup (B-10, B-26). |

## 2. The car QR code (fallback, FR-015)

| Item | Rule |
|---|---|
| Payload (new stickers) | `ciro-fuel:car:<TAGID>` (prefix in any case), where `<TAGID>` is the car's `nfcId` |
| Payload (accepted) | A bare id. *Since 2026-12-07 (API.md §2.4: "the QR code is the car's `nfcId`"): any id of 1–64 characters matching `^[A-Za-z0-9:_-]+$`.* |
| Anything else | Rejected **in the app** with `fuel.start.qr_not_ciro`: another `ciro-fuel:` payload, or a character outside the pattern. Nothing is sent. |
| Sent as | `POST /payment-verification { nfcId, lat, lng }`, the same call and checks as a tag tap. A hex-only id is upper-cased (it is a tag UID); any other id is sent exactly as read. |
| Scanner | `mobile_scanner` live view, `formats: [BarcodeFormat.qrCode]`, `detectionSpeed: noDuplicates`. Stops on the first valid payload. |
| Typing the code | Never offered (FR-015). |

Ops note for whoever prints stickers: the QR must carry the **tag's UID**, not the unused `car.qrCode` field (F11, spec G-35). If stickers carrying `car.qrCode` are already out, the backend needs **[B-21]**: `POST /payment-verification` accepting `{ qrCode }` as an alternative to `nfcId`.

## 3. The dashboard QR (evidence only, FR-035)

- Read once from the dashboard-before evidence JPEG (`QrImageReader`, research R4). The value is the raw payload.
- *Not sent since 2026-12-07: API.md's dashboard-before takes the photo only and rejects unknown fields.* Was: sent as `dashboardQrValue` on dashboard-before **[B-01]**. The server sets `dashboardQrMatchesCar`. A mismatch is **flagged for audit and never rejects** the session (spec: "this feature makes no decision based on it").
- Not shown to the driver.

## 4. Platform configuration

### Android: `android/app/src/main/AndroidManifest.xml`

```xml
<uses-permission android:name="android.permission.NFC" />
<uses-feature android:name="android.hardware.nfc" android:required="false" />
```

"NFC is off": `SystemSettingsService.openNfcSettings()` → method channel `ciro/system_settings`, method `openNfcSettings` → `startActivity(Intent(Settings.ACTION_NFC_SETTINGS))` in `MainActivity`, falling back to `ACTION_WIRELESS_SETTINGS`.

### iOS

`ios/Runner/Runner.entitlements` (keep the existing keys):

```xml
<key>com.apple.developer.nfc.readersession.formats</key>
<array>
  <string>TAG</string>
</array>
```

`ios/Runner/Info.plist`:

```xml
<key>NFCReaderUsageDescription</key>
<string>Ciro Fuel reads your car's tag to start a fueling session.</string>
<key>com.apple.developer.nfc.readersession.iso7816.select-identifiers</key>
<array>
  <string>D2760000850101</string>
  <string>D2760000850100</string>
  <string>A0000006472F0001</string>
</array>
<key>NSLocationTemporaryUsageDescriptionDictionary</key>
<dict>
  <key>CiroFuelStation</key>
  <string>Ciro Fuel needs your precise location to find the station you're fueling at.</string>
</dict>
```

Also:
- Turn on the **NFC Tag Reading** capability for the App ID (developer portal) and refresh the provisioning profiles. This can't be done from a text edit.
- Localize the usage strings in `ar.lproj/InfoPlist.strings`.
- Update the existing `NSCameraUsageDescription` and `NSLocationWhenInUseUsageDescription` to mention Ciro Fuel.

### Session behaviour

| Platform | Behaviour |
|---|---|
| iOS | System NFC sheet with `alertMessageIos: 'fuel.start.nfc_alert'.tr()`. A cancel or timeout returns `null` (no error toast). The sheet's message updates to success before `stopSession`. |
| Android | Reader mode while the start screen is visible. Stopped on dispose and on `paused`. |
| Both | `stopSession()` before every `startSession()` (a leftover session makes iOS refuse a new one). One tap gives one result. Nothing is ever retried silently. |

`CarTagReader.availability()`:

| Value | Start screen shows |
|---|---|
| `enabled` | "Tap the car tag" |
| `disabled` (Android) | **Scan car QR code** + **Open NFC settings** |
| `unsupported` | **Scan car QR code** only |
