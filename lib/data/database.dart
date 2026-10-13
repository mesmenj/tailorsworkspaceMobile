import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

extension OutboxPayload on OutboxData {
  Map<String, dynamic> get payloadMap =>
      jsonDecode(payload) as Map<String, dynamic>;
}

class LocalCustomers extends Table {
  TextColumn get id => text()();
  TextColumn get nom => text()();
  TextColumn get prenom => text()();
  TextColumn get telephone => text()();
  TextColumn get email => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get revision => integer().withDefault(const Constant(0))();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  TextColumn get serverShadow => text().nullable()();
  TextColumn get syncError => text().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

class Outbox extends Table {
  IntColumn get sequence => integer().autoIncrement()();
  TextColumn get operationId => text().unique()();
  TextColumn get customerId => text()();
  IntColumn get baseRevision => integer()();
  TextColumn get payload => text()();
}

class SyncMetadata extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [LocalCustomers, Outbox, SyncMetadata])
class AppDatabase extends _$AppDatabase {
  AppDatabase(String accountId)
    : super(
        driftDatabase(
          name: 'tailor_${accountId.replaceAll('-', '_')}',
          web: DriftWebOptions(
            sqlite3Wasm: Uri.parse('sqlite3.wasm'),
            driftWorker: Uri.parse('drift_worker.js'),
          ),
        ),
      );
  AppDatabase.forTesting(super.executor);
  @override
  int get schemaVersion => 1;
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement(
        'CREATE INDEX customer_names ON local_customers(deleted, nom, prenom)',
      );
      await customStatement(
        'CREATE INDEX outbox_customer ON outbox(customer_id, sequence)',
      );
    },
  );
}
