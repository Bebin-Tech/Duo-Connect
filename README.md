# DuoConnect

Existing Android Flutter project for private communication between two accounts. Development continues from the Antigravity implementation; the screens and architecture have been retained.

**Status: owner-phone release candidate, not production ready.** The existing Firebase project and first account are configured. The owner phone has passed authenticated cloud access, encrypted outbox recovery after process restart, actual network-loss storage, local/foreground/background notification receipt, microphone diagnostics, and camera preview. Recent push delivery is inconsistent and requires further diagnosis. Two-person delivery/calls and backend provisioning remain pending. See [PHONE_TEST_STATUS.md](PHONE_TEST_STATUS.md) for exact evidence, APK details, limitations, and the current unplugged-test result. The friend's account/device remains untouched.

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
- Account 2: pending. The placeholder slot in AppConfig and `config/private_pair` has **no Auth account or authorization record** and cannot access data.
- Android client settings are saved in `android/app/google-services.json` and `lib/config/firebase_options.dart`. These are public client configuration, not service-account credentials.
- Private-access rules and composite indexes deployed. Rules compiled and passed the Firebase validator; broader emulator security tests remain pending.
- Cloud Storage and paid billing were not provisioned. FCM client setup exists, but server push delivery remains unfinished.

### Password recovery on the phone

Choose a notification permission option. At DuoConnect's login screen, use **Forgot Password?**, enter `bbebinr@gmail.com`, and choose **Send Link**. Set a password using Firebase's email, then sign in on your phone. The owner has completed password setup and signed in successfully. The initial reset link had an empty API-key parameter and was repaired using the same project's verified web key; fresh outbound reset emails still need retesting before relying on this flow for the friend. No initial password was disclosed or saved in the project. Never send passwords in chat.

### Add the friend later

Obtain the friend's email, create their Firebase Auth account, and add their actual UID/email with `isAuthorized: true` to `allowed_users/<lowercase-email>`. Replace the pending email in both `lib/config/app_config.dart` and the `config/private_pair.emails` array. Rebuild the same APK for both phones. Changing the pair emails also changes the inherited derivation key, so test messages from an earlier pair configuration may no longer decrypt; production key management must be replaced before private use.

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

The inherited encryption key is derived from public email addresses and a fixed string. Shared-file uploads currently use `putFile` without encrypting the bytes, and media widgets fetch download URLs directly. This does **not** satisfy the original end-to-end encryption requirement. Implement authenticated per-pair key provisioning, secure key persistence and encrypted media upload/download/rendering before private use. Existing tests verify the AES primitive's round trip and tamper handling, not a production key-management protocol.

Push-notification receipt exists, but a trusted server/Cloud Function sender, background handling and notification navigation still need implementation. Calls currently have only STUN servers; configure a TURN service with short-lived credentials from a trusted server for reliable communication across different networks. See the full remaining task list in the status document.

## Release and installation

A locally built release APK currently uses the inherited debug signing configuration. Configure a private release keystore and signing properties outside source control before distribution. Do not commit passwords, keystores or service-account credentials.

```powershell
flutter build apk --release
adb install -r build\app\outputs\flutter-apk\app-release.apk
```

Run the installation command with each phone connected, or transfer the signed APK to both phones and install it manually. Confirm login, bidirectional messaging, attachment downloads, foreground/background notifications, calls across Wi-Fi and cellular networks, revocation, and app-lock behavior on both devices before considering the app complete.
