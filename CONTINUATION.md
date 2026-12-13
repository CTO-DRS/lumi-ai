# Lumi AI — engineering handover

## Canonical identity

- Display name: `Lumi AI`
- Android application ID: `com.ctodrs.lumiai`
- Android namespace: `com.ctodrs.lumiai`
- Flutter package: `lumiai`
- Mascot: `LUMI`
- Source version: `1.0.2+20`

## Changes in this continuation pass

- Replaced plaintext credential persistence with an Android Keystore AES-GCM implementation exposed through a Flutter MethodChannel.
- Added one-time migration of legacy `apiKey` and `accessCode` preferences into encrypted storage, then removes plaintext copies.
- Encrypted live chat history and archived threads; migrated prior plaintext history when possible. Save failures do not fall back to plaintext writes. Android Keystore operations run off the UI thread.
- Disabled Android auto-backup because ciphertext encrypted by a device-bound Keystore key cannot be restored safely to another device.
- Corrected file picker usage to the `file_picker 13.6.1` API (`FilePicker.platform.pickFiles()` returns a `List<PlatformFile>`), supports multi-select, and checks `lengthSync()` / `length()` before loading file bytes.
- Enforced a 10 MB per-file limit and 12 MB aggregate attachment limit.
- Prevented historical PDFs/images from being uploaded again with every later user turn.
- Added tests for credential migration and historical attachment exclusion; updated tests to use an in-memory secure-store test double.
- Removed unverified promises about Cloudflare data retention from the privacy disclosure; the notice now points to Cloudflare terms and explicitly warns users not to send sensitive data.
- Added a GitHub Actions workflow for dependency resolution, static analysis, tests, and debug APK packaging.
- Gated workstation-specific screenshot/golden proof tests behind environment/font checks.
- Bumped app version to `1.0.2+20`.

## Verified from source

- Android `applicationId`, `namespace`, manifest activity, Kotlin package, and secure-storage channel use `com.ctodrs.lumiai`.
- The client code retains `gemini-3.5-flash-lite`; recent Google AI developer forum notices identify it as a supported model after the December 1, 2026 migration from Gemini 2.5 Flash. Actual account access and request success remain account-specific.
- Credential and chat-history writes now route through the Android Keystore-backed method channel rather than ordinary SharedPreferences.

## Checks completed in this environment

- YAML parsing passed for the pubspec, lockfile, lint configuration, and CI workflow.
- Android XML parsing passed for all seven XML files.
- All nine Lottie JSON files parsed successfully; declared assets exist.
- Static checks confirmed consistent Android identity, no remaining old application ID, encrypted storage write paths, current file-picker API usage, and attachment/request replay limits.

These are source-level checks only; they do not replace Dart analysis, Flutter tests, Kotlin compilation, or an Android device run.

## Not verified / release blockers

- Flutter and Dart SDK executables are not present in the execution environment. `flutter pub get`, `flutter analyze`, `flutter test`, and Android packaging were not run. The new GitHub Actions workflow must complete successfully before release.
- Android SDK / Gradle build environment and device installation were not available for runtime validation.
- No release keystore is included. Production signing requires the owner's original key; do not generate a replacement if this app must update an existing installation.
- The Cloudflare Worker source and deployment configuration are absent. Server-side authentication, routing, quota enforcement, abuse controls, and provider privacy behavior cannot be audited from this client archive.
- The app still supports direct Gemini API mode. The API key is protected at rest on Android, but any key embedded in a client binary or entered on a compromised device can be extracted at runtime. A production relay with server-held provider keys is safer.

## Required release gate

Run `flutter pub get`, `flutter analyze`, `flutter test`, and `flutter build appbundle --release` using the project's declared SDK. Then verify package ID, original signing certificate fingerprint, version code, device migration, encrypted data migration, network behavior, privacy disclosures, file-size boundaries, and APK/AAB installation on a physical Android device. Audit and deploy the missing Worker separately before enabling proxy mode for users.
