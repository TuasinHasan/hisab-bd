import 'package:drift/drift.dart';

import 'journal_entries.dart';
import 'ledger_accounts.dart';

class Postings extends Table {
  TextColumn get id => text()();

  TextColumn get journalEntryId => text().references(JournalEntries, #id)();

  TextColumn get accountId => text().references(LedgerAccounts, #id)();

  TextColumn get side => text()();

  IntColumn get amountMinor => integer()();

  TextColumn get currencyCode => text()();

  @override
  Set<Column> get primaryKey => <Column<Object>>{id};
}
