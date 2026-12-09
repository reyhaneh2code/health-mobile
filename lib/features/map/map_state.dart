import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/capabilities/capabilities.dart';
import 'package:hdashboard/core/capabilities/capabilities_repository.dart';
import 'package:hdashboard/features/map/map_models.dart';
import 'package:hdashboard/features/map/map_repository.dart';

/// Hardware and ticket points are only requested from this zoom up, so a
/// country-wide view never asks for (and truncates at) 1000 points.
const detailMinZoom = 10;

/// Layers the signed-in user may switch on: units always (the map module is
/// the gate for the whole page), hardware and tickets only with their own
/// permission (the backend enforces the same on `/api/gis/*`).
final availableLayersProvider = Provider<List<MapLayerKind>>((ref) {
  final caps = ref.watch(currentCapabilitiesProvider);
  return [
    MapLayerKind.units,
    if (caps.can(Capability.hardware)) MapLayerKind.hardware,
    if (caps.canSeeTickets) MapLayerKind.tickets,
  ];
});

/// Layers currently switched on (units by default).
class EnabledLayers extends Notifier<Set<MapLayerKind>> {
  @override
  Set<MapLayerKind> build() => {MapLayerKind.units};

  void toggle(MapLayerKind kind, {required bool on}) {
    state = on ? {...state, kind} : ({...state}..remove(kind));
  }
}

final enabledLayersProvider =
    NotifierProvider<EnabledLayers, Set<MapLayerKind>>(EnabledLayers.new);

/// The map area last settled on by the user; `null` before the first fix.
class ViewportController extends Notifier<MapViewport?> {
  @override
  MapViewport? build() => null;

  // Notifier setters are the idiom here.
  // ignore: use_setters_to_change_properties
  void set(MapViewport v) => state = v;
}

final viewportProvider = NotifierProvider<ViewportController, MapViewport?>(
  ViewportController.new,
);

/// Whether [kind] should be fetched for [v] given the enabled layers.
bool layerActive(MapLayerKind kind, Set<MapLayerKind> enabled, MapViewport v) {
  if (!enabled.contains(kind)) return false;
  return kind == MapLayerKind.units || v.zoom >= detailMinZoom;
}
