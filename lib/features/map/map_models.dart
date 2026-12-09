import 'package:latlong2/latlong.dart';

/// Which kind of point a GeoJSON feature is.
enum MapLayerKind { units, hardware, tickets }

/// One point of a `/api/gis/*` GeoJSON FeatureCollection.
///
/// Only aggregate / asset data is kept: person fields that the hardware
/// endpoint returns are intentionally dropped.
class GeoPoint {
  const GeoPoint({
    required this.kind,
    required this.position,
    required this.title,
    this.id,
    this.subtitle,
    this.details = const {},
  });

  final MapLayerKind kind;
  final LatLng position;
  final int? id;
  final String title;
  final String? subtitle;

  /// Label → value rows shown in the detail sheet.
  final Map<String, String> details;
}

/// A server-side cluster (low zoom): [count] units around [position].
class GeoCluster {
  const GeoCluster({required this.position, required this.count});

  final LatLng position;
  final int count;
}

String? _s(Object? v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

LatLng? _coords(Object? geometry) {
  if (geometry is! Map) return null;
  final c = geometry['coordinates'];
  if (c is! List || c.length < 2) return null;
  final lng = c[0];
  final lat = c[1];
  if (lng is! num || lat is! num) return null;
  if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
  return LatLng(lat.toDouble(), lng.toDouble());
}

List<Map<String, dynamic>> _features(Object? body) {
  if (body is! Map) return const [];
  final f = body['features'];
  if (f is! List) return const [];
  return [
    for (final e in f)
      if (e is Map<String, dynamic>) e,
  ];
}

/// Parses `/api/gis/units`.
List<GeoPoint> parseUnits(Object? body) {
  final out = <GeoPoint>[];
  for (final f in _features(body)) {
    final pos = _coords(f['geometry']);
    if (pos == null) continue;
    final p = (f['properties'] as Map?)?.cast<String, dynamic>() ?? const {};
    out.add(
      GeoPoint(
        kind: MapLayerKind.units,
        position: pos,
        id: (p['id'] as num?)?.toInt(),
        title: _s(p['name']) ?? 'واحد',
      ),
    );
  }
  return out;
}

/// Parses `/api/gis/hardware` (asset data only, never the owner).
List<GeoPoint> parseHardware(Object? body) {
  final out = <GeoPoint>[];
  for (final f in _features(body)) {
    final pos = _coords(f['geometry']);
    if (pos == null) continue;
    final p = (f['properties'] as Map?)?.cast<String, dynamic>() ?? const {};
    final unit = (p['unit'] as Map?)?['name'];
    out.add(
      GeoPoint(
        kind: MapLayerKind.hardware,
        position: pos,
        id: (p['id'] as num?)?.toInt(),
        title: _s(p['pc_name']) ?? 'سخت‌افزار',
        subtitle: _s(unit),
        details: {
          if (_s(p['type']) != null) 'نوع': _s(p['type'])!,
          if (_s(p['os']) != null) 'سیستم‌عامل': _s(p['os'])!,
          if (p['shutdown'] == true) 'وضعیت': 'خاموش',
        },
      ),
    );
  }
  return out;
}

/// Parses `/api/gis/tickets`.
List<GeoPoint> parseTickets(Object? body) {
  final out = <GeoPoint>[];
  for (final f in _features(body)) {
    final pos = _coords(f['geometry']);
    if (pos == null) continue;
    final p = (f['properties'] as Map?)?.cast<String, dynamic>() ?? const {};
    final unit = p['unit'];
    out.add(
      GeoPoint(
        kind: MapLayerKind.tickets,
        position: pos,
        id: ((p['id'] ?? f['id']) as num?)?.toInt(),
        title: _s(p['title']) ?? _s(p['subject']) ?? 'تیکت',
        subtitle: unit is Map ? _s(unit['name']) : _s(p['unit_name']),
        details: {
          if (_s(p['status']) != null) 'وضعیت': _s(p['status'])!,
          if (_s(p['priority']) != null) 'اولویت': _s(p['priority'])!,
        },
      ),
    );
  }
  return out;
}

/// Parses `/api/gis/clusters`.
List<GeoCluster> parseClusters(Object? body) {
  final out = <GeoCluster>[];
  for (final f in _features(body)) {
    final pos = _coords(f['geometry']);
    if (pos == null) continue;
    final p = (f['properties'] as Map?)?.cast<String, dynamic>() ?? const {};
    final count = (p['count'] as num?)?.toInt() ?? 0;
    if (count > 0) out.add(GeoCluster(position: pos, count: count));
  }
  return out;
}
