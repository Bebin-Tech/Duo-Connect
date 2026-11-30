# Owner-phone verification — 30 November 2026

The existing Flutter/Android project was continued, not recreated. Only the owner's I2407 phone was used. No friend account/device was provisioned or tested. The second account is intentionally still a placeholder.

**Status: release-mode test candidate, not a completed app.** Push delivery is inconsistent and the remaining backend/two-endpoint work below is not verified. The user could not restart the phone at this time; restart and physical USB-disconnection acceptance tests remain pending.

## Latest installed APK

- Version 1.0.0, build **7**, Android ARM64, minimum API 24.
- Local artifact: `releases/DuoConnect-owner-test-arm64-v1.0.0-7.apk` (ignored by Git).
- Size: 59,764,591 bytes (about 57 MiB).
- SHA-256: `8ADFD16CDB33BC90BCD582D0DFDF6AC562C616E7FE6145EA9E663A9AA252B47C`.
- APK Signature Scheme v2 verification passed; one signer.
- Installed with an upgrade preserving the existing account and local storage. Android package flags confirm `DEBUGGABLE` is absent.
- Existing development signing identity retained for upgrade compatibility. Production signing/key-backup migration remains future work.

## Changes made in the existing app

- Per-account AES-GCM encrypted durable outbox: local save completes before clearing message input; stable message IDs and a transaction prevent duplicate sends after uncertain acknowledgements.
- Attachments copied into app storage before queuing; storage/cache clearing keeps queued messages and attachments. Sends retry while the process is alive and on reopening.
- Firestore disk persistence, bounded network checks, matched and time-limited cached authorization for offline session restoration, and an app-wide privacy/biometric gate.
- Queued/sent/delivered/read states, visibility-aware receipts, pagination, error/retry controls, and correct local display of restored UTC timestamps.
- Device-generated X25519/HKDF key agreement and versioned authenticated encryption for new text/uploaded attachments. Changed partner keys require approval; compare safety numbers. Private keys stay in secure storage. Historical public-derived encryption remains read-only for migration. No peer key exists yet, so new queued messages wait for secure setup.
- Notification initialization, token refresh, private notification text, foreground/background/cold-start handling, and pending-notification navigation after unlocking. New diagnostics refresh this installation's push registration and verify the token matches the owner record without displaying it.
- Call negotiation/ICE ordering, ring expiry, disconnect cleanup, connection status and a native ongoing-call foreground service. Real calls remain untested.
- Device checks for storage, cloud transport pause/resume, microphone, camera and notifications. Video attachments now use the file-open flow for compatible Android apps; transfer/playback remains untested.

## Evidence and limits

| Check | Observed result |
|---|---|
| Automated regression suite | 15 tests passed on the current build 7 source before the GitHub push: encrypted outbox reload, corruption preservation, acknowledgement replay, account isolation, in-flight mutation guard, key agreement, ciphertext verification, cached authorization and setup UI |
| Static analysis | Latest source/build 7: clean, no issues |
| Owner release login/reopen | PASS — existing account restored across release APK upgrades; biometric unlock exercised by the user |
| Live cloud authorization | PASS — phone reported connected and authorized; owner public-key publication confirmed |
| Durable message recovery | PASS on build 3 — one queued diagnostic message survived force-stop/reopen with app cloud transport paused and was readable from encrypted storage |
| Actual internet loss | PASS on build 3 — Wi-Fi was off; mobile data disabled temporarily; cloud failure reported and one diagnostic message saved/read back |
| Connection restored | PASS — original mobile data state restored to enabled; live cloud check responded again |
| Diagnostic cleanup | PASS — labeled test messages removed; latest build 7 displayed pending count zero |
| Local notification | PASS on build 3 — Android posted app notification ID 7171 |
| Foreground/background FCM | Earlier build 3 tests posted notifications, including ID 913039550 while backgrounded. Later checks on builds 6/7 did not reliably receive pushes, including a foreground attempt. Overall reliability remains UNRESOLVED |
| Push registration repair | PASS on build 7 — phone displayed that its newly generated token matches Firebase for the owner UID. A subsequent server-accepted push still did not establish receipt |
| Notification launch/authentication | Notification tap opened the biometric prompt. A post-unlock routing timing issue was found and fixed. Final cold-launch destination retest remains pending; do not mark it passed |
| Microphone | Build 3 recorded a five-second diagnostic and started local playback; human sound-quality confirmation remains pending |
| Camera | Build 3 live preview visually verified after user-granted permission; capture stopped afterwards |
| Missing-partner voice-call handling | PASS on build 3 — clear error, no fake call UI and no call to another account |
| Call history/files screens | Empty-state navigation passed; actual attachment transfer and real call history remain untested |
| Computer dependency | Release/AOT APK, no `flutter run` used for these release tests, no `adb reverse` mappings |
| USB physically unplugged | PENDING — requires user confirmation after disconnecting the cable |
| Phone power cycle | NOT TESTED — user could not restart at this time |

## Notification investigation

A server-accepted FCM response is not proof of delivery. The most recent delivery attempts remain unresolved even though the phone's registration was regenerated and verified against Firestore.

DuoConnect's phone setting was changed from **Background power smart control** to **Allow background power usage**, scoped only to this app. This alone did not establish a fix. The Autostart eligible-app list was inspected; searching did not show DuoConnect. No other app's configuration was changed.

Firebase documents that an Android app force-stopped from settings must be manually reopened before messages resume. See [Firebase Flutter message handling](https://firebase.google.com/docs/cloud-messaging/flutter/receive-messages). The cold test used `am kill`, not force-stop; this platform rule does not explain away the unresolved test. A phone restart was requested as the next diagnostic, but the user could not restart then.

## Remaining work before completion

- Diagnose and verify reliable push receipt, including process restart/cold launch and authenticated notification navigation.
- Provision a trusted message/call push-sending backend. The developer diagnostic sender is not part of normal app functionality.
- Provision Cloud Storage before testing attachment upload/download. Encrypted Storage rules passed the official syntax validator; no bucket/billing was provisioned and these Storage rules were not deployed.
- Background outbox scheduling when Android has killed the process is not implemented. Stored messages survive and retry on reopening; execution after force-stop cannot be promised.
- Configure the correct second account only when requested; then test real delivery/receipts, synchronization, calls, incoming call handling and attachments across both physical phones and different networks.
- Provision TURN with short-lived credentials for restrictive networks. Bluetooth/Wi-Fi Direct communication is not implemented; no-internet calls are not supported by the current signaling architecture.
- Review legacy metadata-rule validation and add emulator attack tests. Device public-key rules passed the official validator/deployment and the owner phone published successfully; that is not a complete security audit.
- Verify future password-reset emails end to end. A prior hosted reset link had an empty API-key field; one link was repaired and owner login succeeded.
- Complete USB-disconnected and phone-reboot acceptance tests, sound-quality confirmation, release signing and key-backup planning.

The owner's APK is a test candidate. Do not represent it as ready for a friend's login or as a fully completed communication app yet.
