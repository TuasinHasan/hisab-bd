import 'package:drift/native.dart';
import 'package:expense_app/core/database/app_database.dart';
import 'package:expense_app/core/ledger/ledger_posting_service.dart';
import 'package:expense_app/core/ledger/ledger_validator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;
  late LedgerPostingService service;

  setUp(() async {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    service = LedgerPostingService(database);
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
        name: 'Food expense',
        accountType: 'EXPENSE',
        normalSide: 'DEBIT',
        createdAtUtcEpochMs: 1,
      ),
    );
  });

  tearDown(() async {
    await database.close();
  });

  JournalPostCommand command({
    String id = 'journal-1',
    String idempotencyKey = 'request-1',
    int debitAmountMinor = 10000,
    int creditAmountMinor = 10000,
  }) {
    return JournalPostCommand(
      id: id,
      idempotencyKey: idempotencyKey,
      entryType: 'EXPENSE',
      occurredAtUtcEpochMs: 1000,
      effectiveDateIso: '2026-12-21',
      timezoneId: 'Asia/Dhaka',
      createdAtUtcEpochMs: 1000,
      postings: <JournalPostingInput>[
        JournalPostingInput(
          id: 'posting-debit',
          accountId: 'expense',
          side: PostingSide.debit,
          amountMinor: debitAmountMinor,
          currencyCode: 'BDT',
        ),
        JournalPostingInput(
          id: 'posting-credit',
          accountId: 'cash',
          side: PostingSide.credit,
          amountMinor: creditAmountMinor,
          currencyCode: 'BDT',
        ),
      ],
    );
  }

  test('posts a balanced journal and its postings atomically', () async {
    final result = await service.post(command());

    final journal = await database.select(database.journalEntries).getSingle();
    final postings = await database.select(database.postings).get();

    expect(result.journalEntryId, 'journal-1');
    expect(result.wasReplay, isFalse);
    expect(journal.status, 'POSTED');
    expect(postings, hasLength(2));
  });

  test('replays the same idempotency key without duplicating postings', () async {
    final first = await service.post(command());
    final replay = await service.post(command(id: 'journal-retry'));

    expect(replay.journalEntryId, first.journalEntryId);
    expect(replay.wasReplay, isTrue);
    expect(await database.select(database.journalEntries).get(), hasLength(1));
    expect(await database.select(database.postings).get(), hasLength(2));
  });

  test('rejects an unbalanced journal without writing partial data', () {
    expect(
      () => service.post(command(creditAmountMinor: 9999)),
      throwsA(isA<LedgerValidationException>()),
    );

    expect(database.select(database.journalEntries).get(), completion(isEmpty));
    expect(database.select(database.postings).get(), completion(isEmpty));
  });

  test('rejects reuse of an idempotency key with different journal data',
      () async {
    await service.post(command());

    await expectLater(
      service.post(
        command(debitAmountMinor: 9000, creditAmountMinor: 9000),
      ),
      throwsA(isA<IdempotencyConflictException>()),
    );

    expect(await database.select(database.journalEntries).get(), hasLength(1));
    expect(await database.select(database.postings).get(), hasLength(2));
  });

  test('rolls back a draft journal when a posting insert fails', () async {
    await service.post(command());

    await expectLater(
      service.post(
        command(id: 'journal-2', idempotencyKey: 'request-2'),
      ),
      throwsA(isA<Exception>()),
    );

    expect(await database.select(database.journalEntries).get(), hasLength(1));
    expect(await database.select(database.postings).get(), hasLength(2));
  });
}
