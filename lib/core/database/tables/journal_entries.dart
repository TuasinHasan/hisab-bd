import 'package:drift/drift.dart';

class JournalEntries extends Table {
  TextColumn get id => text()();

  TextColumn get idempotencyKey => text().unique()();

  TextColumn get entryType => text()();

  IntColumn get occurredAtUtcEpochMs => integer()();

  TextColumn get effectiveDateIso => text()();

  TextColumn get timezoneId => text()();

  IntColumn get createdAtUtcEpochMs => integer()();

  TextColumn get description => text().nullable()();

  TextColumn get reversalOfId =>
      text().nullable().references(JournalEntries, #id)();

  TextColumn get status => text().withDefault(const Constant('DRAFT'))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}
