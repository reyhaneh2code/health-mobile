import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/map/map_models.dart';
import 'package:hdashboard/features/map/map_repository.dart';
import 'package:hdashboard/features/map/map_state.dart';
import 'package:hdashboard/features/map/tile_config.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

Map<String, Object?> _fc(List<Map<String, Object?>> features) => {
  'type': 'FeatureCollection',
  'features': features,
};

Map<String, Object?> _feature(
  double lng,
  double lat,
  Map<String, Object?> props,
) => {
  'type': 'Feature',
  'geometry': {
    'type': 'Point',
    'coordinates': [lng, lat],
  },
  'properties': props,
};

void main() {
  group('normalizeTileTemplate', () {
    test('accepts https and internal http templates', () {
      expect(
        normalizeTileTemplate('https://t.example.ir/{z}/{x}/{y}.png'),
        isNotNull,
      );
      expect(
        normalizeTileTemplate('http://10.1.2.3:8080/tiles/{z}/{x}/{y}.png'),
        isNotNull,
      );
      expect(
        normalizeTileTemplate('https://{s}.t.example.ir/{z}/{x}/{y}.png'),
        isNotNull,
      );
    });

    test('rejects missing placeholders, spaces, public http', () {
      expect(normalizeTileTemplate(''), isNull);
      expect(normalizeTileTemplate('https://t.example.ir/{z}/{x}.png'), isNull);
      expect(
        normalizeTileTemplate('https://t.example.ir/ {z}/{x}/{y}'),
        isNull,
      );
      expect(
        normalizeTileTemplate('http://tiles.example.com/{z}/{x}/{y}.png'),
        isNull,
      );
      expect(normalizeTileTemplate('ftp://x/{z}/{x}/{y}'), isNull);
    });
  });

  group('tile controller', () {
    test('default, change, invalid and reset', () async {
      final store = MemoryTileUrlStore();
      final c = ProviderContainer(
        overrides: [
          ...testOverrides(),
          tileUrlStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(c.dispose);
      expect(await c.read(tileUrlProvider.future), osmTileTemplate);

      const mine = 'http://192.168.1.5/{z}/{x}/{y}.png';
      expect(await c.read(tileUrlProvider.notifier).change(mine), isTrue);
      expect(await c.read(tileUrlProvider.future), mine);

      expect(await c.read(tileUrlProvider.notifier).change('bad'), isFalse);
      expect(await c.read(tileUrlProvider.future), mine);

      expect(await c.read(tileUrlProvider.notifier).change(''), isTrue);
      expect(await c.read(tileUrlProvider.future), osmTileTemplate);
    });
  });

  group('parsers', () {
    test('units skip invalid coordinates', () {
      final pts = parseUnits(
        _fc([
          _feature(51.4, 35.7, {'id': 3, 'name': 'مرکز'}),
          _feature(500, 35.7, {'id': 4, 'name': 'بد'}),
        ]),
      );
      expect(pts, hasLength(1));
      expect(pts.single.title, 'مرکز');
      expect(pts.single.position.latitude, 35.7);
      expect(pts.single.position.longitude, 51.4);
    });

    test('hardware never exposes the owner', () {
      final pts = parseHardware(
        _fc([
          _feature(51, 35, {
            'id': 9,
            'pc_name': 'PC-1',
            'type': 'Desktop',
            'shutdown': true,
            'unit': {'id': 1, 'name': 'مرکز'},
            'person': {'n_code': '1', 'name': 'نام'},
          }),
        ]),
      );
      final p = pts.single;
      expect(p.subtitle, 'مرکز');
      expect(p.details['وضعیت'], 'خاموش');
      expect(
        p.details.values.join() + (p.subtitle ?? '') + p.title,
        isNot(contains('نام')),
      );
    });

    test('tickets and clusters', () {
      final t = parseTickets(
        _fc([
          _feature(51, 35, {
            'id': 5,
            'title': 'خرابی',
            'status': 'open',
            'unit': {'name': 'مرکز'},
          }),
        ]),
      );
      expect(t.single.title, 'خرابی');
      expect(t.single.details['وضعیت'], 'open');

      final c = parseClusters(
        _fc([
          _feature(51, 35, {'count': 7}),
          _feature(52, 36, {'count': 0}),
        ]),
      );
      expect(c.single.count, 7);
    });

    test('garbage body gives empty lists', () {
      expect(parseUnits(null), isEmpty);
      expect(parseClusters('x'), isEmpty);
    });
  });

  group('MapViewport', () {
    test('rounds outward and formats bbox as minLng,minLat,maxLng,maxLat', () {
      final v = MapViewport.rounded(
        minLat: 35.123,
        minLng: 51.456,
        maxLat: 35.789,
        maxLng: 51.987,
        zoom: 9.6,
      );
      expect(v.bbox, '51.45,35.12,51.99,35.79');
      expect(v.zoom, 10);
    });

    test('tiny pans give equal viewports', () {
      MapViewport mk(double d) => MapViewport.rounded(
        minLat: 35.121 + d,
        minLng: 51.451,
        maxLat: 35.781,
        maxLng: 51.981,
        zoom: 10,
      );
      expect(mk(0), mk(0.002));
    });
  });

  group('layers', () {
    const v = MapViewport(
      minLat: 35,
      minLng: 51,
      maxLat: 36,
      maxLng: 52,
      zoom: 5,
    );

    test('hardware/tickets need detail zoom', () {
      final all = MapLayerKind.values.toSet();
      expect(layerActive(MapLayerKind.units, all, v), isTrue);
      expect(layerActive(MapLayerKind.hardware, all, v), isFalse);
      const close = MapViewport(
        minLat: 35,
        minLng: 51,
        maxLat: 36,
        maxLng: 52,
        zoom: 12,
      );
      expect(layerActive(MapLayerKind.hardware, all, close), isTrue);
      expect(
        layerActive(MapLayerKind.tickets, {MapLayerKind.units}, close),
        isFalse,
      );
    });

    test('toggle', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(enabledLayersProvider), {MapLayerKind.units});
      c.read(enabledLayersProvider.notifier)
        ..toggle(MapLayerKind.hardware, on: true)
        ..toggle(MapLayerKind.units, on: false);
      expect(c.read(enabledLayersProvider), {MapLayerKind.hardware});
    });
  });

  test('repository sends bbox and zoom', () async {
    final api = FakeApi()
      ..on(
        'GET',
        '/api/gis/clusters',
        body: _fc([
          _feature(51, 35, {'count': 3}),
        ]),
      )
      ..on(
        'GET',
        '/api/gis/units',
        body: _fc([
          _feature(51, 35, {'id': 1, 'name': 'الف'}),
        ]),
      );
    final store = MemoryTokenStore('t');
    final repo = MapRepository(makeFakeClientWith(api, store).client);
    const v = MapViewport(
      minLat: 35,
      minLng: 51,
      maxLat: 36,
      maxLng: 52,
      zoom: 8,
    );
    expect((await repo.clusters(v)).single.count, 3);
    expect((await repo.units(v)).single.title, 'الف');
    expect(api.requests.first.query['bbox'], '51.0,35.0,52.0,36.0');
    expect(api.requests.first.query['zoom'], 8);
    expect(api.requests.last.query.containsKey('zoom'), isFalse);
  });
}
