import 'package:drift/native.dart';
import 'package:expense_app/core/database/app_database.dart';
import 'package:expense_app/features/transactions/data/transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;
  late TransactionRepository repository;

  setUp(() {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    repository = TransactionRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('initializes default cash account and categories idempotently', () async {
    await repository.initialize();
    await repository.initialize();

    expect(
      await (database.select(database.ledgerAccounts)
            ..where((account) => account.id.equals('wallet-cash')))
          .get(),
      hasLength(1),
    );
    expect(await database.select(database.categories).get(), hasLength(4));
  });

  test('income and expense update cash balance using minor units', () async {
    await repository.initialize();

    await repository.addTransaction(
      amountMinor: 12500,
      isExpense: false,
      description: 'বেতন',
      categoryId: 'category-income',
    );
    expect(await repository.getCashBalanceMinor(), 12500);

    await repository.addTransaction(
      amountMinor: 2500,
      isExpense: true,
      description: 'খাবার',
      categoryId: 'category-food',
    );
    expect(await repository.getCashBalanceMinor(), 10000);
  });

  test('rejects a category whose type does not match the transaction', () async {
    await repository.initialize();

    await expectLater(
      repository.addTransaction(
        amountMinor: 1000,
        isExpense: true,
        description: 'ভুল ক্যাটাগরি',
        categoryId: 'category-income',
      ),
      throwsArgumentError,
    );
    expect(await database.select(database.journalEntries).get(), isEmpty);
    expect(await database.select(database.postings).get(), isEmpty);
  });

  test('rejects zero or negative amounts without writing a journal', () async {
    await repository.initialize();

    await expectLater(
      repository.addTransaction(
        amountMinor: 0,
        isExpense: true,
        description: 'শূন্য',
        categoryId: 'category-food',
      ),
      throwsArgumentError,
    );
    expect(await database.select(database.journalEntries).get(), isEmpty);
  });
}
