# Project status — 24 Dec 2026

## Verified in GitHub Actions

Latest main-branch commit at the time of this update:
- Commit: `db39e9fa0b650341ab102fb21790666d54125c06`
- Workflow: Flutter Android CI
- Run: https://github.com/TuasinHasan/hisab-bd/actions/runs/51551921534
- Result: SUCCESS

The run completed all configured steps:
- Flutter setup and Android platform generation
- Dependency installation and Drift code generation
- Dart formatting and static analysis
- Automated Flutter tests
- Android debug APK build
- Debug APK artifact upload

Artifact: `expense-app-debug-apk` (GitHub Actions artifact; expires 31 Dec 2026).

This verifies that the current commit passes the configured CI checks and can produce a debug APK. It does NOT verify real-device behavior, complete UI/UX, production security, or release readiness.

## Implemented foundation

- Flutter Material 3 app shell, Riverpod root scope, and GoRouter single route.
- Drift database with nine MVP tables and schema version 2.
- v1 → v2 migration path in the migration strategy.
- Integer minor-unit Money value object with signed 64-bit overflow checks.
- Pure Dart ledger validator for minimum postings, positive amounts, one currency, overflow-safe totals, and debit = credit.
- Unit, ledger-validator, and database bootstrap tests.
- GitHub Actions workflow for formatting, analysis, tests, and Android debug build.

## Confirmed gaps / release blockers

- Dashboard remains a starter placeholder; complete user workflows are not implemented.
- No application service currently performs an atomic DRAFT → POSTED ledger operation.
- Database-level constraints/triggers for posting validity and posted-entry immutability are not yet implemented.
- No unique reversal-per-original protection is present.
- Database tests do not yet cover migration from v1, posting integrity, or posted-entry immutability.
- SQLCipher/database encryption and key management are not enabled.
- Encrypted backup/restore and App Lock are not implemented.
- Physical Android device testing has not been completed.
- Dependency resolution has shown EOL-marked SQLite/SQLCipher-related packages in CI output; compatibility and replacement must be investigated before release.
- `pubspec.lock` is not currently present in the repository; dependency resolution is therefore not yet pinned in version control.

## Active audit

Database integrity work is tracked in:
https://github.com/TuasinHasan/hisab-bd/issues/4

Required next steps:
1. Design and test a safe schema migration without breaking the existing v1 → v2 path.
2. Enforce ledger posting invariants and posted-entry immutability at the database boundary.
3. Add migration, reversal, idempotency, and persistence tests.
4. Implement an atomic Ledger Posting Service.
5. Build wallet and balance projection workflows.
6. Implement transactions, debt/repayments, then the Bengali-first UI.
7. Complete encryption, backup/restore, and real-device QA before any real financial use.

## Safety statement

A successful CI run and a generated debug APK are engineering milestones only. This project is not yet a production-ready finance app. Do not store real financial data until encryption/key management, migration safety, ledger integrity, backup/restore, and device testing are complete.
