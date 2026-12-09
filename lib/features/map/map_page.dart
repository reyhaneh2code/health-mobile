import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/i18n/digits.dart';
import 'package:hdashboard/features/map/map_models.dart';
import 'package:hdashboard/features/map/map_repository.dart';
import 'package:hdashboard/features/map/map_state.dart';
import 'package:hdashboard/features/map/tile_config.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// Iran-wide starting view.
const _initialCenter = LatLng(32.4, 53.7);
const _initialZoom = 5.0;

String _layerLabel(MapLayerKind k) => switch (k) {
  MapLayerKind.units => 'واحدها',
  MapLayerKind.hardware => 'سخت‌افزار',
  MapLayerKind.tickets => 'تیکت‌ها',
};

Color _layerColor(MapLayerKind k) => switch (k) {
  MapLayerKind.units => const Color(0xFF0E7C66),
  MapLayerKind.hardware => const Color(0xFF1565C0),
  MapLayerKind.tickets => const Color(0xFFE65100),
};

IconData _layerIcon(MapLayerKind k) => switch (k) {
  MapLayerKind.units => Icons.local_hospital,
  MapLayerKind.hardware => Icons.computer,
  MapLayerKind.tickets => Icons.confirmation_number,
};

/// Read-only map of units (clustered when zoomed out) with optional
/// hardware and ticket layers. Aggregates only; no disease data is written.
class MapPage extends ConsumerStatefulWidget {
  const MapPage({super.key});

  @override
  ConsumerState<MapPage> createState() => _MapPageState();
}

class _MapPageState extends ConsumerState<MapPage> {
  final _controller = MapController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _syncViewport() {
    final cam = _controller.camera;
    final b = cam.visibleBounds;
    ref
        .read(viewportProvider.notifier)
        .set(
          MapViewport.rounded(
            minLat: b.south,
            minLng: b.west,
            maxLat: b.north,
            maxLng: b.east,
            zoom: cam.zoom,
          ),
        );
  }

  void _onMove() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) _syncViewport();
    });
  }

  Future<void> _editTiles() async {
    final current = ref.read(tileUrlProvider).value ?? '';
    final text = TextEditingController(text: current);
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _TileDialog(controller: text),
    );
    text.dispose();
    if (saved ?? false) ref.invalidate(tileUrlProvider);
  }

  @override
  Widget build(BuildContext context) {
    final tiles = ref.watch(tileUrlProvider);
    final enabled = ref.watch(enabledLayersProvider);
    final available = ref.watch(availableLayersProvider);
    final viewport = ref.watch(viewportProvider);
    final template = tiles.value ?? ref.watch(defaultTileUrlProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('نقشه'),
        actions: [
          IconButton(
            tooltip: 'آدرس کاشی نقشه',
            icon: const Icon(Icons.settings_outlined),
            onPressed: _editTiles,
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _controller,
            options: MapOptions(
              initialCenter: _initialCenter,
              initialZoom: _initialZoom,
              minZoom: 3,
              maxZoom: 18,
              onMapReady: _syncViewport,
              onPositionChanged: (_, _) => _onMove(),
            ),
            children: [
              TileLayer(
                urlTemplate: template,
                userAgentPackageName: 'ir.abharhealth.hdashboard',
              ),
              if (viewport != null) ..._layers(viewport, enabled),
              if (template == osmTileTemplate)
                SimpleAttributionLayer(
                  builder: (_) => const Text('© OpenStreetMap'),
                ),
            ],
          ),
          PositionedDirectional(
            top: 8,
            start: 8,
            end: 8,
            child: _LayerBar(available: available, enabled: enabled),
          ),
          if (viewport != null &&
              enabled.any((k) => k != MapLayerKind.units) &&
              viewport.zoom < detailMinZoom)
            const PositionedDirectional(
              bottom: 24,
              start: 16,
              end: 16,
              child: Card(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'برای دیدن سخت‌افزار و تیکت‌ها بیشتر بزرگ‌نمایی کنید.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _layers(MapViewport v, Set<MapLayerKind> enabled) {
    final widgets = <Widget>[];
    if (layerActive(MapLayerKind.units, enabled, v)) {
      if (v.zoom <= clusterMaxZoom) {
        final data = ref.watch(clustersLayerProvider(v)).value;
        if (data != null) widgets.add(_clusterLayer(data));
      } else {
        final data = ref.watch(unitsLayerProvider(v)).value;
        if (data != null) widgets.add(_pointLayer(data));
      }
    }
    if (layerActive(MapLayerKind.hardware, enabled, v)) {
      final data = ref.watch(hardwareLayerProvider(v)).value;
      if (data != null) widgets.add(_pointLayer(data));
    }
    if (layerActive(MapLayerKind.tickets, enabled, v)) {
      final data = ref.watch(ticketsLayerProvider(v)).value;
      if (data != null) widgets.add(_pointLayer(data));
    }
    return widgets;
  }

  Widget _clusterLayer(List<GeoCluster> clusters) => MarkerLayer(
    markers: [
      for (final c in clusters)
        Marker(
          point: c.position,
          width: 44,
          height: 44,
          child: GestureDetector(
            onTap: () => _controller.move(
              c.position,
              (_controller.camera.zoom + 2).clamp(3, 18),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _layerColor(MapLayerKind.units).withValues(alpha: 0.85),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  Digits.toPersian(c.count),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _pointLayer(List<GeoPoint> points) => MarkerLayer(
    markers: [
      for (final p in points)
        Marker(
          point: p.position,
          width: 36,
          height: 36,
          child: GestureDetector(
            onTap: () => unawaited(_showDetail(p)),
            child: Icon(_layerIcon(p.kind), color: _layerColor(p.kind)),
          ),
        ),
    ],
  );

  Future<void> _showDetail(GeoPoint p) => showModalBottomSheet<void>(
    context: context,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(p.title, style: Theme.of(context).textTheme.titleMedium),
            if (p.subtitle != null) Text(p.subtitle!),
            for (final e in p.details.entries) Text('${e.key}: ${e.value}'),
          ],
        ),
      ),
    ),
  );
}

class _LayerBar extends ConsumerWidget {
  const _LayerBar({required this.available, required this.enabled});

  final List<MapLayerKind> available;
  final Set<MapLayerKind> enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Wrap(
          spacing: 8,
          children: [
            for (final k in available)
              FilterChip(
                label: Text(_layerLabel(k)),
                avatar: Icon(_layerIcon(k), size: 18, color: _layerColor(k)),
                selected: enabled.contains(k),
                onSelected: (on) =>
                    ref.read(enabledLayersProvider.notifier).toggle(k, on: on),
              ),
          ],
        ),
      ),
    );
  }
}

class _TileDialog extends ConsumerStatefulWidget {
  const _TileDialog({required this.controller});

  final TextEditingController controller;

  @override
  ConsumerState<_TileDialog> createState() => _TileDialogState();
}

class _TileDialogState extends ConsumerState<_TileDialog> {
  String? _error;

  Future<void> _save() async {
    final ok = await ref
        .read(tileUrlProvider.notifier)
        .change(widget.controller.text);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(
        () => _error = 'آدرس معتبر نیست. باید {z}، {x} و {y} داشته باشد.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('سرور کاشی نقشه'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'در شبکه داخلی آدرس سرور کاشی را وارد کنید. '
            'خالی بگذارید تا مقدار پیش‌فرض برگردد.',
          ),
          const SizedBox(height: 8),
          TextField(
            controller: widget.controller,
            textDirection: TextDirection.ltr,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              hintText: 'https://tiles.example.ir/{z}/{x}/{y}.png',
              errorText: _error,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('انصراف'),
        ),
        FilledButton(onPressed: _save, child: const Text('ذخیره')),
      ],
    );
  }
}
