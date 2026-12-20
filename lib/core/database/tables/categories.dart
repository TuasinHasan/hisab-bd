import 'package:drift/drift.dart';

class Categories extends Table {
  TextColumn get id => text()();

  TextColumn get nameBn => text().withLength(min: 1, max: 100)();

  TextColumn get nameEn => text().withLength(min: 1, max: 100)();

  TextColumn get categoryType => text()();

  TextColumn get parentId => text().nullable().references(Categories, #id)();

  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}
