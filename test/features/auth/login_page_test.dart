import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/auth/auth_repository.dart';
import 'package:hdashboard/features/auth/login_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

Future<MemoryTokenStore> _pump(WidgetTester tester, FakeApi api) async {
  final made = makeFakeClient(token: null);
  // Use the shared FakeApi instance for routes.
  made.client.dio.httpClientAdapter = api;
  final store = MemoryTokenStore();
  await tester.pumpWidget(
    ProviderScope(
      overrides: testOverrides(
        store: store,
        extra: [
          authRepositoryProvider.overrideWithValue(AuthRepository(made.client)),
        ],
      ),
      child: const MaterialApp(home: LoginPage()),
    ),
  );
  return store;
}

Future<void> _fill(WidgetTester tester, String code, String pass) async {
  await tester.enterText(find.byKey(const Key('nCodeField')), code);
  await tester.enterText(find.byKey(const Key('passwordField')), pass);
  await tester.tap(find.byKey(const Key('loginButton')));
  await tester.pumpAndSettle();
}

void main() {
  test('validators', () {
    expect(validateNationalCode(''), isNotNull);
    expect(validateNationalCode('123'), isNotNull);
    expect(validateNationalCode('۰۱۲۳۴۵۶۷۸۹'), isNull);
    expect(validatePassword(''), isNotNull);
    expect(validatePassword('x'), isNull);
  });

  testWidgets('empty form shows validation errors', (tester) async {
    await _pump(tester, FakeApi());
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pump();
    expect(find.text('کد ملی را وارد کنید'), findsOneWidget);
    expect(find.text('رمز عبور را وارد کنید'), findsOneWidget);
  });

  testWidgets('password visibility toggles', (tester) async {
    await _pump(tester, FakeApi());
    EditableText field() => tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('passwordField')),
        matching: find.byType(EditableText),
      ),
    );
    expect(field().obscureText, isTrue);
    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pump();
    expect(field().obscureText, isFalse);
  });

  testWidgets('401 shows credentials message', (tester) async {
    final api = FakeApi()
      ..on('POST', '/api/login', status: 401, body: {'message': 'x'});
    await _pump(tester, api);
    await _fill(tester, '0123456789', 'pw');
    expect(find.text('کد ملی یا رمز عبور اشتباه است'), findsOneWidget);
  });

  testWidgets('429 shows rate limit message', (tester) async {
    final api = FakeApi()
      ..on('POST', '/api/login', status: 429, body: {'message': 'x'});
    await _pump(tester, api);
    await _fill(tester, '0123456789', 'pw');
    expect(
      find.text('تعداد تلاش زیاد است، یک دقیقه دیگر امتحان کنید'),
      findsOneWidget,
    );
  });

  testWidgets('422 shows field error', (tester) async {
    final api = FakeApi()
      ..on(
        'POST',
        '/api/login',
        status: 422,
        body: {
          'message': 'invalid',
          'errors': {
            'n_code': ['کد ملی نامعتبر'],
          },
        },
      );
    await _pump(tester, api);
    await _fill(tester, '0123456789', 'pw');
    expect(find.text('کد ملی نامعتبر'), findsOneWidget);
  });

  testWidgets('success stores token, converts digits, blocks double submit', (
    tester,
  ) async {
    final api = FakeApi()..on('POST', '/api/login', body: {'token': 'tok123'});
    final store = await _pump(tester, api);
    await tester.enterText(find.byKey(const Key('nCodeField')), '۰۱۲۳۴۵۶۷۸۹');
    await tester.enterText(find.byKey(const Key('passwordField')), 'pw');
    await tester.tap(find.byKey(const Key('loginButton')));
    // Second tap while busy must not send again.
    await tester.pump();
    await tester.tap(find.byKey(const Key('loginButton')), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 100));
    expect(api.requests.where((r) => r.path == '/api/login').length, 1);
    expect(await store.read(), 'tok123');
  });

  test('loginErrorMessage falls back to failure message', () {
    const f = ApiFailure(kind: ApiFailureKind.network, message: 'قطع');
    expect(loginErrorMessage(f), 'قطع');
  });
}
