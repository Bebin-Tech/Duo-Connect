# DuoConnect

Existing Android Flutter project for private communication between two accounts. Development continues from the Antigravity implementation; the screens and architecture have been retained.

**Status: build 11 test candidate, not production ready.** Both accounts are authorized and have signed in on physical Android phones. Readable two-way messaging, read receipts, durable queue recovery and short voice calls have been tested. The user confirmed two-way sound on one owner-initiated call; reverse-call sound was not checked. See [PHONE_TEST_STATUS.md](PHONE_TEST_STATUS.md) for exact evidence and remaining limitations. Final unplugged/reboot acceptance and reliable automatic background alerts remain pending.

The release APK runs directly on Android and connects to hosted Firebase services. It does not require USB, ADB, a running computer or a local development server. Internet access is required for remote messaging and call signaling. Offline messages are encrypted and saved locally, then retried while the app runs or when reopened; background retry after Android kills the process is not implemented. Bluetooth/Wi-Fi Direct calls are not implemented.

## Local checks (PowerShell)

```powershell
Set-Location 'C:\Users\bbebi\OneDrive\Documents\Duo Connect'
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
flutter emulators --launch KAHE_Pixel
flutter run -d emulator-5554
```

Android configuration uses Gradle 8.14, Android Gradle Plugin 8.11.1, Java 17 bytecode, compile SDK 36, minimum Android API 24, and core-library desugaring. Do not switch the wrapper to Gradle 9.7.1: the current Android plugin uses an internal API removed in that distribution.

## Firebase setup — current project

- Project: `duoconnect-bbebinr-2026` (DuoConnect).
- Android app: `com.duoconnect.app.duo_connect`.
- Firebase app ID: `1:270347240483:android:54e09a4a00158af5991d96`.
- Firestore: `(default)`, Standard / Native, Mumbai (`asia-south1`), free tier.
- Email/password sign-in enabled; anonymous sign-in disabled.
- Account 1: `bbebinr@gmail.com`; its Firebase UID is bound in the administrator-managed `allowed_users` record.
- Account 2: `jeya6368@gmail.com`, created and authorized on 1 December 2026 after explicit approval. AppConfig and the server pair now use this address. Password setup and Samsung sign-in are verified. The Samsung requires the ARMv7-compatible APK; two-phone acceptance testing remains in progress.
- Android client settings are saved in `android/app/google-services.json` and `lib/config/firebase_options.dart`. These are public client configuration, not service-account credentials.
- Private-access rules and composite indexes deployed. Rules compiled and passed the Firebase validator; broader emulator security tests remain pending.
- Cloud Storage and paid billing were not provisioned. FCM client setup exists, but server push delivery remains unfinished.

### Password recovery on the phone

Choose a notification permission option. At DuoConnect's login screen, use **Forgot Password?**, enter `bbebinr@gmail.com`, and choose **Send Link**. Set a password using Firebase's email, then sign in on your phone. The owner has completed password setup and signed in successfully. The initial reset link had an empty API-key parameter and was repaired using the same project's verified web key; fresh outbound reset emails still need retesting before relying on this flow for the friend. No initial password was disclosed or saved in the project. Never send passwords in chat.

### Authorized pair

AppConfig and the administrator-managed `config/private_pair` contain the two approved accounts. Authorization records bind each email to its actual Firebase UID. Do not replace either account casually: device identities, peer verification and old encrypted messages require a deliberate migration. Historical owner outbox entries targeting the original placeholder are migrated to the approved friend without changing their IDs or timestamps.

### Firebase CLI commands (PowerShell)

```powershell
npx -y firebase-tools@latest login:list
npx -y firebase-tools@latest deploy --only auth,firestore --project duoconnect-bbebinr-2026
flutter build apk --debug --target-platform android-arm64
adb -s <YOUR_PHONE_SERIAL> install -r build\app\outputs\flutter-apk\app-debug.apk
```

The official Firebase MCP server can also be accessed through `tools/firebase_mcp.mjs` using the installed CLI's npm execution-cache root. It uses the CLI login and does not require service-account keys.

## Database paths

| Path | Purpose |
| --- | --- |
| `config/private_pair` | Administrator-managed list of exactly two emails |
| `allowed_users/{email}` | Administrator-managed UID and authorization record |
| `presence/{email}` | Online state, last seen and FCM token |
| `typing_status/duo_primary_room` | Typing state |
| `rooms/duo_primary_room` | Last message and unread counts |
| `rooms/duo_primary_room/messages/{id}` | Message content and attachment metadata |
| `calls/{id}` | SDP offer/answer and call state |
| `calls/{id}/callerCandidates/{id}` | Caller ICE candidates |
| `calls/{id}/receiverCandidates/{id}` | Receiver ICE candidates |
| Storage `duo_primary_room/{folder}/{filename}` | Shared files, up to 100 MB |

## Before using real private conversations

New messages use device X25519 identities and derived AES-GCM keys persisted through secure storage. Peer keys use first-use pinning and safety numbers; changed keys require approval. The inherited public-derived cipher remains only for reading legacy data. Attachment bytes are encrypted before upload and decrypted before rendering, but full media transfer remains untested because Cloud Storage is not provisioned. Key recovery, device replacement and security-rule attack tests remain open.

Client notification receipt is implemented, but normal message/call alerts still require a deployed trusted push sender. Diagnostic push tests do not provide that backend. Cold notification navigation needs a clean physical retest. Calls currently have only STUN servers; TURN with short-lived credentials is needed for reliable communication across restrictive networks. See the full remaining task list in the status document.

## Release and installation

A locally built release APK currently uses the inherited debug signing configuration. Configure a private release keystore and signing properties outside source control before distribution. Do not commit passwords, keystores or service-account credentials.

```powershell
flutter build apk --release --target-platform android-arm,android-arm64
adb install -r build\app\outputs\flutter-apk\app-release.apk
```

Run the installation command with each phone connected, or transfer the signed APK to both phones and install it manually. Confirm login, bidirectional messaging, attachment downloads, foreground/background notifications, calls across Wi-Fi and cellular networks, revocation, and app-lock behavior on both devices before considering the app complete.
