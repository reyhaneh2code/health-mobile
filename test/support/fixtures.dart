import 'dart:convert';
import 'dart:io';

/// Reads and decodes `test/fixtures/<name>.json`.
Object? fixture(String name) =>
    jsonDecode(File('test/fixtures/$name.json').readAsStringSync());

/// Same, as a JSON object.
Map<String, dynamic> fixtureMap(String name) =>
    fixture(name)! as Map<String, dynamic>;
