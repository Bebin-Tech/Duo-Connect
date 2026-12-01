# Physical-phone verification — updated 1 December 2026

## Current checkpoint

Both physical phones now have standalone release build **11**. Samsung upgrade succeeded on 1 December; versionCode 11 and non-debuggable package flags were verified, no ADB reverse mappings were present, and its existing signed-in home screen reopened with encryption ready. The latest launch also showed a saved-message synchronization warning; a manual retry did not immediately clear it. This needs further network/queue diagnosis and is not marked passed.

Latest APK: `releases/DuoConnect-test-android-v1.0.0-11.apk` (ARMv7/ARM64), SHA-256 `E9F77CBECFACA3970BA1970DF6740FC00EDE21D2E4F874456D245DB9F861BE37`. Final automated checks: **21 tests passed**, static analysis clean. Source uses hosted Firebase rather than a local server. Both-phones-unplugged and reboot acceptance remain pending. Normal automatic background message/call push sending is not deployed.

The dated entries below preserve earlier observations; later entries supersede their pending account, build and test statements.

## Historical owner-phone checkpoint — 30 November 2026

The existing Flutter/Android project was continued, not recreated. Only the owner's I2407 phone was tested. The friend's account was created and authorized on 1 December 2026 after explicit approval; its password setup and phone testing remain pending.

**Status: release-mode test candidate, not a completed app.** Push delivery is inconsistent and the remaining backend/two-endpoint work below is not verified. The user could not restart the phone at this time; restart and physical USB-disconnection acceptance tests remain pending.

## Owner APK at the 30 November checkpoint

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
| Automated regression suite | 15 tests passed with the build 8 second-account configuration: encrypted outbox reload, corruption preservation, acknowledgement replay, account isolation, in-flight mutation guard, key agreement, ciphertext verification, cached authorization and setup UI |
| Static analysis | Current build 8 source: clean, no issues |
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
- Complete the authorized friend account’s password setup and install an updated APK when requested; then test real delivery/receipts, synchronization, calls, incoming call handling and attachments across both physical phones and different networks.
- Provision TURN with short-lived credentials for restrictive networks. Bluetooth/Wi-Fi Direct communication is not implemented; no-internet calls are not supported by the current signaling architecture.
- Review legacy metadata-rule validation and add emulator attack tests. Device public-key rules passed the official validator/deployment and the owner phone published successfully; that is not a complete security audit.
- Verify future password-reset emails end to end. A prior hosted reset link had an empty API-key field; one link was repaired and owner login succeeded.
- Complete USB-disconnected and phone-reboot acceptance tests, sound-quality confirmation, release signing and key-backup planning.

The owner's APK is a test candidate. Do not represent it as ready for a friend's login or as a fully completed communication app yet.


## Second-account email saved — 1 December 2026

The user confirmed `jeya6368@gmail.com` and explicitly chose **Save the email only for now**. The address is saved in these local project notes for later setup. The prepared AppConfig change was reverted; AppConfig and the deployed `config/private_pair` still retain the unprovisioned placeholder. Installed build 7 remains unchanged.

No friend Firebase Auth account, authorization record, or server pair update was created. No email was sent, and no friend's phone was installed or tested. Account creation and authorization require a later explicit request. These note changes have not been pushed to GitHub.


## Second account approved and provisioned — 1 December 2026

After saving the email only, the user explicitly approved creating and authorizing `jeya6368@gmail.com`. The Firebase Auth account was created enabled, with email verification still false and a cryptographically random setup password that was never printed, written to disk, or shared. The authorization record binds the email to UID `QejRhzhzxMbULqBJQMvH4v91W1K2` with `isAuthorized: true`.

The server pair now contains exactly `bbebinr@gmail.com` and `jeya6368@gmail.com`; its setup status is `friend-password-setup-pending`. The owner record was not changed. AppConfig now uses the confirmed friend email. Account and authorization records were read back for verification. No password-reset/invitation email was sent, no friend's phone was installed/tested, and no peer device keys were fabricated. Password setup, real peer key exchange, and two-phone acceptance testing remain pending. Installed build 7 still has the placeholder until an updated APK is installed. All previously listed push/backend/calling limitations remain open.


### Prepared account-configuration APK

Build 8 compiled successfully with `jeya6368@gmail.com` in AppConfig. All 15 tests passed and static analysis is clean. APK v2 signature verification passed with the existing signing identity.

- Local file: `releases/DuoConnect-test-arm64-v1.0.0-8.apk`.
- Size: 59,764,591 bytes.
- SHA-256: `9461C3BA1C833E446BA56DFB79874B8E0A47E3A3C88C2DFBBB3E81B401B52A55`.
- ARM64 test candidate; neither phone was installed or tested in this account-setup step. Build 7 remains the last installed version recorded here. The friend's device compatibility is not yet verified.
- Password setup, push-delivery investigation, backend provisioning, and two-phone acceptance testing remain pending. No password/reset link was disclosed or emailed. These local source and documentation updates have not been pushed to GitHub.


## Samsung M13 installation test — 1 December 2026

The user authorized testing and connected a Samsung SM-M135FU, Android API 34. Its supported ABI list is `armeabi-v7a,armeabi`; the prior ARM64-only candidate cannot run on this phone. Built the existing version 1.0.0+8 for Android ARM/ARM64 and verified both architectures contain `libapp.so` and `libflutter.so`. The APK also contains some plugin x86_64 libraries; x86_64 compatibility was not tested.

- Compatible APK: `releases/DuoConnect-test-android-v1.0.0-8.apk`, 76,132,353 bytes.
- SHA-256: `CA5B34CF08791F7A7A9BE181BF171C404D04ABC09BB8F9F839CAA8DEF9C3FB0E`.
- Installed successfully on Samsung; package versionCode 8, primaryCpuAbi `armeabi-v7a`, and `DEBUGGABLE` absent.
- Startup reached the existing DuoConnect login screen. The phone has a validated internet network. App logs showed a transient network error and subsequent incorrect-credential responses.
- The friend chose to request the password-setup email in the app. The user reported reset email/link failure; clarification of the failure point is pending. No successful friend login is claimed. The account password-update timestamp still matches account creation.
- Only the Samsung is connected. The owner's previously recorded installed version is still 7; it needs the updated email configuration before a two-device test.
- No voice call or two-device message delivery has been tested in this step. Passwords and private reset codes were not inspected or logged.


## Samsung authenticated tests and notification fix — 1 December 2026

Password setup succeeded using a Firebase Admin-generated reset page opened directly on the connected Samsung. The generated link again lacked an API-key value; only that parameter was filled with the verified web client key. The action code remained in memory, was not printed/persisted, and the friend chose the password privately. The user reported that no reset email arrived; email delivery remains unresolved. Auth readback confirmed the password-update timestamp advanced and a successful friend login occurred. The friend published its own device key and online presence using the expected UID.

Samsung evidence:

- Live cloud authorization passed. The app derived its messaging key from its device identity and the existing owner's public key.
- Local notification posted (7171); foreground cloud notification posted (50445251); background data-only notification posted (1391572); a later data-only notification posted (913021983) after verifying the process had stopped with `am kill`.
- Microphone recorded a five-second sample and the app invoked playback. Human sound-quality confirmation remains pending. Live camera preview was visually verified and capture stopped.
- Cold notification launch on build 8 returned to the home screen instead of the requested diagnostic route. Added a navigation-ready gate so pending notification routes wait for the signed-in home screen; added a regression test. All **16 tests pass**, and static analysis is clean.
- Prepared and installed dual-architecture build **9**, preserving the account, key material and queued data. APK: `releases/DuoConnect-test-android-v1.0.0-9.apk`, 76,132,353 bytes; SHA-256 `6918595E62E2C05B9D016AA16272AF2852827E895BC9DF8E052623B037F5CE46`. APK v2 signature verification passed.
- With the app's cloud transport paused, a labeled diagnostic message was durably saved. It survived the build 8→9 upgrade and a separate force-stop/reopen, remaining readable in storage with pending count 1. Server message count stayed unchanged before network resume.
- Resuming cloud sync automatically committed exactly one new message (`d29a5552-ea3e-4f8c-8b81-f909e42419c2`), preserving its original timestamp. It used v2 ciphertext and did not contain the diagnostic plaintext. Pending count returned to zero. This was an app transport-pause test; system Wi-Fi/mobile data were not disabled on Samsung.
- The owner's account later wrote delivery acknowledgements for the friend's messages while its phone was disconnected from this computer. Readable display, replies and real calls still need verification with the owner's updated APK.
- Build 9 cold-notification routing retest is not yet marked passed: Android reported a Recents task removal during one attempt, and another user-authored message was sent during the controlled test. Observed screens therefore do not isolate routing behavior. Cold data-only receipt itself passed. Repeat routing with the phone left untouched.

Requested USB swap: keep Samsung online in the conversation and connect the owner's I2407 so the owner can receive the corrected account configuration/build and two-way tests can proceed. No user-authored chat messages were deleted. The labeled diagnostic message is preserved for end-to-end verification.


## iQOO upgrade, two-way messaging and calls — 1 December 2026

- Owner iQOO I2407 was detected and upgraded from build 7 to 9, then 10 and finally **11**, preserving the account, encryption identity, message history and native camera/microphone/notification permissions. Biometric unlock was performed by the user. Build 11 package flags confirm non-debuggable release mode; no `adb reverse` mappings were present.
- The owner app displayed the friend's decrypted messages, including the earlier offline diagnostic. A legacy outbox blocker was then found: old owner messages still targeted `user2@duoconnect.private`, preventing later queued sends. Added a durable migration restricted to the original owner's exact historical placeholder. It preserves message ID, timestamp, content and attachment path; never redirects a real recipient, foreign account, wrong sender or cancelled message; real recipient UID is still resolved/authorized on the server. Regression tests pass.
- After build 10 unlock, the old queue banner cleared. Three historical owner messages were committed with original timestamps and stable encrypted payloads, followed by the new diagnostic reply. All target the approved friend UID. No user-authored messages were deleted.
- User confirmed the diagnostic reply was readable on Samsung and sent a reply back. The owner UI displayed the return messages. This verifies readable messaging in both directions, with Samsung operating disconnected from this computer.
- Read receipts initially remained sent/delivered. Owner Firestore logs proved `FAILED_PRECONDITION` for the receiverEmail/status inequality query. The configured indexes were absent in the live project. Deployed `firestore.indexes.json`; all three indexes became READY. After reopening/resuming the owner conversation, all nine existing message records were read back with status **read**, including records in both directions.
- Call record `1yRFBtO4Z30x3EU3J8CO`: owner→friend audio call answered, recorded connected duration 3 seconds, then ended. User reported audio worked both ways. A separate controlled owner→friend attempt `G73fmIed8Xo5VoF91ZCL` expired without answer after about 45 seconds, duration zero; the UI returned with “No answer. Call ended.” No microphone foreground service remained after ending.
- Call record `4BJZImYXSZkMEaw4VbkO`: friend→owner audio call answered, connected duration 8 seconds, ended normally. User said they did not check the sound on that reverse call. Do not claim reverse-call audio quality was independently verified.
- Outgoing call screens incorrectly showed the caller's own name. Corrected audio/video contact labels to select the other participant, with tests covering both roles and unknown identities.
- **21 automated tests pass; static analysis is clean.** Latest compatible candidate: `releases/DuoConnect-test-android-v1.0.0-11.apk`; SHA-256 `E9F77CBECFACA3970BA1970DF6740FC00EDE21D2E4F874456D245DB9F861BE37`; APK v2 signature verified. It contains ARMv7/ARM64 Flutter runtimes. iQOO is installed on 11; Samsung remains last recorded on 9 and needs the matching update.
- A fresh data-only owner push on build 11 posted Android notification 639104100. This is new positive foreground-receipt evidence; it does not erase the earlier inconsistent cold/background results or provide automatic message/call push sending.
- The requested USB swap back to Samsung was not yet detected: both ADB and Windows PnP still showed only the iQOO Z10 5G. Samsung build-11 installation and final both-phones-unplugged acceptance tests remain pending.

Current open work remains: deployed trusted push backend for normal background message/call alerts, reliable cold notification navigation retest, reset-email delivery, attachments/Storage provisioning, background outbox scheduling after process death, TURN for restrictive networks, full video-call testing, and final unplugged/reboot checks. Bluetooth/Wi-Fi Direct offline calls are not implemented. No billing plan was enabled. Current source/report updates remain local and unpushed since the earlier GitHub snapshot.

### Latest Samsung synchronization observation

Samsung build 11 Device checks reports **five pending messages**, while Android reports a validated Wi-Fi connection. Cloud sync is enabled (the visible action is "Pause cloud sync for offline test"). Retry did not immediately clear the warning. Saved content was preserved; no queue entries or user messages were deleted. The cause is not yet established, so complete independent operation is not claimed. The latest source and this report are being committed for the requested GitHub update; the local APK remains ignored by Git.
