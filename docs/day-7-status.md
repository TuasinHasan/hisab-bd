# Day 7 status

## Included
- Flutter app shell with Material 3.
- Riverpod root ProviderScope and GoRouter single route.
- Drift database bootstrap with initial ledger tables.
- Money value object and pure ledger validator.
- Unit, ledger and database test examples.
- CI workflow.

## Not yet verified
This workspace did not have Flutter or Dart installed when this starter was generated.
Therefore `flutter pub get`, code generation, `flutter analyze`, tests and Android build
have NOT been executed here. Run the commands in README on a machine with Flutter 3.50
(or a compatible stable SDK with Dart >=3.12), then commit `pubspec.lock`.

## Informant
- Generated `app_database.g_dart` is intentionally not included; generate it with build_runner.
- This bootstrap is not the complete nine-table schema.
- SQLCipher encryption is not enabled yet. Do not store real financial data in this starter
  until encryption/key-management and migration tests are implemented.
- The initial DB PRAGMA setup must be tested on target Android devices before release.

## Second-pass source audit (19 Dec 2026)
- ZIP integrity check passed.
- Added signed 64-bit overflow guards to Money arithmetic and ledger debit/credit aggregation.
- Added regression tests for subtraction and overflow rejection.
- Flutter/Dart SDK is still unavailable in the audit environment; these Dart tests are authored but not executed here.
