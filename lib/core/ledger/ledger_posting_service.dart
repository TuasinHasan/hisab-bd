import 'package:drift/drift.dart';

import '../database/app_database.dart';
import 'ledger_validator.dart';

class JournalPostingInput {
  const JournalPostingInput({
    required this.id,
    required this.accountId,
    required this.side,
    required this.amountMinor,
    required this.currencyCode,
  });

  final String id;
  final String accountId;
  final PostingSide side;
  final int amountMinor;
  final String currencyCode;
}

class JournalPostCommand {
  const JournalPostCommand({
    required this.id,
    required this.idempotencyKey,
    required this.entryType,
    required this.occurredAtUtcEpochMs,
    required this.effectiveDateIso,
    required this.timezoneId,
    required this.createdAtUtcEpochMs,
    required this.postings,
    this.description,
  });

  final String id;
  final String idempotencyKey;
  final String entryType;
  final int occurredAtUtcEpochMs;
  final String effectiveDateIso;
  final String timezoneId;
  final int createdAtUtcEpochMs;
  final String? description;
  final List<JournalPostingInput> postings;
}

class JournalPostResult {
  const JournalPostResult({
    required this.journalEntryId,
    required this.wasReplay,
  });

  final String journalEntryId;
  final bool wasReplay;
}

class LedgerPostingException implements Exception {
  const LedgerPostingException(this.message);

  final String message;

  @override
  String toString() => 'LedgerPostingException: $message';
}

class IdempotencyConflictException extends LedgerPostingException {
  const IdempotencyConflictException()
    : super('The idempotency key was already used for different journal data.');
}

class LedgerPostingService {
  LedgerPostingService(
    this._database, {
    LedgerValidator validator = const LedgerValidator(),
  }) : _validator = validator;

  final AppDatabase _database;
  final LedgerValidator _validator;

  Future<JournalPostResult> post(JournalPostCommand command) {
    _validateCommand(command);

    return _database.transaction(() async {
      final existing = await (_database.select(_database.journalEntries)
            ..where(
              (entry) => entry.idempotencyKey.equals(command.idempotencyKey),
            ))
          .getSingleOrNull();

      if (existing != null) {
        return _resolveReplay(existing, command);
      }

      final accountIds = command.postings
          .map((posting) => posting.accountId)
          .toSet();
      final accounts = await (_database.select(_database.ledgerAccounts)
            ..where((account) => account.id.isIn(accountIds)))
          .get();
      final accountsById = <String, LedgerAccount>{
        for (final account in accounts) account.id: account,
      };

      for (final posting in command.postings) {
        final account = accountsById[posting.accountId];
        if (account == null) {
          throw LedgerPostingException(
            'Ledger account does not exist: ${posting.accountId}',
          );
        }
        if (!account.isActive) {
          throw LedgerPostingException(
            'Ledger account is inactive: ${posting.accountId}',
          );
        }
        if (account.currencyCode != posting.currencyCode) {
          throw LedgerPostingException(
            'Posting currency does not match account currency: '
            '${posting.accountId}',
          );
        }
      }

      await _database.into(_database.journalEntries).insert(
        JournalEntriesCompanion.insert(
          id: command.id,
          idempotencyKey: command.idempotencyKey,
          entryType: command.entryType,
          occurredAtUtcEpochMs: command.occurredAtUtcEpochMs,
          effectiveDateIso: command.effectiveDateIso,
          timezoneId: command.timezoneId,
          createdAtUtcEpochMs: command.createdAtUtcEpochMs,
          description: Value<String?>(command.description),
        ),
      );

      for (final posting in command.postings) {
        await _database.into(_database.postings).insert(
          PostingsCompanion.insert(
            id: posting.id,
            journalEntryId: command.id,
            accountId: posting.accountId,
            side: posting.side.name.toUpperCase(),
            amountMinor: posting.amountMinor,
            currencyCode: posting.currencyCode,
          ),
        );
      }

      await (_database.update(_database.journalEntries)
            ..where((entry) => entry.id.equals(command.id)))
          .write(const JournalEntriesCompanion(status: Value<String>('POSTED')));

      return JournalPostResult(
        journalEntryId: command.id,
        wasReplay: false,
      );
    });
  }

  void _validateCommand(JournalPostCommand command) {
    if (command.id.trim().isEmpty ||
        command.idempotencyKey.trim().isEmpty ||
        command.entryType.trim().isEmpty ||
        command.effectiveDateIso.trim().isEmpty ||
        command.timezoneId.trim().isEmpty) {
      throw const LedgerPostingException(
        'Journal identifiers, type, date, and timezone are required.',
      );
    }

    if (command.postings.any(
      (posting) =>
          posting.id.trim().isEmpty ||
          posting.accountId.trim().isEmpty ||
          posting.currencyCode.trim().isEmpty,
    )) {
      throw const LedgerPostingException(
        'Posting identifiers, account IDs, and currencies are required.',
      );
    }

    final postingIds = command.postings.map((posting) => posting.id).toSet();
    if (postingIds.length != command.postings.length) {
      throw const LedgerPostingException('Posting IDs must be unique.');
    }

    _validator.validate(
      command.postings
          .map(
            (posting) => PostingDraft(
              amountMinor: posting.amountMinor,
              currencyCode: posting.currencyCode,
              side: posting.side,
            ),
          )
          .toList(growable: false),
    );
  }

  Future<JournalPostResult> _resolveReplay(
    JournalEntry existing,
    JournalPostCommand command,
  ) async {
    final existingPostings = await (_database.select(_database.postings)
          ..where((posting) => posting.journalEntryId.equals(existing.id)))
        .get();

    final sameHeader =
        existing.entryType == command.entryType &&
        existing.occurredAtUtcEpochMs == command.occurredAtUtcEpochMs &&
        existing.effectiveDateIso == command.effectiveDateIso &&
        existing.timezoneId == command.timezoneId &&
        existing.createdAtUtcEpochMs == command.createdAtUtcEpochMs &&
        existing.description == command.description &&
        existing.status == 'POSTED';
    final expectedPostings = command.postings
        .map(_postingFingerprint)
        .toList()
      ..sort();
    final actualPostings = existingPostings
        .map(
          (posting) => _postingFingerprint(
            JournalPostingInput(
              id: posting.id,
              accountId: posting.accountId,
              side: posting.side == 'DEBIT'
                  ? PostingSide.debit
                  : PostingSide.credit,
              amountMinor: posting.amountMinor,
              currencyCode: posting.currencyCode,
            ),
          ),
        )
        .toList()
      ..sort();

    if (!sameHeader ||
        expectedPostings.length != actualPostings.length ||
        !_sameValues(expectedPostings, actualPostings)) {
      throw const IdempotencyConflictException();
    }

    return JournalPostResult(
      journalEntryId: existing.id,
      wasReplay: true,
    );
  }

  String _postingFingerprint(JournalPostingInput posting) {
    return '${posting.accountId}|'
        '${posting.side.name.toUpperCase()}|'
        '${posting.amountMinor}|'
        '${posting.currencyCode}';
  }

  bool _sameValues(List<String> first, List<String> second) {
    for (var index = 0; index < first.length; index++) {
      if (first[index] != second[index]) {
        return false;
      }
    }
    return true;
  }
}
