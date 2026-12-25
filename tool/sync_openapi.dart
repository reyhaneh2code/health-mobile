// Extracts the part of the backend OpenAPI contract the app relies on into
// `test/contract/openapi_subset.json`, so the contract test runs offline.
//
// Usage (from the repo root):
//   dart run tool/sync_openapi.dart ../h-dashboard/docs/api/openapi.json
//
// Re-run it whenever the backend's `docs/api/openapi.json` changes, then run
// `flutter test test/contract`. Add an endpoint to [pinned] when the app
// starts using it.
import 'dart:convert';
import 'dart:io';

/// `METHOD path` pairs whose responses the app parses.
const pinned = <String>[
  'POST /login',
  'GET /user',
  'GET /me',
  'POST /token/refresh',
  'GET /notifications',
  'GET /notifications/unread-count',
  'GET /tickets',
  'GET /tickets/{ticket}',
  'GET /tickets/{ticket}/comments',
  'GET /tickets/target-units',
  'GET /tickets/meta',
  'GET /tickets/{ticket}/assignees',
  'POST /tickets/{ticket}/attachments',
  'GET /todos',
];

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln('usage: dart run tool/sync_openapi.dart <openapi.json>');
    exit(64);
  }
  final spec =
      jsonDecode(File(args.single).readAsStringSync()) as Map<String, dynamic>;
  final paths = spec['paths'] as Map<String, dynamic>;
  final components = spec['components'] as Map<String, dynamic>;

  final outPaths = <String, Map<String, dynamic>>{};
  for (final entry in pinned) {
    final [method, path] = entry.split(' ');
    final op = (paths[path] as Map<String, dynamic>?)?[method.toLowerCase()];
    if (op is! Map<String, dynamic>) {
      stderr.writeln('missing in contract: $entry');
      exit(1);
    }
    final params = [
      for (final p in (op['parameters'] as List?) ?? const [])
        (p as Map<String, dynamic>)['name'],
    ];
    (outPaths[path] ??= {})[method.toLowerCase()] = {
      'parameters': params,
      'responses': op['responses'],
    };
  }

  // Pull in every component the pinned operations reference, transitively.
  final schemas = components['schemas'] as Map<String, dynamic>;
  final responses = components['responses'] as Map<String, dynamic>;
  final outSchemas = <String, Object?>{};
  final outResponses = <String, Object?>{};
  final queue = <Object?>[outPaths];
  while (queue.isNotEmpty) {
    final node = queue.removeLast();
    if (node is Map) {
      final ref = node[r'$ref'];
      if (ref is String) {
        final name = ref.split('/').last;
        if (ref.startsWith('#/components/schemas/') &&
            !outSchemas.containsKey(name)) {
          outSchemas[name] = schemas[name];
          queue.add(schemas[name]);
        } else if (ref.startsWith('#/components/responses/') &&
            !outResponses.containsKey(name)) {
          outResponses[name] = responses[name];
          queue.add(responses[name]);
        }
      }
      queue.addAll(node.values);
    } else if (node is List) {
      queue.addAll(node);
    }
  }

  // Headers only matter by name (ETag, Retry-After...); drop their prose.
  void slimHeaders(Object? node) {
    if (node is Map) {
      final headers = node['headers'];
      if (headers is Map) node['headers'] = headers.keys.toList()..sort();
      node.values.forEach(slimHeaders);
    } else if (node is List) {
      node.forEach(slimHeaders);
    }
  }

  slimHeaders(outPaths);
  slimHeaders(outResponses);

  final info = spec['info'] as Map<String, dynamic>;
  final out = {
    'openapi': spec['openapi'],
    'info': {'title': info['title'], 'version': info['version']},
    'paths': _sorted(outPaths),
    'components': {
      'schemas': _sorted(outSchemas),
      'responses': _sorted(outResponses),
    },
  };
  File('test/contract/openapi_subset.json')
    ..createSync(recursive: true)
    ..writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(out)}\n');
  stdout.writeln(
    'wrote ${outPaths.length} paths, ${outSchemas.length} schemas, '
    '${outResponses.length} responses',
  );
}

Map<String, T> _sorted<T>(Map<String, T> m) =>
    Map.fromEntries(m.entries.toList()..sort((a, b) => a.key.compareTo(b.key)));
