import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/customer_repository.dart';
import '../data/database.dart';
import '../data/sync_engine.dart';

final repositoryProvider = Provider<CustomerRepository>(
  (ref) => throw UnimplementedError('Account repository must be provided'),
  dependencies: [],
);
final syncProvider = ChangeNotifierProvider<SyncEngine>(
  (ref) => throw UnimplementedError('Account sync must be provided'),
  dependencies: [],
);
final searchProvider = StateProvider<String>((ref) => '', dependencies: []);
final customersProvider = StreamProvider<List<LocalCustomer>>(
  (ref) =>
      ref.watch(repositoryProvider).watchCustomers(ref.watch(searchProvider)),
  dependencies: [repositoryProvider, searchProvider],
);
final pendingProvider = StreamProvider<int>(
  (ref) => ref.watch(repositoryProvider).watchPending(),
  dependencies: [repositoryProvider],
);
