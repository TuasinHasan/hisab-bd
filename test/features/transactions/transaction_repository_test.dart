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

  test('creates wallets and transfers money atomically between them', () async {
    await repository.initialize();
    await repository.createWallet(
      id: 'wallet-bkash-test',
      name: 'আমার বিকাশ',
      provider: 'BKASH',
    );
    await repository.addTransaction(
      amountMinor: 10000,
      isExpense: false,
      description: 'শুরু ব্যালেন্স',
      categoryId: 'category-income',
    );

    await repository.transfer(
      fromWalletId: 'wallet-cash',
      toWalletId: 'wallet-bkash-test',
      amountMinor: 2500,
      description: 'বিকাশে পাঠানো',
    );

    expect(await repository.getWalletBalanceMinor('wallet-cash'), 7500);
    expect(await repository.getWalletBalanceMinor('wallet-bkash-test'), 2500);
    expect(await repository.getWallets(), hasLength(2));
  });

  test('rejects transfers between wallets with different currencies', () async {
    await repository.initialize();
    await repository.createWallet(
      id: 'wallet-usd-test',
      name: 'USD Wallet',
      currencyCode: 'USD',
    );

    await expectLater(
      repository.transfer(
        fromWalletId: 'wallet-cash',
        toWalletId: 'wallet-usd-test',
        amountMinor: 1000,
        description: 'currency mismatch',
      ),
      throwsArgumentError,
    );
    expect(await database.select(database.journalEntries).get(), isEmpty);
  });


  test('rejects a transfer that exceeds available source balance', () async {
    await repository.initialize();
    await repository.createWallet(
      id: 'wallet-nagad-test',
      name: 'আমার নগদ',
      provider: 'NAGAD',
    );

    await expectLater(
      repository.transfer(
        fromWalletId: 'wallet-cash',
        toWalletId: 'wallet-nagad-test',
        amountMinor: 100,
        description: 'insufficient funds',
      ),
      throwsArgumentError,
    );
    expect(await database.select(database.journalEntries).get(), isEmpty);
  });


  test('records income in the selected wallet rather than cash by default', () async {
    await repository.initialize();
    await repository.createWallet(
      id: 'wallet-bank-test',
      name: 'ব্যাংক',
      provider: 'BANK',
    );

    await repository.addTransaction(
      amountMinor: 8000,
      isExpense: false,
      description: 'ব্যাংক বেতন',
      categoryId: 'category-income',
      walletId: 'wallet-bank-test',
    );

    expect(await repository.getWalletBalanceMinor('wallet-bank-test'), 8000);
    expect(await repository.getCashBalanceMinor(), 0);
  });


  test('reverses a posted transaction without editing its original journal', () async {
    await repository.initialize();
    await repository.addTransaction(
      amountMinor: 10000,
      isExpense: false,
      description: 'আয়',
      categoryId: 'category-income',
    );
    await repository.addTransaction(
      amountMinor: 2500,
      isExpense: true,
      description: 'ভুল খরচ',
      categoryId: 'category-food',
    );
    expect(await repository.getCashBalanceMinor(), 7500);

    final original = await (database.select(database.journalEntries)
          ..where((entry) => entry.entryType.equals('EXPENSE')))
        .getSingle();
    await repository.reverseTransaction(original.id);

    expect(await repository.getCashBalanceMinor(), 10000);
    final unchanged = await (database.select(database.journalEntries)
          ..where((entry) => entry.id.equals(original.id)))
        .getSingle();
    expect(unchanged.status, 'POSTED');
    expect(
      await (database.select(database.journalEntries)
            ..where((entry) => entry.reversalOfId.equals(original.id)))
          .get(),
      hasLength(1),
    );
    await expectLater(
      repository.reverseTransaction(original.id),
      throwsArgumentError,
    );
  });


  test('rejects opening balance when a wallet already has multiple postings', () async {
    await repository.initialize();
    await repository.addTransaction(
      amountMinor: 10000,
      isExpense: false,
      description: 'আয়',
      categoryId: 'category-income',
    );
    await repository.addTransaction(
      amountMinor: 2500,
      isExpense: true,
      description: 'খরচ',
      categoryId: 'category-food',
    );

    await expectLater(
      repository.setOpeningBalance(
        walletId: 'wallet-cash',
        amountMinor: 5000,
      ),
      throwsArgumentError,
    );
    expect(await repository.getCashBalanceMinor(), 7500);
  });

  test('sets an opening balance once without classifying it as income', () async {
    await repository.initialize();
    await repository.setOpeningBalance(
      walletId: 'wallet-cash',
      amountMinor: 25000,
    );

    expect(await repository.getCashBalanceMinor(), 25000);
    await expectLater(
      repository.setOpeningBalance(
        walletId: 'wallet-cash',
        amountMinor: 10000,
      ),
      throwsArgumentError,
    );
  });

}
