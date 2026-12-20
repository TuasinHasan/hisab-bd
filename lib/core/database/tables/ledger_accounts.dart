import 'package:drift/drift.dart';

class LedgerAccounts extends Table {
  TextColumn get id => text()();

  TextColumn get name => text().withLength(min: 1, max: 100)();

  TextColumn get accountType => text()();

  TextColumn get normalSide => text()();

  TextColumn get currencyCode => text().withDefault(const Constant('BDT'))();

  TextColumn get provider => text().nullable()();

  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  IntColumn get createdAtUtcEpochMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}
