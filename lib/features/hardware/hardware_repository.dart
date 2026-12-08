import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/paginated.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/features/hardware/hardware_models.dart';

/// Read-only access to `/api/hardware` (needs `manage_hardware`).
/// Hardware is never written from mobile (see docs/adr).
class HardwareRepository {
  HardwareRepository(this._client);

  final ApiClient _client;

  Future<Paginated<Hardware>> list({
    int page = 1,
    String? search,
    String? type,
    bool? shutdown,
    bool? mark,
  }) => _client.getPage(
    '/api/hardware',
    Hardware.fromJson,
    query: {
      'page': page,
      'per_page': 20,
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      'type': ?type,
      if (shutdown != null) 'shutdown': shutdown ? 1 : 0,
      if (mark != null) 'mark': mark ? 1 : 0,
    },
  );

  Future<HardwareStats> stats() =>
      _client.getOne('/api/hardware/stats', HardwareStats.fromJson);

  Future<Hardware> get(int id) =>
      _client.getOne('/api/hardware/$id', Hardware.fromJson);

  Future<Paginated<HardwareAudit>> audits(int id, {int page = 1}) =>
      _client.getPage(
        '/api/hardware/$id/audits',
        HardwareAudit.fromJson,
        query: {'page': page, 'per_page': 20},
      );
}

final hardwareRepositoryProvider = Provider<HardwareRepository>(
  (ref) => HardwareRepository(ref.watch(apiClientProvider)),
);
