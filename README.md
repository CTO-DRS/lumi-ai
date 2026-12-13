# Lumi AI

Lumi AI is an Arabic-first Flutter assistant featuring the LUMI mascot, chat history, file and image attachments, and configurable AI connectivity.

## Android identity

- Application ID: `com.ctodrs.lumiai`
- Android namespace: `com.ctodrs.lumiai`
- Flutter package: `lumiai`
- Display name: `Lumi AI`
- Version: `1.0.2+20`

## Security design

- Android credentials are encrypted with AES-GCM using a key held by Android Keystore.
- Existing plaintext `apiKey` / `accessCode` values are migrated once and removed from ordinary preferences after successful migration.
- Chat history and archived threads use the same encrypted store; they are not intentionally written back to plaintext preferences.
- Android auto-backup is disabled because the encryption key is device-bound.
- Direct Gemini calls require HTTPS except loopback-only test endpoints.
- Binary attachments are sent only with the latest user turn; previous PDFs and images are not re-uploaded with every follow-up.
- Attachment limits: 10 MB per file and 12 MB total per message.

## Build and verification

Requires the Flutter/Dart versions declared in `pubspec.yaml` and an Android SDK. Run:

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

For release signing, provide the four `LUMI_RELEASE_*` Gradle properties or environment variables documented in `android/app/build.gradle.kts`. Never commit signing credentials or API keys. The release keystore must be the original signing key if this package is updating an already-published app.

## External dependency

The Cloudflare Worker source and deployment configuration are not included in this client archive. Proxy authentication, provider routing, server-side quotas, rate limiting, and provider-side data handling must be audited in that separate repository before production release.


## Glass UI refresh — 1.0.2

The application now uses a unified dark-glass visual system: animated midnight-blue ambient backdrop, translucent frosted surfaces, blur-backed composer and message bubbles, and a context-aware LUMI side panel with grouped actions, active state, conversation history, and attachment workflows. The sidebar respects RTL/LTR layout direction and uses a responsive width.

The redesign changes presentation only; existing chat, attachment, settings, history, and assistant actions remain wired to their original handlers. A Flutter SDK build and widget/golden test run is still required before release approval.
