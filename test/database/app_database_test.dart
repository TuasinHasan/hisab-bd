import 'package:expense_app/core/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  test('creates the initial database schema', () async {
    final accounts = await database.select(database.ledgerAccounts).get();
    final journals = await database.select(database.journalEntries).get();
    final postings = await database.select(database.postings).get();

    expect(accounts, isEmpty);
    expect(journals, isEmpty);
    expect(postings, isEmpty);
  });
}
