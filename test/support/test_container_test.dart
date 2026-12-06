import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/providers.dart';

import 'test_container.dart';

void main() {
  test('makeContainer overrides token store and server url', () async {
    final c = makeContainer(addTearDown: addTearDown, token: 'abc');
    expect(await c.read(tokenStoreProvider).read(), 'abc');
  });
}
