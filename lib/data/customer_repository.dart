import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'database.dart';

typedef Json = Map<String, dynamic>;

class CustomerRepository {
  CustomerRepository(this.db);
  final AppDatabase db;
  static const uuid = Uuid();

  Stream<List<LocalCustomer>> watchCustomers(String search) {
    final query = db.select(db.localCustomers)
      ..where((c) => c.deleted.equals(false));
    if (search.trim().isNotEmpty) {
      final term = '%${search.replaceAll('%', '').replaceAll('_', '').trim()}%';
      query.where(
        (c) =>
            c.nom.like(term) |
            c.prenom.like(term) |
            c.telephone.like(term) |
            c.email.like(term),
      );
    }
    query.orderBy([
      (c) => OrderingTerm.asc(c.nom),
      (c) => OrderingTerm.asc(c.prenom),
    ]);
    return query.watch();
  }

  Stream<int> watchPending() {
    final count = db.outbox.sequence.count();
    final query = db.selectOnly(db.outbox)..addColumns([count]);
    return query.watchSingle().map((row) => row.read(count) ?? 0);
  }

  Future<OutboxData?> nextReady() async {
    final query =
        db.select(db.outbox).join([
            innerJoin(
              db.localCustomers,
              db.localCustomers.id.equalsExp(db.outbox.customerId),
            ),
          ])
          ..where(
            db.localCustomers.serverShadow.isNull() &
                db.localCustomers.syncError.isNull(),
          )
          ..orderBy([OrderingTerm.asc(db.outbox.sequence)])
          ..limit(1);
    return (await query.getSingleOrNull())?.readTable(db.outbox);
  }

  Future<List<OutboxData>> pending() => (db.select(
    db.outbox,
  )..orderBy([(o) => OrderingTerm.asc(o.sequence)])).get();
  Future<LocalCustomer?> customer(String id) => (db.select(
    db.localCustomers,
  )..where((c) => c.id.equals(id))).getSingleOrNull();
  Future<String?> meta(String key) async => (await (db.select(
    db.syncMetadata,
  )..where((m) => m.key.equals(key))).getSingleOrNull())?.value;
  Future<void> setMeta(String key, String value) => db
      .into(db.syncMetadata)
      .insertOnConflictUpdate(
        SyncMetadataCompanion.insert(key: key, value: value),
      );

  Future<void> save({
    String? id,
    required String nom,
    required String prenom,
    required String telephone,
    String email = '',
    String notes = '',
    bool deleted = false,
  }) async {
    final payload = <String, dynamic>{
      'nom': nom.trim(),
      'prenom': prenom.trim(),
      'telephone': telephone.replaceAll(' ', ''),
      'email': email.trim(),
      'notes': notes,
      'deleted': deleted,
    };
    if (payload['nom'].isEmpty ||
        payload['prenom'].isEmpty ||
        !RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(payload['telephone'])) {
      throw const FormatException(
        'Nom, prénom et téléphone international requis.',
      );
    }
    if (nom.trim().length > 100 ||
        prenom.trim().length > 100 ||
        email.length > 254 ||
        notes.length > 4000 ||
        (email.isNotEmpty &&
            !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email.trim()))) {
      throw const FormatException('Vérifiez les champs du client.');
    }
    final customerId = id ?? uuid.v4();
    await db.transaction(() async {
      final existing = await customer(customerId);
      if (existing?.serverShadow != null) {
        throw const FormatException(
          'Résolvez le conflit avant de modifier ce client.',
        );
      }
      if (existing?.syncError == 'validation_error') {
        await (db.delete(
          db.outbox,
        )..where((o) => o.customerId.equals(customerId))).go();
      } else if (existing?.syncError != null) {
        throw const FormatException(
          'Cette modification nécessite une vérification avant reprise.',
        );
      }
      await db
          .into(db.localCustomers)
          .insertOnConflictUpdate(
            LocalCustomersCompanion.insert(
              id: customerId,
              nom: payload['nom'],
              prenom: payload['prenom'],
              telephone: payload['telephone'],
              email: Value(payload['email']),
              notes: Value(notes),
              deleted: Value(deleted),
              revision: Value(existing?.revision ?? 0),
              syncError: const Value(null),
            ),
          );
      // Immutable operations: an in-flight payload must never change under its ID.
      await db
          .into(db.outbox)
          .insert(
            OutboxCompanion.insert(
              operationId: uuid.v4(),
              customerId: customerId,
              baseRevision: existing?.revision ?? 0,
              payload: jsonEncode(payload),
            ),
          );
    });
  }

  Future<void> acknowledge(OutboxData operation, Json server) =>
      db.transaction(() async {
        await (db.delete(
          db.outbox,
        )..where((o) => o.operationId.equals(operation.operationId))).go();
        final next =
            await (db.select(db.outbox)
                  ..where((o) => o.customerId.equals(operation.customerId))
                  ..orderBy([(o) => OrderingTerm.asc(o.sequence)]))
                .get();
        final revision = (server['revision'] as num).toInt();
        for (var i = 0; i < next.length; i++) {
          await (db.update(db.outbox)
                ..where((o) => o.sequence.equals(next[i].sequence)))
              .write(OutboxCompanion(baseRevision: Value(revision + i)));
        }
        if (next.isEmpty) {
          await _putServer(server);
        } else {
          await (db.update(
            db.localCustomers,
          )..where((c) => c.id.equals(operation.customerId))).write(
            LocalCustomersCompanion(
              revision: Value(revision),
              syncError: const Value(null),
            ),
          );
        }
      });

  Future<void> reject(OutboxData operation, Json response) =>
      (db.update(
        db.localCustomers,
      )..where((c) => c.id.equals(operation.customerId))).write(
        LocalCustomersCompanion(
          serverShadow: response['status'] == 'conflict'
              ? Value(jsonEncode(response['server']))
              : const Value.absent(),
          syncError: Value(response['status'] as String),
        ),
      );

  Future<void> applyPull(
    List<Json> rows,
    int cursor,
  ) => db.transaction(() async {
    for (final row in rows) {
      final id = row['id'] as String;
      final local = await customer(id);
      final queue = await (db.select(
        db.outbox,
      )..where((o) => o.customerId.equals(id))).get();
      if (queue.isEmpty) {
        // Do not overwrite an unresolved conflict simply because queue changed.
        if (local?.serverShadow == null &&
            (local == null ||
                (row['revision'] as num).toInt() >= local.revision)) {
          await _putServer(row);
        }
      } else if (local != null &&
          (row['revision'] as num).toInt() > local.revision) {
        await (db.update(
          db.localCustomers,
        )..where((c) => c.id.equals(id))).write(
          LocalCustomersCompanion(
            serverShadow: Value(jsonEncode(row)),
            syncError: const Value('conflict'),
          ),
        );
      }
    }
    await setMeta('cursor', '$cursor');
  });

  Future<void> resolve(
    String id, {
    required bool keepLocal,
  }) => db.transaction(() async {
    final local = await customer(id);
    if (local?.serverShadow == null) return;
    final server = jsonDecode(local!.serverShadow!) as Json?;
    if (server == null) {
      throw const FormatException(
        'Le client distant manque : vérification nécessaire.',
      );
    }
    await (db.delete(db.outbox)..where((o) => o.customerId.equals(id))).go();
    if (!keepLocal) {
      await _putServer(server);
    } else {
      final revision = (server['revision'] as num).toInt();
      await (db.update(db.localCustomers)..where((c) => c.id.equals(id))).write(
        LocalCustomersCompanion(
          revision: Value(revision),
          serverShadow: const Value(null),
          syncError: const Value(null),
        ),
      );
      await db
          .into(db.outbox)
          .insert(
            OutboxCompanion.insert(
              operationId: uuid.v4(),
              customerId: id,
              baseRevision: revision,
              payload: jsonEncode({
                'nom': local.nom,
                'prenom': local.prenom,
                'telephone': local.telephone,
                'email': local.email,
                'notes': local.notes,
                'deleted': local.deleted,
              }),
            ),
          );
    }
  });

  Future<void> _putServer(Json row) => db
      .into(db.localCustomers)
      .insertOnConflictUpdate(
        LocalCustomersCompanion.insert(
          id: row['id'],
          nom: row['nom'],
          prenom: row['prenom'],
          telephone: row['telephone'],
          email: Value(row['email'] ?? ''),
          notes: Value(row['notes'] ?? ''),
          revision: Value((row['revision'] as num).toInt()),
          deleted: Value(row['deleted'] ?? false),
          serverShadow: const Value(null),
          syncError: const Value(null),
        ),
      );
}
