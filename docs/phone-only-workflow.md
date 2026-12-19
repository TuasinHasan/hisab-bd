# Phone-only GitHub Actions workflow

## Purpose
Build and test the Flutter project in GitHub's cloud runner while the project owner uses an Android phone only.

## Workflow stages
1. Checkout repository.
2. Install current Flutter stable on Ubuntu runner.
3. Generate an Android platform shell and copy its `android/` directory into the project.
4. Resolve packages and generate Drift code.
5. Check formatting, analyze Dart/Flutter code, and run tests.
6. Build a debug APK and upload it as a 7-day GitHub Actions artifact.

## Run it
After the workflow is present on `main`, open the repository's Actions tab. Select *Flutter Android CI*, then choose **Run workflow**.

The workflow uploads `app-debug.apk` as an artifact for 7 days.

## Phone test

1. Download artifact ZIP.
2. Extract it on the phone.
3. Install the APK. Android may request permission for the file manager.
4. Open the app and confirm the base screen renders.

Security: this build is for testing only. Do not enter real financial data until database encryption, key-management, backup/restore and reconciliation are implemented and tested.
