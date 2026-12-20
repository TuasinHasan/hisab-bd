import 'package:drift/drift.dart';

class Counterparties extends Table {
  TextColumn get id => text()();

  TextColumn get displayName => text().withLength(min: 1, max: 120)();

  TextColumn get phone => text().nullable()();

  TextColumn get relationTag => text().nullable()();

  IntColumn get createdAtUtcEpochMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}
