import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/tickets/attachment_upload.dart';
import 'package:hdashboard/features/tickets/ticket_detail_page.dart';
import 'package:hdashboard/features/tickets/ticket_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

class _FakePicker implements AttachmentPicker {
  _FakePicker(this.result);
  final List<PickedAttachment> result;

  @override
  Future<PickedAttachment?> camera() async =>
      result.isEmpty ? null : result.first;

  @override
  Future<List<PickedAttachment>> gallery() async => result;

  @override
  Future<List<PickedAttachment>> files() async => result;
}

Map<String, dynamic> _ticket(String status, int attachments) => {
  'data': {
    'id': 11,
    'ticket_code': 'TK-11',
    'subject': 'خرابی چاپگر',
    'content': 'متن',
    'priority': 'normal',
    'status': status,
    'status_name': status,
    'user_id': 7,
    'unit_id': 3,
    'attachments': [
      for (var i = 0; i < attachments; i++)
        {'id': i + 1, 'file_name': 'a$i.png', 'file_size': 10, 'url': 'u'},
    ],
  },
};

Widget _app(FakeApi api, AttachmentPicker picker) {
  final store = MemoryTokenStore('t');
  final c = ProviderContainer(
    overrides: [
      ...testOverrides(store: store),
      apiClientProvider.overrideWithValue(
        makeFakeClientWith(api, store).client,
      ),
      attachmentPickerProvider.overrideWithValue(picker),
    ],
  );
  addTearDown(c.dispose);
  return UncontrolledProviderScope(
    container: c,
    child: const MaterialApp(home: TicketDetailPage(ticketId: 11)),
  );
}

void main() {
  PickedAttachment file(String name, [int size = 100]) =>
      PickedAttachment(path: '/x/$name', name: name, size: size);

  group('validateAttachment', () {
    test('accepts allowed types within limits', () {
      for (final n in ['a.jpg', 'a.JPEG', 'a.png', 'a.pdf', 'a.zip', 'a.rar']) {
        expect(validateAttachment(file(n), alreadyAttached: 0), isNull);
      }
    });

    test('rejects unknown type, big file and a sixth file', () {
      expect(validateAttachment(file('a.exe'), alreadyAttached: 0), isNotNull);
      expect(validateAttachment(file('a'), alreadyAttached: 0), isNotNull);
      expect(
        validateAttachment(
          file('a.pdf', maxAttachmentBytes + 1),
          alreadyAttached: 0,
        ),
        contains('۵ مگابایت'),
      );
      expect(
        validateAttachment(
          file('a.pdf', maxAttachmentBytes),
          alreadyAttached: 0,
        ),
        isNull,
      );
      expect(validateAttachment(file('a.pdf'), alreadyAttached: 5), isNotNull);
    });
  });

  test('repository posts multipart to the attachments endpoint', () async {
    final dir = Directory.systemTemp.createTempSync('upl');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = File('${dir.path}/p.png')..writeAsBytesSync([1, 2, 3]);
    final c = makeFakeClient();
    c.api.on(
      'POST',
      '/api/tickets/11/attachments',
      status: 201,
      body: {
        'data': {'id': 9, 'file_name': 'p.png', 'file_size': 3, 'url': 'u'},
      },
    );
    final a = await TicketRepository(c.client)
        .uploadAttachment(11, path: f.path, fileName: 'p.png');
    expect(a.id, 9);
    expect(c.api.requests.single.method, 'POST');
    expect(
      c.api.requests.single.headers['content-type'].toString(),
      contains('multipart/form-data'),
    );
  });

  group('attachmentFailureText', () {
    ApiFailure fail(int code, {String? msg, Map<String, List<String>>? f}) =>
        ApiFailure(
          kind: code == 403
              ? ApiFailureKind.forbidden
              : ApiFailureKind.validation,
          message: msg ?? 'x',
          statusCode: code,
          serverMessage: msg,
          fieldErrors: f ?? const {},
        );

    test('maps the backend 422 messages and statuses', () {
      expect(
        attachmentFailureText(
          fail(
            422,
            msg: 'This ticket already has the maximum of 5 attachments.',
          ),
        ),
        contains('حداکثر'),
      );
      expect(
        attachmentFailureText(
          fail(422, msg: 'Closed tickets cannot be edited.'),
        ),
        contains('بسته'),
      );
      expect(
        attachmentFailureText(
          fail(
            422,
            f: {
              'file': ['فایل بزرگ است'],
            },
          ),
        ),
        'فایل بزرگ است',
      );
      expect(attachmentFailureText(fail(403)), contains('اجازه'));
      expect(attachmentFailureText(fail(404)), contains('ممکن نیست'));
    });
  });

  testWidgets('open ticket shows the pick buttons; closed one does not', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    addTearDown(tester.view.reset);
    final api = FakeApi()
      ..on('GET', '/api/tickets/11', body: _ticket('created', 0));
    await tester.pumpWidget(_app(api, _FakePicker(const [])));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pick-camera')), findsOneWidget);
    expect(find.byKey(const ValueKey('pick-gallery')), findsOneWidget);
    expect(find.byKey(const ValueKey('pick-file')), findsOneWidget);

    final closed = FakeApi()
      ..on('GET', '/api/tickets/11', body: _ticket('completed', 0));
    await tester.pumpWidget(_app(closed, _FakePicker(const [])));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pick-camera')), findsNothing);
    expect(find.byKey(const ValueKey('upload-closed')), findsOneWidget);
  });

  testWidgets('a picked file that is too large is rejected without upload', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    addTearDown(tester.view.reset);
    final api = FakeApi()
      ..on('GET', '/api/tickets/11', body: _ticket('created', 0));
    await tester.pumpWidget(
      _app(api, _FakePicker([file('big.pdf', maxAttachmentBytes + 1)])),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-file')));
    await tester.pumpAndSettle();
    expect(find.textContaining('بیشتر از ۵ مگابایت'), findsOneWidget);
    expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
  });

  testWidgets('buttons are disabled once five attachments exist', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 6000);
    addTearDown(tester.view.reset);
    final api = FakeApi()
      ..on('GET', '/api/tickets/11', body: _ticket('created', 5));
    await tester.pumpWidget(_app(api, _FakePicker(const [])));
    await tester.pumpAndSettle();
    final btn = tester.widget<ButtonStyleButton>(
      find.byKey(const ValueKey('pick-file')),
    );
    expect(btn.onPressed, isNull);
  });
}
