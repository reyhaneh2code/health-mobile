import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/features/map/map_models.dart';

/// The visible map area, rounded so that tiny pans reuse the same request.
@immutable
class MapViewport {
  const MapViewport({
    required this.minLat,
    required this.minLng,
    required this.maxLat,
    required this.maxLng,
    required this.zoom,
  });

  /// Builds a viewport, rounding the box outward to 2 decimals (~1 km).
  factory MapViewport.rounded({
    required double minLat,
    required double minLng,
    required double maxLat,
    required double maxLng,
    required double zoom,
  }) {
    double down(double v) => (v * 100).floorToDouble() / 100;
    double up(double v) => (v * 100).ceilToDouble() / 100;
    return MapViewport(
      minLat: down(minLat).clamp(-90, 90),
      minLng: down(minLng).clamp(-180, 180),
      maxLat: up(maxLat).clamp(-90, 90),
      maxLng: up(maxLng).clamp(-180, 180),
      zoom: zoom.round().clamp(0, 22),
    );
  }

  final double minLat;
  final double minLng;
  final double maxLat;
  final double maxLng;
  final int zoom;

  /// Backend format `minLng,minLat,maxLng,maxLat`.
  String get bbox => '$minLng,$minLat,$maxLng,$maxLat';

  @override
  bool operator ==(Object other) =>
      other is MapViewport && other.bbox == bbox && other.zoom == zoom;

  @override
  int get hashCode => Object.hash(bbox, zoom);
}

/// Read-only GIS API (`gis:read`); aggregates and asset locations only.
class MapRepository {
  MapRepository(this._client);

  final ApiClient _client;

  Future<List<GeoPoint>> units(MapViewport v) async =>
      parseUnits(await _get('/api/gis/units', v));

  Future<List<GeoCluster>> clusters(MapViewport v) async =>
      parseClusters(await _get('/api/gis/clusters', v, withZoom: true));

  Future<List<GeoPoint>> hardware(MapViewport v) async =>
      parseHardware(await _get('/api/gis/hardware', v));

  Future<List<GeoPoint>> tickets(MapViewport v) async =>
      parseTickets(await _get('/api/gis/tickets', v));

  Future<Object?> _get(String path, MapViewport v, {bool withZoom = false}) =>
      _client.get(
        path,
        query: {'bbox': v.bbox, if (withZoom) 'zoom': v.zoom},
      );
}

final mapRepositoryProvider = Provider<MapRepository>(
  (ref) => MapRepository(ref.watch(apiClientProvider)),
);

/// From this zoom up, individual units are shown instead of clusters.
const clusterMaxZoom = 11;

// Riverpod 3 family types are not nameable; the inference is obvious here.
// ignore_for_file: specify_nonobvious_property_types

final unitsLayerProvider = FutureProvider.autoDispose
    .family<List<GeoPoint>, MapViewport>(
      (ref, v) => ref.watch(mapRepositoryProvider).units(v),
    );

final clustersLayerProvider = FutureProvider.autoDispose
    .family<List<GeoCluster>, MapViewport>(
      (ref, v) => ref.watch(mapRepositoryProvider).clusters(v),
    );

final hardwareLayerProvider = FutureProvider.autoDispose
    .family<List<GeoPoint>, MapViewport>(
      (ref, v) => ref.watch(mapRepositoryProvider).hardware(v),
    );

final ticketsLayerProvider = FutureProvider.autoDispose
    .family<List<GeoPoint>, MapViewport>(
      (ref, v) => ref.watch(mapRepositoryProvider).tickets(v),
    );
