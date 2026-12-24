# হিসাব BD

বাংলাদেশের ব্যক্তিগত আয়-ব্যয় ও দেনা-পাওনার জন্য বাংলা-প্রথম, Android-প্রথম এবং offline-first Flutter অ্যাপ।

> **গুরুত্বপূর্ণ:** এটি এখনো পরীক্ষামূলক MVP। CI-তে analysis, automated tests এবং debug APK build সফল হয়েছে; কিন্তু বাস্তব Android ফোনে database encryption, backup/restore, app lock, share/export এবং সম্পূর্ণ UI workflow এখনো হাতে-কলমে যাচাই করা হয়নি। Production বা গুরুত্বপূর্ণ আর্থিক তথ্যের জন্য এখনই নির্ভর করবেন না।

## বর্তমানে কোডে থাকা ফিচার

- BDT-তে আয় ও খরচ যোগ; wallet নির্বাচন
- Cash, Bank, bKash, Nagad, Rocket এবং custom wallet তৈরির ভিত্তি
- Wallet transfer ও opening balance
- ব্যক্তি/প্রতিপক্ষভিত্তিক টাকা দেওয়া-নেওয়া এবং আংশিক repayment
- Transaction history, search/filter এবং immutable reversal
- মাসিক আয়-ব্যয়ের রিপোর্ট ও CSV share/export
- SQLCipher/SQLite3MultipleCiphers-ভিত্তিক encrypted local database
- Android secure storage-এ database key রাখার ব্যবস্থা
- Argon2id + AES-256-GCM-ভিত্তিক encrypted backup/restore workflow
- Device PIN/pattern/biometric-ভিত্তিক App Lock
- Ledger posting balance, currency এবং posted-entry immutability guards

## প্রযুক্তি

- Flutter / Dart
- Riverpod, GoRouter
- Drift + SQLite (WAL)
- SQLite3MultipleCiphers
- Flutter Secure Storage
- Argon2id এবং AES-256-GCM

## Automated CI

GitHub Actions workflow: **Flutter Android CI**

প্রতিটি push/PR-এ workflow:
1. Flutter ও Android platform প্রস্তুত করে
2. Dependencies install এবং Drift code generation চালায়
3. Dart formatting যাচাই করে
4. Flutter analyze ও automated tests চালায়
5. Android debug APK তৈরি ও artifact হিসেবে upload করে

সর্বশেষ যাচাইকৃত run (2026-12-24):
- Run: https://github.com/TuasinHasan/hisab-bd/actions/runs/51562863804
- Commit: `a51dbcaf6e441a94171546a6c8c905d65eff8987`
- Formatting, Analyze, Tests, Debug APK Build এবং Artifact Upload: সফল
- Artifact: `expense-app-debug-apk` (debug build; production release নয়)

## এখনো বাকি / যাচাই প্রয়োজন

- বাস্তব Android ডিভাইসে সম্পূর্ণ end-to-end QA
- Encrypted database create/reopen এবং legacy migration পরীক্ষা
- Backup তৈরি, ভুল password, restore, rollback ও cross-device restore পরীক্ষা
- App Lock lifecycle এবং device authentication পরীক্ষা
- বাংলা/ইংরেজি language switch ও পূর্ণ localization
- Custom category/tag management
- Launcher icon, branding ও UI/UX/accessibility polish
- পুরোনো schema version থেকে migration test coverage
- Dependency lockfile ও reproducible build hardening
- Signed production release build এবং release QA

## Android ফোন থেকে APK পরীক্ষা

1. উপরের Actions run খুলুন।
2. Artifacts অংশ থেকে `expense-app-debug-apk` ডাউনলোড করুন।
3. ZIP extract করে APK ইনস্টল করুন।
4. শুধুমাত্র test data ব্যবহার করুন; গুরুত্বপূর্ণ/বাস্তব আর্থিক তথ্য নয়।
5. Encryption, backup/restore, App Lock এবং সব প্রধান workflow বাস্তব ডিভাইসে যাচাই না হওয়া পর্যন্ত এটিকে production-ready মনে করবেন না।

## Local development

Flutter stable ও Android SDK প্রয়োজন। চালান:

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
dart format .
flutter analyze
flutter test
flutter build apk --debug
```
