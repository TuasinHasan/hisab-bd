import 'package:drift/drift.dart';

import 'categories.dart';
import 'counterparties.dart';
import 'journal_entries.dart';

class TransactionDetails extends Table {
  TextColumn get journalEntryId =>
      text().references(JournalEntries, #id)();

  TextColumn get transactionType => text()();

  TextColumn get categoryId => text().nullable().references(Categories, #id)();

  TextColumn get counterpartyId =>
      text().nullable().references(Counterparties, #id)();

  TextColumn get note => text().nullable()();

  IntColumn get feeMinor => integer().withDefault(const Constant(0))();

  TextColumn get feeCurrency => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey =>
      <Column<Object>>{journalEntryId};
}
