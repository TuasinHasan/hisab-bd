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
  int get schemaVersion => 4;

  Future<void> _installLedgerGuards() async {
    await customStatement('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_journal_reversal_once
      ON journal_entries(reversal_of_id)
      WHERE reversal_of_id IS NOT NULL
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_journal_no_direct_post
      BEFORE INSERT ON journal_entries
      WHEN NEW.status = 'POSTED'
      BEGIN
        SELECT RAISE(ABORT, 'Create a draft journal and validate it before posting');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_journal_validate_post
      BEFORE UPDATE OF status ON journal_entries
      WHEN NEW.status = 'POSTED' AND OLD.status <> 'POSTED'
      BEGIN
        SELECT CASE WHEN
          (SELECT COUNT(*) FROM postings WHERE journal_entry_id = NEW.id) < 2
          THEN RAISE(ABORT, 'A posted journal needs at least two postings') END;
        SELECT CASE WHEN
          (SELECT COUNT(DISTINCT currency_code) FROM postings WHERE journal_entry_id = NEW.id) <> 1
          THEN RAISE(ABORT, 'A journal must use exactly one currency') END;
        SELECT CASE WHEN EXISTS(
          SELECT 1 FROM postings p
          JOIN ledger_accounts a ON a.id = p.account_id
          WHERE p.journal_entry_id = NEW.id AND p.currency_code <> a.currency_code
        ) THEN RAISE(ABORT, 'Posting currency must match account currency') END;
        SELECT CASE WHEN EXISTS(
          SELECT 1 FROM postings WHERE journal_entry_id = NEW.id AND amount_minor <= 0
        ) THEN RAISE(ABORT, 'Posting amounts must be positive') END;
        SELECT CASE WHEN EXISTS(
          SELECT 1 FROM postings WHERE journal_entry_id = NEW.id AND side NOT IN ('DEBIT', 'CREDIT')
        ) THEN RAISE(ABORT, 'Posting side must be DEBIT or CREDIT') END;
        SELECT CASE WHEN
          (SELECT COALESCE(SUM(CASE WHEN side = 'DEBIT' THEN amount_minor ELSE -amount_minor END), 0)
           FROM postings WHERE journal_entry_id = NEW.id) <> 0
          THEN RAISE(ABORT, 'Journal debits and credits must balance') END;
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_posted_journal_no_update
      BEFORE UPDATE ON journal_entries
      WHEN OLD.status = 'POSTED'
      BEGIN
        SELECT RAISE(ABORT, 'Posted journals are immutable');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_posted_journal_no_delete
      BEFORE DELETE ON journal_entries
      WHEN OLD.status = 'POSTED'
      BEGIN
        SELECT RAISE(ABORT, 'Posted journals cannot be deleted');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_posting_no_insert_into_posted
      BEFORE INSERT ON postings
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = NEW.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Cannot add postings to a posted journal');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_posting_no_update_on_posted
      BEFORE UPDATE ON postings
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = OLD.journal_entry_id AND status = 'POSTED'
      ) OR EXISTS(
        SELECT 1 FROM journal_entries WHERE id = NEW.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Postings in posted journals are immutable');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_posting_no_delete_from_posted
      BEFORE DELETE ON postings
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = OLD.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Postings in posted journals cannot be deleted');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_details_no_insert_into_posted
      BEFORE INSERT ON transaction_details
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = NEW.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Cannot add details to a posted journal');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_details_no_update_on_posted
      BEFORE UPDATE ON transaction_details
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = OLD.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Details of posted journals are immutable');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_details_no_delete_from_posted
      BEFORE DELETE ON transaction_details
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = OLD.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Details of posted journals cannot be deleted');
      END
    ''');
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator migrator) async {
      await migrator.createAll();
      await _installLedgerGuards();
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
      if (from < 4) {
        await _installLedgerGuards();
      }
    },
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA journal_mode = WAL');
    },
  );
}
