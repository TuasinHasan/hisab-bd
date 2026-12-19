# Hisab BD — Expense App Starter

Bangladesh-focused personal finance app starter. Android-first, Bengali-first, offline-first.

## Phone-only development (GitHub Actions)

You do not need to install Flutter or Android Studio on your Android phone. After this project is pushed to the `main` branch:

1. Open the repository on GitHub.
2. Open **Actions** → **Flutter Android CI**.
3. Choose **Run workflow** (or push a new commit to `main`).
4. Wait for dependency resolution, Drift code generation, formatting, analysis, tests and Android debug build.
5. If successful, open the completed run and download the `expense-app-debug-apk` artifact.
6. Extract the artifact ZIP on your phone and install the APK. Android may ask you to allow installation from that browser/file manager.

The workflow creates the Android platform folder on GitHub's cloud runner; it does not require Android Studio on your phone.

## Current status and limitations

This is a Day 7 bootstrap, **not a finished expense app**. It currently contains a Material 3 shell, Riverpod/GoRouter wiring, initial Drift tables, money and ledger validation primitives, and starter tests.

The workflow is prepared but has **not yet been run**. A successful APK and passing Flutter tests must be confirmed by an actual GitHub Actions run. The Flutter SDK, package resolution, generated Drift code and Android build may reveal issues that still need correction.

SQLCipher/database encryption, complete nine-table schema, full transaction workflows, encrypted backup/restore, production key recovery and full security testing are not implemented. Do not store real financial data in this starter.

## Local development

Requires Flutter stable and Android SDK. Run `flutter pub get`, `dart run build_runner build --delete-conflicting-outputs`, `dart format .`, `flutter analyze`, `flutter test`, and `flutter build apk --debug`.
