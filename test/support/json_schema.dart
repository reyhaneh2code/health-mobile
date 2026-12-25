/// A small JSON Schema (2020-12 subset) validator for the contract test.
///
/// Covers what the backend's OpenAPI 3.1 document uses: `$ref`, `type`
/// (single or list, `null` included), `properties`, `required`, `items`,
/// `additionalProperties`, `anyOf`, `oneOf`, `allOf`, `const`, `enum`,
/// `minimum` and `format: date-time`. Unknown keywords are ignored.
class JsonSchemaValidator {
  JsonSchemaValidator(this.document);

  /// The whole OpenAPI document, used to resolve `#/...` references.
  final Map<String, dynamic> document;

  /// Every violation of [schema] by [value]; empty when it conforms.
  List<String> validate(Object? value, Object? schema, [String at = r'$']) {
    final errors = <String>[];
    _check(value, schema, at, errors);
    return errors;
  }

  Object? resolve(String ref) {
    if (!ref.startsWith('#/')) throw ArgumentError('external ref: $ref');
    Object? node = document;
    for (final part in ref.substring(2).split('/')) {
      node = (node! as Map<String, dynamic>)[part];
      if (node == null) throw ArgumentError('unresolved ref: $ref');
    }
    return node;
  }

  void _check(Object? value, Object? schema, String at, List<String> errors) {
    if (schema is bool) {
      if (!schema) errors.add('$at: not allowed');
      return;
    }
    if (schema is! Map<String, dynamic>) return;

    final ref = schema[r'$ref'];
    if (ref is String) _check(value, resolve(ref), at, errors);

    final type = schema['type'];
    if (type != null) {
      final types = type is List ? type.cast<String>() : [type as String];
      if (!types.any((t) => _isType(value, t))) {
        errors.add('$at: expected ${types.join('|')}, got ${_typeOf(value)}');
        return;
      }
    }

    if (schema.containsKey('const') && schema['const'] != value) {
      errors.add('$at: expected const ${schema['const']}');
    }
    final enumValues = schema['enum'];
    if (enumValues is List && !enumValues.contains(value)) {
      errors.add('$at: $value not in $enumValues');
    }
    final minimum = schema['minimum'];
    if (minimum is num && value is num && value < minimum) {
      errors.add('$at: $value < $minimum');
    }
    if (schema['format'] == 'date-time' && value is String) {
      if (!isIsoUtc(value)) errors.add('$at: "$value" is not ISO-8601 UTC');
    }

    for (final sub in (schema['allOf'] as List?) ?? const <Object?>[]) {
      _check(value, sub, at, errors);
    }
    final anyOf = (schema['anyOf'] ?? schema['oneOf']) as List?;
    if (anyOf != null) {
      final branches = [for (final s in anyOf) validate(value, s, at)];
      if (!branches.any((b) => b.isEmpty)) {
        errors.add(
          '$at: matches no branch '
          '(${branches.map((b) => b.first).join(' / ')})',
        );
      }
    }

    if (value is Map<String, dynamic>) {
      final props =
          (schema['properties'] as Map<String, dynamic>?) ??
          const <String, dynamic>{};
      for (final name in (schema['required'] as List?) ?? const <Object?>[]) {
        if (!value.containsKey(name)) errors.add('$at: missing "$name"');
      }
      final extra = schema['additionalProperties'];
      for (final entry in value.entries) {
        final key = entry.key;
        if (props.containsKey(key)) {
          _check(entry.value, props[key], '$at.$key', errors);
        } else if (extra != null) {
          _check(entry.value, extra, '$at.$key', errors);
        }
      }
    }
    if (value is List && schema['items'] != null) {
      for (var i = 0; i < value.length; i++) {
        _check(value[i], schema['items'], '$at[$i]', errors);
      }
    }
  }

  static bool _isType(Object? v, String t) => switch (t) {
    'null' => v == null,
    'string' => v is String,
    'integer' => v is int || (v is double && v == v.roundToDouble()),
    'number' => v is num,
    'boolean' => v is bool,
    'array' => v is List,
    'object' => v is Map,
    _ => true,
  };

  static String _typeOf(Object? v) => switch (v) {
    null => 'null',
    String() => 'string',
    int() => 'integer',
    double() => 'number',
    bool() => 'boolean',
    List() => 'array',
    Map() => 'object',
    _ => v.runtimeType.toString(),
  };
}

/// Laravel's `toISOString()` shape: `2026-12-05T06:30:00.000000Z`.
final _isoUtc = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?Z$');

/// Whether [value] is an ISO-8601 timestamp in UTC (`Z` suffix).
bool isIsoUtc(String value) =>
    _isoUtc.hasMatch(value) && DateTime.tryParse(value) != null;
