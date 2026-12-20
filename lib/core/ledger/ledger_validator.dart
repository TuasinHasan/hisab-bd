enum PostingSide { debit, credit }

class PostingDraft {
  const PostingDraft({
    required this.amountMinor,
    required this.currencyCode,
    required this.side,
  });

  final int amountMinor;
  final String currencyCode;
  final PostingSide side;
}

class LedgerValidationException implements Exception {
  const LedgerValidationException(this.message);
  final String message;

  @override
  String toString() => 'LedgerValidationException: $message';
}

class LedgerValidator {
  const LedgerValidator();

  static const int _maxInt64 = 0x7FFFFFFFFFFFFFFF;

  void validate(List<PostingDraft> postings) {
    if (postings.length < 2) {
      throw const LedgerValidationException(
        'A journal needs at least two postings.',
      );
    }

    if (postings.any((PostingDraft p) => p.amountMinor <= 0)) {
      throw const LedgerValidationException(
        'Posting amounts must be positive.',
      );
    }

    final Set<String> currencies = postings
        .map((PostingDraft p) => p.currencyCode)
        .toSet();
    if (currencies.length != 1) {
      throw const LedgerValidationException(
        'Mixed currencies are not allowed.',
      );
    }

    var debits = 0;
    var credits = 0;
    for (final PostingDraft posting in postings) {
      if (posting.side == PostingSide.debit) {
        if (debits > _maxInt64 - posting.amountMinor) {
          throw const LedgerValidationException(
            'Debit total exceeds the supported 64-bit range.',
          );
        }
        debits += posting.amountMinor;
      } else {
        if (credits > _maxInt64 - posting.amountMinor) {
          throw const LedgerValidationException(
            'Credit total exceeds the supported 64-bit range.',
          );
        }
        credits += posting.amountMinor;
      }
    }

    if (debits != credits) {
      throw const LedgerValidationException('Debits must equal credits.');
    }
  }
}
