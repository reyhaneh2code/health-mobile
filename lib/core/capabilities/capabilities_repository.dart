import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/capabilities/capabilities.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/features/auth/auth_controller.dart';

/// Module probes: a light `GET` per module. 2xx means allowed, `403` means
/// not allowed, anything else is undecided.
///
/// Fallback only, for a server that predates `GET /api/me` (404/405).
const probeEndpoints = <Capability, String>{
  Capability.ticketsRead: '/api/tickets',
  Capability.todos: '/api/todos',
  Capability.hardware: '/api/hardware',
  Capability.hr: '/api/hr/stats',
  Capability.map: '/api/gis/stats',
};

class CapabilitiesRepository {
  CapabilitiesRepository(this._client);

  final ApiClient _client;

  /// Reads the token abilities from `GET /api/me` (one request). Falls back
  /// to [probe] when the endpoint is missing or unreachable; a 401 is
  /// rethrown (the session handler signs out).
  Future<Capabilities> load() async {
    try {
      final body = await _client.get('/api/me');
      final raw = body is Map ? body['abilities'] : null;
      if (raw is! List) return await probe();
      return fromAbilities(raw.whereType<String>());
    } on ApiFailure catch (f) {
      if (f.kind == ApiFailureKind.unauthorized) rethrow;
      // No /api/me (old server), offline or 5xx: probe; undecided modules
      // stay visible and flagged partial.
      return probe();
    }
  }

  /// Maps token abilities to app capabilities. `tickets:write` is minted for
  /// `create_ticket` or `manage_unit_tickets`; the server still answers 403
  /// for an action the exact permission does not cover.
  static Capabilities fromAbilities(Iterable<String> abilities) {
    final a = abilities.toSet();
    return Capabilities({
      Capability.notifications,
      if (a.contains('tickets:read')) Capability.ticketsRead,
      if (a.contains('tickets:write')) ...{
        Capability.ticketsCreate,
        Capability.ticketsManage,
      },
      if (a.contains('todos:read')) Capability.todos,
      if (a.contains('hardware:read')) Capability.hardware,
      if (a.contains('hr:read')) Capability.hr,
      if (a.contains('gis:read')) Capability.map,
    });
  }

  Future<Capabilities> probe() async {
    final entries = await Future.wait(
      probeEndpoints.entries.map((e) async => (e.key, await _check(e.value))),
    );
    final granted = <Capability>{Capability.notifications};
    var partial = false;
    for (final (cap, result) in entries) {
      switch (result) {
        case _Probe.allowed:
          granted.add(cap);
        case _Probe.denied:
          break;
        case _Probe.unknown:
          // Offline or server error: show the module, the server decides.
          partial = true;
          granted.add(cap);
      }
    }
    // Ticket write permissions cannot be probed without writing. Inferred:
    // whoever may read tickets sees the write actions, a 403 at action time
    // is shown as a normal error. Replaced by real permissions with B1.
    if (granted.contains(Capability.ticketsRead)) {
      granted.addAll({Capability.ticketsCreate, Capability.ticketsManage});
    }
    return Capabilities(granted, isPartial: partial);
  }

  Future<_Probe> _check(String path) async {
    try {
      await _client.get(path, query: {'per_page': 1});
      return _Probe.allowed;
    } on ApiFailure catch (f) {
      return switch (f.kind) {
        ApiFailureKind.forbidden => _Probe.denied,
        _ => _Probe.unknown,
      };
    }
  }
}

enum _Probe { allowed, denied, unknown }

final capabilitiesRepositoryProvider = Provider<CapabilitiesRepository>(
  (ref) => CapabilitiesRepository(ref.watch(apiClientProvider)),
);

/// Loaded once per session (cached by the provider); signing out or a 401
/// flips the auth status, which recomputes this to [Capabilities.none].
/// `ref.invalidate` forces a reload.
final capabilitiesProvider = FutureProvider<Capabilities>((ref) async {
  final status = ref.watch(authControllerProvider);
  if (status != AuthStatus.signedIn) return Capabilities.none;
  return ref.read(capabilitiesRepositoryProvider).load();
});

/// Synchronous view for the UI: [Capabilities.baseline] while probing.
final currentCapabilitiesProvider = Provider<Capabilities>((ref) {
  final status = ref.watch(authControllerProvider);
  if (status != AuthStatus.signedIn) return Capabilities.none;
  return ref.watch(capabilitiesProvider).value ?? Capabilities.baseline;
});
