import 'package:drift/drift.dart';

class OutboxMutations extends Table {
  TextColumn get eventId => text()();

  TextColumn get deviceId => text()();

  IntColumn get sequence => integer()();

  TextColumn get payload => text()();

  TextColumn get status => text().withDefault(const Constant('PENDING'))();

  IntColumn get retryCount => integer().withDefault(const Constant(0))();

  IntColumn get createdAtUtcEpochMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{eventId};

  @override
  List<Set<Column<Object>>> get uniqueKeys => <Set<Column<Object>>>[
    <Column<Object>>{deviceId, sequence},
  ];
}
