import 'package:expense_app/core/ledger/ledger_validator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const validator = LedgerValidator();

  test('accepts a balanced two-posting journal', () {
    expect(
      () => validator.validate(const <PostingDraft>[
        PostingDraft(
          amountMinor: 20000,
          currencyCode: 'BDT',
          side: PostingSide.debit,
        ),
        PostingDraft(
          amountMinor: 20000,
          currencyCode: 'BDT',
          side: PostingSide.credit,
        ),
      ]),
      returnsNormally,
    );
  });

  test('rejects an unbalanced journal', () {
    expect(
      () => validator.validate(const <PostingDraft>[
        PostingDraft(
          amountMinor: 20000,
          currencyCode: 'BDT',
          side: PostingSide.debit,
        ),
        PostingDraft(
          amountMinor: 19999,
          currencyCode: 'BDT',
          side: PostingSide.credit,
        ),
      ]),
      throwsA(isA<LedgerValidationException>()),
    );
  });

  test('rejects a single posting', () {
    expect(
      () => validator.validate(const <PostingDraft>[
        PostingDraft(
          amountMinor: 100,
          currencyCode: 'BDT',
          side: PostingSide.debit,
        ),
      ]),
      throwsA(isA<LedgerValidationException>()),
    );
  });

  test('rejects zero amount', () {
    expect(
      () => validator.validate(const <PostingDraft>[
        PostingDraft(
          amountMinor: 0,
          currencyCode: 'BDT',
          side: PostingSide.debit,
        ),
        PostingDraft(
          amountMinor: 0,
          currencyCode: 'BDT',
          side: PostingSide.credit,
        ),
      ]),
      throwsA(isA<LedgerValidationException>()),
    );
  });

  test('rejects totals that overflow signed 64-bit storage', () {
    expect(
      () => validator.validate(const <PostingDraft>[
        PostingDraft(
          amountMinor: 0x7FFFFFFFFFFFFFFF,
          currencyCode: 'BDT',
          side: PostingSide.debit,
        ),
        PostingDraft(
          amountMinor: 1,
          currencyCode: 'BDT',
          side: PostingSide.debit,
        ),
        PostingDraft(
          amountMinor: 0x7FFFFFFFFFFFFFFF,
          currencyCode: 'BDT',
          side: PostingSide.credit,
        ),
        PostingDraft(
          amountMinor: 1,
          currencyCode: 'BDT',
          side: PostingSide.credit,
        ),
      ]),
      throwsA(isA<LedgerValidationException>()),
    );
  });

  test('rejects mixed currencies', () {
    expect(
      () => validator.validate(const <PostingDraft>[
        PostingDraft(
          amountMinor: 100,
          currencyCode: 'BDT',
          side: PostingSide.debit,
        ),
        PostingDraft(
          amountMinor: 100,
          currencyCode: 'USD',
          side: PostingSide.credit,
        ),
      ]),
      throwsA(isA<LedgerValidationException>()),
    );
  });
}
