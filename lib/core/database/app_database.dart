import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables/app_settings.dart';
import 'tables/categories.dart';
import 'tables/counterparties.dart';
import 'tables/fee_rules.dart';
import 'tables/journal_entries.dart';
import 'tables/ledger_accounts.dart';
import 'tables/outbox_mutations.dart';
import 'tables/postings.dart';
import 'tables/transaction_details.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: <Type>[
    LedgerAccounts,
    JournalEntries,
    Postings,
    Counterparties,
    Categories,
    TransactionDetails,
    OutboxMutations,
    FeeRules,
    AppSettings,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(driftDatabase(name: 'expense_app'));

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator migrator) async {
      await migrator.createAll();
    },
    onUpgrade: (Migrator migrator, int from, int to) async {
      if (from < 2) {
        await migrator.addColumn(ledgerAccounts, ledgerAccounts.provider);
        await migrator.addColumn(ledgerAccounts, ledgerAccounts.isActive);
        await migrator.createTable(counterparties);
        await migrator.createTable(categories);
        await migrator.createTable(transactionDetails);
        await migrator.createTable(outboxMutations);
        await migrator.createTable(feeRules);
        await migrator.createTable(appSettings);
      }
    },
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA journal_mode = WAL');
    },
  );
}
