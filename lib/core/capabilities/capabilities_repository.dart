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
/// Temporary until B1 (#41): once `GET /api/me` returns abilities and
/// permissions, replace `probe` with a single call and delete this table.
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

/// Probed once per session (cached by the provider); signing out or a 401
/// flips the auth status, which recomputes this to [Capabilities.none].
/// `ref.invalidate` forces a re-probe.
final capabilitiesProvider = FutureProvider<Capabilities>((ref) async {
  final status = ref.watch(authControllerProvider);
  if (status != AuthStatus.signedIn) return Capabilities.none;
  return ref.read(capabilitiesRepositoryProvider).probe();
});

/// Synchronous view for the UI: [Capabilities.baseline] while probing.
final currentCapabilitiesProvider = Provider<Capabilities>((ref) {
  final status = ref.watch(authControllerProvider);
  if (status != AuthStatus.signedIn) return Capabilities.none;
  return ref.watch(capabilitiesProvider).value ?? Capabilities.baseline;
});
