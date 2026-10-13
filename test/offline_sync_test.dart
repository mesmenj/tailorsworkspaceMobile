import 'dart:async';
import 'dart:io';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tailor_workspace/data/customer_repository.dart';
import 'package:tailor_workspace/data/database.dart';
import 'package:tailor_workspace/data/remote_gateway.dart';
import 'package:tailor_workspace/data/sync_engine.dart';

class FakeRemote implements RemoteGateway {
  final rows = <String, Json>{};
  final receipts = <String, Json>{};
  bool unavailable = false, loseAck = false;
  Completer<void>? gate;
  int pushes = 0;
  @override
  Future<Json> ensureAtelier() async {
    if (unavailable) throw Exception('offline');
    return {'id': 'atelier-a', 'generation': 1};
  }

  @override
  Future<Json> push(OutboxData op, int generation) async {
    await gate?.future;
    pushes++;
    if (receipts.containsKey(op.operationId)) {
      return {...receipts[op.operationId]!, 'status': 'already_applied'};
    }
    final old = rows[op.customerId];
    if ((old?['revision'] ?? 0) != op.baseRevision) {
      return {'status': 'conflict', 'server': old};
    }
    final server = <String, dynamic>{
      ...op.payloadMap,
      'id': op.customerId,
      'revision': (old?['revision'] ?? 0) + 1,
    };
    rows[op.customerId] = server;
    final response = <String, dynamic>{'status': 'applied', 'server': server};
    receipts[op.operationId] = response;
    if (loseAck) {
      loseAck = false;
      throw Exception('lost response');
    }
    return response;
  }

  @override
  Future<Json> pull(int cursor, int generation) async => {
    'status': 'ok',
    'changes': rows.values.toList(),
    'cursor': receipts.length,
    'has_more': false,
  };
}

void main() {
  // Multiple executors are intentional: this suite verifies isolated accounts.
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);
  tearDownAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false);
  late AppDatabase db;
  late CustomerRepository repo;
  late FakeRemote remote;
  late SyncEngine engine;
  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = CustomerRepository(db);
    remote = FakeRemote();
    engine = SyncEngine(repo, remote);
  });
  tearDown(() async {
    await engine.stop();
    engine.dispose();
    await db.close();
  });
  Future<void> create({String? id, String notes = 'Local'}) => repo.save(
    id: id,
    nom: 'Mbarga',
    prenom: 'Aline',
    telephone: '+237690123456',
    notes: notes,
  );
  test(
    'Sauvegarde client et outbox atomique, validation sans ligne partielle',
    () async {
      await expectLater(
        repo.save(nom: '', prenom: 'Aline', telephone: '123'),
        throwsFormatException,
      );
      expect(await repo.pending(), isEmpty);
      expect(await db.select(db.localCustomers).get(), isEmpty);
      await create();
      expect((await repo.pending()).length, 1);
      expect((await db.select(db.localCustomers).get()).length, 1);
    },
  );
  test('Hors ligne conserve données et reprise synchronise', () async {
    remote.unavailable = true;
    await create();
    await engine.sync();
    expect((await repo.pending()).length, 1);
    expect(engine.error, isNotNull);
    remote.unavailable = false;
    await engine.sync();
    expect(await repo.pending(), isEmpty);
    expect(remote.rows.length, 1);
  });
  test(
    'Réponse perdue : replay même operation, pas de doublon ni nouvelle revision',
    () async {
      await create();
      remote.loseAck = true;
      await engine.sync();
      expect((await repo.pending()).length, 1);
      await engine.sync();
      expect(await repo.pending(), isEmpty);
      expect(remote.rows.values.single['revision'], 1);
      expect(remote.receipts.length, 1);
    },
  );
  test(
    'Deux éditions locales avant envoi sont rebasées dans leur ordre',
    () async {
      await create();
      final id = (await repo.pending()).single.customerId;
      await create(id: id, notes: 'Dernier brouillon');
      await engine.sync();
      expect(await repo.pending(), isEmpty);
      expect(remote.rows[id]!['notes'], 'Dernier brouillon');
      expect(remote.rows[id]!['revision'], 2);
    },
  );
  test('Édition pendant envoi ne disparaît pas sous ack ancien', () async {
    await create();
    final id = (await repo.pending()).single.customerId;
    remote.gate = Completer<void>();
    final syncing = engine.sync();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await create(id: id, notes: 'Saisie pendant envoi');
    remote.gate!.complete();
    await syncing;
    expect((await repo.customer(id))!.notes, 'Saisie pendant envoi');
    expect(remote.rows[id]!['notes'], 'Saisie pendant envoi');
    expect(await repo.pending(), isEmpty);
  });
  test(
    'Conflit garde local et serveur, choix local crée une nouvelle operation',
    () async {
      await create();
      await engine.sync();
      final id = remote.rows.keys.single;
      await create(id: id, notes: 'Mon brouillon');
      remote.rows[id] = {
        ...remote.rows[id]!,
        'revision': 2,
        'notes': 'Autre appareil',
      };
      await engine.sync();
      final local = await repo.customer(id);
      expect(local!.notes, 'Mon brouillon');
      expect(local.serverShadow, contains('Autre appareil'));
      expect((await repo.pending()).length, 1);
      await repo.resolve(id, keepLocal: true);
      await engine.sync();
      expect(remote.rows[id]!['notes'], 'Mon brouillon');
      expect(remote.rows[id]!['revision'], 3);
      expect(await repo.pending(), isEmpty);
    },
  );
  test(
    'Pull ne remplace pas brouillon, résolution serveur sans rejeu local',
    () async {
      await create();
      await engine.sync();
      final id = remote.rows.keys.single;
      await create(id: id, notes: 'Mon brouillon');
      await repo.applyPull([
        {...remote.rows[id]!, 'revision': 2, 'notes': 'Autre version'},
      ], 2);
      expect((await repo.customer(id))!.notes, 'Mon brouillon');
      await repo.resolve(id, keepLocal: false);
      expect((await repo.customer(id))!.notes, 'Autre version');
      expect(await repo.pending(), isEmpty);
      expect(await repo.meta('cursor'), '2');
    },
  );
  test(
    'Ancien événement de pull ne fait pas régresser une revision acquittée',
    () async {
      await create();
      await engine.sync();
      final id = remote.rows.keys.single;
      await create(id: id, notes: 'Revision récente');
      await engine.sync();
      await repo.applyPull([
        {...remote.rows[id]!, 'revision': 1, 'notes': 'Ancien événement'},
      ], 10);
      expect((await repo.customer(id))!.notes, 'Revision récente');
      expect((await repo.customer(id))!.revision, 2);
    },
  );
  test('Base locale distincte pour chaque compte', () async {
    final other = AppDatabase.forTesting(NativeDatabase.memory());
    await create();
    expect(await other.select(other.localCustomers).get(), isEmpty);
    await other.close();
  });
  test(
    'Redémarrage sur fichier SQLite retrouve client ET opération en attente',
    () async {
      final dir = await Directory.systemTemp.createTemp('tailor-restart');
      final file = File('${dir.path}/account.sqlite');
      var persistent = AppDatabase.forTesting(NativeDatabase(file));
      var r = CustomerRepository(persistent);
      await r.save(
        nom: 'Test',
        prenom: 'Redémarrage',
        telephone: '+237690123456',
      );
      await persistent.close();
      persistent = AppDatabase.forTesting(NativeDatabase(file));
      r = CustomerRepository(persistent);
      expect((await r.pending()).length, 1);
      expect(
        (await persistent.select(persistent.localCustomers).get())
            .single
            .prenom,
        'Redémarrage',
      );
      await persistent.close();
      await dir.delete(recursive: true);
    },
  );
  test('Appels sync concurrents partagent une exécution', () async {
    await create();
    await Future.wait([engine.sync(), engine.sync(), engine.sync()]);
    expect(remote.pushes, 1);
    expect(await repo.pending(), isEmpty);
  });
}
