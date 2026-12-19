import 'package:drift/drift.dart';

class LedgerAccounts extends Table {
  TextColumn get id => text()();

  TextColumn get name => text().withLength(min: 1, max: 100)();

  TextColumn get accountType => text()();

  TextColumn get normalSide => text()();

  TextColumn get currencyCode => text().withDefault(const Constant('BDT'))();

  IntColumn get createdAtUtcEpochMs => integer()();

  @override
  Set<Column> get primaryKey => <Column<Object>>{id};
}
