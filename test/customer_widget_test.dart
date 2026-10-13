import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tailor_workspace/app/providers.dart';
import 'package:tailor_workspace/data/customer_repository.dart';
import 'package:tailor_workspace/data/database.dart';
import 'package:tailor_workspace/data/sync_engine.dart';
import 'package:tailor_workspace/ui/customer_screen.dart';
import 'offline_sync_test.dart' show FakeRemote;

void main() {
  testWidgets('Créer un client depuis écran vide et le retrouver sans réseau', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = CustomerRepository(db);
    final engine = SyncEngine(repo, FakeRemote())..paused = true;
    await tester.runAsync(() async {
      await db.customSelect('SELECT 1').get();
    });
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: tailorTheme(),
          home: ProviderScope(
            overrides: [
              repositoryProvider.overrideWithValue(repo),
              syncProvider.overrideWith((ref) => engine),
              searchProvider.overrideWith((ref) => ''),
            ],
            child: const CustomerScreen(),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );
    await tester.tap(find.text('Ajouter un client'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('client-prenom')), 'Aline');
    await tester.enterText(find.byKey(const Key('client-nom')), 'Mbarga');
    await tester.enterText(
      find.byKey(const Key('client-phone')),
      '+237690123456',
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('save-client')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('client-form-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.byKey(const Key('save-client')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aline Mbarga'), findsOneWidget);
    expect((await tester.runAsync(repo.pending))!.length, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
