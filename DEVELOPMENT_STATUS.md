# DuoConnect development review — 30 November 2026

## Existing progress reviewed

Opened the existing Antigravity conversation, **DuoConnect Flutter App Development**, for this same workspace. It reports 4/7 roadmap steps and 51 changed files, followed by quota errors. That is the previous agent's progress indicator, not a measured product completion percentage.

The project already contains all 13 requested screens, four state providers, Firebase service wrappers, message/user/call models, Firestore-based WebRTC signaling, media selection and audio widgets, themes and Android permissions. This workspace has no Git repository, so no historical diff or commit baseline is available. The project was not recreated.

## Continued development

- Fixed the AES-GCM constructor compile error and replaced the obsolete counter test referencing nonexistent `MyApp`.
- Cleared analyzer findings, migrated deprecated color calls and declared the HTTP and hashing dependencies used by the code.
- Removed authorization self-enrollment and the network-error fallback that granted access. Verification now fetches the server record and checks email, enabled state and Firebase UID; resumed sessions and biometric unlock also require verification.
- Corrected nested unread-count writes and recipient lookup using the administrator's actual Firebase UID. Read receipts now query recipient email rather than the inherited placeholder UID.
- Fixed the outgoing call's asynchronous remote-description check; queue ICE candidates until the remote SDP exists; create the call record before publishing local ICE; propagate answer/end state to the call provider and avoid overwriting rejected calls as ended. Outgoing duration starts after an answer.
- Added a setup-required startup screen so the unconfigured app can open without attempting Firebase initialization.
- Added draft Firestore/Storage authorization rules, required composite indexes and Firebase CLI configuration.
- Upgraded the recorder dependency from 5.2.1 to 6.2.1 after APK compilation exposed an incompatible Linux implementation pulled into the Dart import graph; package resolution now selects record_linux 1.3.1.
- Set compile SDK 36 to meet the installed Android plugins' requirements.
- Added Android notification desugaring and corrected the Gradle 9.7.1 / Android plugin incompatibility by using the installed Gradle 8.14 distribution.
- Hardened download caching: URL-specific bounded hashes, filename sanitization, HTTP and size checks, temporary files, and client cleanup. File cards inspect the cache without automatically downloading attachments.

## Validation

- `flutter analyze --no-pub`: no issues found.
- `flutter test --no-pub`: 7 tests pass (startup, small screen/large text, authorization failures, AES text/binary round trips and tampering, cache collisions and unsafe filenames).
- Android emulator `KAHE_Pixel` launched and detected as `emulator-5554` (Android API 37).
- `flutter build apk --debug --no-pub`: succeeded after fixing Gradle, compile SDK and recorder dependency issues. APK: `build/app/outputs/flutter-apk/app-debug.apk` (195,749,923 bytes). Release build remains unverified.
- Emulator smoke test: APK installed successfully on Android API 37; launched `com.duoconnect.app.duo_connect/.MainActivity` and visually verified the DuoConnect setup-required screen. The first resumed emulator exited during installation; a cold boot with 2 GB guest RAM succeeded. The first cold launch was slow (roughly 45 seconds); startup performance needs testing on physical devices. This verifies unconfigured startup only, not chat/call functionality.
- Firebase rules have not been emulator-tested or deployed. Firebase CLI is not installed.
- Live messaging/calls cannot be verified: the user confirmed there is no Firebase project or configured account pair.

## Remaining tasks, ordered by dependency and impact

1. **Firebase provisioning:** create project, register Android package, configure app values, create two Auth users and administrative pair/authorization records; test and deploy rules/indexes. The README contains the exact record structure.
2. **Key management and media encryption:** replace the inherited publicly derivable shared key with authenticated pair-key provisioning and secure storage; encrypt uploaded media and decrypt before rendering/opening; review metadata leakage and tokenized URLs. Existing AES primitives alone do not make the app secure.
3. **Authentication lifecycle:** enforce the app-lock state across all routes on resume, wait for initialization rather than a fixed splash delay, handle errors throughout biometric/session initialization, and clear per-user chat/call state on sign-out. Presence needs robust disconnect handling.
4. **Chat reliability:** show stream/send failures and retries, preserve unsent text/replies, distinguish delivered versus read only when the conversation is visible, verify unread counters and offline synchronization with two users. Main-screen listeners currently mark messages read too early. Add pagination beyond the latest 100 messages.
5. **Attachments:** apply upload-state cleanup on errors, surface validation/upload failures, handle concurrent uploads, implement video preview, ensure decrypted caches have an appropriate retention policy, and test the full upload/download/open flow. Download hardening in this continuation does not complete E2EE.
6. **Calls:** add TURN with short-lived credentials; serialize negotiation callbacks and cancellation; handle permission denial, failed setup, timeouts/missed calls and stale offers; prevent repeated incoming-call dialogs; test answer/reject/end on both phones and background incoming calls. Current fixes have not been exercised against live Firestore or a second device.
7. **Notifications:** implement trusted backend FCM sending, token-refresh cleanup, background/cold-start processing and authenticated tap navigation; connect notification preferences. Client receipt code cannot send pushes by itself.
8. **Backend verification:** add Firebase emulator rules tests for unauthenticated/third-account access, UID impersonation, authorization self-writes/revocation, message ownership/receipts, signaling writes and file access. Tighten metadata, typing/presence field validation and abuse limits as part of review.
9. **Release:** use a private release signing key, create the requested custom launcher icon, verify all settings/preferences, build release APK and run the original acceptance checklist on two physical Android phones over different networks.

The UI and substantial service code are present, but the app is not production ready. A defensible overall percentage requires live acceptance testing; counting screens or files would overstate completion.


## Firebase provisioning and first-phone test — 30 November 2026

The user requested Firebase setup and then directed testing on their own phone first, deferring the friend's phone/account.

- Signed in to Firebase as `bbebinr@gmail.com` through the official one-time Google authorization flow.
- Created project `duoconnect-bbebinr-2026`, registered the existing Android package, retrieved client configuration, and connected it to the existing Flutter app.
- Created the default Standard / Native Firestore database in Mumbai (`asia-south1`), selected by the user; confirmed free-tier status.
- Enabled email/password authentication, disabled anonymous authentication, and deployed private Firestore rules and indexes. The Firebase rule validator returned `OK: No errors detected.`
- Provisioned account `bbebinr@gmail.com` (UID `deeef04f176b4b7a9af9cf3890db01ce`) and its matching authorization record. The initial random credential was never disclosed or saved in plaintext; the user will set their own password with the app's reset-email flow. The temporary import hash file was removed after account verification.
- Provisioned `config/private_pair` with the owner and an unprovisioned friend placeholder; no friend Auth account or authorization record exists yet.
- Static analysis clean and all 7 tests pass with the real client configuration installed. The setup-screen tests now directly test that screen rather than initializing real Firebase in widget tests.
- Built an ARM64 debug APK, installed it successfully on the user's Android 16 phone, and launched it. Verified that it reached the Android notification permission prompt.
- Password setup and first sign-in are pending user action. No credentials are requested in chat. No claim is made yet that live authenticated chat reads/writes, notifications, or calls have passed.
- Cloud Storage / paid billing, the friend's account, and two-phone message/call testing remain deferred. Existing key-management/media-encryption limitations still apply.


### Password-reset handler diagnosis

The user's newest Firebase reset email opened the hosted error page with “The selected page mode is invalid.” Registered an additional Firebase web app (`DuoConnect account recovery`, app ID `1:270347240483:web:8f34ccfd31b06121991d96`) and retrieved its public web API key. An action link generated through the official Firebase Admin SDK was confirmed to contain `mode=resetPassword` and a valid action code, but an empty `apiKey` parameter. Filled that missing parameter with the verified web key for this same project and opened the link directly on the connected phone. No password or reset token was printed or persisted. This repairs that reset link; correct API-key generation in future outbound reset emails is not yet verified.


### First-phone authentication verified

The user confirmed the app opened after password setup. Firebase account inspection confirmed the password was updated, the account is enabled, and a successful `lastLoginAt` was recorded. Firestore contains the matching user-created `presence/bbebinr@gmail.com` record with the expected UID and `isOnline: true`. This verifies first-phone authentication and an authenticated Firestore write. Notification token fields were excluded from the inspection. The friend's account, message exchange, attachments and voice/video calls are still untested; no second account was fabricated for this check.


## Owner-phone stabilization and release candidate — 30 November 2026

Continued the existing project. The latest source, implementation details, exact physical test evidence, APK hash, and remaining blockers are recorded in [PHONE_TEST_STATUS.md](PHONE_TEST_STATUS.md). This supersedes earlier pending provisioning/login/build statements above. The owner-only release candidate is installed as build 4 and is non-debuggable. The final automated suite passes 15 tests and analysis is clean. No friend account/device was provisioned or tested in this continuation. The app is not yet declared complete; unplugged confirmation and the explicitly listed backend/two-endpoint work remain outstanding.


## Current GitHub snapshot — 30 November 2026

Latest owner-phone APK is build 7. See [PHONE_TEST_STATUS.md](PHONE_TEST_STATUS.md) for the consolidated evidence and unresolved work; this supersedes earlier build-number and notification-pass interpretations. A refreshed phone push registration matches Firebase, but recent push delivery remains inconsistent. The user could not restart the phone for the next diagnostic. Physical unplugged testing and all second-account/device tests remain pending. No completion claim is made.


## Second account authorized — 1 December 2026

After an explicit yes to creating and authorizing the second account, `jeya6368@gmail.com` was created in Firebase Auth and bound to its generated UID in `allowed_users`. The server pair and AppConfig now contain the owner and this friend email. Readback verified the enabled Auth account, authorization binding, and pair. The owner authorization record was preserved. No email was sent, no friend device keys were invented, and no second-phone installation/testing occurred. Password setup is pending. The earlier save-only choice and placeholder state are superseded by this later approval; see PHONE_TEST_STATUS.md for details.

## Latest shared-device checkpoint — 1 December 2026

Both iQOO and Samsung now have standalone, non-debuggable release build 11. The Samsung update preserved the signed-in account and reopened with encryption ready; no ADB reverse mappings were present. Latest automated validation: 21 tests pass and static analysis is clean. Two-way readable messaging/read receipts and short voice-call tests are detailed in PHONE_TEST_STATUS.md. Samsung currently reports five pending messages despite a validated network; this is unresolved. Final unplugged/reboot acceptance, production push sending, Storage/media provisioning and TURN remain open. Earlier sections are historical; see the current checkpoint in PHONE_TEST_STATUS.md for current status.
