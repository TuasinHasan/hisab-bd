# Dependency compatibility snapshot — 19 Dec 2026

The versions below were checked against the package listings available on this date.
They are starting constraints, not a substitute for resolving and committing `pubspec.lock`.

| Package | Constraint | Evidence |
|---|---:|---|
| Flutter SDK | 3.50.x | Flutter 3.50 release notes |
| Dart SDK | >=3.12 | Riverpod 3.5 and build_runner 2.17.2 SDK requirements |
| drift | ^2.36.0 | pub.dev latest stable listing |
| drift_dev | ^2.36.0 | pub.dev latest stable listing |
| drift_flutter | ^0.3.1 | pub.dev package listing |
| flutter_riverpod | ^3.5.0 | pub.dev latest stable listing; Dart >=3.12 |
| go_router | ^18.2.1 | pub.dev listing indicates latest 18.2.1 |
| build_runner | ^2.17.2 | pub.dev latest stable listing; Dart >=3.11 |

References:
- https://flutter.dev/blog/whats-new-in-flutter-3-50
- https://pub.dev/packages/drift
- https://pub.dev/packages/drift_dev
- https://pub.dev/packages/drift_flutter
- https://pub.dev/packages/flutter_riverpod
- https://pub.dev/packages/go_router
- https://pub.dev/packages/build_runner

Important: SQLCipher is deliberately not included in this initial scaffold. Its compatibility
with the selected Drift/SQLite setup and Android build configuration must be proven in a
separate spike before real financial data is stored.
