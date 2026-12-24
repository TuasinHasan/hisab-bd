import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:expense_app/core/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  test('creates all nine MVP database tables', () async {
    expect(await database.select(database.ledgerAccounts).get(), isEmpty);
    expect(await database.select(database.journalEntries).get(), isEmpty);
    expect(await database.select(database.postings).get(), isEmpty);
    expect(await database.select(database.counterparties).get(), isEmpty);
    expect(await database.select(database.categories).get(), isEmpty);
    expect(await database.select(database.transactionDetails).get(), isEmpty);
    expect(await database.select(database.outboxMutations).get(), isEmpty);
    expect(await database.select(database.feeRules).get(), isEmpty);
    expect(await database.select(database.appSettings).get(), isEmpty);
  });

  test('ledger account defaults to active BDT account', () async {
    await database
        .into(database.ledgerAccounts)
        .insert(
          LedgerAccountsCompanion.insert(
            id: 'cash',
            name: 'Cash',
            accountType: 'ASSET',
            normalSide: 'DEBIT',
            createdAtUtcEpochMs: 1,
          ),
        );

    final account = await database.select(database.ledgerAccounts).getSingle();
    expect(account.currencyCode, 'BDT');
    expect(account.isActive, isTrue);
    expect(account.provider, isNull);
  });
  test('database rejects an unbalanced journal when posting', () async {
    await database.into(database.ledgerAccounts).insert(
      LedgerAccountsCompanion.insert(
        id: 'cash',
        name: 'Cash',
        accountType: 'ASSET',
        normalSide: 'DEBIT',
        createdAtUtcEpochMs: 1,
      ),
    );
    await database.into(database.ledgerAccounts).insert(
      LedgerAccountsCompanion.insert(
        id: 'expense',
        name: 'Expense',
        accountType: 'EXPENSE',
        normalSide: 'DEBIT',
        createdAtUtcEpochMs: 1,
      ),
    );
    await database.into(database.journalEntries).insert(
      JournalEntriesCompanion.insert(
        id: 'unbalanced',
        idempotencyKey: 'unbalanced',
        entryType: 'EXPENSE',
        occurredAtUtcEpochMs: 1,
        effectiveDateIso: '2026-12-24',
        timezoneId: 'Asia/Dhaka',
        createdAtUtcEpochMs: 1,
      ),
    );
    await database.into(database.postings).insert(
      PostingsCompanion.insert(
        id: 'unbalanced-debit',
        journalEntryId: 'unbalanced',
        accountId: 'expense',
        side: 'DEBIT',
        amountMinor: 100,
        currencyCode: 'BDT',
      ),
    );
    await database.into(database.postings).insert(
      PostingsCompanion.insert(
        id: 'unbalanced-credit',
        journalEntryId: 'unbalanced',
        accountId: 'cash',
        side: 'CREDIT',
        amountMinor: 90,
        currencyCode: 'BDT',
      ),
    );

    await expectLater(
      (database.update(database.journalEntries)
            ..where((entry) => entry.id.equals('unbalanced')))
          .write(const JournalEntriesCompanion(status: Value('POSTED'))),
      throwsA(isA<Exception>()),
    );
  });

  test('posted journals and their postings cannot be edited', () async {
    for (final account in [
      ('cash', 'Cash', 'ASSET', 'DEBIT'),
      ('expense', 'Expense', 'EXPENSE', 'DEBIT'),
    ]) {
      await database.into(database.ledgerAccounts).insert(
        LedgerAccountsCompanion.insert(
          id: account.$1,
          name: account.$2,
          accountType: account.$3,
          normalSide: account.$4,
          createdAtUtcEpochMs: 1,
        ),
      );
    }
    await database.into(database.journalEntries).insert(
      JournalEntriesCompanion.insert(
        id: 'balanced',
        idempotencyKey: 'balanced',
        entryType: 'EXPENSE',
        occurredAtUtcEpochMs: 1,
        effectiveDateIso: '2026-12-24',
        timezoneId: 'Asia/Dhaka',
        createdAtUtcEpochMs: 1,
      ),
    );
    await database.into(database.postings).insert(
      PostingsCompanion.insert(
        id: 'balanced-debit',
        journalEntryId: 'balanced',
        accountId: 'expense',
        side: 'DEBIT',
        amountMinor: 100,
        currencyCode: 'BDT',
      ),
    );
    await database.into(database.postings).insert(
      PostingsCompanion.insert(
        id: 'balanced-credit',
        journalEntryId: 'balanced',
        accountId: 'cash',
        side: 'CREDIT',
        amountMinor: 100,
        currencyCode: 'BDT',
      ),
    );
    await (database.update(database.journalEntries)
          ..where((entry) => entry.id.equals('balanced')))
        .write(const JournalEntriesCompanion(status: Value('POSTED')));

    await expectLater(
      (database.update(database.journalEntries)
            ..where((entry) => entry.id.equals('balanced')))
          .write(const JournalEntriesCompanion(description: Value('changed'))),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      (database.delete(database.postings)
            ..where((posting) => posting.id.equals('balanced-debit')))
          .go(),
      throwsA(isA<Exception>()),
    );
  });


  test('database rejects journals inserted directly as posted', () async {
    await expectLater(
      database.into(database.journalEntries).insert(
        JournalEntriesCompanion.insert(
          id: 'direct-post',
          idempotencyKey: 'direct-post',
          entryType: 'EXPENSE',
          occurredAtUtcEpochMs: 1,
          effectiveDateIso: '2026-12-24',
          timezoneId: 'Asia/Dhaka',
          createdAtUtcEpochMs: 1,
          status: const Value('POSTED'),
        ),
      ),
      throwsA(isA<Exception>()),
    );
  });


  test('database rejects a journal with fewer than two postings', () async {
    await database.into(database.ledgerAccounts).insert(
      LedgerAccountsCompanion.insert(
        id: 'cash',
        name: 'Cash',
        accountType: 'ASSET',
        normalSide: 'DEBIT',
        createdAtUtcEpochMs: 1,
      ),
    );
    await database.into(database.journalEntries).insert(
      JournalEntriesCompanion.insert(
        id: 'single-posting',
        idempotencyKey: 'single-posting',
        entryType: 'EXPENSE',
        occurredAtUtcEpochMs: 1,
        effectiveDateIso: '2026-12-24',
        timezoneId: 'Asia/Dhaka',
        createdAtUtcEpochMs: 1,
      ),
    );
    await database.into(database.postings).insert(
      PostingsCompanion.insert(
        id: 'only-posting',
        journalEntryId: 'single-posting',
        accountId: 'cash',
        side: 'DEBIT',
        amountMinor: 100,
        currencyCode: 'BDT',
      ),
    );

    await expectLater(
      (database.update(database.journalEntries)
            ..where((entry) => entry.id.equals('single-posting')))
          .write(const JournalEntriesCompanion(status: Value('POSTED'))),
      throwsA(isA<Exception>()),
    );
  });

  test('database rejects posting currency that differs from account currency', () async {
    await database.into(database.ledgerAccounts).insert(
      LedgerAccountsCompanion.insert(
        id: 'cash-usd',
        name: 'USD Cash',
        accountType: 'ASSET',
        normalSide: 'DEBIT',
        currencyCode: const Value('USD'),
        createdAtUtcEpochMs: 1,
      ),
    );
    await database.into(database.ledgerAccounts).insert(
      LedgerAccountsCompanion.insert(
        id: 'equity-usd',
        name: 'USD Equity',
        accountType: 'EQUITY',
        normalSide: 'CREDIT',
        currencyCode: const Value('USD'),
        createdAtUtcEpochMs: 1,
      ),
    );
    await database.into(database.journalEntries).insert(
      JournalEntriesCompanion.insert(
        id: 'currency-mismatch',
        idempotencyKey: 'currency-mismatch',
        entryType: 'OPENING_BALANCE',
        occurredAtUtcEpochMs: 1,
        effectiveDateIso: '2026-12-24',
        timezoneId: 'Asia/Dhaka',
        createdAtUtcEpochMs: 1,
      ),
    );
    await database.into(database.postings).insert(
      PostingsCompanion.insert(
        id: 'mismatch-debit',
        journalEntryId: 'currency-mismatch',
        accountId: 'cash-usd',
        side: 'DEBIT',
        amountMinor: 100,
        currencyCode: 'BDT',
      ),
    );
    await database.into(database.postings).insert(
      PostingsCompanion.insert(
        id: 'mismatch-credit',
        journalEntryId: 'currency-mismatch',
        accountId: 'equity-usd',
        side: 'CREDIT',
        amountMinor: 100,
        currencyCode: 'BDT',
      ),
    );

    await expectLater(
      (database.update(database.journalEntries)
            ..where((entry) => entry.id.equals('currency-mismatch')))
          .write(const JournalEntriesCompanion(status: Value('POSTED'))),
      throwsA(isA<Exception>()),
    );
  });

}
