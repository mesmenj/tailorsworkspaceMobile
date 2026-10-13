import 'package:supabase_flutter/supabase_flutter.dart';
import 'customer_repository.dart';
import 'database.dart';

abstract class RemoteGateway {
  Future<Json> ensureAtelier();
  Future<Json> push(OutboxData operation, int generation);
  Future<Json> pull(int cursor, int generation);
}

class SupabaseGateway implements RemoteGateway {
  SupabaseGateway(this.client);
  final SupabaseClient client;
  @override
  Future<Json> ensureAtelier() async =>
      Map<String, dynamic>.from(await client.rpc('ensure_atelier') as Map);
  @override
  Future<Json> push(OutboxData operation, int generation) async =>
      Map<String, dynamic>.from(
        await client.rpc(
              'push_customer',
              params: {
                'p_operation_id': operation.operationId,
                'p_customer_id': operation.customerId,
                'p_generation': generation,
                'p_base_revision': operation.baseRevision,
                'p_payload': operation.payloadMap,
              },
            )
            as Map,
      );
  @override
  Future<Json> pull(int cursor, int generation) async =>
      Map<String, dynamic>.from(
        await client.rpc(
              'pull_customers',
              params: {
                'p_cursor': cursor,
                'p_generation': generation,
                'p_limit': 100,
              },
            )
            as Map,
      );
}
