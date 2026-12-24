# হিসাব BD (Hisab BD)

বাংলাদেশের ব্যক্তিগত আয়-ব্যয়, ওয়ালেট ও ধার-দেনার হিসাব রাখার জন্য বাংলা-প্রথম, Android-প্রথম এবং offline-first অ্যাপ।

> **বর্তমান অবস্থা:** মূল MVP workflow-গুলোর কোড যুক্ত হয়েছে এবং GitHub Actions-এ automated analysis, tests ও Android debug APK build সফল হয়েছে। তবে বাস্তব Android ফোনে end-to-end পরীক্ষা, পূর্ণ localization এবং production signing এখনো বাকি। তাই এটিকে production-ready বা সম্পূর্ণ নিরাপদ আর্থিক অ্যাপ হিসেবে বিবেচনা করবেন না।

## বর্তমানে বাস্তবায়িত

- আয় ও ব্যয়ের লেনদেন; ওয়ালেট নির্বাচন
- Cash, Bank, bKash, Nagad, Rocket এবং custom wallet তৈরি
- ওয়ালেটের মধ্যে transfer এবং opening balance
- টাকা দেওয়া/পাওয়া, দেনাদার-পাওনাদার এবং আংশিক repayment
- লেনদেনের তালিকা, search, type filter এবং reversal (মূল লেনদেন মুছে না ফেলে)
- মাসিক আয়-ব্যয় রিপোর্ট ও CSV export
- App Lock: ডিভাইসের PIN/pattern/password/সমর্থিত biometric authentication
- encrypted SQLite database; Android secure storage-এ database key
- passphrase-সুরক্ষিত encrypted backup ও restore

## প্রযুক্তি ও ডেটা নীতি

- Flutter / Dart; Drift ORM; SQLite with SQLite3MultipleCiphers
- Riverpod এবং GoRouter
- BDT-এর জন্য integer minor units; floating-point দিয়ে অর্থের হিসাব নয়
- double-entry ledger; প্রতিটি journal balanced হতে হবে
- posted journal immutable; সংশোধনের জন্য reversal journal
- local-first; MVP-তে cloud sync বা SMS access নেই

## Android APK (GitHub Actions)

কম্পিউটারে Flutter বা Android Studio ইনস্টল না করেও Android ফোন থেকে APK নেওয়া যাবে:

1. [সর্বশেষ সফল GitHub Actions run](https://github.com/TuasinHasan/hisab-bd/actions/runs/51562863804) খুলুন।
2. নিচের **Artifacts** অংশ থেকে `expense-app-debug-apk` ডাউনলোড করুন।
3. ZIP extract করে `app-debug.apk` ইনস্টল করুন। Android-এ প্রয়োজন হলে এই file manager/browser-এর জন্য install permission দিন।

এই artifact-টি debug build; এটি Play Store বা production release নয়। Artifact-এর মেয়াদ ৭ দিন, তাই মেয়াদ শেষ হলে নতুন successful run থেকে ডাউনলোড করতে হবে।

## CI-তে যাচাইকৃত

সর্বশেষ যাচাইকৃত commit: `a51dbcaf6e441a94171546a6c8c905d65eff8987`

- Flutter dependency resolution ও Drift code generation
- Dart formatting check
- `flutter analyze --no-fatal-infos`
- `flutter test`
- `flutter build apk --debug`
- APK artifact upload

CI সফল হওয়া মানে code-level checks ও build সফল; এটি বাস্তব ফোনে সব feature কাজ করার প্রমাণ নয়।

## এখনো বাকি / সীমাবদ্ধতা

- বাস্তব Android ডিভাইসে প্রথমবার database তৈরি, App Lock, wallet/debt/report workflow পরীক্ষা
- backup/restore, ভুল passphrase, interrupted restore এবং cross-device restore পরীক্ষা
- পুরোনো database schema থেকে সব migration path-এর পূর্ণ test coverage
- বাংলা/ইংরেজি language switch ও পূর্ণ English localization
- custom category/tag management
- app logo ও launcher icon
- UI/UX, accessibility, empty/error/loading state এবং date filtering polish
- dependency lockfile commit করে reproducible build নিশ্চিত করা
- signed release APK এবং release validation

**বাস্তব আর্থিক তথ্য ব্যবহারের আগে:** নিজের গুরুত্বপূর্ণ তথ্যের আলাদা backup রাখুন। Encrypted backup-এর passphrase হারালে backup পুনরুদ্ধার নাও করা যেতে পারে। এই সংস্করণকে এখনো production-grade financial record system ধরে নেবেন না।

## Developer commands

Flutter stable ও Android SDK-সহ development environment-এ:

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
dart format .
flutter analyze --no-fatal-infos
flutter test
flutter build apk --debug
```

## Project

- Repository: https://github.com/TuasinHasan/hisab-bd
- CI workflow: [Flutter Android CI](https://github.com/TuasinHasan/hisab-bd/actions/workflows/ci.yml)
