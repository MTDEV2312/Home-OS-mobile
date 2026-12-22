import 'dart:async';

import 'package:home_os_mobile/features/realtime/household_realtime_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase Realtime adapter backed by a single `postgres_changes` channel per household.
class SupabaseHouseholdRealtimeGateway implements HouseholdRealtimeGateway {
  const SupabaseHouseholdRealtimeGateway(this._client);

  final SupabaseClient _client;

  @override
  Stream<HouseholdRealtimeEvent> watchHousehold(String householdId) {
    RealtimeChannel? channel;
    late final StreamController<HouseholdRealtimeEvent> controller;

    void emit(String table) {
      if (controller.isClosed) return;
      controller.add(
        HouseholdRealtimeEvent(householdId: householdId, table: table),
      );
    }

    controller = StreamController<HouseholdRealtimeEvent>(
      onListen: () {
        final active = _client.channel('household:$householdId');
        channel = active;

        for (final table in householdScopedRealtimeTables) {
          active.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'household_id',
              value: householdId,
            ),
            callback: (_) => emit(table),
          );
        }

        for (final table in unscopedChildRealtimeTables) {
          active.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            callback: (_) => emit(table),
          );
        }

        active.subscribe();
      },
      onCancel: () {
        final active = channel;
        channel = null;
        if (active != null) {
          unawaited(_client.removeChannel(active));
        }
      },
    );

    return controller.stream;
  }
}
