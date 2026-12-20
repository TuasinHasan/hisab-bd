import 'package:drift/drift.dart';

class FeeRules extends Table {
  TextColumn get id => text()();

  TextColumn get provider => text()();

  TextColumn get operation => text()();

  TextColumn get effectiveFromIso => text()();

  TextColumn get effectiveToIso => text().nullable()();

  IntColumn get rateNumerator => integer().withDefault(const Constant(0))();

  IntColumn get rateDenominator =>
      integer().withDefault(const Constant(1))();

  IntColumn get fixedFeeMinor => integer().withDefault(const Constant(0))();

  TextColumn get sourceUrl => text().nullable()();

  IntColumn get verifiedAtUtcEpochMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}
