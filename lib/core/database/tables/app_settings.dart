import 'package:drift/drift.dart';

class AppSettings extends Table {
  TextColumn get settingKey => text()();

  TextColumn get settingValue => text()();

  IntColumn get updatedAtUtcEpochMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{settingKey};
}
